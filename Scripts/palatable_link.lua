-- Read the shared host record at most once per second. Missing records leave the UI unchanged.
local Wire = require("palatable_wire")
local Palished = require("palished")
local ENGINE = "/Script/Engine.Default__GameplayStatics"
local UTILITY = "/Script/Pal.Default__PalUtility"
local SCENE = "/Script/Engine.SceneComponent"
local REFRESH = 1 -- seconds between two reads of the record
local M = {}

local world -- what this module knows of the world being played; a new table at each map load
local started = false
local clock = function() return os.clock() end
local function fresh() return {said = {}} end
local valid, log = Palished.valid, Palished.log
local function once(s) if not world.said[s] then world.said[s] = true; log(s) end end

-- Somewhere in the game for the engine calls to start from.
local function context(given)
    if valid(given) then return given end
    local ok, helpers = pcall(require, "UEHelpers")
    if not ok or type(helpers) ~= "table" or not helpers.GetPlayerController then return end
    local found, controller = pcall(helpers.GetPlayerController)
    if found and valid(controller) then return controller end
end

-- Try cheap lookups before scanning for the game state.
local function find(given)
    local ctx = context(given)
    if not ctx then return end -- no player yet: try again at the next read
    local routes = {
        {"GameplayStatics:GetGameState", function() return StaticFindObject(ENGINE):GetGameState(ctx) end},
        {"PalUtility:GetPalGameStateInGame", function() return StaticFindObject(UTILITY):GetPalGameStateInGame(ctx) end},
        {"FindFirstOf(PalGameStateInGame)", function() return FindFirstOf("PalGameStateInGame") end, walk = true},
    }
    for _, route in ipairs(routes) do
        if not route.walk or not world.walked then
            world.walked = world.walked or route.walk
            local ok, state = pcall(route[2])
            if ok and valid(state) then
                once("Palatable link: game state found by " .. route[1])
                return state
            end
        end
    end
    once("Palatable link: no game state found by any route")
end

local function announce(record)
    local v = record.version
    once(string.format("Palatable link: server runs Palatable %d.%d.%d, ammo slot = %s", v[1], v[2], v[3],
        record.ammoSlot and ("Common slot " .. (record.ammoSlot == Palished.AMMO_LAST and "last" or record.ammoSlot)) or "off"))
end

function M.current(given)
    local now = clock()
    if world.at and now - world.at < REFRESH then return world.record end
    world.at = now
    if not valid(world.state) then world.state = nil end
    world.state = world.state or find(given)
    local record
    if world.state then
        local class = StaticFindObject(SCENE)
        if valid(class) then record = Wire.read(world.state, class) end
    end
    world.record = record
    if record then announce(record) end
    return record
end

-- Refresh on inventory open so a new server record can take effect.
function M.opening(given)
    local record = M.current(given)
    if not world.opened then
        world.opened = true
        if not record then
            once("Palatable link: no record found at the first inventory opening (no Palatable on the server, or its "
                .. "record has not reached this client)")
        end
    end
    return record
end

-- Discard cached handles on world travel.
function M.start()
    if started then return M end
    started = true
    RegisterLoadMapPreHook(function() world = fresh() end) -- the world being left: forget its game state and record
    log("Loaded: Palatable link (reads the server's handshake record on the game state)")
    return M
end

M.clock = function(fn) clock = fn end -- tests only: the time source
world = fresh()
return M
