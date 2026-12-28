-- Test the real host settings and server_spheres.lua on a fake engine that reproduces what a copy of the
-- 1.0.5 server showed (2026-12-02): the bullet's native OnBlock comes after the game counted the bounce and, at
-- the last one, after it destroyed the sphere (its own position then reads 0, 0, 0 while IsValid still says true);
-- the hit carries the place; PalIncidentBase:DropItem crashes when OccuredObject is empty. A capture that starts
-- anywhere makes a capture body (PalSphereBodyBase) on the server.
-- Run: lua tests/test_server_spheres.lua ./
local root = arg[1] or "./"
package.path = root .. "Scripts/?.lua;" .. package.path
local Server = require("server")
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
local NULL = object("null", {}); kill(NULL) -- what an empty object property reads as
local function param(v) return { get = function(self) assert(type(self) == "table", "get called with a dot"); return v end } end
_G.FName = function(s) return { fname = s, ToString = function() return s end } end

local BALL = "/Game/Pal/Blueprint/Weapon/Bullet/NewPalSPhere/BP_ThrowCaptureObjectBase.BP_ThrowCaptureObjectBase_C"
local W

-- A world: one incident system, the game's settings, the item list, and what the mod did to it.
local function newWorld(opt)
    opt = opt or {}
    W = { time = 1000, elapsed = 0, lines = {}, queue = {}, delays = {}, loops = {}, hooks = {}, bodyHooks = {}, drops = {}, made = 0, searches = 0,
        finds = {}, forgetters = {}, server = opt.server ~= false, max = opt.max or 2, dropFails = opt.dropFails }
    W.system = object("BP_PalIncidentSystem_C world.System", {})
    W.ballClass = object("class BP_ThrowCaptureObjectBase_C", {})
    W.incidentClass = object("class PalIncidentBase", {})
    W.setting = object("PalGameSetting", setmetatable({}, { __index = function(_, k)
        if k == "CaptureBallBoundCountMax" then return W.max end
    end }), { CaptureBallBoundCountMax = function(v)
        assert(math.type(v) == "integer", "the bounce limit is written as a whole number")
        W.limitWrites = (W.limitWrites or 0) + 1
        if not W.limitWriteIgnored then W.max = v end
    end })
    -- PalSphereX stands for a real item whose name only starts like a sphere's (a launcher, say): the name rule must refuse it
    local known = { PalSphere = true, PalSphere_Mega = true, PalSphere_Ultimate = true, PalSphere_Ancient_1 = true, SphereLauncher = true, PalSphereX = true }
    local map = { Find = function(self, name)
        assert(type(self) == "table" and name.fname, "Find takes an FName")
        if not known[name.fname] then error("key not found") end -- the real map raises on an unknown key
        local id = name.fname
        return param(object("item " .. id, { ID = { ToString = function() return id end } }))
    end }
    W.items = object("DA_StaticItemDataAsset", { StaticItemDataMap = map })
    W.utility = object("Default__PalUtility", { GetGameSetting = function(ctx)
        assert(ctx == W.system, "the settings are asked from the world")
        W.settingAsked = (W.settingAsked or 0) + 1
        return W.setting
    end })
    W.kismet = object("Default__KismetSystemLibrary", { IsServer = function(ctx) assert(ctx == W.system); return W.server end })
    local paths = {
        [BALL] = function() if W.classNotLoaded then return nil end return W.ballClass end,
        ["/Script/Pal.PalIncidentBase"] = function() return W.incidentClass end,
        ["/Game/Pal/DataAsset/Item/DA_StaticItemDataAsset.DA_StaticItemDataAsset"] = function() return W.items end,
        ["/Script/Pal.Default__PalUtility"] = function() return W.utility end,
        ["/Script/Engine.Default__KismetSystemLibrary"] = function() return W.kismet end,
    }
    _G.StaticFindObject = function(path)
        W.finds[path] = (W.finds[path] or 0) + 1
        local f = assert(paths[path], "unknown path " .. tostring(path))
        return f()
    end
    _G.FindAllOf = function(class)
        eq(class, "PalIncidentSystem", "the only search is for the incident system")
        W.searches = W.searches + 1
        if W.noWorld then return nil end
        return { object("Default__PalIncidentSystem", {}), W.system }
    end
    _G.StaticConstructObject = function(class, outer)
        assert(class == W.incidentClass and outer == W.system, "the drop object is a PalIncidentBase of this world")
        W.made = W.made + 1
        local occured
        local incident
        incident = object("incident " .. W.made, setmetatable({}, { __index = function(_, k)
            if k == "OccuredObject" then
                if occured then return occured end
                local n = object("null", {}); kill(n); return n
            end
            if k == "DropItem" then return function(name, count, where, direction)
                assert(occured == W.system, "CRASH: DropItem with an empty OccuredObject")
                assert(W.inHook == nil, "DropItem was called in the middle of a collision")
                if W.dropFails then error("the game refused") end
                assert(math.type(direction.X) == "float" and math.type(direction.Y) == "float" and math.type(direction.Z) == "float", "the release is made of floats")
                W.drops[#W.drops + 1] = { id = name.fname, count = count, x = where.X, y = where.Y, z = where.Z,
                    dx = direction.X, dy = direction.Y, dz = direction.Z, by = incident }
            end end
        end }), { OccuredObject = function(v) occured = v end })
        return incident
    end
    _G.NotifyOnNewObject = function(path, fn)
        eq(path, "/Script/Pal.PalSphereBodyBase", "captures are watched through the capture body")
        if opt.noNotify then error("no NotifyOnNewObject") end
        W.bodyHooks[#W.bodyHooks + 1] = fn
    end
    _G.RegisterHook = function(path, pre, post)
        eq(path, "/Script/Pal.PalBullet:OnBlock", "the hook is on the bullet's native OnBlock")
        check(post == nil, "one callback only")
        W.hooks[#W.hooks + 1] = pre
    end
    local settings = Server.settings({missedSpheres=opt.enabled ~= false})
    W.F = require("server_spheres")({
        log = function(s) W.lines[#W.lines + 1] = s end,
        valid = function(o) return o ~= nil and o:IsValid() end,
        later = function(ms, fn) assert(math.type(ms) == "integer" and ms >= 0, "a whole delay"); W.queue[#W.queue + 1] = fn; W.delays[#W.delays + 1] = ms end,
        every = function(ms, fn) W.loops[#W.loops + 1] = { ms = ms, fn = fn } end,
        onMapLoad = function(fn) W.forgetters[#W.forgetters + 1] = fn end,
        now = function() return W.time end,
        settings = settings,
    })
    return W.F
end
local function logged(pattern)
    local n = 0
    for _, l in ipairs(W.lines) do if l:find(pattern) then n = n + 1 end end
    return n
end
-- One turn of the delayed calls; a quarter of a second of game time goes by.
local function runQueue()
    W.elapsed = W.elapsed + 0.25
    local q = W.queue
    W.queue = {}
    for _, fn in ipairs(q) do fn() end
end
local address = 0x1000
-- A thrown thing. Only a capture sphere may have its bounce count read. While it flies its owner is the weapon
-- that threw it (b.weapon); once destroyed, at its last bounce, it has no owner any more.
local function named(s) return { ToString = function() return s end } end
local function classOf(name) return function() return { GetFName = function() return named(name) end } end end
local function newWeapon(class, item, bullet, last)
    return object("weapon " .. class, { GetClass = classOf(class), ownItemID = { StaticId = named(item or "None") },
        BulletItemName = named(bullet or "None"), LastReloadedBulletItemId = named(last or "None") })
end
local function newBall(item, isSphere, class)
    address = address + 0x40
    local b = { bounces = 0, item = item or "PalSphere", address = address, life = 1.2, class = class or "BP_PalSphere_ThrowObject_C",
        isSphere = isSphere ~= false, born = W.elapsed }
    local function gone()
        local is = b.bounces >= W.max + 1
        if is and not b.goneAt then b.goneAt = W.elapsed end
        return is
    end
    b.object = object("ball " .. b.item, setmetatable({}, { __index = function(_, k)
        if k == "IsA" then return function(class) assert(class == W.ballClass, "IsA takes the capture sphere class"); return b.isSphere end end
        assert(b.isSphere, "a bullet that is not a capture sphere was read: " .. tostring(k))
        if k == "BoundCount" then return b.bounces end
        if k == "LifeTimer" then
            gone()
            if type(b.life) ~= "number" or b.life < 0 then return b.life end -- an odd value stays as the test set it
            return b.life + ((b.goneAt or W.elapsed) - b.born)
        end
        if k == "OwnerStaticItemId" then return named(b.item) end
        if k == "GetAddress" then return function() return b.address end end
        if k == "GetClass" then return classOf(b.class) end
        if k == "GetOwner" then return function()
            if gone() then return nil end -- destroyed: the engine has taken its owner away
            W.ownerAsked = (W.ownerAsked or 0) + 1
            return b.weapon
        end end
    end }))
    return b
end
-- One bounce off the world at a place, as the game does it: counted first, then OnBlock.
local function bounce(b, x, y, z)
    b.bounces = b.bounces + 1
    b.x, b.y, b.z = x, y, z
    W.inHook = true
    for _, hook in ipairs(W.hooks) do
        -- Normal: away from the surface that was hit (b.normal; a test that sets none gets a hit without one)
        hook(param(b.object), param(nil), param(nil), param(nil), param(nil), param({ Location = { X = x, Y = y, Z = z }, ImpactPoint = { X = x, Y = y, Z = z - 12 }, Normal = b.normal }))
    end
    W.inHook = nil
end
local function start() check(W.F.start(), "starts"); W.loops[1].fn() end
-- A capture starts somewhere: the game makes a capture body on this machine.
local function capture() for _, fn in ipairs(W.bodyHooks) do fn(param({})) end end

-- 1. A sphere that misses: nothing at the first two bounces, one sphere on the ground at the third.
do
    newWorld()
    start()
    eq(#W.loops, 1, "one loop"); eq(W.loops[1].ms, 2000, "every 2 s")
    eq(#W.hooks, 1, "one hook"); eq(logged("^Spheres: a missed Pal Sphere now stays on the ground"), 1, "said once")
    W.loops[1].fn(); W.loops[1].fn()
    eq(#W.hooks, 1, "the hook is registered once, whatever the number of ticks"); eq(W.searches, 1, "one search of the world")
    local b = newBall("PalSphere")
    bounce(b, 100, 200, 300); runQueue(); eq(#W.drops, 0, "first bounce: nothing")
    bounce(b, 150, 200, 300); runQueue(); eq(#W.drops, 0, "second bounce: nothing")
    bounce(b, 180, 210, 305)
    eq(#W.drops, 0, "the drop is not made in the middle of the collision")
    runQueue()
    eq(#W.drops, 1, "third bounce: one sphere on the ground")
    local d = W.drops[1]
    eq(d.id, "PalSphere", "the same kind"); eq(d.count, 1, "one")
    eq(d.x, 180, "at the place of the last hit, x"); eq(d.y, 210, "y"); eq(d.z, 307, "where the sphere itself was at the hit (305), 2 cm further off the ground")
    check(d.z - 293 >= 12, "never lower than the thrown sphere was: its centre stays 12 cm or more above the ground at 293")
    eq(d.dx, 0.0, "it arrived at 300 cm/s along the ground: none of that is given to the dropped sphere"); eq(d.dy, 0.0, "nothing sideways")
    eq(d.dz, 0.2, "only the least release, off the ground")
    eq(W.delays[#W.delays], 100, "a tenth of a second after the last bounce (it was three), and by no other timer")
    eq(#W.delays, 1, "one timer for the whole throw: no look, no second wait before the drop")
    eq(W.F.dropped, 1, "counted")
    eq(logged("^Spheres: a missed PalSphere was put on the ground at %(180, 210, 307%); 1 so far %(where it ended, on a surface facing 0%.0, 0%.0, 1%.0%)$"), 1, "and written, with the surface")
    eq(logged("^Spheres: first thrown sphere seen: bounce 1 of 3, a PalSphere, read from the sphere"), 1, "the first thrown sphere is written down, once")
    eq(logged("ERROR"), 0, "no error")
end
-- 2. Each kind comes back as itself; each drop has its own drop object.
do
    newWorld()
    start()
    for _, id in ipairs({ "PalSphere_Mega", "PalSphere_Ancient_1" }) do
        local b = newBall(id)
        bounce(b, 1, 2, 3); bounce(b, 1, 2, 3); bounce(b, 1, 2, 3); runQueue()
    end
    eq(#W.drops, 2, "two spheres"); eq(W.drops[1].id, "PalSphere_Mega", "a Mega for a Mega"); eq(W.drops[2].id, "PalSphere_Ancient_1", "an Ancient for an Ancient")
    eq(W.made, 2, "one drop object per sphere"); check(W.drops[1].by ~= W.drops[2].by, "never the same drop object twice")
end
-- 3. The same sphere answered once: a second OnBlock at the limit gives nothing more; a later sphere at the same address does.
do
    newWorld()
    start()
    local b = newBall()
    b.bounces = 2
    bounce(b, 5, 5, 5); b.bounces = 2; bounce(b, 6, 6, 6); runQueue()
    eq(#W.drops, 1, "one sphere for one sphere: a second call for the same destroyed sphere gives nothing more")
    -- another sphere that the engine put at the same address is told apart by its own life timer, even at once
    local c = newBall(); c.address = b.address; c.bounces = 2; c.life = 0.7
    bounce(c, 7, 7, 7); runQueue()
    eq(#W.drops, 2, "another sphere at the same address, in the same second, is answered")
    W.time = W.time + 3
    c = newBall(); c.address = b.address; c.bounces = 2
    bounce(c, 8, 8, 8); runQueue()
    eq(#W.drops, 3, "and so is one three seconds later")
end
-- 4. What is not a capture sphere is not even read: a bullet, a grenade.
do
    newWorld()
    start()
    local bullet = newBall("AssaultRifle_Default1", false)
    for _ = 1, 5 do bounce(bullet, 1, 1, 1) end
    runQueue()
    eq(#W.drops, 0, "a bullet drops nothing"); eq(logged("ERROR"), 0, "and raises nothing")
    eq(W.finds[BALL], 1, "the sphere class is looked up once, not at every bullet")
end
-- 5. Only a sphere the item list knows is put down: when nothing of the throw names one (not the sphere, not its
--    weapon, not a class), nothing is dropped. Never a launcher, a look-alike or an unknown sphere.
do
    newWorld()
    start()
    for _, id in ipairs({ "SphereLauncher", "None", "PalSphereX", "PalSphere_Fake", "" }) do
        for _ = 1, 2 do
            local b = newBall(id, true, "BP_CaptureWire_ThrowObject_C") -- a capture object whose class names no sphere
            b.bounces = 2
            bounce(b, 1, 1, 1); runQueue()
        end
    end
    eq(#W.drops, 0, "nothing was put down"); eq(W.made, 0, "no drop object was even made")
    eq(W.F.refused, 10, "ten refusals"); eq(logged("is left alone, its kind could not be read"), 5, "one line per case, not per throw")
    eq(logged("ERROR"), 0, "a refusal is not an error")
    -- the same odd names on a real sphere object: its class still says which sphere it is
    local b = newBall("SphereLauncher", true, "BP_PalSphere_ThrowObject_Mega_C"); b.bounces = 2
    bounce(b, 1, 1, 1); runQueue()
    eq(#W.drops, 1, "a sphere shot by a launcher comes back"); eq(W.drops[1].id, "PalSphere_Mega", "as the sphere it is, never as the launcher")
end
-- 6. The bounce limit is the game's own number.
do
    newWorld({ max = 4 })
    start()
    local b = newBall()
    for _ = 1, 4 do bounce(b, 1, 1, 1) end
    runQueue(); eq(#W.drops, 0, "four bounces with a limit of 5: still flying")
    bounce(b, 9, 9, 9); runQueue(); eq(#W.drops, 1, "the fifth ends it")
    newWorld({ max = -1 })
    start()
    b = newBall(); bounce(b, 1, 1, 1); runQueue()
    eq(#W.drops, 0, "an odd limit: nothing"); eq(logged("bounce limit reads %-1"), 1, "said once"); check(W.F.off, "and the change is off")
end
-- 7. A client of a server does nothing and hooks nothing; after a new map where this machine hosts, it does.
do
    newWorld({ server = false })
    start()
    eq(#W.hooks, 0, "no hook on a client"); eq(logged("this is a client of a server"), 1, "said once")
    W.loops[1].fn(); eq(logged("this is a client of a server"), 1, "not said again")
    eq(#W.forgetters, 1, "the module asked to be told about a new map")
    W.server = true
    W.forgetters[1]()
    local searches = W.searches
    for _ = 1, 7 do W.time = W.time + 2; W.loops[1].fn() end
    eq(W.searches, searches, "14 s after a new map: the world is not searched, the old one may still be there")
    eq(#W.hooks, 0, "and nothing is hooked yet")
    W.time = W.time + 2
    W.loops[1].fn()
    eq(#W.hooks, 1, "hosting now: the hook is registered")
    local b = newBall(); b.bounces = 2; bounce(b, 1, 1, 1); runQueue()
    eq(#W.drops, 1, "and a missed sphere is put down")
    -- the other way: a host that joins a server keeps its hook, and the hook stays silent
    W.server = false
    W.forgetters[1](); W.time = W.time + 15; W.loops[1].fn()
    b = newBall(); b.bounces = 2; bounce(b, 1, 1, 1); runQueue()
    eq(#W.drops, 1, "as a client again: nothing more"); eq(#W.hooks, 1, "and no second hook")
    -- the watch on captures was set while this machine hosted, and stays: as a client it records nothing
    eq(#W.bodyHooks, 1, "the capture watch from the hosted world is still there")
    local seen = W.F.captures
    capture(); capture()
    eq(W.F.captures, seen, "captures seen as a client of a server are not recorded")
end
-- 8. No world yet: nothing, and the search is made at most every 15 s. A world that goes away is searched again.
do
    newWorld()
    W.noWorld = true
    check(W.F.start(), "starts")
    for _ = 1, 7 do W.loops[1].fn(); W.time = W.time + 2 end
    eq(W.searches, 1, "14 s of ticks: one search"); eq(#W.hooks, 0, "no hook without a world")
    W.time = W.time + 2; W.loops[1].fn(); eq(W.searches, 2, "16 s: a second search")
    W.noWorld = false
    W.time = W.time + 15; W.loops[1].fn()
    eq(#W.hooks, 1, "the world is there: the hook is registered")
    kill(W.system)
    W.system = object("BP_PalIncidentSystem_C world2.System", {})
    local b = newBall(); b.bounces = 2
    W.time = W.time + 20
    bounce(b, 1, 1, 1); runQueue()
    eq(#W.drops, 1, "the dead world object is not used: the new one is found and takes the drop")
end
-- 9. The game refuses the drop: one error line each time, and after five the change turns itself off.
do
    newWorld({ dropFails = true })
    start()
    for i = 1, 7 do
        local b = newBall(); b.bounces = 2
        bounce(b, i, i, i); runQueue()
    end
    eq(logged("^ERROR Spheres: .*the game refused"), 5, "five error lines, not seven")
    eq(logged("5 errors; the change is off"), 1, "said once"); check(W.F.off, "off")
    eq(W.F.dropped, 0, "nothing counted as put down")
end
-- 9b. The loader refuses the hook: an error line each try, five at most, then off. Never a line every 2 s for ever.
do
    newWorld()
    _G.RegisterHook = function() error("no such function") end
    check(W.F.start(), "starts")
    for _ = 1, 9 do W.loops[1].fn() end
    eq(logged("^ERROR Spheres: the bullets cannot be listened to: .*no such function"), 5, "five error lines, not nine")
    check(W.F.off, "off"); check(not W.F.hooked, "and not counted as listening")
end
-- 10. Switched off in config.lua: nothing starts.
do
    newWorld({enabled=false})
    check(W.F.start() == false, "off: start says so"); eq(#W.loops, 0, "no loop"); eq(#W.hooks, 0, "no hook")
end
-- 11. The 11th to 24th drops are not written one by one: the log stays small.
do
    newWorld()
    start()
    for i = 1, 25 do
        local b = newBall(); b.bounces = 2
        bounce(b, i, i, i); runQueue()
        W.time = W.time + 3
    end
    eq(#W.drops, 25, "25 spheres"); eq(logged("was put on the ground"), 11, "ten lines, then the 25th")
end
-- 12. A capture decided by the thrower's game: the server's own copy of that throw may still bounce out. No sphere then.
do
    newWorld()
    start()
    eq(#W.bodyHooks, 1, "one watch on the capture bodies"); check(W.F.watching, "watching")
    -- thrown 3 s ago; the capture started 1 s ago, during the flight; the server's copy bounces out now
    local b = newBall(); b.bounces = 2; b.life = 3.0
    W.time = W.time - 1; capture(); W.time = W.time + 1
    bounce(b, 1, 1, 1); W.time = W.time + 2; runQueue()
    eq(#W.drops, 0, "a capture started during the flight: nothing is put down"); eq(W.F.spent, 1, "counted as used up")
    eq(logged("^Spheres: a PalSphere that bounced out is not put down: a capture started during its flight; 1 so far"), 1, "and written")
    -- the capture reaches the server just AFTER the last bounce of its own copy: the wait catches it
    W.time = W.time + 100
    b = newBall(); b.bounces = 2
    bounce(b, 2, 2, 2); W.time = W.time + 1; capture(); W.time = W.time + 1; runQueue()
    eq(#W.drops, 0, "a capture that arrives during the wait: nothing is put down"); eq(W.F.spent, 2, "two used up")
    -- a capture long before the throw does not count against a later miss
    W.time = W.time + 30
    b = newBall(); b.bounces = 2; b.life = 2.0
    bounce(b, 3, 3, 3); W.time = W.time + 2; runQueue()
    eq(#W.drops, 1, "a capture 30 s before the throw: the missed sphere is put down")
    -- an odd flight time is taken for the longest a sphere can fly: any capture of the last 20 s holds the sphere back
    W.time = W.time + 100
    capture(); W.time = W.time + 15
    b = newBall(); b.bounces = 2; b.life = -5
    bounce(b, 4, 4, 4); W.time = W.time + 2; runQueue()
    eq(#W.drops, 1, "unknown flight time and a capture 15 s ago: held back")
    W.loops[1].fn()
    eq(logged("^Spheres: first capture seen on this machine"), 1, "the first capture seen is written down, once")
    eq(W.F.captures, 3, "three captures seen"); eq(logged("ERROR"), 0, "no error")
end
-- 12b. One capture uses up one sphere, so it holds back one sphere only (PK's server, 8 and 9 December 2026: two
--      spheres held back one and two seconds apart). A second sphere thrown at a Pal that is already being caught
--      is a miss like any other and comes back.
do
    newWorld()
    start()
    -- the capture starts; the server's copy of that throw bounces out, and so does a second sphere a second later
    local a = newBall("PalSphere_Mega"); a.bounces = 2; a.life = 1.0
    capture()
    bounce(a, 1, 1, 1); W.time = W.time + 1; runQueue()
    eq(#W.drops, 0, "the first sphere to end is the capture's: held back"); eq(W.F.spent, 1, "one sphere used up")
    local b = newBall("PalSphere_Mega"); b.bounces = 2; b.life = 1.0
    bounce(b, 2, 2, 2); W.time = W.time + 1; runQueue()
    eq(#W.drops, 1, "the second sphere of the same moment comes back"); eq(W.F.spent, 1, "the capture held one sphere only")
    eq(W.F.beside, 1, "counted as thrown beside a capture")
    eq(logged("was put on the ground at .* %(a capture of that moment already holds another sphere back; 1 such so far%)$"), 1, "and the log says why it came back")
    -- a third one in the same moment comes back too
    local c = newBall("PalSphere_Mega"); c.bounces = 2; c.life = 2.0
    bounce(c, 3, 3, 3); W.time = W.time + 1; runQueue()
    eq(#W.drops, 2, "and so does a third"); eq(W.F.spent, 1, "still one"); eq(W.F.beside, 2, "two beside")
    eq(logged("holds another sphere back; 2 such so far%)$"), 1, "counted in the log")
    -- two captures hold two spheres back, whatever the order they end in; the third comes back
    newWorld()
    start()
    capture(); capture()
    for i = 1, 3 do
        local s3 = newBall(); s3.bounces = 2; s3.life = 1.0
        bounce(s3, i, i, i); runQueue()
    end
    eq(W.F.spent, 2, "two captures: two spheres held back"); eq(#W.drops, 1, "the third comes back")
    -- a capture that already holds a sphere is not freed by time: a minute later it is simply forgotten
    newWorld()
    start()
    capture()
    local s1 = newBall(); s1.bounces = 2; bounce(s1, 1, 1, 1); runQueue()
    eq(W.F.spent, 1, "held")
    W.time = W.time + 70
    local s2 = newBall(); s2.bounces = 2; bounce(s2, 2, 2, 2); runQueue()
    eq(#W.drops, 1, "70 s later a miss comes back"); eq(W.F.beside, 0, "and not as 'beside a capture': that capture is long over")
    -- a new map: the captures of the world that was left hold nothing back in the next one
    newWorld()
    start()
    capture()
    W.forgetters[1](); W.time = W.time + 16; W.loops[1].fn()
    -- (a sphere whose flight time cannot be read counts for the longest flight, 20 s: the old capture, 16 s ago,
    -- would be inside that window if it had been kept)
    local s4 = newBall(); s4.bounces = 2; s4.life = -5; bounce(s4, 1, 1, 1); runQueue()
    eq(#W.drops, 1, "a capture of the world that was left holds nothing back"); eq(W.F.beside, 0, "and is not even remembered")
    eq(logged("ERROR"), 0, "no error")
    -- a capture that held nothing back (its own sphere ended on the Pal, on the server too) is over once the
    -- flight of a later sphere no longer reaches back to it: that later miss comes back, and not "beside a capture"
    newWorld()
    start()
    capture()
    W.time = W.time + 30
    local s5 = newBall(); s5.bounces = 2; s5.life = 2.0; bounce(s5, 1, 1, 1); runQueue()
    eq(#W.drops, 1, "a capture 30 s before the throw, with no sphere to its name, holds nothing back"); eq(W.F.spent, 0, "nothing used up")
    eq(W.F.beside, 0, "and the sphere is not counted as thrown beside a capture")
    eq(logged("already holds another sphere back"), 0, "nor does the log say so")
    -- the sphere that ends first takes the capture, even if it was thrown later
    newWorld()
    start()
    capture()
    local late = newBall("PalSphere_Mega"); late.bounces = 2; late.life = 0.5
    local early = newBall("PalSphere_Ultimate"); early.bounces = 2; early.life = 2.5
    bounce(late, 1, 1, 1); bounce(early, 2, 2, 2); runQueue()
    eq(W.F.spent, 1, "one held"); eq(#W.drops, 1, "one given back"); eq(W.drops[1].id, "PalSphere_Ultimate", "the one that ended second is the one that comes back")
    -- two captures, five seconds apart, and each one's own sphere bounces out: both are held, whatever their
    -- flight times. The sphere that flew long (its flight reaches both captures) must take the OLDER capture and
    -- leave the newer one to the sphere whose short flight reaches only that one. (Independent check, 2026-12-10:
    -- walking the captures newest first gives one of the two players the Pal and the sphere.)
    newWorld()
    start()
    capture(); W.time = W.time + 5; capture(); W.time = W.time + 1
    local long = newBall(); long.bounces = 2; long.life = 6.0
    bounce(long, 1, 1, 1); runQueue()
    local short = newBall(); short.bounces = 2; short.life = 0.5
    bounce(short, 2, 2, 2); runQueue()
    eq(W.F.spent, 2, "two captures with overlapping flights: each holds its own sphere back")
    eq(#W.drops, 0, "nothing comes back"); eq(W.F.beside, 0, "and none is counted beside a capture")
    -- the edge of a flight, in whole seconds: a sphere that flew 1.0 s reaches back 2 s before its last bounce
    newWorld()
    start()
    capture(); W.time = W.time + 2
    local edge = newBall(); edge.bounces = 2; edge.life = 1.0
    bounce(edge, 1, 1, 1); runQueue()
    eq(W.F.spent, 1, "a capture exactly at the start of the flight holds the sphere back"); eq(#W.drops, 0, "nothing given back")
    newWorld()
    start()
    capture(); W.time = W.time + 3
    local out = newBall(); out.bounces = 2; out.life = 1.0
    bounce(out, 1, 1, 1); runQueue()
    eq(W.F.spent, 0, "a capture one second before the flight holds nothing back"); eq(#W.drops, 1, "the sphere comes back")
    eq(W.F.beside, 0, "as an ordinary miss")
    -- the ordinary lines thin out after ten spheres; the one that shows the rule at work is still written
    newWorld()
    start()
    for i = 1, 12 do
        local m = newBall(); m.bounces = 2; m.life = 1.0
        bounce(m, i * 1000, 0, 0); runQueue()
    end
    eq(#W.drops, 12, "twelve ordinary misses come back"); eq(logged("was put on the ground"), 10, "ten of them written")
    W.time = W.time + 30
    capture()
    local own = newBall(); own.bounces = 2; own.life = 1.0
    bounce(own, 1, 1, 1); runQueue()
    local extra = newBall(); extra.bounces = 2; extra.life = 1.0
    bounce(extra, 2, 2, 2); runQueue()
    eq(#W.drops, 13, "the sphere thrown beside the capture comes back"); eq(W.F.beside, 1, "counted")
    eq(logged("was put on the ground at .*; 13 so far .* %(a capture of that moment already holds another sphere back; 1 such so far%)$"), 1, "and written, though it is the thirteenth")
    -- a sphere beside a capture that the game refuses to put down is not counted as one
    newWorld()
    start()
    capture()
    local own2 = newBall(); own2.bounces = 2; bounce(own2, 1, 1, 1); runQueue()
    W.dropFails = true
    local odd = newBall(); odd.bounces = 2
    bounce(odd, 2, 2, 2); runQueue()
    W.dropFails = false
    eq(#W.drops, 0, "the game refused the drop"); eq(W.F.beside, 0, "so it is not counted beside a capture")
    eq(logged("^ERROR Spheres: .*the game refused"), 1, "and the refusal is an error line")
    -- nor is one that the mod itself declines to put down (here: a game version without the drop class)
    newWorld()
    start()
    capture()
    local own3 = newBall(); own3.bounces = 2; bounce(own3, 1, 1, 1); runQueue()
    eq(W.F.spent, 1, "the capture's own sphere is held back")
    W.incidentClass = nil
    local none = newBall(); none.bounces = 2
    bounce(none, 2, 2, 2); runQueue()
    eq(#W.drops, 0, "nothing can be put down"); eq(logged("this game version has no PalIncidentBase"), 1, "the mod says why")
    eq(W.F.beside, 0, "and the sphere is not counted beside a capture")
end
-- 13. A loader that cannot watch the captures: said once; missed spheres are still put down.
do
    newWorld({ noNotify = true })
    start()
    eq(logged("^Spheres: captures cannot be seen with this loader"), 1, "said"); check(not W.F.watching, "not watching")
    local b = newBall(); b.bounces = 2; bounce(b, 1, 1, 1); W.time = W.time + 2; runQueue()
    eq(#W.drops, 1, "the sphere is put down"); eq(logged("ERROR"), 0, "and it is not an error")
end
-- 14. The class of a thrown sphere is not in memory yet: the hook searches nothing, however many bullets hit; the
--     tick does, at every turn where spheres are given back, and says once that misses are lost meanwhile.
do
    newWorld()
    W.classNotLoaded = true
    start()
    local finds = W.finds[BALL]
    eq(finds, 1, "one look-up by the tick"); eq(logged("the game has not loaded the thrown sphere yet"), 1, "said")
    local b = newBall(); b.bounces = 2
    for _ = 1, 100 do bounce(b, 1, 1, 1) end
    runQueue()
    eq(W.finds[BALL], finds, "100 hits: not one look-up from the hook"); eq(#W.drops, 0, "and nothing put down")
    for _ = 1, 3 do W.time = W.time + 2; W.loops[1].fn() end
    eq(W.finds[BALL], finds + 3, "on the server the class is looked up again at every tick"); eq(logged("has not loaded the thrown sphere yet"), 1, "said once")
    W.classNotLoaded = false
    W.time = W.time + 2; W.loops[1].fn()
    b = newBall(); b.bounces = 2; bounce(b, 1, 1, 1); W.time = W.time + 2; runQueue()
    eq(#W.drops, 1, "as soon as the class is there, missed spheres are put down")
    finds = W.finds[BALL]
    for _ = 1, 20 do W.loops[1].fn() end
    eq(W.finds[BALL], finds, "a class that is known is not looked up again")
end
-- 15. With no world for a long time (a title screen), the searches are spaced out; a new map brings them back to 15 s.
do
    newWorld()
    W.noWorld = true
    check(W.F.start(), "starts")
    for _ = 1, 300 do W.loops[1].fn(); W.time = W.time + 2 end
    check(W.searches <= 8, "ten minutes without a world: at most 8 searches (got " .. W.searches .. ")")
    check(W.searches >= 5, "and still a few")
    W.noWorld = false
    W.forgetters[1]()
    local searches = W.searches
    for _ = 1, 9 do W.time = W.time + 2; W.loops[1].fn() end
    eq(W.searches, searches + 1, "18 s after a new map the world is searched again"); eq(#W.hooks, 1, "and found")
    -- found after a long wait, then gone without a new map: searched again 15 s later, not minutes later
    newWorld()
    W.noWorld = true
    check(W.F.start(), "starts")
    for _ = 1, 300 do W.loops[1].fn(); W.time = W.time + 2 end
    W.noWorld = false
    for _ = 1, 130 do W.loops[1].fn(); W.time = W.time + 2 end
    eq(#W.hooks, 1, "the world is found at the next spaced-out search")
    kill(W.system); W.system = object("BP_PalIncidentSystem_C world3.System", {})
    searches = W.searches
    for _ = 1, 9 do W.time = W.time + 2; W.loops[1].fn() end
    eq(W.searches, searches + 1, "a world that goes away after that is searched again within 18 s")
end
-- 16. The world changes while a sphere waits for its answer: nothing is put down in the new world.
do
    newWorld()
    start()
    local b = newBall(); b.bounces = 2; bounce(b, 1, 1, 1)
    W.forgetters[1]()
    W.time = W.time + 2; runQueue()
    eq(#W.drops, 0, "a new map before the answer: nothing"); eq(logged("ERROR"), 0, "and no error")
    -- a long load: the answer of the old world comes only after the new world is up and this machine hosts it
    newWorld()
    start()
    b = newBall(); b.bounces = 2; bounce(b, 1, 1, 1)
    W.forgetters[1]()
    W.time = W.time + 16; W.loops[1].fn()
    check(W.F.server, "the new world is up and hosted here")
    runQueue()
    eq(#W.drops, 0, "the old world's sphere is not put down at that place of the new world")
end
-- 17. What PK's dedicated server showed (2026-12-03): the thrown sphere carries no item name ('None'). The weapon
--     that threw it is its owner while it flies; the kind is read then and kept until the last bounce.
do
    newWorld()
    start()
    local function throw(b)
        bounce(b, 1, 1, 1); bounce(b, 2, 2, 2); bounce(b, 3, 3, 3)
        W.time = W.time + 2; runQueue(); W.time = W.time + 30
    end
    local b = newBall("None"); b.weapon = newWeapon("BP_PalSphere_Ultimate_C", "PalSphere_Ultimate")
    throw(b)
    eq(#W.drops, 1, "a sphere with no name of its own is put down"); eq(W.drops[1].id, "PalSphere_Ultimate", "as the item of the weapon that threw it")
    eq(logged("^Spheres: first thrown sphere seen: bounce 1 of 3, a PalSphere_Ultimate, read from the weapon's item"), 1, "the first sighting says where the kind was read")
    eq(logged("^Spheres: the kind of a thrown sphere is read from the weapon's item %(first: PalSphere_Ultimate%)"), 1, "and the source is written once")
    -- a launcher: the weapon's own item is the launcher, its bullet is the sphere
    b = newBall("None"); b.weapon = newWeapon("BP_SphereLauncher_C", "SphereLauncher", "PalSphere_Mega")
    throw(b)
    eq(W.drops[2].id, "PalSphere_Mega", "a launcher's shot comes back as its sphere, read from the weapon's bullet")
    b = newBall("None"); b.weapon = newWeapon("BP_SphereLauncher_C", "SphereLauncher", "None", "PalSphere_Mega")
    throw(b)
    eq(W.drops[3].id, "PalSphere_Mega", "or from the weapon's last bullet")
    -- a weapon that names nothing: its class does
    b = newBall("None"); b.weapon = newWeapon("BP_PalSphere_Mega_C")
    throw(b)
    eq(W.drops[4].id, "PalSphere_Mega", "the weapon's class names the sphere")
    b = newBall("None"); b.weapon = newWeapon("BP_PalSphere_C")
    throw(b)
    eq(W.drops[5].id, "PalSphere", "the plain sphere too")
    -- no weapon at all: the class of the thrown sphere is the last word
    b = newBall("None", true, "BP_PalSphere_ThrowObject_Ancient1_C")
    throw(b)
    eq(W.drops[6].id, "PalSphere_Ancient_1", "BP_PalSphere_ThrowObject_Ancient1_C is the item PalSphere_Ancient_1")
    -- the kind is read while the sphere flies: at the last bounce the weapon is gone, the kept name is used
    b = newBall("None", true, "BP_CaptureWire_ThrowObject_C"); b.weapon = newWeapon("BP_Weapon_C", "PalSphere_Ultimate")
    throw(b)
    eq(W.drops[7].id, "PalSphere_Ultimate", "read at the first bounce, used at the last")
    -- a name kept for one sphere is never used for another one that takes its address
    local first = newBall("None", true, "BP_CaptureWire_ThrowObject_C"); first.weapon = newWeapon("BP_Weapon_C", "PalSphere_Ultimate")
    bounce(first, 1, 1, 1) -- seen flying once, then gone without a third bounce (it caught a Pal)
    local second = newBall("None", true, "BP_CaptureWire_ThrowObject_C"); second.address = first.address
    second.weapon = newWeapon("BP_Weapon_C", "PalSphere_Mega")
    throw(second)
    eq(W.drops[8].id, "PalSphere_Mega", "the second sphere comes back as itself")
    -- and a name kept too long ago is not used at all
    first = newBall("None", true, "BP_CaptureWire_ThrowObject_C"); first.weapon = newWeapon("BP_Weapon_C", "PalSphere_Ultimate")
    bounce(first, 1, 1, 1)
    W.time = W.time + 60
    second = newBall("None", true, "BP_CaptureWire_ThrowObject_C"); second.address = first.address; second.bounces = 2
    bounce(second, 1, 1, 1); W.time = W.time + 2; runQueue()
    eq(#W.drops, 8, "a name read a minute ago for that address is not trusted: nothing is put down")
    -- a name that was used is thrown away: a sphere of unknown kind that takes the address a few seconds later gets nothing
    first = newBall("None", true, "BP_CaptureWire_ThrowObject_C"); first.weapon = newWeapon("BP_Weapon_C", "PalSphere_Ultimate")
    bounce(first, 1, 1, 1); bounce(first, 2, 2, 2); bounce(first, 3, 3, 3); W.time = W.time + 2; runQueue()
    eq(#W.drops, 9, "the first one comes back")
    W.time = W.time + 3
    second = newBall("None", true, "BP_CaptureWire_ThrowObject_C"); second.address = first.address; second.bounces = 2
    bounce(second, 1, 1, 1); W.time = W.time + 2; runQueue()
    eq(#W.drops, 9, "the next one at that address, of unknown kind, does not come back as the first one's kind")
    eq(logged("ERROR"), 0, "no error")
end
-- Palished only observes the host's normal bounce limit.
do
    newWorld({max=999999})
    start()
    bounce(newBall(),1,1,1)
    eq(W.limitWrites, nil, "another mod's rolling setting stays untouched")
    eq(#W.queue, 0, "no rolling timer")
    eq(#W.drops, 0, "no early drop")
end
do
    newWorld()
    start()
    eq(W.limitWrites, nil, "the game's bounce limit is not written")
    local b = newBall(); bounce(b, 1, 1, 1); bounce(b, 2, 2, 2)
    eq(#W.queue, 0, "a sphere that flies is not looked at")
    eq(logged("rolls until it stops"), 0, "nothing said about rolling")
end
print("test_spheres: " .. checks .. " checks passed")
