-- Behavioral harness: palatable_link.lua on a fake engine. The record is the one Palatable's server publishes on the
-- game state (palatable_wire.lua); the module finds the game state once per world, reads the record at most once a
-- second, forgets everything at a map load, and says in the log what it found.
local root = arg[1] or "./"
package.path = root .. "Scripts/?.lua;" .. package.path
local realprint = print
local W = require("palatable_wire")
local checks = 0
local function check(c, what) checks = checks + 1; assert(c, what) end

local logs, now, loadMap = {}, 0, nil
local calls = {}
function print(s) assert(s:find("^%[Palished%] ") and s:sub(-1) == "\n", "log tag: " .. s); logs[#logs + 1] = s:gsub("^%[Palished%] ", ""):gsub("\n$", "") end
local function logged(text) local n = 0 for _, l in ipairs(logs) do if l:find(text, 1, true) then n = n + 1 end end return n end

local id = 0
local function object(t)
    id = id + 1
    t.alive = true; t.id = id
    function t:IsValid() return self.alive end
    return t
end
local SCENE = object({})
-- a game state carrying the engine's own root component and, maybe, our record
local function gameState(record)
    local list = {object({RelativeLocation = {X = 0, Y = 0, Z = 0}, RelativeScale3D = {X = 1, Y = 1, Z = 1}})}
    if record then
        local loc, scale = W.encode(record.version, record.features, record.slot, record.rev or 0)
        list[#list + 1] = object({RelativeLocation = loc, RelativeScale3D = scale})
    end
    local s = object({components = list})
    function s:K2_GetComponentsByClass(class)
        assert(class == SCENE, "asked for the SceneComponent class")
        calls.read = (calls.read or 0) + 1
        local out = {}
        for i, c in ipairs(self.components) do out[i] = {get = function() return c end} end
        return out
    end
    return s
end

local worldState = nil -- what the game state routes give
local routes = {statics = true, utility = true}
local player = object({})
local function install()
    function StaticFindObject(path)
        if path == "/Script/Engine.SceneComponent" then return SCENE end
        if path == "/Script/Engine.Default__GameplayStatics" then
            return object({GetGameState = function(_, ctx) assert(ctx == player); calls.statics = (calls.statics or 0) + 1
                if not routes.statics then error("no such function") end return worldState end})
        end
        if path == "/Script/Pal.Default__PalUtility" then
            return object({GetPalGameStateInGame = function(_, ctx) assert(ctx == player); calls.utility = (calls.utility or 0) + 1
                if not routes.utility then error("no such function") end return worldState end})
        end
    end
    function FindFirstOf(class) assert(class == "PalGameStateInGame"); calls.walk = (calls.walk or 0) + 1; return worldState end
    function RegisterLoadMapPreHook(fn) loadMap = fn; calls.hooks = (calls.hooks or 0) + 1 end
    package.loaded.UEHelpers = nil
    package.preload.UEHelpers = function() return {GetPlayerController = function() return player end} end
end
local function fresh()
    logs, now, calls = {}, 0, {}
    package.loaded.palatable_link = nil
    install()
    local link = require("palatable_link")
    link.clock(function() return now end)
    link.start()
    return link
end
local RECORD = {version = {0, 2, 0}, features = {ammoSlot = true}, slot = 0}

-- 1. a record on the game state: read, logged once, the line names the route and the slot
do
    local link = fresh()
    check(logged("Loaded: Palatable link") == 1, "load line")
    worldState = gameState(RECORD)
    local r = link.current()
    check(r and r.ammoSlot == 0 and r.version[2] == 2, "record read")
    check(logged("Palatable link: server runs Palatable 0.2.0, ammo slot = Common slot 0") == 1, "found line")
    check(logged("Palatable link: game state found by GameplayStatics:GetGameState") == 1, "route named")
    check(calls.walk == nil and calls.utility == nil, "the cheap route was enough, no walk over every object")
    -- read afresh at most once a second
    local reads = calls.read
    for _ = 1, 20 do link.current() end
    check(calls.read == reads, "nothing read inside the second")
    now = 0.99; link.current(); check(calls.read == reads, "still inside the second")
    now = 1.0; link.current(); check(calls.read == reads + 1, "read again after a second")
    check(logged("server runs Palatable") == 1, "the found line is said once")
    -- the game state is kept: the second read did not ask the engine for it again
    check(calls.statics == 1, "game state asked once")
    -- opening: a record exists, so no 'none' line
    now = 5; link.opening(); check(logged("no record found") == 0, "no none line with a record")
end

-- 2. no record: nil, one line at the first opening only, none at the second
do
    local link = fresh()
    worldState = gameState(nil)
    check(link.current() == nil, "only the engine's own root component: no record")
    check(logged("server runs Palatable") == 0, "nothing found, nothing said")
    now = 2
    check(link.opening() == nil, "opening: nil")
    check(logged("Palatable link: no record found at the first inventory opening") == 1, "the none line")
    now = 4; link.opening(); now = 6; link.opening()
    check(logged("no record found") == 1, "said once")
    -- a record that arrives later is found, and said
    worldState.components[#worldState.components + 1] = gameState(RECORD).components[2]
    now = 8
    check(link.current() and logged("server runs Palatable 0.2.0") == 1, "late record found")
end

-- 3. a broken record is no record (checksum), a feature off is a record without a slot
do
    local link = fresh()
    worldState = gameState(RECORD)
    worldState.components[2].RelativeScale3D.Y = worldState.components[2].RelativeScale3D.Y + 1
    check(link.current() == nil, "bad checksum: vanilla")
    link = fresh()
    worldState = gameState({version = {0, 3, 1}, features = {ammoSlot = false}})
    local r = link.current()
    check(r and r.ammoSlot == nil, "record without a slot")
    check(logged("server runs Palatable 0.3.1, ammo slot = off") == 1, "off line")
end

-- 4. a map load forgets the game state and the record: a stale game state that still passes IsValid is not read
do
    local link = fresh()
    local old = gameState(RECORD)
    worldState = old
    check(link.current(), "record in the first world")
    local newer = gameState(nil)
    worldState = newer
    now = 0.5
    check(link.current(), "inside the second: the answer kept")
    loadMap()
    check(link.current() == nil, "after the map load, the old record is gone at once (new game state has none)")
    check(calls.statics == 2, "the game state is asked again in the new world")
    -- the old object still reports valid (JEU.md: 12 to 20 % of them do): it is never read again
    check(old:IsValid(), "old state still passes IsValid")
    local reads = calls.read
    now = 5; link.current()
    check(calls.read == reads + 1, "the new world's state is read (and the old one is not)")
    -- the new world's own record is announced again
    worldState = gameState({version = {0, 2, 0}, features = {ammoSlot = true}, slot = 0})
    loadMap(); now = 9
    check(link.current() and logged("server runs Palatable 0.2.0, ammo slot = Common slot 0") == 2, "said again in the new world")
    -- a dead game state is found again
    worldState.alive = false
    local fresher = gameState({version = {0, 2, 0}, features = {ammoSlot = true}, slot = 3})
    worldState = fresher
    now = 11
    local r = link.current()
    check(r and r.ammoSlot == 3, "a game state that died is replaced")
    -- the first opening of the new world says nothing when a record is there, and the old world's flag is forgotten
    loadMap(); worldState = gameState(nil); now = 20
    check(link.opening() == nil and logged("no record found at the first inventory opening") == 1, "the none line again in the new world")
end

-- 5. routes: the second when the first is missing, the walk last, once per world
do
    local link = fresh()
    routes.statics = false
    worldState = gameState(RECORD)
    check(link.current(), "second route")
    check(logged("game state found by PalUtility:GetPalGameStateInGame") == 1 and calls.walk == nil, "second route named, no walk")
    routes.utility = false
    link = fresh()
    check(link.current(), "walk route")
    check(logged("game state found by FindFirstOf(PalGameStateInGame)") == 1 and calls.walk == 1, "walk route named")
    -- nothing found anywhere: one line, and the walk is not repeated every second
    worldState = nil
    loadMap(); now = 30
    check(link.current() == nil, "no game state")
    check(logged("no game state found by any route") == 1, "said")
    local walks = calls.walk
    for i = 1, 5 do now = 30 + i * 2; link.current() end
    check(calls.walk == walks and logged("no game state found by any route") == 1, "the walk is made once per world")
    routes.statics, routes.utility = true, true
end

-- 6. no player yet: nothing is asked, nothing walked
do
    local link = fresh()
    package.preload.UEHelpers = function() return {GetPlayerController = function() return nil end} end
    package.loaded.UEHelpers = nil
    worldState = gameState(RECORD)
    check(link.current() == nil and calls.statics == nil and calls.walk == nil, "no context: no call")
    package.loaded.UEHelpers = nil
    package.preload.UEHelpers = function() return {GetPlayerController = function() return player end} end
    now = 3
    check(link.current(), "with a player the record is read")
    -- a context given by the caller is used
    link = fresh()
    check(link.current(player), "a given context")
end

-- 7. start registers the map hook once
do
    local link = fresh()
    link.start(); link.start()
    check(calls.hooks == 1, "start twice registers once")
end

print = realprint
print("test_palatable_link: " .. checks .. " checks passed")
