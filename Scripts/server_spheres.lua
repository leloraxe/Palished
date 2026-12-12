-- A missed Pal Sphere stays on the ground: a thrown sphere that catches nothing ends as one sphere of the same
-- kind lying there as a dropped item, to pick up again.
-- The server decides (dedicated, or the host of a solo or co-op game); a player's own game needs nothing for that.
-- With `roll` on, the sphere also rolls until it stops instead of vanishing after three bounces, and becomes the
-- dropped sphere on the spot; for that the player's game needs the mod too, with the same setting (see below).
--
-- How the game does it (read in the 1.0.5 files, run on a copy of a server, then seen on PK's server, 2026-12-03):
-- the thrown sphere is a bullet (BP_PalSphere_ThrowObject_C) that every machine flies on its own, the server too.
-- Each time it touches the world without a Pal to catch, the game counts one more bounce (BoundCount), destroys
-- the sphere at CaptureBallBoundCountMax + 1 bounces (3), and then calls the bullet's native OnBlock with the
-- place of the hit. The sphere was taken from the inventory when it left the hand, so a miss loses it.
-- So this mod listens to OnBlock, and when the sphere ends asks the game to drop one sphere of that kind there,
-- with the call the game uses for its own drops (PalIncidentBase:DropItem). One sphere out, one sphere back.
-- The dropped sphere appears where the thrown one ended and stays there (PK, 2026-12-12: "more accurate where it
-- lands and doesn't change place another time"): at the place the hit gives for the sphere itself (its centre,
-- about 12 cm off the surface: not the point of the surface, where it would sit half in the ground), 2 cm further
-- off the surface, and let go with the least release, straight off that surface. It is not given the speed of the
-- thrown sphere any more: that made it hop up to 2.5 m further, a second landing after the one the player saw.
-- On a floor it settles on the spot. Off a wall or a ceiling it ends in the air, as the thrown one did, and falls
-- straight down by the game's own physics: the ground under it is not looked for (no trace of the world has been
-- run from this mod, and one that goes wrong takes the server down).
-- A dropped sphere exists one game tick after it is asked for (measured, 2026-12-03): what is seen between the
-- thrown sphere and the dropped one is the wait below, and the network.
--
-- The wait (`waitMs`, 100 ms; it was 300 until 2026-12-12, PK: "appear faster on the ground"). It is the only
-- time the mod adds: the timer runs its call on the game thread at the first tick after the wait, and nothing else
-- stands between the last bounce and the drop. It cannot be nothing: a drop must not be made in the middle of the
-- collision, and the capture rule below needs the capture to be known here first. That is reasoned, not measured:
-- the throw and the capture both come from the thrower's game with the same network delay, so the capture is
-- known here about when the server's own copy passes the Pal, and its last bounce comes later; 100 ms are left
-- for an uneven network and for a sphere that catches at its very last touch. If "not put down: a capture started
-- during its flight" stops showing at captures and spheres come back next to a caught Pal, the wait is too short.
-- A rolling sphere keeps its 0.6 s: there the wait covers the thrower's own copy still rolling.
--
-- Which sphere it was: on a dedicated server the thrown sphere does not carry its item name ('None'). The weapon
-- that threw it is its owner while it flies, and knows; so the kind is read at the bounces before the last,
-- while the sphere still exists, and kept.
--
-- A capture is decided by the game of the player who threw: his sphere can catch a Pal while the server's own copy
-- of the same throw misses and bounces out. Seen on PK's server over a week (2026-12-03 to 2026-12-10): that
-- happens at almost every capture, 24 times for 12 real misses. So a capture that started during the flight of a
-- sphere (the game makes a capture body on every machine when one starts) holds that sphere back.
-- One capture uses up one sphere, so it holds back one sphere only: a second sphere thrown at a Pal that is
-- already being caught is a miss like any other and comes back (PK, 2026-12-10, after two pairs of spheres held
-- back one and two seconds apart). Which of two spheres is the capture's own cannot be told from here, so the
-- first to end is held; the count stays right either way. A capture whose own sphere ended on the Pal, on the
-- server too, still holds back the next miss of that moment: one sphere may then stay lost that could have come
-- back; never the other way round.
--
-- Rolling (`roll`, off unless asked for; PK tried it on 2026-12-03 and went back: with the game's homing a sphere
-- that keeps rolling finds Pals by itself, "like a aimbot"): the bounce limit of the game is written so high that it is never
-- reached, on the server and in the player's game, so the sphere bounces, rolls and slides until it stops by
-- itself. Once it is slow on the ground (under `restSpeed` at two looks in a row, having touched the ground in
-- between), or has rolled for `rollSeconds`, the server puts it down as the dropped sphere, where it is and going
-- the way it went, and removes its flying copy; the player's game removes its own copy a moment later, the time
-- for the server's sphere to arrive. (PK, 2026-12-03, of a first version that waited for a dead stop: "it slide a
-- bit for too long".) A player's game without the mod still ends its sphere after three
-- bounces: for that player the sphere vanishes early and comes back where the server's copy stopped.
--
-- What rolling must not open (review of 2026-12-03): the copy in the thrower's game is the one that catches, and it
-- lives on after the server's copy has stopped. So the server waits a moment before it puts the sphere down, and
-- the player's game, as soon as its own copy is slow, takes away its power to start a capture (the game's own
-- flag IsLocalControlled: a copy without it only removes itself on a Pal) before it removes it. What stays open:
-- a copy in the thrower's game that keeps rolling more than about half a second longer than the server's can
-- still catch a Pal after the sphere came back; and a player's game with `roll` on a server that has it off rolls
-- on alone. Before this is given to other people the server has to tell the players' games its own setting.
--
-- Lost as before, or as a price of all this: a sphere that never touches anything (thrown into the void); a
-- sphere whose copy on the server touched a Pal that the thrower's own copy missed (the server's copy removes
-- itself there, and nothing says where the sphere would have ended).
return function(E)
    local valid, log = E.valid, E.log
    local cfg = E.settings.spheres
    local HOOK = "/Script/Pal.PalBullet:OnBlock"
    local BALL = "/Game/Pal/Blueprint/Weapon/Bullet/NewPalSPhere/BP_ThrowCaptureObjectBase.BP_ThrowCaptureObjectBase_C"
    local BODY = "/Script/Pal.PalSphereBodyBase" -- the capture body: what the game makes where a capture starts
    local INCIDENT = "/Script/Pal.PalIncidentBase"
    local ITEMS = "/Game/Pal/DataAsset/Item/DA_StaticItemDataAsset.DA_StaticItemDataAsset"
    local UTILITY = "/Script/Pal.Default__PalUtility"
    local KISMET = "/Script/Engine.Default__KismetSystemLibrary"
    local PREFIX = "PalSphere" -- every sphere item is named PalSphere or PalSphere_<kind>
    local LIFT = 2             -- cm off the surface it hit, added to the 12 cm its centre already has: as a rolling sphere is put down
    local NUDGE = 0.2          -- the release of a sphere that stays where it ended, off the surface: about 8 cm, as a rolling sphere lying still
    local SEARCH_EVERY = 15    -- seconds between two searches of the world (each walks the whole object array)
    local SEARCH_MAX = 240     -- with no world for a while (a title screen), the searches are spaced out up to this
    local LIFE_MAX = 20        -- seconds a thrown sphere can fly (the game deletes it then)
    local LIFE_END = 17        -- a rolling sphere still alive this long after its throw is put down where it is
    local SAME_BALL = 2        -- seconds during which the same thrown sphere is not answered twice
    local MAX_ERRORS = 5       -- after this many errors the change turns itself off for this run
    local ROLL_LIMIT = 1000000 -- bounces: never reached, so only stopping ends a rolling sphere
    local REST_MS = 250        -- a rolling sphere is looked at this often once it has touched the ground
    local STILL = 5            -- cm/s; under this a sphere lies still, whether or not it was seen touching the ground
    local ROLL_WAIT = 500      -- with roll, on top of waitMs: between the sphere being slow and the sphere on the ground (0.6 s in all)
    local GHOST_MS = 700       -- in the player's game, its own sphere stays this long once it is slow: the server's one arrives meanwhile
    local RELEASE = 100        -- cm/s of the sphere for one unit of the drop's release (measured: about 40 cm of travel per unit)
    local RELEASE_MAX = 6      -- the dropped sphere is never thrown further than about 2.5 m
    local F = { dropped = 0, refused = 0, spent = 0, beside = 0, captures = 0, rested = 0, server = false, rolling = false,
        hooked = false, watching = false, off = false }
    local now = E.now or os.time
    local system, searchedAt, wait, empty, authority, ballClass, incidentClass, items, limit = nil, nil, SEARCH_EVERY, 0
    local recent, told, errors, captures = {}, {}, 0, {}
    local kinds = {} -- per flying sphere (its address): the item name read while it existed, and when
    local watch = {} -- per rolling sphere (its address): the sphere, when it was first seen, where it was at the last look
    local epoch = 0  -- one more at each new map: an answer that waited through a map change is thrown away
    local gameLimit  -- the game's own bounce limit, read before `roll` writes over it
    local classSearchedAt -- when the class of a thrown sphere was last looked up without being found

    local function find(path)
        local ok, o = pcall(StaticFindObject, path)
        return ok and valid(o) and o or nil
    end
    -- A map hands out a parameter wrapper: its value is behind :get().
    local function value(v)
        local ok, inner = pcall(function() return v:get() end)
        if ok then return inner end
        return v
    end
    local function once(key, line)
        if told[key] then return end
        told[key] = true
        log(line)
    end

    -- The incident system of the world: the object the game's drop call works from. Kept, checked before each
    -- use, searched for at most every 15 s (a search costs about 27 ms of the server's game thread), and less and
    -- less often while there is no world at all.
    local function world()
        if system ~= nil and valid(system) then return system end
        system = nil
        local t = now()
        if searchedAt and t - searchedAt < wait then return nil end
        searchedAt = t
        local ok, list = pcall(FindAllOf, "PalIncidentSystem")
        if ok and type(list) == "table" then
            for _, o in ipairs(list) do
                if valid(o) and not o:GetFullName():find("Default__", 1, true) then system = o break end
            end
        end
        if system then
            wait, empty = SEARCH_EVERY, 0
        else
            empty = empty + 1
            if empty > 3 then wait = math.min(wait * 2, SEARCH_MAX) end
        end
        return system
    end

    -- How many bounces end a sphere: the same number the game's own Blueprint computes. With `roll` the game's
    -- number is first replaced by one that is never reached; the game's own is kept to be said in the log.
    local function bounces(ctx)
        if limit then return limit end
        local utility = find(UTILITY)
        if not utility then return nil end
        local setting = utility:GetGameSetting(ctx)
        if not valid(setting) then return nil end
        local max = setting.CaptureBallBoundCountMax
        if math.type(max) ~= "integer" or max < 0 or max > ROLL_LIMIT then
            once("limit", "Spheres: the game's bounce limit reads " .. tostring(max) .. "; missed spheres are left alone")
            F.off = true
            return nil
        end
        if cfg.roll and (F.server or F.rolling) then
            if max ~= ROLL_LIMIT - 1 then
                gameLimit = gameLimit or max + 1
                setting.CaptureBallBoundCountMax = ROLL_LIMIT - 1
                if setting.CaptureBallBoundCountMax ~= ROLL_LIMIT - 1 then
                    once("roll kept", "Spheres: the bounce limit did not keep the value; thrown spheres end after " .. (max + 1) .. " bounces as in the game")
                    limit = max + 1
                    return limit
                end
            end
            once("roll", string.format("Spheres: a thrown sphere now rolls until it stops (the game ends it after %s bounces)%s", tostring(gameLimit or "?"),
                F.server and "; a player's game needs the mod with the same setting to see it roll" or "; the server puts the sphere down where it stops"))
            limit = ROLL_LIMIT
            return limit
        end
        limit = max + 1
        return limit
    end

    -- The game's own bounce limit back, when this machine stops looking after rolling spheres: a new map (the
    -- limit outlives the world, and for a while nothing watches the spheres of the next one), or the change
    -- turning itself off. A limit left out of reach would let every copy roll on until the game deletes it.
    local function restore()
        pcall(function()
            if not gameLimit then return end
            local utility = find(UTILITY)
            if not (utility and system ~= nil and valid(system)) then return end
            local setting = utility:GetGameSetting(system)
            if valid(setting) and setting.CaptureBallBoundCountMax == ROLL_LIMIT - 1 then
                setting.CaptureBallBoundCountMax = gameLimit - 1
            end
        end)
        limit = nil
    end

    -- The item must be a sphere the game knows: a launcher, a grenade or an unknown name is never dropped.
    local function sphere(id)
        if type(id) ~= "string" or id:sub(1, #PREFIX) ~= PREFIX then return false end
        local rest = id:sub(#PREFIX + 1)
        if rest ~= "" and rest:sub(1, 1) ~= "_" then return false end
        if items == nil or not valid(items) then items = find(ITEMS) end
        if not items then return false end
        local ok, found = pcall(function() return value(items.StaticItemDataMap:Find(FName(id))) end)
        return ok and valid(found) and found.ID:ToString() == id
    end

    local function className(o)
        local ok, name = pcall(function() return o:GetClass():GetFName():ToString() end)
        return ok and type(name) == "string" and name or nil
    end
    -- "BP_PalSphere_ThrowObject_Mega_C" and "BP_PalSphere_Mega_C" name the Mega sphere; "..._Ancient1_C" the item
    -- PalSphere_Ancient_1. Only a name the item list knows is taken.
    local function fromClass(name)
        if not name then return nil end
        local rest = name:match("^BP_PalSphere_ThrowObject(.-)_C$") or name:match("^BP_PalSphere(.-)_C$")
        if not rest then return nil end
        if rest == "" then return sphere(PREFIX) and PREFIX or nil end
        local as = PREFIX .. rest
        if sphere(as) then return as end
        local spaced = as:gsub("(%a)(%d+)$", "%1_%2")
        if spaced ~= as and sphere(spaced) then return spaced end
        return nil
    end
    -- The item name of a thrown sphere and where it was read, or nil and everything that was tried.
    local function kind(ball)
        local tried = {}
        local function try(source, read)
            local ok, v = pcall(read)
            local id = ok and v ~= nil and tostring(v) or nil
            tried[#tried + 1] = source .. " '" .. tostring(ok and id or "?") .. "'"
            if id and sphere(id) then return id end
        end
        local id = try("the sphere", function() return ball.OwnerStaticItemId:ToString() end)
        if id then return id, "the sphere" end
        local okw, weapon = pcall(function() return ball:GetOwner() end)
        if okw and weapon ~= nil and valid(weapon) then
            for _, c in ipairs({
                { "the weapon's item", function() return weapon.ownItemID.StaticId:ToString() end },
                { "the weapon's bullet", function() return weapon.BulletItemName:ToString() end },
                { "the weapon's last bullet", function() return weapon.LastReloadedBulletItemId:ToString() end },
            }) do
                id = try(c[1], c[2])
                if id then return id, c[1] end
            end
            local name = className(weapon)
            tried[#tried + 1] = "the weapon's class '" .. tostring(name) .. "'"
            id = fromClass(name)
            if id then return id, "the weapon's class" end
        else
            tried[#tried + 1] = "no weapon"
        end
        local name = className(ball)
        tried[#tried + 1] = "the sphere's class '" .. tostring(name) .. "'"
        id = fromClass(name)
        if id then return id, "the sphere's class" end
        return nil, table.concat(tried, ", ")
    end

    -- One sphere on the ground, through the game's own drop, with the release it is given. The incident object
    -- is made for this one call and left to the game: nothing of ours holds an object the engine may free.
    local function drop(id, x, y, z, dx, dy, dz, note, tell)
        local ctx = world()
        if not ctx then
            F.refused = F.refused + 1
            once("no world", "Spheres: a missed sphere could not be put down, the world was not found")
            return false
        end
        if not sphere(id) then
            F.refused = F.refused + 1
            once("item " .. tostring(id), "Spheres: a missed throw of '" .. tostring(id) .. "' is left alone: not a sphere the game's item list knows")
            return false
        end
        if incidentClass == nil or not valid(incidentClass) then incidentClass = find(INCIDENT) end
        if not incidentClass then
            F.refused = F.refused + 1
            once("no class", "Spheres: this game version has no PalIncidentBase; missed spheres are left alone")
            F.off = true
            restore()
            return false
        end
        local incident = StaticConstructObject(incidentClass, ctx)
        if not valid(incident) then error("the drop object could not be made") end
        -- The game's DropItem works from OccuredObject: left empty, it crashed a copy of the server (2026-12-02).
        incident.OccuredObject = ctx
        if not valid(incident.OccuredObject) then error("the drop object did not take the world") end
        incident:DropItem(FName(id), 1, { X = x + 0.0, Y = y + 0.0, Z = z + 0.0 }, { X = dx + 0.0, Y = dy + 0.0, Z = dz + 0.0 })
        F.dropped = F.dropped + 1
        if tell or F.dropped <= 10 or F.dropped % 25 == 0 then
            log(string.format("Spheres: a missed %s was put on the ground at (%.0f, %.0f, %.0f); %d so far%s", id, x, y, z, F.dropped, note or ""))
        end
        return true
    end

    -- The captures of the last minute, oldest first: when each started and whether it already holds a sphere
    -- back. Never an object.
    local function recentCaptures(t)
        if #captures == 0 then return captures end
        local keep = {}
        for _, c in ipairs(captures) do
            if t - c.at <= 60 and c.at <= t then keep[#keep + 1] = c end
        end
        captures = keep
        return captures
    end

    -- Put the sphere down, unless a capture that started since it was thrown has no sphere to its name yet:
    -- one capture, one sphere held back.
    local function settle(id, x, y, z, since, born, dx, dy, dz, note)
        -- the world changed, or the change went off, while the sphere waited: its place means nothing any more
        if born ~= epoch or not F.server or F.off then return false end
        local taken = false
        -- Oldest first, and it has to stay so: a sphere that flew long takes the oldest free capture and leaves
        -- the newer ones to the spheres whose flight only reaches those. Newest first, two captures by two players
        -- could give one of them the Pal and the sphere.
        for _, c in ipairs(recentCaptures(now())) do
            if c.at >= since then
                if not c.held then
                    c.held = true
                    F.spent = F.spent + 1
                    if F.spent <= 5 or F.spent % 25 == 0 then
                        log(string.format("Spheres: a %s that bounced out is not put down: a capture started during its flight; %d so far", id, F.spent))
                    end
                    return false
                end
                taken = true
            end
        end
        if taken then
            -- Thrown at a Pal that was already being caught: the capture has its sphere, this one is a miss.
            -- Told with its own count, the first five times and then every 25th: the ordinary lines thin out
            -- after ten, and this is the line that shows the rule at work.
            local nth = F.beside + 1
            note = (note or "") .. string.format(" (a capture of that moment already holds another sphere back; %d such so far)", nth)
            local put = drop(id, x, y, z, dx, dy, dz, note, nth <= 5 or nth % 25 == 0)
            if put then F.beside = nth end
            return put
        end
        return drop(id, x, y, z, dx, dy, dz, note)
    end

    local function failed(err)
        errors = errors + 1
        log("ERROR Spheres: " .. tostring(err))
        if errors >= MAX_ERRORS and not F.off then
            F.off = true
            restore()
            log("Spheres: " .. MAX_ERRORS .. " errors; the change is off until the next start")
        end
    end

    -- The sphere of this throw has ended at a place: which kind it was, once per sphere, and the answer.
    -- `ball` may be destroyed already (its last bounce) or still there (it stopped rolling).
    local function answer(ball, key, t, x, y, z, dx, dy, dz, delay, note, ended)
        local known = kinds[key]
        kinds[key] = nil
        local id, source
        if known and t - known.at <= LIFE_MAX + 2 and t >= known.at then id, source = known.id, known.source end
        if not id then id, source = kind(ball) end -- never seen flying: what is left of it is asked
        if not id then
            F.refused = F.refused + 1
            once("kind " .. tostring(source), "Spheres: a sphere that bounced out is left alone, its kind could not be read: " .. tostring(source))
            return
        end
        once("source " .. source, "Spheres: the kind of a thrown sphere is read from " .. source .. " (first: " .. id .. ")")
        local life = ball.LifeTimer -- seconds since it was thrown
        if type(life) ~= "number" or life ~= life or life < 0 or life > LIFE_MAX then life = LIFE_MAX end
        -- The same sphere is answered once. A sphere the game has destroyed (`ended`) keeps the life timer it
        -- died with, so a second call for it carries the same number, while another sphere that the engine put at
        -- the same address a moment later carries its own: the two are told apart, and the second one is not lost.
        local same = ended and (key .. " " .. tostring(life)) or key
        for k, at in pairs(recent) do
            if t - at > SAME_BALL or t < at then recent[k] = nil end
        end
        if recent[same] then return end
        recent[same] = t
        local since, born = t - math.ceil(life) - 1, epoch
        local function go()
            local good, why = pcall(settle, id, x, y, z, since, born, dx, dy, dz, note)
            if not good then failed(why) end
        end
        if delay then E.later(delay, go) else go() end
    end

    -- Is this still the flying sphere it was? Asked of the object the engine has at that address now. A sphere
    -- the game has destroyed still answers IsValid, and IsActorBeingDestroyed says false (seen on a copy of the
    -- server, 2026-12-03); what gives it away is its place, which reads exactly (0, 0, 0), and its life timer,
    -- which no longer runs (a sphere at rest keeps counting). Returns its place too.
    local function alive(ball)
        local class = ballClass
        if not (class ~= nil and valid(class) and ball ~= nil and valid(ball) and ball:IsA(class)) then return false end
        local p = ball:K2_GetActorLocation()
        if p.X == 0 and p.Y == 0 and p.Z == 0 then return false end
        return true, p
    end

    -- A rolling sphere, looked at four times a second from its first touch of the ground until it is slow on the
    -- ground: slow at two looks in a row, having touched the ground in between (or lying still). Slow once is not
    -- enough, and slow in the air is not either: the top of a bounce is slow too. A sphere that keeps rolling (a
    -- slope) is put down after `rollSeconds` all the same.
    local check
    local function look(key)
        local w = watch[key]
        if not w then return end
        if w.born ~= epoch or F.off or not (F.server or F.rolling) then watch[key] = nil return end
        local ball, t = w.ball, now()
        local there, p = alive(ball)
        local life = there and ball.LifeTimer
        -- gone: it caught a Pal, or the game ended it some other way
        if not there or t - w.at > LIFE_MAX + 2 or (w.life ~= nil and life == w.life) then watch[key] = nil return end
        local v = ball.ProjectileMovement.Velocity
        local speed2 = v.X * v.X + v.Y * v.Y + v.Z * v.Z
        local slow = speed2 <= cfg.restSpeed * cfg.restSpeed
        local grounded = w.touched == true or speed2 <= STILL * STILL
        local stopped = slow and w.slow == true and grounded
        local known = type(life) == "number"
        if known and w.life0 == nil then w.life0 = life end
        local rolled = known and life - w.life0 or 0 -- seconds since it was first looked at
        local dying = known and (rolled >= cfg.rollSeconds or life >= LIFE_END) -- long enough, or the game is about to delete it
        if not (stopped or dying) then
            w.slow, w.touched, w.life = slow, false, life
            E.later(REST_MS, function() check(key) end)
            return
        end
        watch[key] = nil
        -- The game is catching a Pal with this very sphere (a slow roll into a sleeping Pal, in a hosted game): it
        -- is the game's to finish. Removing it now would cut the capture short.
        local okt, target = pcall(function() return ball.TargetPal end)
        if okt and target ~= nil and valid(target) then return end
        if F.server then
            F.rested = F.rested + 1
            -- put down where it is, released the way it still goes (nothing sideways for a sphere that lies still)
            local dx, dy = v.X / RELEASE, v.Y / RELEASE
            local size = math.sqrt(dx * dx + dy * dy)
            if size ~= size or size == math.huge then dx, dy = 0, 0
            elseif size > RELEASE_MAX then dx, dy = dx * RELEASE_MAX / size, dy * RELEASE_MAX / size end
            -- The copy in the thrower's game is the one that catches, and it is slow a moment later than this
            -- one: the sphere is put down after a wait, unless a capture has started by then.
            answer(ball, key, t, p.X, p.Y, p.Z + 2, dx, dy, 0.2, cfg.waitMs + ROLL_WAIT, string.format(" (it rolled %.1f s)", rolled))
            if alive(ball) then ball:K2_DestroyActor() end -- the server's flying copy has done its part
        else
            -- The player's own copy is the one that can catch a Pal. From now on the server may give the sphere
            -- back, so this copy must not catch any more: without the game's flag IsLocalControlled a copy that
            -- touches a Pal only removes itself. If the flag cannot be taken away, the copy is removed at once.
            local disarmed = pcall(function() ball.IsLocalControlled = false end)
            if disarmed then
                local okr, still = pcall(function() return ball.IsLocalControlled end)
                disarmed = okr and still == false
            end
            if not disarmed then
                once("disarm", "Spheres: a slow sphere cannot be kept from catching in this game version; it is removed at once instead of a moment later")
                if alive(ball) then ball:K2_DestroyActor() end
                return
            end
            -- it stays a moment more, the time for the server's sphere to take its place
            E.later(GHOST_MS, function()
                local ok, err = pcall(function()
                    if w.born == epoch and alive(ball) then ball:K2_DestroyActor() end
                end)
                if not ok then failed(err) end
            end)
        end
    end
    check = function(key)
        local ok, err = pcall(look, key)
        if not ok then watch[key] = nil failed(err) end
    end

    -- Every bullet that hits the world passes here: the first lines must stay cheap, and nothing is searched here.
    local function onBlock(context, _, _, _, _, hit)
        if not (F.server or F.rolling) or F.off then return end
        local ok, err = pcall(function()
            local class = ballClass
            if class == nil or not valid(class) then return end
            local ball = context:get()
            if not ball:IsA(class) then return end
            local ctx = world()
            if not ctx then return end
            local max = bounces(ctx)
            if not max then return end
            local key, t = tostring(ball:GetAddress()), now()
            local count = ball.BoundCount
            if count < max then
                -- still flying: its weapon is still its owner. On the server, what it is called is read now and kept.
                -- A sphere that slides touches the ground many times a second: its kind is read at its first bounce,
                -- and again only as long as it is not known.
                local known = kinds[key]
                if F.server and (count <= 1 or not known or not known.id or t - known.at > LIFE_MAX + 2 or t < known.at) then
                    for k, old in pairs(kinds) do
                        if t - old.at > LIFE_MAX + 2 or t < old.at then kinds[k] = nil end
                    end
                    local id, source = kind(ball)
                    kinds[key] = { id = id, source = source, at = t }
                    if not told["first"] then
                        -- once per start: proof that this machine sees the bounces of a thrown sphere, and what it reads of it
                        once("first", string.format("Spheres: first thrown sphere seen: bounce %s of %s, %s", tostring(count),
                            max >= ROLL_LIMIT and "any number" or tostring(max),
                            id and ("a " .. id .. ", read from " .. source) or ("kind not found (" .. tostring(source) .. ")")))
                    end
                end
                -- rolling: from its first touch of the ground it is looked at until it stops
                if max >= ROLL_LIMIT then
                    local w = watch[key]
                    if not w or t - w.at > LIFE_MAX + 2 or t < w.at then
                        watch[key] = { ball = ball, at = t, born = epoch, touched = true }
                        E.later(REST_MS, function() check(key) end)
                    else
                        w.touched = true -- on the ground since the last look
                    end
                end
                return
            end
            if not F.server then return end -- a player's game: the game itself has just removed that sphere
            -- The sphere is destroyed by now: its own position reads (0, 0, 0). The hit still has the place where
            -- the sphere was (Location: its centre, not the point of the surface) and the surface. The dropped
            -- sphere is put there and let go with the least release, off the surface: it stays where the thrown one
            -- ended, whatever speed that one arrived with.
            local h = hit:get()
            local where = h.Location
            local nx, ny, nz = 0, 0, 1 -- away from the surface; a floor when the hit does not say
            local okn, n = pcall(function() return h.Normal end)
            if okn and n ~= nil and type(n.X) == "number" and type(n.Y) == "number" and type(n.Z) == "number" then
                local size = math.sqrt(n.X * n.X + n.Y * n.Y + n.Z * n.Z)
                if size == size and size > 0.5 and size < 1.5 then nx, ny, nz = n.X / size, n.Y / size, n.Z / size end
            end
            local dx, dy, dz = nx * NUDGE, ny * NUDGE, nz * NUDGE
            -- Nothing is made in the middle of a collision, and a capture decided in the thrower's game needs a
            -- moment to reach this machine: the answer waits, as little as that takes (the header says why).
            answer(ball, key, t, where.X + nx * LIFT, where.Y + ny * LIFT, where.Z + nz * LIFT, dx, dy, dz, cfg.waitMs,
                string.format(" (where it ended, on a surface facing %.1f, %.1f, %.1f)", nx, ny, nz), true)
        end)
        if not ok then failed(err) end
    end

    -- A capture started somewhere: the game made a capture body on this machine. Only the time is kept, and
    -- nothing of the object is read.
    local function onBody()
        if not F.server then return end
        captures[#captures + 1] = { at = now(), held = false }
        F.captures = F.captures + 1
    end

    -- Looked at every 2 s: cheap while the world is known. Says once whether this machine decides, and listens
    -- to the bullets only where there is something to do: on the server, and in a player's game when spheres roll.
    function F.tick()
        if F.off then return end
        local ctx = world()
        if not ctx then return end
        if authority == nil then
            local kismet = find(KISMET)
            if not kismet then return end
            authority = kismet:IsServer(ctx) == true
            F.server = authority
            F.rolling = not authority and cfg.roll == true
            if not authority and not F.rolling then
                once("client", "Spheres: this is a client of a server; missed spheres are put down by the server and nothing is done here")
            end
        end
        if not (F.server or F.rolling) then return end
        if not F.hooked then
            local ok, err = pcall(RegisterHook, HOOK, onBlock)
            if not ok then failed("the bullets cannot be listened to: " .. tostring(err)) return end
            F.hooked = true
        end
        if F.server and not told["listening"] then
            once("listening", "Spheres: a missed Pal Sphere now stays on the ground where it stops (listening to thrown spheres)")
            if not F.watching then
                local seen, why = pcall(NotifyOnNewObject, BODY, onBody)
                F.watching = seen
                if not seen then
                    log("Spheres: captures cannot be seen with this loader (" .. tostring(why) .. "): a sphere that bounces out is put down even when the thrower's game started a capture")
                end
            end
        end
        -- The class of a thrown sphere, looked up here and never in the hook: a search by path is slow.
        if ballClass == nil or not valid(ballClass) then
            local t = now()
            -- Where spheres are given back the look-up is made at every tick: it costs 1 to 2 ms there, and a sphere
            -- missed while the class is not known would be lost. In a player's game it costs about 27 ms: every 15 s.
            if F.server or not classSearchedAt or t - classSearchedAt >= SEARCH_EVERY or t < classSearchedAt then
                ballClass = find(BALL)
                classSearchedAt = not ballClass and t or nil
                if not ballClass and F.server then once("no ball class", "Spheres: the game has not loaded the thrown sphere yet; a sphere missed before it has is not given back") end
            end
        end
        -- With `roll` the game's limit is written as soon as the world is known, not at the first throw.
        if cfg.roll and limit == nil then bounces(ctx) end
        local t = now()
        recentCaptures(t)
        for k, w in pairs(watch) do
            if t - w.at > LIFE_MAX + 5 or t < w.at then watch[k] = nil end
        end
        if F.captures > 0 then once("capture", "Spheres: first capture seen on this machine: captures decided in a player's game do reach it") end
    end

    -- A new map: every object of the old world is forgotten, and the question "does this machine decide" is asked again.
    -- The world is not searched again before 15 s: the old one may still be found while the game takes it down.
    function F.forget()
        restore() -- while the world that is left is still there
        system, searchedAt, wait, empty, authority, limit = nil, now(), SEARCH_EVERY, 0, nil, nil
        -- a class or the item list may be unloaded with the old map: they are looked up again in the next one
        ballClass, items, incidentClass, classSearchedAt = nil, nil, nil, nil
        F.server, F.rolling = false, false
        epoch = epoch + 1
        recent, captures, kinds, watch = {}, {}, {}, {}
        told["client"], told["listening"], told["roll"] = nil, nil, nil
    end

    function F.start()
        if not cfg.enabled then return false end
        if E.onMapLoad then E.onMapLoad(F.forget) end
        E.every(2000, F.tick)
        return true
    end

    return F
end
