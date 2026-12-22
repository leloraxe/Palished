-- Palished's server part (brought over from Palatable, 2026-12-11): what acts where the world is hosted, the dedicated
-- server or the game of a solo or co-op host. A missed Pal Sphere stays on the ground (server_spheres.lua), the last slot of
-- each inventory takes only ammo (server_ammo.lua), one slot more so that it takes none of the player's
-- (server_ammo_extra.lua), and the link that tells the players' games the server runs the ammo slot (server_link.lua).
-- The base care that was here, a Pal laid on its bed and a stuck Pal put back on the ground, moved to Growing Grounds
-- 0.2.9-beta (PK, 2026-12-16: "the bed, unstuck and everything is migrated related to the base").
-- With ammoExtraSlot turned off, the extra slot is given back (server_slot_back.lua, 2026-12-15).
-- Each module asks the game whether this machine is the server and stays idle when it is not: in the game of a player
-- who joins a server, this part does nothing.
-- Palatable, the mod these come from, runs the same features. With Palatable enabled beside Palished, Palatable keeps
-- the ammo slot and the link (no two links write the record), and keeps the spheres unless its own config.lua turns
-- them off (spheres = { enabled = false }): no sphere comes back twice. Settings are Palished's config.lua: missedSpheres,
-- ammoSlot, ammoExtraSlot.
local Palished = require("palished")
local LINK_VERSION = { 0, 4, 0 } -- the record's version: major 0, the one the wire and Palished's reader accept
local S = {}

-- Whether the loader runs Palatable from the same Mods folder: its enabled.txt, or a "Palatable : 1" line in mods.txt.
-- mods: the Mods folder, with its trailing separator.
function S.palatableBeside(mods, open)
    open = open or io.open
    local f = open(mods .. "Palatable" .. mods:sub(-1) .. "enabled.txt", "rb")
    if f then f:close() return true end
    local list = open(mods .. "mods.txt", "rb")
    if not list then return false end
    local text = list:read("a") or ""
    list:close()
    text = text:gsub("^\239\187\191", "") -- UE4SS skips the UTF-8 BOM on the first line.
    for line in text:gmatch("[^\r\n]+") do
        if not line:match("^%s*;") and line:match("^%s*Palatable%s*:%s*1%s*$") then return true end
    end
    return false
end

-- Whether Palatable, beside, runs one of its features itself ("spheres"): true unless its config.lua says
-- <feature> = { enabled = false }. A file that cannot be read counts as on, as Palatable's default is: two mods never
-- both give a sphere back.
function S.palatableRuns(mods, feature, load)
    load = load or loadfile
    local chunk = load(mods .. "Palatable" .. mods:sub(-1) .. "config.lua", "t", {})
    if not chunk then return true end
    local ok, config = pcall(chunk)
    if not ok or type(config) ~= "table" or type(config[feature]) ~= "table" then return true end
    return config[feature].enabled ~= false
end

-- Whether this is a dedicated server: the server's executable sits a few folders above the mod (Pal/Binaries/Win64,
-- with the mod in ue4ss/Mods/Palished or deeper). The client's executable has another name.
function S.dedicated(root, open)
    open = open or io.open
    if not root then return false end
    local sep = root:match("[/\\]") or "/"
    local dir = root
    for _ = 1, 6 do
        dir = dir:match("^(.*)[/\\][^/\\]+$")
        if not dir then return false end
        for _, exe in ipairs({ "PalServer-Win64-Shipping-Cmd.exe", "PalServer-Win64-Shipping.exe" }) do
            local f = open(dir .. sep .. exe, "rb")
            if f then f:close() return true end
        end
    end
    return false
end

