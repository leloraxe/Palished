-- The missed spheres through the real spheres.lua and pal_rules.lua, on a fake engine that does what a copy of the
-- 1.0.5 server showed (2026-12-02): the bullet's native OnBlock comes after the game counted the bounce and, at
-- the last one, after it destroyed the sphere (its own position then reads 0, 0, 0 while IsValid still says true);
-- the hit carries the place; PalIncidentBase:DropItem crashes when OccuredObject is empty. A capture that starts
-- anywhere makes a capture body (PalSphereBodyBase) on the server.
-- Run: lua tests/test_spheres.lua ./
local root = arg[1] or "./"
package.path = root .. "Scripts/?.lua;" .. root .. "tests/support/?.lua;" .. package.path
local R = require("pal_rules")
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
    package.loaded.spheres = nil
    local settings = R.settings(opt.config)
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
        x = 0, y = 0, z = 0, vx = 300.0, vy = 0.0, vz = -200.0, isSphere = isSphere ~= false, born = W.elapsed, canCatch = true }
    -- gone: the game destroyed it at its bounce limit, or it caught a Pal, or the mod removed it. From then on,
    -- as a copy of the server showed (2026-12-03): IsValid still true, IsActorBeingDestroyed false, the place
    -- reads (0, 0, 0) and the life timer stands still.
    local function gone()
        local is = b.destroyed or b.bounces >= W.max + 1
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
        if k == "IsActorBeingDestroyed" then return function() return false end end -- never true, even for a destroyed sphere
        if k == "TargetPal" then return b.target or NULL end -- the Pal the game is catching with this sphere
        if k == "IsLocalControlled" then return b.canCatch end -- the game's flag: only such a copy starts a capture
        if k == "ProjectileMovement" then return { Velocity = { X = b.vx, Y = b.vy, Z = b.vz } } end
        if k == "K2_GetActorLocation" then return function()
            if gone() then return { X = 0, Y = 0, Z = 0 } end
            return { X = b.x, Y = b.y, Z = b.z }
        end end
        if k == "K2_DestroyActor" then return function()
            assert(not gone(), "a sphere that is already gone was destroyed again")
            b.removedByMod = true
            if b.destroyIgnored then return end -- the game does not let it go: it lies there still
            b.destroyed = true
            gone()
        end end
    end }), { IsLocalControlled = function(v)
        assert(type(v) == "boolean", "the flag is written as true or false")
        if b.flagReadOnly then error("the flag cannot be written") end
        if not b.flagIgnored then b.canCatch = v end
    end })
    return b
