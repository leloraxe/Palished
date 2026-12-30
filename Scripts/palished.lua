-- What every Palished module would otherwise copy: validity, the log, object flags, the numbers of ESlateVisibility,
-- a canvas slot's edges, the copy of a box slot's look, the game's minimum font size, the mod's folder, the import of a picture, the guarded
-- game-thread timer and the creation watch of a hooked class. Plain helpers only: no hook of its own, and nothing kept from a world. Each
-- module keeps its own failure guard, its caches and what it forgets at a map load.
local RENDERING = "/Script/Engine.Default__KismetRenderingLibrary"
local UTILITY = "/Script/Pal.Default__PalUtility"
local M = {}

-- The version of the mod: the one place it is written. tools/package.py reads it for the name of the zip, and the Mod
-- Settings tab shows it above Palished's section.
M.VERSION = "1.8.6-preview.2"

-- In the link's ammo slot index (palatable_wire.lua, 0..4094): "the last slot of each player's Common container". Sent by
-- Palished's own server part (server_ammo.lua), which reserves each player's last slot; Palatable sends a real index (0).
-- The wire is not changed: 4094 is the highest index it carries, and no container has that many slots.
M.AMMO_LAST = 4094

-- ESlateVisibility, as the engine takes it in SetVisibility and gives it from GetVisibility.
M.Visibility = {Visible = 0, Collapsed = 1, Hidden = 2, HitTestInvisible = 3, SelfHitTestInvisible = 4}

local function valid(o) return o and o:IsValid() end
M.valid = valid
-- A real object of the game: not a class default object (0x10) nor an archetype (0x20), which the game's screens are
-- also announced for.
function M.live(o) return valid(o) and not o:HasAnyFlags(0x30) end
function M.classOf(o) return o:GetClass():GetAddress() end
function M.liveClass(o)
    if M.live(o) then return M.classOf(o) end
end

-- IsValid can pass after Unreal reuses a widget's address.
function M.hasClass(o, expected)
    if not expected or not valid(o) then return false end
    local ok, class = pcall(M.classOf, o)
    return ok and class == expected
end

-- The same object, by address: two handles can name one object.
function M.same(a, b) return valid(a) and valid(b) and a:GetAddress() == b:GetAddress() end

function M.log(s) print("[Palished] " .. tostring(s) .. "\n") end
-- A log function and a once-only one of a module, which keeps the lines it said.
function M.logger()
    local said = {}
    return M.log, function(s) if not said[s] then said[s] = true; M.log(s) end end
end

-- A call that may fail, which logs its error instead of letting it out.
function M.safe(fn)
    local ok, err = pcall(fn)
    if not ok then M.log("ERROR " .. tostring(err)) end
end
-- A game-thread timer whose callback is guarded by safe.
function M.later(ms, fn)
    ExecuteInGameThreadWithDelay(ms, function() M.safe(fn) end)
end

-- Only for work that belongs to a particular window or world. The engine can still
-- run its timer after reset, but the captured objects are released immediately.
-- Keep startup and hook registration on the original timer.
function M.scopedTimer(schedule)
    local pending = {}
    local function later(ms, fn)
        local function run()
            local action = pending[run]
            if action then
                pending[run] = nil
                action()
            end
        end
        pending[run] = fn
        schedule(ms, run)
    end
    return later, function() pending = {} end
end

-- Group notices from one frame. Clearing pending on travel detaches the
-- old callback without blocking a new batch in the next world.
function M.batch(later, run)
    local q = {}
    function q.collect()
        if q.pending then return q.pending end
        local batch = {}
        q.pending = batch
        later(0, function()
            if q.pending ~= batch then return end
            q.pending = nil
            run(batch)
        end)
        return batch
    end
    return q
end

-- Each module owns its registrations. UE4SS retains callbacks even when
-- a Blueprint isn't loaded, so reuse the first callback and bound retries.
local HOOK_TRIES = 6
function M.hooks()
    local h, pending = {attempts = 0}, {}
    function h.bind(path, fn)
        if h[path] then return true end
        local entry = pending[path]
        if not entry then
            entry = {fn = fn, tries = 0}
            pending[path] = entry
        end
        if entry.tries >= HOOK_TRIES then return false end
        entry.tries, h.attempts = entry.tries + 1, h.attempts + 1
        if not pcall(RegisterHook, path, entry.fn) then return false end
        h[path], pending[path] = true, nil
        return true
    end
    return h
end

-- Install before the first widget draws. Coalesce retries for a burst of
-- objects and retire the watcher after success or repeated failure.
function M.watch(path, later, install)
    local remaining, queued = HOOK_TRIES, false
    local function attempt()
        if remaining == 0 then return end
        remaining = remaining - 1
        if install() then remaining = 0 end
    end
    NotifyOnNewObject(path, function()
        if remaining == 0 then return end
        pcall(attempt)
        if remaining > 0 and not queued then
            queued = true
            later(100, function() queued = false; attempt() end)
        end
    end)
    later(1000, attempt) -- the class may already exist at startup
end

