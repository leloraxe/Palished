-- The link through the real link.lua and link_wire.lua, on a fake engine: a game state that owns a default scene
-- root, a component list that K2_GetComponentsByClass hands out as RemoteUnrealParam, floats for every vector, and a
-- count of every write. Nothing here runs in the game: the server only publishes, reuses, rewrites and forgets as
-- these checks say.
-- Run: lua tests/test_link.lua ./
local root = arg[1] or "./"
package.path = root .. "Scripts/?.lua;" .. root .. "tests/support/?.lua;" .. package.path
local Wire = require("palatable_wire")
local checks = 0
local function check(cond, what) checks = checks + 1; if not cond then error("FAILED: " .. what, 2) end end
local function eq(a, b, what) check(a == b, what .. " (got " .. tostring(a) .. ", wanted " .. tostring(b) .. ")") end

local function object(name, members, writable)
    local state = { alive = true }
    local proxy = {}
    setmetatable(proxy, {
        __index = function(_, k)
            if k == "IsValid" then return function(self) assert(self == proxy, "IsValid called with a dot"); return state.alive end end
            assert(state.alive, "a dead object was used: " .. name .. "." .. tostring(k))
            assert(not state.zombie, "CRASH: an object of the old world was used: " .. name .. "." .. tostring(k))
            if k == "GetFullName" then return function(self) assert(self == proxy); return name end end
            local v = members[k]
            assert(v ~= nil, "unknown member " .. name .. "." .. tostring(k))
            if type(v) == "function" then
                return function(self, ...) assert(self == proxy, k .. " called with a dot"); return v(...) end
            end
            return v
        end,
        __newindex = function(_, k, v)
            assert(writable and writable[k], "the mod may not write " .. name .. "." .. tostring(k))
            writable[k](v)
        end,
        __state = state,
    })
    return proxy
end
local function kill(o) getmetatable(o).__state.alive = false end
-- An object of a world that is gone: the loader still says IsValid, any other use is the crash.
local function zombie(o) getmetatable(o).__state.zombie = true end
local function param(v) return { get = function(self) assert(type(self) == "table"); return v end } end
local function vec(v) return { X = v.X + 0.0, Y = v.Y + 0.0, Z = v.Z + 0.0 } end

local W
local VERSION = { 0, 2, 0 }

