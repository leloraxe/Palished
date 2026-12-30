-- Stateless engine helpers. Callers own caches and reset them on map travel.
local RENDERING = "/Script/Engine.Default__KismetRenderingLibrary"
local UTILITY = "/Script/Pal.Default__PalUtility"
local M = {}

-- Shared by the package name and settings tab.
M.VERSION = "1.8.6-preview.2"

-- Reserve the highest wire index for the last Common slot. Palatable sends a fixed index.
M.AMMO_LAST = 4094

M.Visibility = {Visible = 0, Collapsed = 1, Hidden = 2, HitTestInvisible = 3, SelfHitTestInvisible = 4}

local function valid(o) return o and o:IsValid() end
M.valid = valid
-- Skip class defaults (0x10) and archetypes (0x20).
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

-- Reset releases captured widgets even when Unreal fires the timer later.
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

-- Coalesce same-frame notices. World travel detaches pending callbacks.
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

-- Reuse callbacks across attempts because UE4SS retains failed registrations.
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

-- Try on construction, then bound retries when a class loads late.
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
function M.allLive(class)
    local out = {}
    local ok, list = pcall(FindAllOf, class)
    if not ok or type(list) ~= "table" then return out end
    for _, o in ipairs(list) do
        if valid(o) and not o:GetFullName():find("Default__", 1, true) then out[#out + 1] = o end
    end
    return out
end
-- Throttle full object scans across map loads.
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

-- Return left, top, right and bottom relative to the anchor.
function M.edges(slot)
    local at, size, align = slot:GetPosition(), slot:GetSize(), slot:GetAlignment()
    return at.X - align.X * size.X, at.Y - align.Y * size.Y, at.X + (1 - align.X) * size.X, at.Y + (1 - align.Y) * size.Y
end

-- Copy layout properties, optionally including the size rule.
function M.copySlot(from, to, withSize)
    to:SetPadding(from.Padding)
    to:SetHorizontalAlignment(from.HorizontalAlignment)
    to:SetVerticalAlignment(from.VerticalAlignment)
    if withSize then to:SetSize(from.Size) end
end

-- Return zero when the minimum font size is unavailable.
function M.minFontSize(context)
    local ok, size = pcall(function()
        return StaticFindObject(UTILITY):GetOptionSubsystem(context):GetUISettings().MinFontSize
    end)
    return ok and type(size) == "number" and size or 0
end

-- Resolve paths from the calling script. Tail calls hide it from debug.getinfo.
function M.modFile(...)
    local source = debug.getinfo(2, "S").source:gsub("^@", "")
    local root, sep = source:match("^(.*)([/\\])[Ss]cripts[/\\][^/\\]+$")
    return root and table.concat({root, ...}, sep)
end

-- Distinguish missing files from textures rejected by the importer.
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
