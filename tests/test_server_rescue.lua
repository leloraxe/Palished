-- server_rescue.lua: a stuck base Pal is put back on the ground, on a fake engine that does what the 1.0.5 server copy
-- showed Palatable (2026-11-28): a Pal moved with K2_SetActorLocation lands where it is put. The cases are Palatable's
-- (tests/test_pal_fixes.lua at 64e736f, the rescue's), with Palished's log lines; the numbers are server.lua's, the
-- waits shortened for the tests (20 s still, 60 s between two rescues of one Pal).
-- Run: lua tests/test_server_rescue.lua ./
local root = arg[1] or "./"
package.path = root .. "Scripts/?.lua;" .. package.path
local S = require("server")
local checks = 0
local function check(cond, what) checks = checks + 1; if not cond then error("FAILED: " .. what, 2) end end
local function eq(a, b, what) check(a == b, what .. " (got " .. tostring(a) .. ", wanted " .. tostring(b) .. ")") end

-- Any use of a dead object other than IsValid is the crash that pcall does not catch in the game. A method called
-- with a dot instead of a colon loses its first argument on this loader: the fakes refuse it.
local function object(name, members)
    local state = { alive = true }
    local proxy = {}
    setmetatable(proxy, {
        __index = function(_, k)
            if k == "IsValid" then return function(self) assert(self == proxy, "IsValid called with a dot"); return state.alive end end
            assert(state.alive, "a dead object was used: " .. name .. "." .. tostring(k))
            if k == "GetFullName" then return function(self) assert(self == proxy, "GetFullName called with a dot"); return name end end
            local v = members[k]
            assert(v ~= nil, "unknown member " .. name .. "." .. tostring(k))
            if type(v) == "function" then
                return function(self, ...)
                    assert(self == proxy, k .. " called with a dot")
                    return v(...)
                end
            end
            return v
        end,
        __newindex = function(_, k) error("the mod may not write " .. name .. "." .. tostring(k), 2) end,
        __state = state, __members = members,
    })
    return proxy
end
local function kill(o) getmetatable(o).__state.alive = false end
local function members(o) return getmetatable(o).__members end
local NULL = object("null", {}); kill(NULL) -- what an empty object property reads as

local W -- the fake world
local function vec(x, y, z) return { X = x, Y = y, Z = z } end

local function newPal(kind, n, at, action, actionType)
    -- A Pal walking into a trap stands off the walkable ground; any other Pal stands on it unless a test says so.
    local walkingInto = type(action) == "string" and action:find("Approach", 1, true) ~= nil
    local pal = { kind = kind, at = at, action = action, actionType = actionType or 54, half = 30, moves = {}, onNav = not walkingInto, navAsked = 0 }
    local aiAction = function()
        if not pal.action then return NULL end
        return object(pal.action .. " /Engine/Transient." .. pal.action .. "_1", {})
    end
    pal.controller = object("controller", {
        GetAIActionComponent = function() return object("aiActions", { GetCurrentAction_BP = aiAction }) end,
        IsOnNavMesh = function() pal.navAsked = pal.navAsked + 1; return pal.onNav end,
    })
    pal.actor = object("BP_" .. kind .. "_C /Game/Pal/Maps/MainWorld.PersistentLevel.BP_" .. kind .. "_C_" .. n, {
        K2_GetActorLocation = function() return vec(pal.at.X, pal.at.Y, pal.at.Z) end,
        GetController = function() return pal.noController and NULL or pal.controller end,
        K2_SetActorLocation = function(to, sweep, hit, teleport)
            assert(sweep == false and type(hit) == "table" and teleport == true, "a rescue is a teleport without sweep")
            pal.moves[#pal.moves + 1] = to
            if W.refuseMoves then return false end
            pal.at = vec(to.X, to.Y, to.Z)
            pal.onNav = true -- it now stands on the ground at the Palbox
            return true
        end,
        CapsuleComponent = object("capsule", { GetScaledCapsuleHalfHeight = function() return pal.half end }),
        ActionComponent = object("actions", { GetCurrentActionType = function(queue) assert(queue == false); return pal.actionType end }),
    })
    pal.handle = object("handle" .. n, { TryGetIndividualActor = function() return pal.gone and NULL or pal.actor end })
    return pal
end

local function newBase(n, spawn, pals, state)
    local base = { pals = pals, state = state or 2 }
    local slots = {}
    for i, p in ipairs(pals) do slots[i] = object("slot" .. i, { Handle = p.handle }) end
    slots[#slots + 1] = object("emptySlot", { Handle = NULL })
    base.director = object("director" .. n, {
        State = base.state,
        SpawnTransform = { Translation = spawn },
        CharacterContainer = object("container" .. n, { SlotArray = slots }),
    })
    base.model = object("PalBaseCampModel /Game/Pal/Maps/MainWorld.PalBaseCampModel_" .. n, { WorkerDirector = base.director })
    return base
end

local function newWorld(opts)
    W = { server = true, bases = {}, logs = {}, loops = {}, time = 1000, ground = nil, reach = nil, calls = { find = 0 } }
    W.reach = 400 -- where the game's "random reachable point" lands, cm from the ground under the spawn point
    W.spawn = { X = -165481, Y = 373886, Z = 2989 }
    for k, v in pairs(opts or {}) do W[k] = v end
    -- Palished's numbers (server.lua), with the waits of these tests: 20 s still, 60 s between two rescues of one Pal;
    -- the older cases keep one wait for every Pal, test 16 checks the shorter wait of a buried one.
    local cfg = S.settings({ stuckPals = true }).rescue
    cfg.stuckSeconds, cfg.cooldownSeconds = 20, 60
    cfg.buriedSeconds = cfg.stuckSeconds
    for k, v in pairs(W.config or {}) do cfg[k] = v end
    local nav = object("Default__NavigationSystemV1", {
        -- The walkable ground of the fake world: one floor at height W.ground, everywhere, or only within
        -- W.platform cm of the spawn point when that is set. A projection finds it when it is inside the box.
        K2_ProjectPointToNavigation = function(ctx, pt, out, data, filter, extent)
            assert(type(ctx) == "table" and data == nil and filter == nil, "projection arguments")
            assert(math.type(extent.X) == "float" and math.type(extent.Z) == "float", "the box is made of floats")
            if not W.ground then return false end
            -- the nearest of the floors (the base's ground, and a cave under it when the test has one)
            local best
            for _, z in ipairs({ W.ground, W.cave }) do
                local onPlatform = not W.platform or z ~= W.ground
                    or math.sqrt((pt.X - W.spawn.X) ^ 2 + (pt.Y - W.spawn.Y) ^ 2) <= W.platform + extent.X
                if onPlatform and math.abs(pt.Z - z) <= extent.Z and (not best or math.abs(pt.Z - z) < math.abs(pt.Z - best)) then best = z end
            end
            if not best then return false end
            out.X, out.Y, out.Z = pt.X, pt.Y, best
            return true
        end,
        K2_GetRandomReachablePointInRadius = function(ctx, origin, out, radius, data, filter)
            assert(math.type(radius) == "float", "the radius is a float parameter")
            W.calls.reach = (W.calls.reach or 0) + 1
            local step = W.reach
            if type(step) == "table" then step = step[math.min(W.calls.reach, #step)] end
            if not step then return false end
            out.X, out.Y, out.Z = origin.X + step, origin.Y, origin.Z
            return true
        end,
    })
    local kismet = object("Default__KismetSystemLibrary", { IsServer = function(ctx) assert(type(ctx) == "table"); return W.server end })
    local default = object("PalBaseCampModel /Script/Pal.Default__PalBaseCampModel", {})
    _G.FindAllOf = function(class)
        W.calls.find = W.calls.find + 1
        if class == "PalBaseCampModel" then
            local out = { default }
            for _, b in ipairs(W.bases) do out[#out + 1] = b.model end
            return #out > 1 and out or (W.noBases and nil or out)
        elseif class == "PalWorkAssign" then
            return W.assigns
        end
        error("unexpected FindAllOf " .. tostring(class))
    end
    _G.StaticFindObject = function(path)
        if path == "/Script/NavigationSystem.Default__NavigationSystemV1" then return W.noNav and NULL or nav end
        if path == "/Script/Engine.Default__KismetSystemLibrary" then return kismet end
        error("unexpected StaticFindObject " .. tostring(path))
    end
    local F = dofile(root .. "Scripts/server_rescue.lua")({
        settings = { rescue = cfg },
        valid = function(o) return o ~= nil and o:IsValid() end,
        log = function(s) W.logs[#W.logs + 1] = s end,
        every = function(ms, fn) W.loops[#W.loops + 1] = { ms = ms, fn = fn } end,
        onMapLoad = function(fn) W.forgetters = W.forgetters or {}; W.forgetters[#W.forgetters + 1] = fn end,
        now = function() return W.time end,
    })
    W.F = F
    return F
end
-- Sweeps every 5 s for the given number of seconds.
local function run(seconds)
    for _ = 1, seconds // 5 do
        W.time = W.time + 5
        W.F.sweep()
    end
end
local function logged(pattern)
    local n = 0
    for _, l in ipairs(W.logs) do if l:find(pattern) then n = n + 1 end end
    return n
end

local SPAWN = vec(-165481, 373886, 2989)
local APPROACH, WORKING, SLEEPING = "BP_AIAction_BaseCampWorker_Approach_C", "BP_AIAction_Worker_Working_C", "BP_AIActionBaseCamp_Sleep_C"

-- 1. A Pal trapped under the floor at a restart: walking, not moving. Put on the ground at the Palbox after 20 s.
do
    local trapped = newPal("FlowerDinosaur", 1, vec(-165510, 373718, 2532), APPROACH)
    local worker = newPal("SoldierBee", 2, vec(-164247, 376921, 3626), WORKING)
    local walker = newPal("OctopusGirl", 3, vec(-165000, 373000, 2676), APPROACH)
    local queued = newPal("LeafPrincess", 4, vec(-163859, 371966, 2450), APPROACH); queued.onNav = true
    newWorld({ ground = 2660 })
    W.bases[1] = newBase(1, SPAWN, { trapped, worker, walker, queued })
    for step = 1, 4 do
        W.time = W.time + 5; walker.at.X = walker.at.X + 300; W.F.sweep()
        eq(#trapped.moves, 0, "not moved before 20 s (sweep " .. step .. ")")
    end
    W.time = W.time + 5; walker.at.X = walker.at.X + 300; W.F.sweep()
    eq(#trapped.moves, 1, "moved at 20 s")
    local to = trapped.moves[1]
    eq(to.X, SPAWN.X + 400, "beside the spawn point, on a reachable spot outside its column"); eq(to.Y, SPAWN.Y, "same Y")
    eq(to.Z, 2660 + 30, "standing on the walkable ground: half a capsule above it, no more")
    eq(#worker.moves, 0, "a Pal standing at its work is never moved"); eq(#walker.moves, 0, "a Pal that walks is never moved")
    eq(#queued.moves, 0, "a Pal that waits its turn on walkable ground is never moved")
    eq(logged("^Pal rescue: FlowerDinosaur stood still for 20 s off the walkable ground while walking %(BP_AIAction_BaseCampWorker_Approach_C%) at %(%-165510, 373718, 2532%); moved to the ground at the Palbox"), 1, "the rescue is logged with the Pal, the place and the action")
    eq(logged("^Pal rescue: this is where the world is hosted"), 1, "the server line"); eq(logged("^Pal rescue: first look done, every 5 s$"), 1, "the first look line")
    walker.action, walker.onNav = WORKING, true -- it reached its work, on the ground
    run(300)
    eq(#trapped.moves, 1, "once on walkable ground it is left alone, walking or not"); eq(#queued.moves, 0, "the queue too"); eq(W.F.rescued, 1, "one rescue counted")
end

-- 2. On a client of a server the fixes stay idle: nothing is read after the first look, nothing moves.
do
    local trapped = newPal("FlowerDinosaur", 1, vec(0, 0, 0), APPROACH)
    local sleeper = newPal("CowPal", 2, vec(5000, 0, 0), SLEEPING, 1)
    local F = newWorld({ server = false, ground = 100 })
    W.bases[1] = newBase(1, SPAWN, { trapped, sleeper })
    check(F.start(), "the loop starts"); eq(#W.loops, 1, "one loop"); eq(W.loops[1].ms, 5000, "every 5 s")
    check(math.type(W.loops[1].ms) == "integer", "the delay is an integer")
    for _ = 1, 20 do W.time = W.time + 5; W.loops[1].fn() end
    eq(#trapped.moves, 0, "no rescue on a client"); eq(#sleeper.moves, 0, "nothing moved on a client")
    eq(logged("^Pal rescue: this is a client of a server"), 1, "said once"); eq(W.calls.find, 1, "the game is not searched again after the answer")
end

-- 3. Before any base exists the answer is not known; once one exists the fixes run.
do
    local trapped = newPal("SmallYeti", 1, vec(0, 0, 0), APPROACH)
    local F = newWorld({ ground = 100, noBases = true })
    eq(F.sweep(), nil, "no base yet: not decided"); eq(#W.logs, 0, "nothing said")
    W.bases[1] = newBase(1, SPAWN, { trapped })
    run(40)
    eq(#trapped.moves, 1, "rescued once a base exists (an empty list is searched again after 15 s)")
end

-- 4. A base whose Pals are not out yet (director not Active) is not looked at; no navmesh means the spawn point.
do
    local waiting = newPal("ChickenPal", 1, vec(0, 0, 0), APPROACH)
    local trapped = newPal("SmallYeti", 2, vec(10, 0, -900), APPROACH)
    newWorld({ ground = nil })
    W.bases[1] = newBase(1, SPAWN, { waiting }, 1); W.bases[2] = newBase(2, vec(1, 2, 3), { trapped })
    run(60)
    eq(#waiting.moves, 0, "WaitForLoadingAround: untouched")
    eq(#trapped.moves, 1, "the other base is served")
    eq(trapped.moves[1].Z, 3, "without navmesh under the spawn point, the spawn point itself")
    eq(logged("moved to the spawn point"), 1, "and the log says so")
    W.noNav = true; trapped.at = vec(10, 0, -900); trapped.onNav = false
    run(60)
    eq(#trapped.moves, 2, "without a navigation system at all, still rescued"); eq(trapped.moves[2].X, 1, "to the spawn point")
end

-- 5. A Pal that stays trapped: cooldown, three rescues, then left alone and said once.
do
    local trapped = newPal("Penguin", 1, vec(0, 0, -3000), APPROACH)
    newWorld({ ground = 100, refuseMoves = true })
    W.bases[1] = newBase(1, SPAWN, { trapped })
    run(25); eq(#trapped.moves, 1, "first")
    eq(logged("the game refused the move"), 1, "a refused move is said")
    run(55); eq(#trapped.moves, 1, "inside the cooldown")
    run(300)
    eq(#trapped.moves, 3, "three in ten minutes"); eq(logged("trapped again after 3 rescues in 600 s; left alone"), 1, "said once")
end

-- 6. Objects that die or are missing between sweeps: no error, no move.
do
    local a = newPal("LazyCatfish", 1, vec(0, 0, 0), APPROACH)
    local b = newPal("CowPal", 2, vec(0, 0, 0), APPROACH)
    local c = newPal("Sheep", 3, vec(0, 0, 0), APPROACH)
    local d = newPal("Fox", 4, vec(0, 0, 0), nil)
    newWorld({ ground = 100 })
    W.bases[1] = newBase(1, SPAWN, { a, b, c, d })
    run(10)
    kill(a.actor); b.gone = true; c.noController = true
    run(60)
    eq(#a.moves + #b.moves + #c.moves + #d.moves, 0, "no move for a dead actor, a Pal without body, without controller, without action")
    kill(W.bases[1].director)
    run(30)
    eq(logged("ERROR"), 0, "and no error line")
end

-- 12. The pile at the Palbox spawn point: Pals that stay there doing nothing are spread out; the others are left.
do
    local IDLE, MINING = 54, 28
    local piled = newPal("CubeTurtle", 1, vec(SPAWN.X, SPAWN.Y, 2580), "BP_AIAction_BaseCampSpawningForWorker_C", IDLE); piled.onNav = true
    local waiting = newPal("LazyDragon_Electric", 2, vec(SPAWN.X + 60, SPAWN.Y - 40, 2690), "BP_AIAction_BaseCampWorker_Wait_C", IDLE); waiting.onNav = true
    local under = newPal("OctopusGirl", 3, vec(SPAWN.X + 116, SPAWN.Y, 2318), "BP_AIAction_BaseCampWorker_Wait_C", IDLE)
    local mining = newPal("KingBahamut", 4, vec(SPAWN.X - 100, SPAWN.Y, 2690), "BP_AIAction_Worker_Working_C", MINING); mining.onNav = true
    local idleFar = newPal("Sheep", 5, vec(SPAWN.X + 900, SPAWN.Y, 2690), "BP_AIAction_BaseCampWorker_Wait_C", IDLE); idleFar.onNav = true
    local edge = newPal("Fox", 6, vec(SPAWN.X + 251, SPAWN.Y, 2690), "BP_AIAction_BaseCampWorker_Wait_C", IDLE); edge.onNav = true
    local asleep = newPal("CowPal", 7, vec(SPAWN.X, SPAWN.Y + 50, 2690), "BP_AIActionBaseCamp_Sleep_C", 1); asleep.onNav = true
    newWorld({ ground = 2660, reach = { 100, 280, 500, 550 } })
    W.bases[1] = newBase(1, SPAWN, { piled, waiting, under, mining, idleFar, edge, asleep })
    run(20)
    eq(#piled.moves + #waiting.moves + #under.moves, 0, "not before 20 s")
    run(5)
    eq(#piled.moves, 1, "a Pal that does nothing on the spawn point is moved")
    eq(piled.moves[1].X, SPAWN.X + 500, "to the first try that lies outside the column: 100 and 280 are inside it")
    eq(piled.moves[1].Z, 2690, "standing on the ground: a Pal that never landed, half in the floor, is taken out")
    eq(#waiting.moves, 1, "one that waits for work in the pile too"); eq(#under.moves, 1, "and one under the floor of the Palbox, whatever it is doing")
    eq(logged("^Pal rescue: CubeTurtle stood still for 20 s in the pile at the Palbox spawn point %(BP_AIAction_BaseCampSpawningForWorker_C%)"), 1, "the log names the pile")
    run(300)
    eq(#piled.moves + #waiting.moves + #under.moves, 3, "once out of the column they are left alone")
    eq(#mining.moves, 0, "a Pal that mines beside the Palbox is left alone")
    eq(#idleFar.moves, 0, "a Pal that waits elsewhere in the base is left alone"); eq(#edge.moves, 0, "251 cm is outside the column")
    eq(#asleep.moves, 0, "a sleeper is server_beds.lua's business")
    -- when no try lands outside the column, the furthest one is kept
    local stuck = newPal("Sheep", 8, vec(SPAWN.X, SPAWN.Y, 2690), "BP_AIAction_BaseCampWorker_Wait_C", IDLE); stuck.onNav = true
    newWorld({ ground = 2660, reach = { 100, 220, 150, 90, 90, 90, 90, 90 } })
    W.bases[1] = newBase(1, SPAWN, { stuck })
    run(25)
    eq(#stuck.moves, 1, "moved"); eq(stuck.moves[1].X, SPAWN.X + 220, "to the furthest of eight tries"); eq(W.calls.reach, 8, "eight tries, no more")
    -- Palished's numbers: the spread is wider than the column, as Palatable's settings kept it
    local r = S.settings({ stuckPals = true }).rescue
    check(r.spreadRadius >= r.spawnRadius + 100, "the spread is wider than the column")
end

-- 13. A Pal at the Palbox spawn point that does not stand on the ground, whatever it does: set on the ground
--     where it is. A Pal at work on the ground there is left alone, even between two gestures.
do
    local IDLE, LOGGING, MINING, SLEEP = 54, 27, 28, 1
    local WORK = "BP_AIAction_Worker_Working_C"
    local floating = newPal("FlowerDinosaur", 1, vec(SPAWN.X + 80, SPAWN.Y, 2800), WORK, LOGGING); floating.onNav = true
    local under = newPal("LazyCatfish", 2, vec(SPAWN.X - 30, SPAWN.Y + 160, 2532), WORK, MINING)
    local underIdle = newPal("OctopusGirl", 3, vec(SPAWN.X + 116, SPAWN.Y, 2532), WORK, IDLE)
    local atWork = newPal("ThunderBird", 4, vec(SPAWN.X, SPAWN.Y, 2690), WORK, IDLE); atWork.onNav = true
    local atWork2 = newPal("JellyfishFairy", 5, vec(SPAWN.X + 20, SPAWN.Y, 2690), WORK, LOGGING); atWork2.onNav = true
    local asleepInAir = newPal("CowPal", 6, vec(SPAWN.X, SPAWN.Y + 50, 2800), SLEEPING, SLEEP)
    local farInAir = newPal("BirdDragon", 7, vec(SPAWN.X + 900, SPAWN.Y, 3154), WORK, 37)
    newWorld({ ground = 2660 })
    W.bases[1] = newBase(1, SPAWN, { floating, under, underIdle, atWork, atWork2, asleepInAir, farInAir })
    run(20); eq(#floating.moves + #under.moves + #underIdle.moves, 0, "not before 20 s")
    run(5)
    eq(#floating.moves, 0, "a Pal working ON something at the spawn point (a pile of logs) is left alone: set down, it climbs back")
    eq(#under.moves, 1, "a Pal that works from under the floor is lifted"); eq(under.moves[1].X, SPAWN.X - 30, "at its own place"); eq(under.moves[1].Z, 2690, "onto the floor")
    eq(#underIdle.moves, 1, "also when its work shows no gesture at that moment"); eq(underIdle.moves[1].X, SPAWN.X + 116, "at its own place, not aside: its AI is at work")
    eq(logged("^Pal rescue: LazyCatfish stood still for 20 s off the ground at the Palbox spawn point %(BP_AIAction_Worker_Working_C%) at %(%-165511, 374046, 2532%); set on the ground where it was %(%-165511, 374046, 2690%)"), 1, "the log says it was set down where it was")
    run(300)
    eq(#floating.moves + #under.moves + #underIdle.moves, 2, "once on the ground they are left alone")
    eq(#atWork.moves, 0, "a Pal at work on the ground at the spawn point is left alone between two gestures")
    eq(#atWork2.moves, 0, "and during one"); eq(#asleepInAir.moves, 0, "a sleeper is server_beds.lua's business"); eq(#farInAir.moves, 0, "a Pal in the air elsewhere is not looked at")
    -- beside the floor of the Palbox (a platform 150 cm wide): no ground at its own place, so it goes to the usual landing
    local beside = newPal("SmallYeti", 8, vec(SPAWN.X + 230, SPAWN.Y, 2400), WORK, MINING)
    newWorld({ ground = 2660, platform = 150 })
    W.bases[1] = newBase(1, SPAWN, { beside })
    run(25)
    eq(#beside.moves, 1, "moved"); eq(beside.moves[1].X, SPAWN.X + 400, "to the usual landing, not straight up into the air")
    eq(logged("off the ground at the Palbox spawn point %(BP_AIAction_Worker_Working_C%) at .-; moved to the ground at the Palbox"), 1, "and the log says so")
    -- no navigation system: nobody is called misplaced
    local unknown = newPal("Sheep", 9, vec(SPAWN.X, SPAWN.Y, 2800), WORK, MINING)
    newWorld({ ground = 2660, noNav = true })
    W.bases[1] = newBase(1, SPAWN, { unknown })
    run(120); eq(#unknown.moves, 0, "without a navmesh to judge by, a working Pal is left alone")
end

-- 14. Anywhere in the base: a worker off the walkable ground that does not move, while it switches between its
--     work, waiting and walking (the floating loggers PK saw), is set on the nearest floor at its own place.
do
    local WAIT = "BP_AIAction_BaseCampWorker_Wait_C"
    local logger = newPal("GrassMammoth_Ice", 1, vec(-150000, 370000, 2500), WORKING, 27); logger.onNav = false -- 1.9 m under the floor
    local onPile = newPal("GrassMammoth_Ice", 7, vec(-149000, 370000, 3070), WORKING, 27); onPile.onNav = false -- 3.8 m up, on a pile of logs
    local sleeper = newPal("CowPal", 2, vec(-150500, 370000, 3070), SLEEPING, 1); sleeper.onNav = false
    local lifted = newPal("Sheep", 3, vec(-151000, 370000, 3070), WAIT, 46); lifted.onNav = false
    local spa = newPal("Sekhmet", 4, vec(-151500, 370000, 2600), "BP_AIAction_BaseCamp_InSpa_C", 39); spa.onNav = false
    local underMap = newPal("SwordCutlassfish", 5, vec(-163400, 373767, 1071), WAIT, 54); underMap.onNav = false -- 20 m from the Palbox, 16 m down
    local fine = newPal("SoldierBee", 6, vec(-152000, 370000, 2690), WORKING, 33)
    local ledge = newPal("FlowerDinosaur", 8, vec(-170048, 375008, 3362), WAIT, 54); ledge.onNav = false -- a tree on a ledge, no navmesh near
    local level = newPal("LavaGirl", 9, vec(-151000, 371000, 2690), WAIT, 54); level.onNav = false -- off the navmesh by the game's word, at floor height
    newWorld({ ground = 2660, cave = 1100 }) -- a cave floor 15 m under the base, as under PK's first base
    W.bases[1] = newBase(1, SPAWN, { logger, sleeper, lifted, spa, underMap, fine, onPile, ledge, level })
    local cycle = { { WORKING, 27 }, { WAIT, 54 }, { APPROACH, 54 }, { WORKING, 54 } }
    for i = 1, 4 do
        logger.action, logger.actionType = cycle[i][1], cycle[i][2]
        W.time = W.time + 5; W.F.sweep()
    end
    eq(#logger.moves, 0, "not before 20 s")
    logger.action, logger.actionType = WORKING, 27
    W.time = W.time + 5; W.F.sweep()
    eq(#logger.moves, 1, "switching between work, wait and walk does not hide that it never moves")
    eq(logger.moves[1].X, -150000, "lifted at its own place"); eq(logger.moves[1].Z, 2690, "standing on the floor over it")
    eq(logged("^Pal rescue: GrassMammoth_Ice stood still for 20 s off the ground at its work %(BP_AIAction_Worker_Working_C%) at %(%-150000, 370000, 2500%); set on the ground where it was %(%-150000, 370000, 2690%)"), 1, "the log says where and why")
    eq(#onPile.moves, 0, "one standing on a pile, above the floor, is left alone")
    eq(#underMap.moves, 1, "one fallen under the map is moved too")
    eq(underMap.moves[1].X, SPAWN.X + 400, "to the Palbox, not to the cave floor next to it, 15 m under the base")
    eq(logged("SwordCutlassfish stood still for 20 s off the ground at its work, with no floor near it"), 1, "and the log says why")
    logger.onNav = true
    run(300)
    eq(#logger.moves, 1, "once on the ground it is left alone")
    eq(#sleeper.moves + #lifted.moves + #spa.moves + #fine.moves + #onPile.moves, 0, "asleep, carried, in the spa, at work on the ground, or on a pile: left alone")
    eq(#ledge.moves, 0, "at a tree on a ledge with no navmesh near, above the base: left alone (it walked there)")
    eq(#level.moves, 0, "at floor height already: nothing to set right")
end

-- 15. A Pal the game counts as working at its station while it stands 35 m away (it worked the furnace from
--     under the Palbox floor on PK's server): put beside the station. Near ones, transport jobs and trees: left alone.
do
    local far = newPal("KingBahamut", 1, vec(SPAWN.X + 100, SPAWN.Y, 2690), WORKING, 35)
    local near = newPal("Manticore_Dark", 2, vec(-162900, 371900, 2690), WORKING, 35)
    local carrier = newPal("NightLady", 3, vec(SPAWN.X, SPAWN.Y + 3000, 2690), WORKING, 41)
    local logger = newPal("GrassMammoth_Ice", 4, vec(SPAWN.X - 3000, SPAWN.Y, 2690), WORKING, 27)
    local waiting = newPal("Sekhmet", 5, vec(SPAWN.X, SPAWN.Y - 3000, 2690), "BP_AIAction_Work_WaitForWorkable_C", 54)
    newWorld({ ground = 2660 })
    W.bases[1] = newBase(1, SPAWN, { far, near, carrier, logger, waiting })
    local function assign(pal, n, state, workingState, workName, transform)
        local work = object(workName .. " /Game/Pal/Maps/MainWorld.Work_" .. n, { Transform = transform })
        return object("assign" .. n, {
            State = state, WorkingState = workingState,
            AssignedIndividualId = { InstanceId = { A = n, B = 0, C = 0, D = 0 } },
            GetOuter = function() return work end,
        })
    end
    local function mapObject(cached, at)
        return object("transform", { GetClass = function() return { GetFName = function() return { ToString = function() return "PalWorkProgressTransformMapObject" end } end } end,
            bCached = cached, TransformCache = { Translation = at } })
    end
    for i, p in ipairs({ far, near, carrier, logger, waiting }) do
        members(p.handle).GetIndividualID = function() return { InstanceId = { A = i, B = 0, C = 0, D = 0 } } end
    end
    W.assigns = {
        assign(far, 1, 2, 2, "PalWorkProgress", mapObject(true, vec(-162705, 371954, 2409))),
        assign(near, 2, 2, 2, "PalWorkProgress", mapObject(true, vec(-162705, 371954, 2409))),
        assign(carrier, 3, 2, 2, "PalWorkTransportItemInBaseCamp", mapObject(true, vec(-162385, 376306, 2724))),
        assign(logger, 4, 2, 2, "PalWorkDeforestFoliage", mapObject(false, vec(-162705, 371954, 2409))), -- a stale place, not cached
        assign(waiting, 5, 2, 3, "PalWorkProgress", mapObject(true, vec(-162705, 371954, 2409))),
    }
    run(25); eq(#far.moves, 0, "not before 20 s from the second sweep (the stations are searched then)")
    run(5)
    eq(#far.moves, 1, "the Pal working its furnace from 35 m away is moved")
    eq(far.moves[1].X, -162705, "beside its station"); eq(far.moves[1].Z, 2690, "standing on the ground")
    eq(logged("^Pal rescue: KingBahamut worked PalWorkProgress from 33 m away for 20 s"), 1, "the log names the job and the distance")
    run(300)
    eq(#far.moves, 1, "once there it is left alone")
    eq(#near.moves + #carrier.moves + #logger.moves + #waiting.moves, 0, "near its station, carrying, at a tree, or waiting: left alone")
end

-- 16. A Pal buried under the Palbox floor at a server start is moved after 10 s, as a bed lays its sleeper; one
--     walking into a wall on the ground, or idling in the pile, still waits the full time.
do
    local buriedWorker = newPal("CubeTurtle", 1, vec(SPAWN.X + 30, SPAWN.Y, 2532), WORKING, 28)
    local buriedWalker = newPal("GrassMammoth_Ice", 2, vec(SPAWN.X - 40, SPAWN.Y, 2532), APPROACH)
    local piled = newPal("Penguin", 3, vec(SPAWN.X, SPAWN.Y + 20, 2690), "BP_AIAction_BaseCampWorker_Wait_C", 54)
    local wall = newPal("Sheep", 4, vec(SPAWN.X + 3000, SPAWN.Y, 2690), APPROACH)
    newWorld({ ground = 2660, config = { buriedSeconds = 10 } })
    W.bases[1] = newBase(1, SPAWN, { buriedWorker, buriedWalker, piled, wall })
    run(10); eq(#buriedWorker.moves + #buriedWalker.moves, 0, "not at 5 s (the first look starts the clock)")
    run(5)
    eq(#buriedWorker.moves, 1, "buried at work: moved at 10 s"); eq(buriedWorker.moves[1].Z, 2690, "onto the floor")
    eq(#buriedWalker.moves, 1, "buried while walking: moved at 10 s")
    eq(logged("^Pal rescue: CubeTurtle stood still for 10 s off the ground at the Palbox spawn point"), 1, "the log gives the real wait")
    eq(#piled.moves + #wall.moves, 0, "the pile and a Pal against a wall wait longer")
    run(10)
    eq(#piled.moves, 1, "the pile is moved at 20 s")
    run(300)
    eq(#wall.moves, 0, "a Pal stuck against a wall at floor height is left to the game's own unstick")
    eq(S.settings({ stuckPals = true }).rescue.buriedSeconds, 10, "Palished's wait for a buried Pal: 10 s")
    eq(S.settings({ stuckPals = true }).rescue.stuckSeconds, 45, "and for the others: 45 s, after the game's own unstick")
end

-- 17. The cost on the server: a FindAllOf walks the whole object array (about 27 ms on PK's world). At most one per
--     sweep: the bases every minute, the work assignments every 30 s, 30 in ten minutes; a base built later is found.
do
    local worker = newPal("SoldierBee", 1, vec(-164247, 376921, 3626), WORKING)
    newWorld({ ground = 2660 })
    W.bases[1] = newBase(1, SPAWN, { worker })
    W.assigns = {}
    local most, before = 0, W.calls.find
    for _ = 1, 120 do
        local b0 = W.calls.find
        W.time = W.time + 5; W.F.sweep()
        most = math.max(most, W.calls.find - b0)
    end
    eq(most, 1, "never more than one full search in a sweep")
    check(W.calls.find - before <= 31, "about 30 searches in 10 minutes, not 120 (got " .. (W.calls.find - before) .. ")")
    -- a second base built later: its trapped Pal is found within a minute and the wait
    local late = newPal("Penguin", 3, vec(SPAWN.X + 5000, SPAWN.Y, 2000), APPROACH) -- walking 6.6 m under the floor
    W.bases[2] = newBase(2, vec(SPAWN.X + 5000, SPAWN.Y, SPAWN.Z), { late })
    run(90)
    eq(#late.moves, 1, "a base built later is found again, and its trapped Pal moved")
    -- a kept base is destroyed between two searches: never touched again, no error
    kill(W.bases[1].model); W.bases[1] = nil
    for _ = 1, 6 do W.time = W.time + 5; W.F.sweep() end
    eq(logged("ERROR"), 0, "objects that died in between are skipped")
end

-- 18. The night of 2026-11-29 on PK's server: big Pals that walk over piles of logs and fences, off the navmesh 1 to 3 m
--     ABOVE the floor, were moved 465 times. Now they are left alone; one walking under a floor is still moved.
do
    local overPile = newPal("GrassMammoth_Ice", 1, vec(-150000, 370000, 2900), APPROACH)          -- feet 2.1 m above the floor
    local underFloor = newPal("GrassGolem", 2, vec(-151000, 370000, 2500), APPROACH)              -- feet 1.9 m under it
    newWorld({ ground = 2660 })
    W.bases[1] = newBase(1, SPAWN, { overPile, underFloor })
    run(600)
    eq(#overPile.moves, 0, "a Pal walking over a pile is never moved")
    eq(#underFloor.moves, 1, "one walking under a floor is moved, once")
end

-- 18. A new map in a player's game: a hosted world is left, then the player joins a server. The lists kept from the
--     old world hold objects the loader still calls valid (their memory is used again): touching one is a crash.
--     Everything is forgotten at the new map, nothing is searched for 15 s, and "is this the server" is asked again.
do
    local trapped = newPal("Sheep", 1, vec(0, 0, 0), APPROACH)
    newWorld({ ground = 0 })
    W.bases[1] = newBase(1, SPAWN, { trapped })
    W.assigns = {}
    check(W.F.start(), "starts"); eq(#W.forgetters, 1, "the module asked to be told about a new map")
    run(15); eq(logged("this is where the world is hosted"), 1, "hosting: the rescue watches the bases")
    -- the old world goes away: its objects still answer IsValid, and any other use of them is the crash
    local function zombie(o)
        local m = members(o)
        for k in pairs(m) do m[k] = nil end
        setmetatable(m, { __index = function(_, k) error("CRASH: an object of the old world was used (" .. tostring(k) .. ")") end })
    end
    local oldBase = W.bases[1].model
    W.forgetters[1]()
    zombie(oldBase)
    W.bases, W.server = {}, false
    local finds = W.calls.find
    run(10); eq(W.calls.find, finds, "10 s after the new map: nothing is searched, the old world may still be there")
    local other = newPal("Sheep", 3, vec(0, 0, 0), APPROACH)
    W.bases[1] = newBase(2, SPAWN, { other })
    run(120)
    check(W.calls.find > finds, "then the bases are searched again")
    eq(logged("this is a client"), 1, "and the question is asked again: now a client of a server")
    eq(#other.moves, 0, "where nothing is moved"); eq(logged("ERROR"), 0, "and no object of the old world was touched")
end

-- 19. A player's game that sees no base (it joined a server, or no base is built yet): the bases are searched less and
--     less often, as the beds are, never every 15 s for good; a base built later is still found, within ten minutes.
do
    newWorld({ ground = 2660 })
    check(W.F.start(), "starts")
    for _ = 1, 60 * 12 do W.time = W.time + 5; W.F.sweep() end -- one hour, no base
    -- at 5, 20, 35, 50, 80, 140, 260, 500, 980 s, then every 10 min
    eq(W.calls.find, 13, "no base: searched less and less often in an hour")
    eq(#W.logs, 0, "nothing said while nothing is known")
    local trapped = newPal("Sheep", 1, vec(SPAWN.X + 3000, SPAWN.Y, 2000), APPROACH) -- walking 6.6 m under the floor
    W.bases[1] = newBase(1, SPAWN, { trapped })
    run(600 + 25)
    eq(#trapped.moves, 1, "a base built later is found within ten minutes, and its trapped Pal moved")
    -- a client that sees the bases: one search, the answer, then nothing more
    newWorld({ ground = 0, server = false })
    W.bases[1] = newBase(1, SPAWN, { newPal("Sheep", 2, vec(0, 0, 0), APPROACH) })
    run(3600)
    eq(W.calls.find, 1, "a client that sees a base: one search in an hour")
end

-- 20. Off: no loop, no map hook.
do
    newWorld({ config = { enabled = false } })
    check(W.F.start() == false and #W.loops == 0 and not W.forgetters, "off: nothing starts")
end

print("test_server_rescue: " .. checks .. " checks passed")