-- The settings the modules were written for, from Palished's switches. The rolling sphere's timings keep Palatable's values; the wait before
-- a missed sphere is put down is a third of Palatable's (100 ms for 300: see server_spheres.lua).
function S.settings(settings)
    return {
        spheres = { enabled = settings.missedSpheres == true, roll = false, waitMs = 100, restSpeed = 100, rollSeconds = 4 },
        ammoSlot = { enabled = settings.ammoSlot == true, extraSlot = settings.ammoExtraSlot == true, giveBack = settings.ammoExtraSlot == false },
    }
end

-- Starts the part: returns false and why when it stays off, else true (its modules start a second later, on the game thread).
function S.start(settings, root)
    local cfg = S.settings(settings)
    if not cfg.spheres.enabled and not cfg.ammoSlot.enabled and not cfg.ammoSlot.giveBack then
        return false, "missed spheres and ammo slot are off in config.lua"
    end
    local mods = root and root:match("^(.*[/\\])[^/\\]+[/\\]?$")
    local log, safe = Palished.log, Palished.safe
    if mods and S.palatableBeside(mods) then
        -- Palatable's pouches give slots of their own: a count cannot tell Palished's extra slot from theirs, so nothing is given back.
        if cfg.ammoSlot.giveBack then
            log("Server part: ammoExtraSlot is off, but with Palatable beside Palished the extra slot is not given back (Palatable's pouches give slots of their own)")
        end
        cfg.ammoSlot.enabled, cfg.ammoSlot.extraSlot, cfg.ammoSlot.giveBack = false, false, false
        if cfg.spheres.enabled and S.palatableRuns(mods, "spheres") then cfg.spheres.enabled = false end
        if not cfg.spheres.enabled then return false, "Palatable is enabled beside Palished and runs these features itself" end
        log("Server part: Palatable is enabled beside Palished and keeps the ammo slot and its link; its config.lua turns off "
            .. "missed spheres, so Palished runs them")
    end
    local forgetters = {}
    local mapLoadKnown = false
    if type(RegisterLoadMapPreHook) == "function" then
        mapLoadKnown = pcall(RegisterLoadMapPreHook, function()
            for _, fn in ipairs(forgetters) do safe(fn) end
        end)
    end
    local E = {
        root = root, log = log, valid = Palished.valid, settings = cfg, mapLoadKnown = mapLoadKnown, version = LINK_VERSION,
        later = function(ms, fn) Palished.later(math.floor(ms), fn) end,
        every = function(ms, fn) return LoopInGameThreadWithDelay(math.floor(ms), function() safe(fn) end) end,
        onMapLoad = function(fn) forgetters[#forgetters + 1] = fn end,
    }
    local function make(name, extra)
        return pcall(function()
            local env = setmetatable(extra or {}, { __index = E })
            return require(name)(env)
        end)
    end
    local hasSpheres, spheres = make("server_spheres")
    local hasLink, link = make("server_link")
    local hasAmmo, ammo = make("server_ammo", { link = hasLink and link or nil })
    local hasBack, back = nil, nil
    if cfg.ammoSlot.giveBack then hasBack, back = make("server_slot_back") end
    -- The loops start from the game thread; the ammo slot offers its feature to the link before the link's first look.
    E.later(1000, function()
        local parts = {}
        local function run(label, has, module)
            if not has then log("Server part: " .. label .. " could not load: " .. tostring(module)); parts[#parts + 1] = label .. " FAILED" return end
            local ok, on = pcall(module.start)
            if not ok then log("Server part: " .. label .. " could not start: " .. tostring(on)) end
            parts[#parts + 1] = label .. (ok and (on and " on" or " off") or " FAILED")
        end
        run("missed spheres", hasSpheres, spheres)
        run("ammo slot", hasAmmo, ammo)
        if cfg.ammoSlot.enabled then run("link", hasLink, link) end
        if cfg.ammoSlot.giveBack then run("extra slot given back", hasBack, back) end
        log("Server part loaded: " .. table.concat(parts, ", ") .. " (each stays idle on a machine that is not the server)")
    end)
    return true
end

return S
