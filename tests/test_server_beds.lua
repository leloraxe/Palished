-- server_beds.lua: a Pal that sleeps away from its bed is laid on it, on a fake engine. The calls are Palatable's
-- (pal_fixes.lua, run on PK's server since 2026-11-29): the bed model's GetSleepingHandle, TryGetIndividualActor,
-- the bed actor's Pal location component, the action type, and the game's FixSleepingLocation_ToAll.
-- Run: lua tests/test_server_beds.lua ./
local root = arg[1] or "./"
package.path = root .. "Scripts/?.lua;" .. package.path
local checks = 0
local function check(ok, what) checks = checks + 1; if not ok then error("FAILED: " .. what, 2) end end

-- an object of the game: valid until killed; a method called with a dot fails
local function object(name, members)
    local alive = true
    local o = {}
    setmetatable(o, { __index = function(_, k)
        if k == "IsValid" then return function(self) assert(self == o, "IsValid with a dot"); return alive end end
        assert(alive, "a dead object was used: " .. name .. "." .. tostring(k))
        if k == "GetFullName" then return function(self) assert(self == o); return name end end
        if k == "kill" then return function() alive = false end end
        local v = members[k]
        assert(v ~= nil, "unknown member " .. name .. "." .. tostring(k))
        if type(v) == "function" then return function(self, ...) assert(self == o, k .. " with a dot"); return v(...) end end
        return v
    end })
    return o
end
local function valid(o) return o ~= nil and o:IsValid() end

local W = { server = true, time = 1000, finds = 0, fixes = {}, logs = {}, beds = {} }
local SPOT = object("SpotClass", {})
local KISMET = object("Kismet", { IsServer = function(ctx) assert(valid(ctx), "IsServer without a world"); return W.server end })
StaticFindObject = function(path)
    if path == "/Script/Engine.Default__KismetSystemLibrary" then return KISMET end
    if path == "/Script/Pal.PalMapObjectMedicalPalBedPalLocationComponent" then return SPOT end
end
FindAllOf = function(class)
    assert(class == "PalMapObjectMedicalPalBedModel", "searched " .. class)
    W.finds = W.finds + 1
    return W.beds
end
local function logged(text) local n = 0 for _, l in ipairs(W.logs) do if l:find(text, 1, true) then n = n + 1 end end return n end

-- A Pal at (x, y, z), its capsule 50 cm high from its centre, asleep unless told; a bed with its Pal location at
-- (0, 0, 100) and its sleeper (or none).
local function pal(name, x, y, z, action)
    local p = { at = { X = x, Y = y, Z = z }, action = action or 1 }
    p.actor = object("BP_" .. name .. "_C /Game/Pal/Maps/MainWorld.BP_" .. name .. "_C_" .. tostring(#W.fixes + 7), {
        ActionComponent = object("Actions", { GetCurrentActionType = function(b) assert(b == false); return p.action end }),
        CapsuleComponent = object("Capsule", { GetScaledCapsuleHalfHeight = function() return 50 end }),
        K2_GetActorLocation = function() return p.at end,
        FixSleepingLocation_ToAll = function(t)
            W.fixes[#W.fixes + 1] = { who = name, t = t }
            p.at = { X = t.Translation.X, Y = t.Translation.Y, Z = t.Translation.Z + 50 }
        end,
    })
    return p
end
local function bed(n, sleeper)
    local b = { sleeper = sleeper }
    local spot = object("Spot", {
        K2_GetComponentLocation = function() return { X = 0, Y = 0, Z = 100 } end,
        K2_GetComponentToWorld = function() return { Rotation = { X = 0, Y = 0, Z = 0.5, W = 0.87 }, Translation = { X = 0, Y = 0, Z = 100 } } end,
    })
    local actor = object("BedActor" .. n, { GetComponentByClass = function(c) assert(c == SPOT); return spot end })
    local handle = object("Handle" .. n, { TryGetIndividualActor = function() return b.sleeper and b.sleeper.actor end })
    b.model = object("PalMapObjectMedicalPalBedModel /Game/Pal/Maps/MainWorld.Bed" .. n, {
        GetSleepingHandle = function() return handle end,
        GetActor = function() return actor end,
    })
    return b
end

local function module(settings)
    W.loops, W.mapHooks = {}, {}
    local E = {
        valid = valid, log = function(s) W.logs[#W.logs + 1] = s end, now = function() return W.time end,
        settings = { beds = settings or { enabled = true, sweepSeconds = 5, distance = 150, confirmSweeps = 2, maxTries = 3 } },
        every = function(ms, fn) W.loops[#W.loops + 1] = { ms = ms, fn = fn } end,
        onMapLoad = function(fn) W.mapHooks[#W.mapHooks + 1] = fn end,
    }
    return dofile(root .. "Scripts/server_beds.lua")(E)
end
local function sweep(n, F) for _ = 1, n or 1 do W.time = W.time + 5; F.sweep() end end

-- 1. Off: nothing starts
do
    local F = module({ enabled = false })
    check(F.start() == false and #W.loops == 0 and #W.mapHooks == 0, "off: no loop, no map hook")
end

-- 2. On the server: a Pal asleep 3 m from its bed is laid on it at the second look; one on its bed, one awake and a
--    free bed are left as they are
do
    local F = module()
    check(F.start() == true and W.loops[1].ms == 5000 and #W.mapHooks == 1, "a sweep every 5 s, a map hook")
    local away, onBed, awake = pal("Kitsunebi", 300, 0, 150), pal("Lamball", 20, 0, 152), pal("Cattiva", 900, 0, 150, 0)
    W.beds = { bed(1, away).model, bed(2, onBed).model, bed(3, awake).model, bed(4, nil).model }
    sweep(1, F)
    check(logged("Pal beds: this is where the world is hosted") == 1 and #W.fixes == 0, "first look: told, nothing laid yet")
    sweep(1, F)
    check(#W.fixes == 1 and W.fixes[1].who == "Kitsunebi", "second look: the one away is laid")
    local t = W.fixes[1].t
    check(t.Translation.Z == 100 and t.Rotation.Z == 0.5 and t.Rotation.W == 0.87 and t.Scale3D.X == 1.0, "on the bed's own transform")
    check(logged("Pal beds: Kitsunebi slept 3.0 m from its bed; laid on the bed at (0, 0, 100)") == 1, "said: " .. tostring(W.logs[#W.logs]))
    sweep(4, F)
    check(#W.fixes == 1 and F.snapped == 1, "on its bed now: left there; the others never touched")
end

-- 3. A Pal that the game takes away again is laid three times, then left alone, said once; a new sleeper starts over
do
    W.fixes, W.logs, W.beds = {}, {}, {}
    local F = module()
    F.start()
    local stubborn = pal("Foxparks", 0, 400, 150)
    local b = bed(1, stubborn)
    W.beds = { b.model }
    for _ = 1, 8 do sweep(2, F); stubborn.at = { X = 0, Y = 400, Z = 150 } end
    check(#W.fixes == 3, "three tries: " .. #W.fixes)
    check(logged("Pal beds: Foxparks is still 4.0 m from its bed after 3 tries; left alone") == 1, "given up, said once")
    b.sleeper = pal("Pengullet", 0, 400, 150)
    sweep(2, F)
    check(#W.fixes == 4 and W.fixes[4].who == "Pengullet", "another sleeper on that bed: laid")
    -- a sleeper that wakes before the second look is not laid
    W.fixes = {}
    local sleepy = pal("Daedream", 500, 0, 150)
    b.sleeper = sleepy
    sweep(1, F); sleepy.action = 0; sweep(1, F); sleepy.action = 1; sweep(1, F)
    check(#W.fixes == 0, "awake in between: counted again from the start")
    sweep(1, F)
    check(#W.fixes == 1, "then two looks in a row: laid")
end

-- 4. The beds are searched once a minute, not at every sweep; with no bed, less and less often
do
    W.fixes, W.logs, W.finds = {}, {}, 0
    local F = module()
    F.start()
    W.beds = { bed(1, nil).model }
    sweep(1, F)
    check(W.finds == 1, "searched at the first sweep")
    sweep(11, F)
    check(W.finds == 1, "kept for a minute: " .. W.finds)
    sweep(1, F)
    check(W.finds == 2, "searched again after a minute")
    W.finds, W.beds = 0, {}
    local G = module()
    G.start()
    for _ = 1, 60 * 12 do sweep(1, G) end -- one hour, no bed
    -- at 0, 15, 30, 45, 75, 135, 255, 495, 975 s, then every 10 min
    check(W.finds == 13, "no bed: searched less and less often, " .. W.finds .. " times in an hour")
end

-- 5. In the game of a player who joins a server: said once, nothing laid, the beds not searched again
do
    W.fixes, W.logs, W.finds, W.server = {}, {}, 0, false
    local F = module()
    F.start()
    W.beds = { bed(1, pal("Kitsunebi", 300, 0, 150)).model }
    sweep(30, F)
    check(#W.fixes == 0 and W.finds == 1 and logged("Pal beds: this is a client of a server") == 1, "client: idle after one search")
    -- a new map: asked again (a player who left the server and hosts his own world)
    W.server = true
    W.mapHooks[1]()
    sweep(2, F)
    check(W.finds == 1, "no search right after the map change")
    sweep(4, F)
    check(W.finds == 2 and logged("Pal beds: this is where the world is hosted") == 1, "searched again 15 s later, and the server now")
    sweep(1, F)
    check(#W.fixes == 1, "and the Pal is laid")
end

-- 6. A bed that is gone, or whose actor is not there, is skipped; a dead sleeper too
do
    W.fixes, W.logs, W.finds, W.server = {}, {}, 0, true
    local F = module()
    F.start()
    local p = pal("Kitsunebi", 300, 0, 150)
    local b = bed(1, p)
    W.beds = { b.model }
    sweep(1, F)
    p.actor.kill()
    sweep(2, F)
    check(#W.fixes == 0, "a dead sleeper: nothing")
    b.model.kill()
    sweep(2, F)
    check(#W.fixes == 0, "a dead bed: skipped")
end

io.write(checks .. " checks passed\n")
