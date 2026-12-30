-- Return a missed sphere on the host after the final OnBlock bounce. A
-- dedicated server can see an empty item name on the projectile, so read its
-- weapon before the last bounce destroys it. Drop just beyond the hit centre
-- with minimal velocity to avoid embedding the item or making it bounce again.
--
-- A throw can hit on the client while the server sees a miss. Delay the drop
-- until collision handling finishes and capture notifications can arrive.
-- One capture suppresses one overlapping throw. The server cannot identify
-- the exact projectile, so suppress the first to finish. This can lose a miss
-- during a simultaneous capture but avoids duplicating spheres.
-- A throw with no final bounce has no safe drop location.
local Palished = require("palished")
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
    local LIFT = 2             -- cm above the hit centre
    local NUDGE = 0.2          -- minimum release away from the surface
    local SEARCH_EVERY = 15    -- seconds between two searches of the world (each walks the whole object array)
    local SEARCH_MAX = 240     -- with no world for a while (a title screen), the searches are spaced out up to this
    local LIFE_MAX = 20        -- seconds a thrown sphere can fly (the game deletes it then)
    local SAME_BALL = 2        -- seconds during which the same thrown sphere is not answered twice
    local MAX_ERRORS = 5       -- after this many errors the change turns itself off for this run
    local F = { dropped = 0, refused = 0, spent = 0, beside = 0, captures = 0, server = false,
        hooked = false, watching = false, off = false }
    local now = E.now or os.time
    local system, searchedAt, wait, empty, authority, ballClass, incidentClass, items, limit = nil, nil, SEARCH_EVERY, 0
    local recent, told, errors, captures = {}, {}, 0, {}
    local kinds = {} -- per flying sphere (its address): the item name read while it existed, and when
    local epoch = 0  -- one more at each new map: an answer that waited through a map change is thrown away

    local find, value = Palished.find, Palished.value -- a map hands out a parameter wrapper: its value is behind :get()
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

    -- Read the game's bounce limit. Never change it or take over a rolling sphere.
    local function bounces(ctx)
        if limit then return limit end
        local utility = find(UTILITY)
        if not utility then return nil end
        local setting = utility:GetGameSetting(ctx)
        if not valid(setting) then return nil end
        local max = setting.CaptureBallBoundCountMax
        if math.type(max) ~= "integer" or max < 0 or max >= 999999 then
            once("limit", "Spheres: the game's bounce limit reads " .. tostring(max) .. "; missed spheres are left alone")
            F.off = true
            return nil
        end
        limit = max + 1
        return limit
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
            return false
        end
        local incident = StaticConstructObject(incidentClass, ctx)
        if not valid(incident) then error("the drop object could not be made") end
        -- DropItem dereferences OccuredObject. A missing world here can crash the server.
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
            log("Spheres: " .. MAX_ERRORS .. " errors; the change is off until the next start")
        end
    end

    -- The sphere of this throw has ended at a place: which kind it was, once per sphere, and the answer.
    local function answer(ball, key, t, x, y, z, dx, dy, dz, note)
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
        -- The same sphere is answered once. A sphere the game has destroyed keeps the life timer it
        -- died with, so a second call for it carries the same number, while another sphere that the engine put at
        -- the same address a moment later carries its own: the two are told apart, and the second one is not lost.
        local same = key .. " " .. tostring(life)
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
        E.later(cfg.waitMs, go)
    end

    -- Every bullet that hits the world passes here: the first lines must stay cheap, and nothing is searched here.
    local function onBlock(context, _, _, _, _, hit)
        if not F.server or F.off then return end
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
                if count <= 1 or not known or not known.id or t - known.at > LIFE_MAX + 2 or t < known.at then
                    for k, old in pairs(kinds) do
                        if t - old.at > LIFE_MAX + 2 or t < old.at then kinds[k] = nil end
                    end
                    local id, source = kind(ball)
                    kinds[key] = { id = id, source = source, at = t }
                    if not told["first"] then
                        -- once per start: proof that this machine sees the bounces of a thrown sphere, and what it reads of it
                        once("first", string.format("Spheres: first thrown sphere seen: bounce %s of %s, %s", tostring(count),
                            tostring(max),
                            id and ("a " .. id .. ", read from " .. source) or ("kind not found (" .. tostring(source) .. ")")))
                    end
                end
                return
            end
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
            answer(ball, key, t, where.X + nx * LIFT, where.Y + ny * LIFT, where.Z + nz * LIFT, dx, dy, dz,
                string.format(" (where it ended, on a surface facing %.1f, %.1f, %.1f)", nx, ny, nz))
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

    -- Only the host needs to listen for bullets and captures.
    function F.tick()
        if F.off then return end
        local ctx = world()
        if not ctx then return end
        if authority == nil then
            local kismet = find(KISMET)
            if not kismet then return end
            authority = kismet:IsServer(ctx) == true
            F.server = authority
            if not authority then
                once("client", "Spheres: this is a client of a server; missed spheres are put down by the server and nothing is done here")
            end
        end
        if not F.server then return end
        if not F.hooked then
            local ok, err = pcall(RegisterHook, HOOK, onBlock)
            if not ok then failed("the bullets cannot be listened to: " .. tostring(err)) return end
            F.hooked = true
        end
        if not told["listening"] then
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
        if not valid(ballClass) then
            ballClass = find(BALL)
            if not ballClass then once("no ball class", "Spheres: the game has not loaded the thrown sphere yet; a sphere missed before it has is not given back") end
        end
        local t = now()
        recentCaptures(t)
        if F.captures > 0 then once("capture", "Spheres: first capture seen on this machine: captures decided in a player's game do reach it") end
    end

    -- A new map: every object of the old world is forgotten, and the question "does this machine decide" is asked again.
    -- The world is not searched again before 15 s: the old one may still be found while the game takes it down.
    function F.forget()
        system, searchedAt, wait, empty, authority, limit = nil, now(), SEARCH_EVERY, 0, nil, nil
        -- a class or the item list may be unloaded with the old map: they are looked up again in the next one
        ballClass, items, incidentClass = nil, nil, nil
        F.server = false
        epoch = epoch + 1
        recent, captures, kinds = {}, {}, {}
        told["client"], told["listening"] = nil, nil
    end

    function F.start()
        if not cfg.enabled then return false end
        if E.onMapLoad then E.onMapLoad(F.forget) end
        E.every(2000, F.tick)
        return true
    end

    return F
end