-- Pass a world-local cache. Script objects can already exist before LoadAsset.
function M.asset(path, cache)
    local o = cache and cache[path]
    if valid(o) then return o end
    if path:sub(1, 8) == "/Script/" then o = StaticFindObject(path) end
    if not valid(o) then o = LoadAsset(path) end
    assert(valid(o), "Unavailable: " .. path)
    if cache then cache[path] = o end
    return o
end

function M.find(path)
    local ok, o = pcall(StaticFindObject, path)
    return ok and valid(o) and o or nil
end
-- A hook parameter's value: UE4SS hands some wrapped (v:get()), some plain.
function M.value(v)
    local ok, inner = pcall(function() return v:get() end)
    if ok then return inner end
    return v
end
-- An id's Guid (id.ID) as one key, "A:B:C:D".
function M.guidKey(id)
    local g = id.ID
    return string.format("%d:%d:%d:%d", g.A, g.B, g.C, g.D)
end
-- The real objects of a class (valid, never its class default object): a list, empty when there are none.
function M.allLive(class)
    local out = {}
    local ok, list = pcall(FindAllOf, class)
    if not ok or type(list) ~= "table" then return out end
    for _, o in ipairs(list) do
        if valid(o) and not o:GetFullName():find("Default__", 1, true) then out[#out + 1] = o end
    end
    return out
end
-- FindAllOf stalls the server thread. Cache the manager and throttle searches across map loads.
function M.playerManager(now)
    local manager, at = nil, nil
    return function()
        if manager ~= nil and valid(manager) then return manager end
        local t = now()
        if at and t - at < 30 then return nil end
        at = t
        manager = M.allLive("PalPlayerManager")[1]
        return manager
    end, function() manager, at = nil, now() end
end

-- A child of a panel, by name (a widget that is not a variable of its screen).
function M.child(panel, name)
    for i = 0, panel:GetChildrenCount() - 1 do
        local c = panel:GetChildAt(i)
        if valid(c) and c:GetFName():ToString() == name then return c end
    end
end

-- A canvas slot's edges: left, top, right, bottom, measured from its anchor point. The slot's position is the point of
-- its box that its alignment names ((0,0) the top left, (1,1) the bottom right), so the edges are not position and size
-- alone. Add the anchor point times the canvas size for canvas coordinates.
function M.edges(slot)
    local at, size, align = slot:GetPosition(), slot:GetSize(), slot:GetAlignment()
    return at.X - align.X * size.X, at.Y - align.Y * size.Y, at.X + (1 - align.X) * size.X, at.Y + (1 - align.Y) * size.Y
end

-- The look of a box or overlay slot given to another: padding and alignment, and the size rule when `withSize` (an
-- overlay slot has no Size, so the caller says). `from` is a slot, or a table that holds those four fields.
function M.copySlot(from, to, withSize)
    to:SetPadding(from.Padding)
    to:SetHorizontalAlignment(from.HorizontalAlignment)
    to:SetVerticalAlignment(from.VerticalAlignment)
    if withSize then to:SetSize(from.Size) end
end

-- The game's minimum font size (Settings, Common: 0, 12, 16 or 18); 0 when it cannot be read. `context` is any
-- widget; the caller keeps its own clamp.
function M.minFontSize(context)
    local ok, size = pcall(function()
        return StaticFindObject(UTILITY):GetOptionSubsystem(context):GetUISettings().MinFontSize
    end)
    return ok and type(size) == "number" and size or 0
end

-- A file of the mod's folder, found from the path of the script that asks (.../Palished/Scripts/<script>.lua): the
-- parts are joined to the folder with its own separator, as in modFile("Icons", "x.png"). nil when that path is
-- unknown. Not to be called as a tail call, which would hide the asking script from debug.getinfo.
function M.modFile(...)
    local source = debug.getinfo(2, "S").source:gsub("^@", "")
    local root, sep = source:match("^(.*)([/\\])[Ss]cripts[/\\][^/\\]+$")
    return root and table.concat({root, ...}, sep)
end

-- A picture file as a texture of the engine. nil, "absent" when the file cannot be opened (or is nil), nil,
-- "refused" when the engine gives no texture. The caller keeps the texture and says what it wants of either.
function M.importPicture(context, file)
    local f = file and io.open(file, "rb")
    if not f then return nil, "absent" end
    f:close()
    local lib = StaticFindObject(RENDERING)
    local tex = valid(lib) and lib:ImportFileAsTexture2D(context, file)
    if valid(tex) then return tex end
    return nil, "refused"
end

-- Palworld's Saturation parameter removes colour at 1 and adds it below 0.
local SATURATION = "/Game/Pal/Material/UI/Ingame/M_UI_ColorSaturation.M_UI_ColorSaturation"
function M.saturated(pc, art, path, amount)
    local lib = StaticFindObject("/Script/Engine.Default__KismetMaterialLibrary")
    local m = lib:CreateDynamicMaterialInstance(pc, art(SATURATION), FName("None"), 0)
    m:SetTextureParameterValue(FName("Texture"), art(path))
    m:SetScalarParameterValue(FName("Saturation"), amount)
    return m
end

return M