-- A scene component as the engine keeps it: vectors of floats, the calls the mod makes, a log of them.
local function newComponent(name, loc, scale)
    local c = { name = name, loc = vec(loc), scale = vec(scale), calls = {}, replicated = false, destroyed = false }
    local function note(what) c.calls[#c.calls + 1] = what end
    c.object = object(name, setmetatable({
        SetMobility = function(m) assert(m == 2, "movable"); note("mobility") end,
        SetComponentTickEnabled = function(on) assert(on == false); note("tick") end,
        SetVisibility = function(on, p) assert(on == false and p == false); note("visibility") end,
        SetHiddenInGame = function(on, p) assert(on == true and p == false); note("hidden") end,
        K2_SetRelativeLocation = function(l, sweep, hit, teleport)
            assert(sweep == false and type(hit) == "table" and teleport == true, "the call the Palbox twin makes")
            if W.setupFails then error("engine said no") end
            if W.writesIgnored then return true end
            c.loc = vec(l); note("location"); return true
        end,
        SetRelativeScale3D = function(s) if W.writesIgnored then return end; c.scale = vec(s); note("scale") end,
        SetIsReplicated = function(on) assert(on == true); c.replicated = true; note("replicated") end,
        K2_DestroyComponent = function(owner) assert(owner == W.state, "destroyed through its owner"); c.destroyed = true; note("destroy") end,
    }, { __index = function(_, k)
        if k == "RelativeLocation" then return c.loc end
        if k == "RelativeScale3D" then return c.scale end
    end }))
    return c
end

local function newWorld(opts)
    W = { server = true, logs = {}, loops = {}, forgetters = {}, finds = {}, time = 1000, comps = {}, added = 0,
        replicated = true, flushes = 0, forces = 0, serverAsked = 0 }
    for k, v in pairs(opts or {}) do W[k] = v end
    -- A game state of its own, with its own default scene root: a new world makes another one.
    function W.newGameState(label)
        W.root = newComponent("DefaultSceneRoot" .. label, { X = 0, Y = 0, Z = 0 }, { X = 1, Y = 1, Z = 1 })
        W.comps = { W.root }
        W.state = object("BP_PalGameStateInGame_C /Game/Pal/Maps/MainWorld.BP_PalGameStateInGame_C_" .. label, setmetatable({
            FlushNetDormancy = function() W.flushes = W.flushes + 1 end,
            ForceNetUpdate = function() W.forces = W.forces + 1 end,
            AddComponentByClass = function(class, manual, transform, deferred)
                assert(class == W.class and manual == true and deferred == false and transform.Scale3D.X == 1, "the call the Palbox twin makes")
                W.added = W.added + 1
                if W.addFails then return W.noObject end
                local c = newComponent("SceneComponent_" .. W.added, { X = 0, Y = 0, Z = 0 }, { X = 1, Y = 1, Z = 1 })
                W.comps[#W.comps + 1] = c
                W.lastNew = c
                return c.object
            end,
            K2_GetComponentsByClass = function(class)
                assert(class == W.class, "asked for scene components")
                local list = {}
                for _, c in ipairs(W.comps) do if not c.destroyed then list[#list + 1] = param(c.object) end end
                return list
            end,
        }, { __index = function(_, k) if k == "bReplicates" then return W.replicated end end }))
        W.default = object("BP_PalGameStateInGame_C /Game/Pal/Blueprint/System/Default__BP_PalGameStateInGame_C", {})
    end
    W.newGameState("1")
    W.noObject = object("null", {}); kill(W.noObject)
    W.class = object("Class /Script/Engine.SceneComponent", {})
    W.kismet = object("Default__KismetSystemLibrary", { IsServer = function(ctx)
        assert(ctx == W.state, "asked about the game state"); W.serverAsked = W.serverAsked + 1; return W.server
    end })
    _G.FindAllOf = function(name)
        W.finds[name] = (W.finds[name] or 0) + 1
        W.findCount = (W.findCount or 0) + 1
        if W.noState or name ~= (W.className or "BP_PalGameStateInGame_C") then return nil end
        return { W.default, W.state }
    end
    _G.StaticFindObject = function(path)
        if path == "/Script/Engine.SceneComponent" then return W.class end
        if path == "/Script/Engine.Default__KismetSystemLibrary" then return W.kismet end
        error("unexpected StaticFindObject " .. tostring(path))
    end
    W.L = dofile(root .. "Scripts/server_link.lua")({
        version = VERSION,
        valid = function(o) return o ~= nil and o:IsValid() end,
        log = function(s) W.logs[#W.logs + 1] = s end,
        every = function(ms, fn) W.loops[#W.loops + 1] = { ms = ms, fn = fn } end,
        onMapLoad = function(fn) W.forgetters[#W.forgetters + 1] = fn end,
        now = function() return W.time end,
        mapLoadKnown = W.mapLoadKnown,
    })
    return W.L
end
local function ticks(n) for _ = 1, n do W.L.tick() end end
local function logged(pattern)
    local n = 0
    for _, l in ipairs(W.logs) do if l:find(pattern) then n = n + 1 end end
    return n
end
local function record(c) return Wire.decode(c.loc, c.scale) end
local function ours()
    local out = {}
    for _, c in ipairs(W.comps) do if not c.destroyed and c ~= W.root and record(c) then out[#out + 1] = c end end
    return out
end

-- 0. What a module may offer.
do
    local L = newWorld()
    check(not pcall(L.offer, "grapple", 0), "an unknown feature is refused")
    check(not pcall(L.offer, "ammoSlot"), "the ammo slot needs its slot index")
    check(not pcall(L.offer, "ammoSlot", -1), "a negative slot is refused")
    check(not pcall(L.offer, "ammoSlot", 4095), "the no-slot value is not a slot")
    check(not pcall(L.offer, "ammoSlot", 1.5), "a fraction is refused")
    check(not pcall(L.offer, "ammoSlot", "0"), "a string is refused")
    check(L.offer("ammoSlot", 0), "slot 0 is accepted")
    check(L.offer("hardwood"), "hardwood is a bare bit: it needs no slot index")
    check(L.offer("ammoSlot", 4094), "4094 (AMMO_LAST, the last slot of each player) is the highest slot the wire carries, and is accepted")
end

-- 0c. Palished's own server offers AMMO_LAST (4094): it is published, and a client reads it back as slot 4094, not as "no slot".
do
    local L = newWorld()
    L.start(); L.offer("ammoSlot", 4094); ticks(1)
    local made = ours()
    eq(#made, 1, "one component of ours")
    local r = record(made[1])
    check(r and r.features.ammoSlot and r.ammoSlot == 4094, "the record says ammo slot 4094 (AMMO_LAST)"); eq(r.revision, 0, "revision 0")
    eq(Wire.NO_SLOT, 4095, "the wire is unchanged: 4095 is still the no-slot value")
    L.offer("ammoSlot", 4094); ticks(3); eq(record(made[1]).revision, 0, "the same offer again changes nothing")
end

-- 0b. Hardwood alone, then the ammo slot too: each change is a new revision, and a repeat changes nothing.
do
    local L = newWorld()
    L.offer("hardwood"); ticks(1)
    local c = ours()[1]
    local r = record(c)
    check(r and r.features.hardwood and not r.features.ammoSlot and r.ammoSlot == nil, "hardwood only: the bit is set, no ammo slot"); eq(r.revision, 0, "revision 0")
    eq(logged("^Link: published on the game state: link 0%.2%.0, hardwood, revision 0 %(new component%)$"), 1, "said")
    ticks(5); eq(record(c).revision, 0, "left alone"); eq(#W.logs, 1, "nothing more is said")
    L.offer("ammoSlot", 0); ticks(1)
    r = record(c)
    check(r.features.hardwood and r.features.ammoSlot and r.ammoSlot == 0 and r.revision == 1, "the ammo slot joins: both, revision 1")
    eq(logged("^Link: changed: link 0%.2%.0, ammoSlot %(slot 0%), hardwood, revision 0 %-> 1$"), 1, "said")
    L.offer("hardwood"); ticks(3); eq(record(c).revision, 1, "the same offer again changes nothing")
    -- a record of an earlier run without the bit is rewritten once hardwood is offered
    L = newWorld()
    local loc, scale = Wire.encode(VERSION, { ammoSlot = true }, 0, 3)
    local old = newComponent("SceneComponent_old", loc, scale); W.comps[#W.comps + 1] = old
    L.offer("ammoSlot", 0); L.offer("hardwood"); ticks(2)
    r = record(old)
    check(r.features.hardwood and r.ammoSlot == 0 and r.revision == 4, "an older record without the bit is rewritten in place, revision 3 + 1"); eq(W.added, 0, "no new component")
end

-- 1. The server publishes once, then leaves it alone.
do
    local L = newWorld()
    check(L.start(), "starts"); eq(#W.loops, 1, "one loop"); eq(W.loops[1].ms, 5000, "every 5 s"); eq(#W.forgetters, 1, "and told about a new map")
    L.offer("ammoSlot", 0)
    ticks(1)
    local made = ours()
    eq(#made, 1, "one component of ours on the game state"); eq(W.added, 1, "added once")
    local r = record(made[1])
    check(r and r.ammoSlot == 0 and r.features.ammoSlot, "it says: ammo slot 0"); eq(r.revision, 0, "revision 0")
    eq(r.version[1] .. "." .. r.version[2] .. "." .. r.version[3], "0.2.0", "version 0.2.0")
    check(made[1].replicated, "marked replicated"); eq(table.concat(made[1].calls, ","), "mobility,tick,visibility,hidden,location,scale,replicated", "set up like the Palbox twin")
    check(W.forces >= 1 and W.flushes >= 1, "the net channel was woken and updated")
    eq(W.root.loc.X, 0.0, "the game's own scene root is untouched"); eq(#W.root.calls, 0, "no call reached it")
    eq(logged("^Link: published on the game state: link 0%.2%.0, ammoSlot %(slot 0%), revision 0 %(new component%)$"), 1, "one line says so")
    local flushes = W.flushes
    ticks(50)
    eq(W.added, 1, "never a second component"); eq(#made[1].calls, 7, "nothing rewritten"); eq(#W.logs, 1, "nothing more is said"); eq(W.flushes, flushes, "no net traffic")
    eq(W.findCount, 1, "the game state is found once and kept, not searched every 5 s")
    eq(W.serverAsked, 1, "the role is asked once")
end

-- 2. Only the server publishes: a client of a server and a game that is not the authority leave the game state alone.
do
    local L = newWorld({ server = false })
    L.offer("ammoSlot", 0)
    ticks(10)
    eq(W.added, 0, "no component on a client"); eq(#W.root.calls, 0, "nothing touched"); eq(W.flushes, 0, "no net call")
    eq(logged("this is a client of a server"), 1, "said once"); eq(W.serverAsked, 1, "and asked once")
end

-- 3. A Lua reload: our component is already there with the same content (kept, said once) or another (rewritten in place).
do
    local L = newWorld()
    local loc, scale = Wire.encode(VERSION, { ammoSlot = true }, 0, 5)
    local old = newComponent("SceneComponent_old", loc, scale)
    W.comps[#W.comps + 1] = old
    L.offer("ammoSlot", 0)
    ticks(5)
    eq(W.added, 0, "the component of the earlier run is reused: none added"); eq(#old.calls, 0, "and not written, the content is the same")
    eq(record(old).revision, 5, "its revision is kept"); eq(logged("^Link: our record was already on the game state and is kept, ammoSlot %(slot 0%), revision 5$"), 1, "one line says so")

    L = newWorld()
    old = newComponent("SceneComponent_old", Wire.encode(VERSION, { ammoSlot = false }, nil, 5))
    loc, scale = Wire.encode(VERSION, { ammoSlot = false }, nil, 5)
    old = newComponent("SceneComponent_old", loc, scale)
    W.comps[#W.comps + 1] = old
    L.offer("ammoSlot", 0)
    ticks(3)
    eq(W.added, 0, "another content: still no new component"); eq(#ours(), 1, "one of ours")
    eq(W.forces, 1, "the rewrite asks for a net update"); eq(W.flushes, 1, "after waking the channel")
    local r = record(old)
    check(r.ammoSlot == 0 and r.revision == 6, "rewritten in place, revision 5 + 1")
    eq(logged("^Link: changed: link 0%.2%.0, ammoSlot %(slot 0%), revision 5 %-> 6$"), 1, "one line says so")
    -- an older version of Palatable left its record: the version is part of the content
    L = newWorld()
    loc, scale = Wire.encode({ 0, 1, 0 }, { ammoSlot = true }, 0, 9)
    old = newComponent("SceneComponent_old", loc, scale); W.comps[#W.comps + 1] = old
    L.offer("ammoSlot", 0); ticks(2)
    check(record(old).version[2] == 2 and record(old).revision == 10, "a record of another version is rewritten, revision up")
end

-- 4. The content changes while running: the revision goes up by one each time, wrapping at 4096.
do
    local L = newWorld()
    ticks(1)
    local c = ours()[1]
    check(c and record(c).ammoSlot == nil and not record(c).features.ammoSlot, "no feature offered: a record with the version only")
    eq(logged("published on the game state: link 0%.2%.0, no feature, revision 0"), 1, "said")
    local forced = W.forces
    L.offer("ammoSlot", 0); ticks(1)
    check(record(c).ammoSlot == 0 and record(c).revision == 1, "the ammo slot appears: revision 1")
    eq(W.forces, forced + 1, "and the change was sent to the players' games")
    eq(logged("^Link: changed: link 0%.2%.0, ammoSlot %(slot 0%), revision 0 %-> 1$"), 1, "said")
    L.offer("ammoSlot", 0); ticks(3); eq(record(c).revision, 1, "the same offer again changes nothing")
    L.offer("ammoSlot", 7); ticks(1)
    check(record(c).ammoSlot == 7 and record(c).revision == 2, "another slot index: revision 2")
    eq(W.added, 1, "always the same component")
    -- the wrap
    local loc, scale = Wire.encode(VERSION, { ammoSlot = true }, 7, 4095)
    c.loc, c.scale = vec(loc), vec(scale)
    L.offer("ammoSlot", 8); ticks(1)
    check(record(c).ammoSlot == 8 and record(c).revision == 0, "4095 + 1 wraps to 0")
    -- someone else resets our numbers: put back at once
    c.loc, c.scale = vec({ X = 0, Y = 0, Z = 0 }), vec({ X = 1, Y = 1, Z = 1 })
    ticks(1)
    check(record(c) and record(c).ammoSlot == 8, "a component that lost its record gets it back (on the same component)")
    eq(W.added, 1, "without a second component")
end

-- 5. A new map: the game state, the role and our component are forgotten; the old world is not touched, nothing is
--    searched for 10 s, then the new world gets its own component.
do
    local L = newWorld()
    L.start(); L.offer("ammoSlot", 0)
    ticks(2)
    local oldOurs = ours()[1]
    check(oldOurs, "published in the first world")
    W.forgetters[1]()
    zombie(W.state); for _, c in ipairs(W.comps) do zombie(c.object) end
    W.newGameState("2")
    local finds = W.findCount
    W.time = W.time + 5; ticks(1)
    eq(W.findCount, finds, "5 s after the new map: nothing searched, the old world may still answer")
    eq(#ours(), 0, "nothing published yet")
    W.time = W.time + 6; ticks(1)
    eq(#ours(), 1, "11 s after it: the new world's game state gets its own component"); check(W.findCount > finds, "searched again")
    eq(W.serverAsked, 2, "the role was asked again")
    eq(logged("^Link: published on the game state"), 2, "and published again, said again")
    -- the forgetting also resets a failure count
    local L2 = newWorld({ writesIgnored = true })
    L2.start(); L2.offer("ammoSlot", 0); ticks(12)
    eq(logged("given up"), 1, "given up in the first world")
    W.writesIgnored = false; W.forgetters[1](); W.time = W.time + 11; ticks(1)
    eq(#ours(), 1, "a new map starts again")
end

-- 6. The game state dies between two looks (a world change the loader did not announce): found again, no stale use.
do
    local L = newWorld()
    L.offer("ammoSlot", 0); ticks(1)
    kill(W.state)
    local old = ours()[1]
    W.newGameState("2")
    ticks(1)
    eq(#ours(), 1, "the new game state got its record after the old one died"); eq(#old.calls, 7, "the dead world's component was not touched")
end

-- 7. Failures: said once, rolled back, and no second component after a write that was not read back.
do
    local L = newWorld({ addFails = true })
    L.offer("ammoSlot", 0)
    ticks(4)
    eq(logged("the record could not be written: .*the component was not created"), 1, "a component that was not created: said once")
    eq(#ours(), 0, "nothing published")
    W.addFails = false
    ticks(1)
    eq(#ours(), 1, "and published as soon as the engine allows it")

    L = newWorld({ replicated = false })
    L.offer("ammoSlot", 0)
    ticks(3)
    eq(W.added, 0, "a game state that does not replicate gets nothing"); eq(logged("the game state is not replicated"), 1, "said once")

    -- the numbers do not stick: no second component each tick; said once; given up after ten tries
    L = newWorld({ writesIgnored = true })
    L.offer("ammoSlot", 0)
    ticks(30)
    eq(W.added, 1, "a write that is not read back never makes a second component")
    eq(logged("not read back on the server"), 1, "said once"); eq(logged("given up after 10 failures"), 1, "and given up, said once")
    ticks(20); eq(#W.logs, 2, "then silence")
    local flushed, forced = W.flushes, W.forces
    ticks(40); eq(W.flushes, flushed, "given up: no more writes are tried"); eq(W.forces, forced, "no net update either"); eq(W.added, 1, "no component")

    -- a setup call that raises: the half-made component is destroyed, each time
    L = newWorld({ setupFails = true })
    L.offer("ammoSlot", 0)
    ticks(3)
    eq(logged("the record could not be written: .*engine said no"), 1, "a setup that raises is said once")
    eq(W.added, 3, "tried at each look"); eq(#ours(), 0, "nothing is published")
    check(W.lastNew.destroyed, "the half-made component is destroyed")
    for _, c in ipairs(W.comps) do if c ~= W.root then check(c.destroyed, "none is left behind") end end
end

-- 8. The cost: with no game state the search is every 5 s for a minute, then every 30 s; a loader without the new-map call
--    searches each look instead of keeping an object it cannot trust.
do
    local L = newWorld({ noState = true })
    for i = 1, 12 do W.time = W.time + 5; L.tick() end
    eq(W.findCount, 24, "twelve looks in a minute: both class names each time")
    for i = 1, 12 do W.time = W.time + 5; L.tick() end
    check(W.findCount <= 24 + 2 * 3, "then one search per 30 s, not per 5 s (" .. W.findCount .. ")")
    W.noState = false
    W.time = W.time + 31; L.offer("ammoSlot", 0); L.tick()
    eq(#ours(), 1, "found when it appears")

    L = newWorld({ mapLoadKnown = false })
    L.offer("ammoSlot", 0)
    ticks(4)
    eq(W.findCount, 4, "no map hook: the game state is searched at every look, never kept")
    eq(W.added, 1, "and still published once")

    -- the other class name answers
    L = newWorld({ className = "PalGameStateInGame" })
    L.offer("ammoSlot", 0); ticks(1)
    eq(#ours(), 1, "found through the C++ class name when the Blueprint name has no instance")
end

print("test_link: " .. checks .. " checks passed")