end
-- The game destroys a sphere (it caught a Pal): it stays "valid", at (0, 0, 0), its timer stopped.
local function gameDestroys(b) b.destroyed = true; b.goneAt = W.elapsed end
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
-- 10. Switched off in config.lua: nothing starts. A whole section of the wrong kind keeps the default (on).
do
    newWorld({ config = { spheres = { enabled = false } } })
    check(W.F.start() == false, "off: start says so"); eq(#W.loops, 0, "no loop"); eq(#W.hooks, 0, "no hook")
    local s, refused = R.settings({ spheres = "yes" })
    check(s.spheres.enabled == true, "a wrong section keeps the default"); eq(refused[1], "spheres", "and is named")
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
    -- in a player's game (rolling), where the look-up is dear, it is made every 15 s only
    newWorld({ server = false, config = { spheres = { roll = true } } })
    W.classNotLoaded = true
    start()
    finds = W.finds[BALL]
    for _ = 1, 7 do W.time = W.time + 2; W.loops[1].fn() end
    eq(W.finds[BALL], finds, "14 s of ticks in a player's game: not looked up again")
    W.time = W.time + 2; W.loops[1].fn()
    eq(W.finds[BALL], finds + 1, "16 s: looked up again")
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
-- 18. Rolling, on the server: the game's bounce limit is written out of reach, the sphere bounces as long as it
--     moves, and is put down once it is slow on the ground: slow at two looks in a row, having touched the ground
--     in between (or lying still). It is put down where it is, released the way it still goes.
do
    newWorld({ config = { spheres = { roll = true } } })
    start()
    eq(W.max, 999999, "the bounce limit is written out of reach"); eq(W.limitWrites, 1, "one write")
    eq(logged("^Spheres: a thrown sphere now rolls until it stops %(the game ends it after 3 bounces%); a player's game needs the mod"), 1, "said once")
    local asked = W.settingAsked
    for _ = 1, 10 do W.loops[1].fn() end
    eq(W.limitWrites, 1, "and not written again at every tick"); eq(W.settingAsked, asked, "nor even read again")
    local b = newBall("None"); b.weapon = newWeapon("BP_PalSphere_Mega_C", "PalSphere_Mega")
    bounce(b, 100, 0, 50)
    eq(logged("^Spheres: first thrown sphere seen: bounce 1 of any number, a PalSphere_Mega, read from the weapon's item"), 1, "the first sighting")
    eq(#W.queue, 1, "from its first touch of the ground the sphere is looked at"); eq(W.delays[1], 250, "four times a second")
    asked = W.ownerAsked
    for i = 2, 9 do bounce(b, 100 + 40 * i, 0, 50) end
    eq(#W.queue, 1, "eight more bounces: still one look pending, not one per bounce"); eq(#W.drops, 0, "nine bounces: it is still rolling")
    eq(W.ownerAsked, asked, "its kind was read at the first bounce, not at each of the eight that followed")
    -- fast on the ground: nothing. Slow once: nothing.
    b.vx, b.vz = 250.0, 60.0; runQueue()
    b.vx, b.vz = 80.0, 0.0; b.x = 500; bounce(b, 500, 0, 50); runQueue()
    eq(#W.drops, 0, "slow at one look only: not put down")
    -- fast again (it hopped), then slow at two looks in a row but in the air all along, the top of a hop: nothing
    b.vx, b.vz = 200.0, 150.0; bounce(b, 520, 0, 50); runQueue()
    b.vx, b.vz = 40.0, 60.0; b.z = 120; runQueue()
    b.vx, b.vz = 40.0, -60.0; runQueue()
    eq(#W.drops, 0, "slow twice in the air, without touching the ground in between: not put down")
    -- slow at two looks in a row, and it touched the ground in between: put down, while it still moves a little
    b.vx, b.vy, b.vz = 60.0, -30.0, 0.0; b.x, b.z = 700, 50
    bounce(b, 700, 0, 50); runQueue()
    eq(W.F.rested, 1, "slow on the ground: its roll is over"); check(b.removedByMod, "the server's flying copy is removed at once")
    eq(#W.drops, 0, "but the sphere is not put down at once: the thrower's own copy may still catch a Pal")
    eq(W.delays[#W.delays], 600, "it comes a little over half a second later: the shorter wait of a plain miss does not shorten a roll")
    runQueue()
    eq(#W.drops, 1, "no capture meanwhile: the sphere is put down")
    local d = W.drops[1]
    eq(d.id, "PalSphere_Mega", "the kind read while it flew"); eq(d.x, 700, "where it is"); eq(d.z, 52, "on the spot, 2 cm up")
    eq(d.dx, 0.6, "released the way it still goes: 60 cm/s forward is 0.6"); eq(d.dy, -0.3, "and sideways the same"); eq(d.dz, 0.2, "barely lifted")
    eq(#W.queue, 0, "and it is not looked at any more"); eq(logged("ERROR"), 0, "no error")
    eq(logged("^Spheres: a missed PalSphere_Mega was put on the ground at %(700, 0, 52%); 1 so far %(it rolled 1%.[23] s%)"), 1, "written, with how long it rolled: five looks, 1.25 s")
    -- a sphere that lies dead still is put down without having been seen touching the ground again
    b = newBall(); bounce(b, 10, 10, 10)
    b.vx, b.vy, b.vz = 0.0, 0.0, 0.0; runQueue(); runQueue(); runQueue()
    eq(#W.drops, 2, "lying still at two looks: put down"); eq(W.drops[2].dx, 0.0, "and not thrown anywhere")
    -- the thrower's own copy catches a Pal just after the server's copy stopped: the capture arrives during the wait
    b = newBall(); bounce(b, 10, 10, 10)
    b.vx, b.vy, b.vz = 0.0, 0.0, 0.0; runQueue(); runQueue()
    capture()
    runQueue()
    eq(#W.drops, 2, "a capture that starts during the wait holds the sphere back"); eq(W.F.spent, 1, "counted as used up")
    -- a hosted game: the game is catching a Pal with this very sphere (it rolled slowly into a sleeping Pal).
    -- The sphere is the game's to finish: not put down, and above all not removed.
    b = newBall(); bounce(b, 10, 10, 10)
    b.vx, b.vy, b.vz = 0.0, 0.0, 0.0; b.target = object("a sleeping Pal", {})
    runQueue(); runQueue(); runQueue()
    eq(#W.drops, 2, "a sphere the game is catching with is not put down"); check(not b.removedByMod, "and it is not removed: the capture goes on")
    eq(logged("ERROR"), 0, "no error")
end
-- 18b. Rolling: the same sphere is put down once, even if its flying copy would not go away and is slow again.
do
    newWorld({ config = { spheres = { roll = true } } })
    start()
    local b = newBall(); b.destroyIgnored = true
    bounce(b, 10, 10, 10)
    b.vx, b.vy, b.vz = 0.0, 0.0, 0.0; runQueue(); runQueue(); runQueue()
    eq(#W.drops, 1, "slow on the ground: put down")
    bounce(b, 10, 10, 10); runQueue(); runQueue(); runQueue(); runQueue()
    eq(#W.drops, 1, "the same sphere, still there and slow again a second later: nothing more"); eq(logged("ERROR"), 0, "no error")
end
-- 19. Rolling: a sphere that catches a Pal, or that the game ends some other way, is simply let go.
do
    newWorld({ config = { spheres = { roll = true } } })
    start()
    local b = newBall(); bounce(b, 1, 1, 1)
    gameDestroys(b) -- it caught a Pal
    runQueue(); runQueue()
    eq(#W.drops, 0, "nothing is put down for a sphere that caught a Pal"); eq(#W.queue, 0, "and it is not looked at any more")
    eq(logged("ERROR"), 0, "no error")
    -- destroyed while it lay still: slow, not moved, "valid", "not being destroyed". It must not be put down at (0, 0, 0).
    b = newBall(); bounce(b, 300, 300, 40)
    b.vx, b.vz = 0.0, 0.0; runQueue()
    gameDestroys(b)
    runQueue(); runQueue(); runQueue()
    eq(#W.drops, 0, "a destroyed sphere, which reads as lying still at (0, 0, 0), is not put down")
    -- the place alone could lie (a sphere really at the origin): a life timer that stands still gives a destroyed sphere away too
    b = newBall(); bounce(b, 300, 300, 40)
    b.vx, b.vz = 0.0, 0.0; runQueue()
    b.goneAt = W.elapsed -- its timer stops, while its place still reads as before
    runQueue(); runQueue(); runQueue()
    eq(#W.drops, 0, "a sphere whose life timer stands still is not put down either")
    -- the object at that address is not a sphere any more (the engine gave the memory to something else)
    b = newBall(); bounce(b, 1, 1, 1)
    b.isSphere = false
    runQueue(); runQueue()
    eq(#W.drops, 0, "an object that is no sphere any more is not read"); eq(logged("ERROR"), 0, "and no error")
end
-- 20. Rolling: a capture that started during the flight holds the sphere back, where it stopped too.
do
    newWorld({ config = { spheres = { roll = true } } })
    start()
    local b = newBall(); b.life = 2.0
    bounce(b, 1, 1, 1); capture()
    b.vx, b.vz = 0.0, 0.0; runQueue(); runQueue(); runQueue()
    eq(#W.drops, 0, "a capture started during the flight: the stopped sphere is not put down"); eq(W.F.spent, 1, "counted as used up")
    check(b.removedByMod, "its flying copy is removed all the same")
end
-- 21. Rolling: a sphere that never slows down (a long slope) is put down where it is after `rollSeconds`, released
--     the way it goes but never thrown further than the cap; and in any case before the game deletes it.
do
    newWorld({ config = { spheres = { roll = true } } })
    start()
    local b = newBall(); bounce(b, 1, 1, 1)
    b.vx = 900.0
    for i = 1, 15 do b.x = b.x + 225; bounce(b, b.x, 1, 1); runQueue() end
    eq(#W.drops, 0, "3.75 s of fast rolling: not put down yet")
    b.x = b.x + 225; runQueue(); runQueue()
    check(b.removedByMod, "4 s after its first look, still fast: its roll is over"); runQueue()
    eq(#W.drops, 1, "and it is put down where it was")
    eq(W.drops[1].dx, 6.0, "released the way it goes, held to the cap"); eq(logged("%(it rolled 4%.0 s%)"), 1, "and the log says how long")
    -- a shorter limit from config.lua
    newWorld({ config = { spheres = { roll = true, rollSeconds = 1 } } })
    start()
    b = newBall(); bounce(b, 1, 1, 1); b.vx = 900.0
    for _ = 1, 4 do runQueue() end
    check(not b.removedByMod, "under a second: still rolling"); runQueue(); check(b.removedByMod, "one second: its roll is over")
    runQueue(); eq(#W.drops, 1, "and it is put down")
    -- the game is about to delete it: put down whatever the limit says
    newWorld({ config = { spheres = { roll = true, rollSeconds = 17 } } })
    start()
    b = newBall(); b.life = 16.9; bounce(b, 1, 1, 1); b.vx = 900.0
    runQueue(); runQueue()
    eq(#W.drops, 1, "17 s after the throw: put down before the game deletes it")
end
-- 22. Rolling, in a player's game (a client of the server): the same limit is written there, the player's own copy
--     of a stopped sphere stays half a second and is then removed. Nothing is ever put down by a client.
do
    newWorld({ server = false, config = { spheres = { roll = true } } })
    start()
    eq(W.max, 999999, "the player's game gets the same bounce limit"); check(W.F.rolling and not W.F.server, "rolling, not deciding")
    eq(#W.hooks, 1, "the bullets are listened to"); eq(#W.bodyHooks, 0, "captures are the server's business")
    eq(logged("listening to thrown spheres"), 0, "the server's line is not written"); eq(logged("this is a client of a server"), 0, "nor the idle one")
    eq(logged("^Spheres: a thrown sphere now rolls until it stops %(the game ends it after 3 bounces%); the server puts the sphere down"), 1, "said once")
    local b = newBall("None"); b.weapon = newWeapon("BP_PalSphere_C", "PalSphere")
    bounce(b, 1, 1, 1); bounce(b, 2, 1, 1)
    check(b.canCatch, "while it rolls, the player's copy can catch a Pal, as in the game")
    b.vx, b.vz = 0.0, 0.0; runQueue(); runQueue()
    check(not b.removedByMod, "slow: the player's copy is still there")
    check(b.canCatch == false, "but it can no longer start a capture: the server may give the sphere back from now on")
    eq(W.delays[#W.delays], 700, "it stays a moment, the time for the server's sphere to arrive")
    runQueue()
    check(b.removedByMod, "then it is removed"); eq(#W.drops, 0, "a player's game never puts a sphere down"); eq(W.made, 0, "nor makes a drop object")
    eq(logged("first thrown sphere seen"), 0, "and reads no kind"); eq(logged("ERROR"), 0, "no error")
    -- the game ends the player's copy by itself during that half second (it caught a Pal): the mod does not touch it
    b = newBall(); bounce(b, 1, 1, 1)
    b.vx, b.vz = 0.0, 0.0; runQueue(); runQueue()
    gameDestroys(b)
    runQueue()
    check(not b.removedByMod, "a copy the game removed is not removed a second time"); eq(logged("ERROR"), 0, "no error")
    -- a new map during that half second: the sphere of the old world is not touched
    b = newBall(); bounce(b, 1, 1, 1)
    b.vx, b.vz = 0.0, 0.0; runQueue(); runQueue()
    W.forgetters[1](); runQueue()
    check(not b.removedByMod, "nor is a sphere of the world that was left")
    -- (the new world is found again 16 s after the map change, and this game is its client as before)
    W.time = W.time + 16; W.loops[1].fn()
    check(W.F.rolling, "rolling again in the next world")
    -- a game version where the flag cannot be taken away: the copy is removed at once rather than left able to catch
    b = newBall(); b.flagReadOnly = true; bounce(b, 1, 1, 1)
    b.vx, b.vz = 0.0, 0.0; runQueue(); runQueue()
    check(b.removedByMod, "a copy that cannot be disarmed is removed at once")
    eq(logged("cannot be kept from catching in this game version"), 1, "said once"); eq(logged("ERROR"), 0, "it is not an error")
    b = newBall(); b.flagIgnored = true; bounce(b, 1, 1, 1)
    b.vx, b.vz = 0.0, 0.0; runQueue(); runQueue()
    check(b.removedByMod, "nor is a copy whose flag did not keep the value")
    -- the game is catching a Pal with the player's copy: it is left alone, armed and in place
    b = newBall(); bounce(b, 1, 1, 1)
    b.vx, b.vz = 0.0, 0.0; b.target = object("a Pal being caught", {})
    runQueue(); runQueue(); runQueue(); runQueue()
    check(b.canCatch and not b.removedByMod, "a copy the game is catching with is neither disarmed nor removed")
    -- a player's game where the limit did not take: its sphere ends at three bounces, and the mod does nothing about it
    newWorld({ server = false, config = { spheres = { roll = true } } })
    W.limitWriteIgnored = true
    start()
    b = newBall("None"); b.weapon = newWeapon("BP_PalSphere_C", "PalSphere")
    bounce(b, 1, 1, 1); bounce(b, 2, 2, 2); bounce(b, 3, 3, 3); runQueue(); runQueue()
    eq(#W.drops, 0, "nothing put down by a player's game"); eq(logged("the kind of a thrown sphere"), 0, "and no kind read at the last bounce")
    -- a sphere the game ends at its own limit in a player's game without roll is none of the mod's business
    newWorld({ server = false })
    start()
    eq(#W.hooks, 0, "a player's game without roll listens to nothing"); eq(W.limitWrites, nil, "and writes nothing")
end
-- 23. Rolling: the game does not keep the written limit: said once, and spheres end after three bounces as before.
do
    newWorld({ config = { spheres = { roll = true } } })
    W.limitWriteIgnored = true
    start()
    eq(logged("the bounce limit did not keep the value; thrown spheres end after 3 bounces"), 1, "said")
    local b = newBall(); bounce(b, 1, 1, 1); bounce(b, 2, 2, 2); bounce(b, 3, 3, 3); runQueue()
    eq(#W.drops, 1, "the third bounce still puts the sphere down"); eq(logged("ERROR"), 0, "no error")
end
-- 24. Rolling: a new map while a sphere is being looked at: it is forgotten, nothing is put down, nothing removed.
do
    newWorld({ config = { spheres = { roll = true } } })
    start()
    local b = newBall(); bounce(b, 1, 1, 1)
    W.forgetters[1]()
    b.vx, b.vz = 0.0, 0.0; runQueue(); runQueue(); runQueue()
    eq(#W.drops, 0, "nothing put down after the map changed"); check(not b.removedByMod, "and the sphere of the old world is not touched")
    eq(#W.queue, 0, "no look left"); eq(logged("ERROR"), 0, "no error")
    eq(W.max, 2, "the game's own bounce limit is back for the time nothing watches the spheres")
    local finds = W.finds[BALL]
    W.time = W.time + 16; W.loops[1].fn()
    eq(W.max, 999999, "in the next world the limit is written again"); eq(W.finds[BALL], finds + 1, "and the class of a thrown sphere is looked up afresh")
    -- the change turns itself off after five errors: the game's limit goes back, spheres end after three bounces again
    newWorld({ config = { spheres = { roll = true } }, dropFails = true })
    start()
    for i = 1, 5 do
        b = newBall(); bounce(b, i, i, i)
        b.vx, b.vz = 0.0, 0.0; runQueue(); runQueue(); runQueue()
    end
    check(W.F.off, "five failed drops: the change is off"); eq(W.max, 2, "and the game's own bounce limit is back")
end
-- 24b. The dropped sphere stays where the thrown one ended: whatever speed the thrown one arrived with, the place
-- and the release are the same. (The old release went up to 6, about 2.5 m of a second flight.)
do
    newWorld()
    start()
    local function last(vx, vy, vz)
        local b = newBall(); b.bounces = 2; b.vx, b.vy, b.vz = vx, vy, vz
        W.time = W.time + 5; bounce(b, 40, 50, 60); runQueue()
        return W.drops[#W.drops]
    end
    for _, v in ipairs({ { 2000.0, -1000.0, -800.0 }, { 300.0, 0.0, -200.0 }, { 0.0, 0.0, -60.0 }, { 0.0, 0.0, 0.0 } }) do
        local d = last(v[1], v[2], v[3])
        local what = string.format("arriving at %.0f, %.0f, %.0f: ", v[1], v[2], v[3])
        eq(d.x, 40, what .. "at the hit, x"); eq(d.y, 50, what .. "y"); eq(d.z, 62, what .. "2 cm above the place of the sphere at the hit")
        eq(d.dx, 0.0, what .. "not sent forward"); eq(d.dy, 0.0, what .. "nor sideways"); eq(d.dz, 0.2, what .. "the least release only")
    end
    eq(#W.drops, 4, "each of them came back"); eq(logged("ERROR"), 0, "no error")
end
-- 24c. The surface that was hit decides which way "off the surface" is: the sphere is put 2 cm off it and let go
-- with the least release that way, never into it. Off a wall or a ceiling it then falls by the game's physics.
do
    newWorld()
    start()
    local function last(b, x, y, z) b.bounces = 2; W.time = W.time + 5; bounce(b, x, y, z); runQueue(); return W.drops[#W.drops] end
    local function near(a, want, what) check(math.abs(a - want) < 1e-9, what .. " (got " .. tostring(a) .. ", wanted " .. want .. ")") end
    -- a wall facing -x, hit at 500 cm/s while falling at 100
    local b = newBall(); b.vx, b.vy, b.vz = 500.0, 0.0, -100.0; b.normal = { X = -1.0, Y = 0.0, Z = 0.0 }
    local d = last(b, 1000, 0, 300)
    near(d.dx, -0.2, "a wall: let go off the wall, not sent back across the room"); near(d.dy, 0, "nothing sideways"); near(d.dz, 0, "nothing up or down: it falls by itself")
    eq(d.x, 998, "put 2 cm off the wall"); eq(d.z, 300, "at the height of the hit")
    -- a ceiling, hit from below at 400 cm/s
    b = newBall(); b.vx, b.vy, b.vz = 0.0, 0.0, 400.0; b.normal = { X = 0.0, Y = 0.0, Z = -1.0 }
    d = last(b, 0, 0, 800)
    near(d.dz, -0.2, "a ceiling: let go downwards"); eq(d.z, 798, "put 2 cm under it")
    -- a slope rising towards +x (its normal leans back), hit while rolling forward
    local k = math.sqrt(0.5)
    b = newBall(); b.vx, b.vy, b.vz = 300.0, 0.0, 0.0; b.normal = { X = -k, Y = 0.0, Z = k }
    d = last(b, 0, 0, 0)
    near(d.dx, -0.2 * k, "a slope: let go off the slope"); near(d.dz, 0.2 * k, "upwards"); near(d.x, -2 * k, "put 2 cm off the slope, x"); near(d.z, 2 * k, "and z")
    -- a normal that is not one (zero, absurd, missing numbers): taken for a floor
    for _, odd in ipairs({ { X = 0.0, Y = 0.0, Z = 0.0 }, { X = 40.0, Y = 0.0, Z = 0.0 }, { X = 0 / 0, Y = 0.0, Z = 1.0 }, { X = "up" } }) do
        b = newBall(); b.vx, b.vy, b.vz = 300.0, 0.0, -200.0; b.normal = odd
        d = last(b, 0, 0, 100)
        near(d.dx, 0, "an odd normal: as on a floor"); near(d.dz, 0.2, "upwards"); eq(d.z, 102, "2 cm above the hit")
    end
    -- a normal a little longer or shorter than one is still a direction
    b = newBall(); b.vx, b.vy, b.vz = 300.0, 0.0, -200.0; b.normal = { X = 0.0, Y = 0.0, Z = 1.2 }
    d = last(b, 0, 0, 100)
    near(d.dx, 0, "a normal of length 1.2 is brought back to 1"); near(d.dz, 0.2, "upwards the same"); eq(d.z, 102, "and 2 cm, not 2.4")
    eq(logged("ERROR"), 0, "no error")
end
-- 25. Without roll nothing of this runs: no limit written, no look, the third bounce ends the sphere.
do
    newWorld()
    start()
    eq(W.limitWrites, nil, "the game's bounce limit is not written")
    local b = newBall(); bounce(b, 1, 1, 1); bounce(b, 2, 2, 2)
    eq(#W.queue, 0, "a sphere that flies is not looked at")
    eq(logged("rolls until it stops"), 0, "nothing said about rolling")
end
-- 26. The settings of the rolling keep their bounds.
do
    local st, refused = R.settings({ spheres = { roll = "yes", waitMs = 99999.9, restSpeed = 0 } })
    check(st.spheres.roll == false, "a wrong switch keeps roll off"); eq(st.spheres.waitMs, 5000, "the wait is at most 5 s"); eq(st.spheres.restSpeed, 1, "the speed at least 1 cm/s")
    eq(refused[1], "spheres.roll", "and the refusal is named")
    eq(R.settings({ spheres = { rollSeconds = 0 } }).spheres.rollSeconds, 0.5, "a sphere rolls at least half a second")
    eq(R.settings({ spheres = { rollSeconds = 60 } }).spheres.rollSeconds, 17, "and at most 17: the game deletes it at 20")
    eq(R.settings().spheres.restSpeed, 100, "put down under 1 m/s"); eq(R.settings().spheres.rollSeconds, 4, "or after 4 s")
    check(math.type(R.settings({ spheres = { waitMs = 120.7 } }).spheres.waitMs) == "integer", "a whole wait, for the timer")
end
print("test_spheres: " .. checks .. " checks passed")
