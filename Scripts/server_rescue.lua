-- A stuck Pal is put back on the ground (brought over from Palatable, 2026-12-13; PK: "Port the Pal rescue"). A game bug
-- fixed, where the world is hosted only (the dedicated server, or the game of a solo or co-op host): in the game of a
-- player who joins a server this stays idle. Nothing is created, no save is edited, a player needs nothing.
-- Seen by Palatable on a copy of a 1.0.5 dedicated server (2026-11-28): at a restart every Pal of a base appears in the
-- same instant at the Palbox spawn point; the engine pushes some of them through the floor, where they stay. Each look,
-- every base Pal with a body in the world is checked; one that has not moved for a while is set right when it is:
--  * trapped: walking somewhere, off the walkable ground and BELOW it (under a floor, under the map): put down on the
--    walkable ground at its Palbox, outside the column of the spawn point;
--  * piled: idle in that column, where every Pal of the base appears at once: put down a few metres aside;
--  * misplaced: in that column and not standing on the ground (it started working where it appeared, in the air or under
--    the floor): set on the ground where it is;
--  * stranded: anywhere in the base, off the walkable ground and not walking, with the floor above its feet or nowhere
--    near: set on that floor where it is, or at the Palbox when it is under the map;
--  * remote: the game counts it as working at a station far away from it (it worked a furnace from under the Palbox
--    floor, 35 m from it): put beside that station.
-- A Pal standing ON something (a pile of logs, a fence) is left alone: set down, it climbs straight back (465 moves of
-- five big Pals in one night on PK's server, 2026-11-29). The game's own unstick gets the first try: `stuckSeconds`
-- still (the game takes about 20 s); a Pal under a floor or under the map waits only `buriedSeconds`, since nothing in
-- the game frees it. The same Pal is not moved again before `cooldownSeconds`; after `maxPerWindow` moves in
-- `windowSeconds` it is left alone for `restSeconds`, said once. Asleep, dead, in the spa, carried or thrown: never moved
-- (a sleeper away from its bed is server_beds.lua's).
-- The rule and its numbers are Palatable's (pal_fixes.lua and pal_rules.lua), run on PK's server since 2026-11-28.
-- Cost: FindAllOf walks every object (about 27 ms of the server's game thread on PK's world, measured 2026-11-29). The
-- bases are searched every minute and the work assignments every 30 s, never two searches in one look. While no base
-- is found, less and less often, as for the beds: a player's game that sees no base never searches more than that.
return function(E)
    local valid, log, cfg = E.valid, E.log, E.settings.rescue
    local now = E.now or os.time
    local BASE = "PalBaseCampModel"
    local NAV = "/Script/NavigationSystem.Default__NavigationSystemV1"
    local KISMET = "/Script/Engine.Default__KismetSystemLibrary"
    local ACTIVE = 2 -- EPalBaseCampWorkerDirectorState::Active
    local REFRESH = { [BASE] = 60, PalWorkAssign = 30 } -- seconds between two searches of each list
    local FIRST, EMPTY_MAX = 15, 600 -- seconds between two searches while no base is found: at first, at most
    local F = { rescued = 0, searches = 0 }
    local pals, cache, searched, baseWait, empty, authority, announced

    -- The rules, with no game object ------------------------------------------------------------------------------

    local function distance(a, b)
        return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2)
    end
    -- A walking action is one in which a Pal is going somewhere: standing still in it means it cannot get there.
    local WALKING = { "Approach", "ReturnToDefaultPosition", "SpawningForWorker" }
    local function isWalking(actionName)
        if type(actionName) ~= "string" then return false end
        for _, word in ipairs(WALKING) do
            if actionName:find(word, 1, true) then return true end
        end
        return false
    end
    -- A Pal whose AI is at a work place ("...Worker_Working"), even between two gestures of the work.
    local function isWorking(actionName)
        return type(actionName) == "string" and actionName:find("Working", 1, true) ~= nil
    end
    -- The action types (EPalActionType) in which a Pal does nothing a player can see: None, and the placeholder the game
    -- shows while a Pal walks or waits (WaitLoadingAction).
    local function isIdle(actionType) return actionType == 0 or actionType == 54 end
    -- Sleep and death (EPalActionType 1 and 3): never moved by the misplaced rule.
    local function isDown(actionType) return actionType == 1 or actionType == 3 end
    -- Action types in which a Pal may rightly be off the walkable ground and still: asleep, dead, in the spa, lifted,
    -- carried, thrown (1, 3, 39 IdleInSpa, 45 Liftup, 46 BeLiftup, 47 Throw, 48 BeThrown).
    local AWAY = { [1] = true, [3] = true, [39] = true, [45] = true, [46] = true, [47] = true, [48] = true }
    local function mayFloat(actionType) return actionType == nil or AWAY[actionType] == true end

    -- One look at one Pal. obs = { x, y, z, walking, onNavmesh, atSpawn, idle, working, misplaced, stranded, remote,
    -- buried, below }. Returns "rescue" (moved away: trapped, piled), "ground" (set on the ground where it is),
    -- "station" (put beside its station), "gave-up" the one time its moves run out, else nil. A gap between two looks
    -- longer than three sweeps (the server stalled, the clock was set) starts the stillness clock again.
    local function observe(time, key, obs)
        local p = pals[key]
        if not p then
            p = { rescues = {} }
            pals[key] = p
        end
        local gap = p.seen and time - p.seen
        p.seen = time
        if gap and (gap < 0 or gap > 3 * cfg.sweepSeconds) then p.anchor, p.since = nil, nil end
        -- trapped: walking, off the walkable ground, and BELOW it. obs.below = nil when it could not be told (no
        -- navigation system): then walking off the walkable ground is enough.
        local trapped = obs.walking and obs.onNavmesh == false and obs.below ~= false
        local piled = obs.atSpawn == true and obs.idle == true and obs.working ~= true
        local misplaced = obs.atSpawn == true and obs.misplaced == true
        local stranded = obs.stranded == true
        local remote = obs.remote == true
        if not (trapped or piled or misplaced or stranded or remote) then
            p.anchor, p.since = nil, nil
            return nil
        end
        if not p.anchor or distance(obs, p.anchor) > cfg.moveTolerance then
            p.anchor, p.since = { x = obs.x, y = obs.y, z = obs.z }, time
            return nil
        end
        if p.restUntil and time < p.restUntil then return nil end
        local need = obs.buried and math.min(cfg.buriedSeconds, cfg.stuckSeconds) or cfg.stuckSeconds
        if time - p.since < need then return nil end
        if p.lastRescue and time - p.lastRescue < cfg.cooldownSeconds then return nil end
        local kept = {}
        for _, t in ipairs(p.rescues) do
            if time - t < cfg.windowSeconds then kept[#kept + 1] = t end
        end
        p.rescues = kept
        if #kept >= cfg.maxPerWindow then
            p.restUntil = time + cfg.restSeconds
            p.rescues, p.anchor, p.since = {}, nil, nil
            return "gave-up"
        end
        kept[#kept + 1] = time
        p.lastRescue = time
        p.anchor, p.since = nil, nil
        if remote then return "station" end
        return (trapped or piled) and "rescue" or "ground"
    end

    -- The game ------------------------------------------------------------------------------------------------------

    local function find(path)
        local ok, o = pcall(StaticFindObject, path)
        return ok and valid(o) and o or nil
    end
    -- Live instances of a class: valid, and never the class default object.
    local function live(class)
        local out = {}
        local ok, list = pcall(FindAllOf, class)
        if not ok or type(list) ~= "table" then return out end
        for _, o in ipairs(list) do
            if valid(o) and not o:GetFullName():find("Default__", 1, true) then out[#out + 1] = o end
        end
        return out
    end
    -- A kept list, searched again when it is old and no other list was searched in this look; each object checked
    -- with IsValid where it is used.
    local function cached(class, time)
        local c = cache[class]
        local every = class == BASE and baseWait or REFRESH[class]
        if (not c or time - c.at >= every or time < c.at) and not searched then
            searched = true
            F.searches = F.searches + 1
            c = { at = time, list = class == "PalWorkAssign" and (function()
                local ok, list = pcall(FindAllOf, class)
                return ok and type(list) == "table" and list or {}
            end)() or live(class) }
            cache[class] = c
            if class == BASE then
                if #c.list > 0 then
                    baseWait, empty = REFRESH[BASE], 0
                else
                    empty = empty + 1
                    baseWait = empty > 3 and math.min(baseWait * 2, EMPTY_MAX) or FIRST
                end
            end
        end
        local out = {}
        for _, o in ipairs(c and c.list or {}) do
            if valid(o) then out[#out + 1] = o end
        end
        return out
    end
    -- "BP_FlowerDinosaur_C /Game/...BP_FlowerDinosaur_C_2147416682" -> the kind and the instance key
    local function kindOf(actor)
        local full = actor:GetFullName()
        return (full:match("^BP_([%w_]-)_C ") or full:match("^(%S+)") or "?"), full
    end

    -- The workers of a base that have a body in the world: { actor, kind, key, id }.
    local function workers(model)
        local out = {}
        local director = model.WorkerDirector
        if not valid(director) or director.State ~= ACTIVE then return out, director end
        local container = director.CharacterContainer
        if not valid(container) then return out, director end
        local slots = container.SlotArray
        for i = 1, #slots do
            local slot = slots[i]
            if valid(slot) then
                local handle = slot.Handle
                if valid(handle) then
                    local actor = handle:TryGetIndividualActor()
                    if valid(actor) then
                        local kind, key = kindOf(actor)
                        local okId, id = pcall(function() return handle:GetIndividualID() end)
                        out[#out + 1] = { actor = actor, kind = kind, key = key, id = okId and id or nil }
                    end
                end
            end
        end
        return out, director
    end

    -- The name of what the Pal's AI is doing right now (or nil), and whether the Pal stands on the navmesh.
    local function aiAction(actor)
        local controller = actor:GetController()
        if not valid(controller) then return nil end
        local component = controller:GetAIActionComponent()
        if not valid(component) then return nil end
        local action = component:GetCurrentAction_BP()
        if not valid(action) then return nil end
        local name = action:GetFullName():match("^(%S+)")
        return name, controller:IsOnNavMesh() == true
    end

    -- Where a moved Pal goes: walkable ground that can be reached from under the Palbox spawn point, outside the column
    -- of that point (so that it is not in the pile again) and within spreadRadius of it. The game gives a random
    -- reachable point; the furthest of a few tries is kept. Without a navmesh under the spawn point, the spawn point.
    local function landing(model, director, actor)
        local spawn = director.SpawnTransform.Translation
        local spot = { X = spawn.X, Y = spawn.Y, Z = spawn.Z }
        local nav = find(NAV)
        if not nav then return spot, "the spawn point" end
        local ground = {}
        if not nav:K2_ProjectPointToNavigation(model, spot, ground, nil, nil, { X = 50.0, Y = 50.0, Z = 600.0 })
            or type(ground.Z) ~= "number" then
            return spot, "the spawn point"
        end
        local target, best = ground, -1
        for _ = 1, 8 do
            local near = {}
            if nav:K2_GetRandomReachablePointInRadius(model, ground, near, cfg.spreadRadius + 0.0, nil, nil)
                and type(near.Z) == "number" then
                local flat = math.sqrt((near.X - ground.X) ^ 2 + (near.Y - ground.Y) ^ 2)
                if flat > best then target, best = near, flat end
                if flat > cfg.spawnRadius + 50 then break end
            end
        end
        local capsule = actor.CapsuleComponent
        local half = valid(capsule) and capsule:GetScaledCapsuleHalfHeight() or 0
        -- Exactly standing height: a base Pal walks on the navmesh and does not fall, so a higher point leaves it in the air.
        return { X = target.X, Y = target.Y, Z = target.Z + half }, "the ground at the Palbox"
    end

    -- The walkable ground nearest to a Pal at its own place (up to 6 m above or below its feet), as a point where it
    -- stands; nil when there is none, or when it lies more than 6 m from the height of the base's ground (under the
    -- map, a cave below the base): then the Pal goes to the Palbox instead.
    local function nearGround(model, director, actor, at)
        local nav = find(NAV)
        if not nav then return nil end
        local capsule = actor.CapsuleComponent
        local half = valid(capsule) and capsule:GetScaledCapsuleHalfHeight() or 0
        local spawn = director.SpawnTransform.Translation
        local base = {}
        if not nav:K2_ProjectPointToNavigation(model, { X = spawn.X, Y = spawn.Y, Z = spawn.Z }, base, nil, nil,
            { X = 50.0, Y = 50.0, Z = 600.0 }) or type(base.Z) ~= "number" then
            return nil
        end
        local feet = at.Z - half
        -- no walkable ground near it: under the map when it is far below the base's ground (to the Palbox); anywhere
        -- else it is at a place the navmesh does not cover (a tree on a ledge), which it walked to: left alone
        local lost = feet < base.Z - 600 and "none" or "away"
        local near = {}
        if not nav:K2_ProjectPointToNavigation(model, { X = at.X, Y = at.Y, Z = feet }, near, nil, nil,
            { X = 150.0, Y = 150.0, Z = 600.0 }) or type(near.Z) ~= "number" then
            return nil, lost
        end
        if math.abs(near.Z - base.Z) > 600 then return nil, lost end
        -- the floor is under its feet: it stands on something, and is left alone
        if near.Z < feet - 50 then return nil, "on top" end
        -- the floor is at its feet: nothing to set right
        if near.Z <= feet + 50 then return nil, "level" end
        return { X = near.X, Y = near.Y, Z = near.Z + half }, "under"
    end

    -- Does the Pal stand on walkable ground, and where is the floor of the Palbox spawn point under or over it?
    -- standing: navmesh within 60 cm of its feet, straight under it. floor: the navmesh at the height of the ground
    -- under the spawn point, at the Pal's own place (nil when the Pal is beside that floor).
    local function footing(model, director, actor, at)
        local nav = find(NAV)
        if not nav then return true, nil end
        local capsule = actor.CapsuleComponent
        local half = valid(capsule) and capsule:GetScaledCapsuleHalfHeight() or 0
        local own = {}
        local standing = nav:K2_ProjectPointToNavigation(model, { X = at.X, Y = at.Y, Z = at.Z - half }, own, nil, nil,
            { X = 40.0, Y = 40.0, Z = 60.0 }) == true
        if standing then return true, nil end
        local spawn = director.SpawnTransform.Translation
        local ground = {}
        if not nav:K2_ProjectPointToNavigation(model, { X = spawn.X, Y = spawn.Y, Z = spawn.Z }, ground, nil, nil,
            { X = 50.0, Y = 50.0, Z = 600.0 }) or type(ground.Z) ~= "number" then
            return false, nil
        end
        local floor = {}
        if nav:K2_ProjectPointToNavigation(model, { X = at.X, Y = at.Y, Z = ground.Z }, floor, nil, nil,
            { X = 40.0, Y = 40.0, Z = 80.0 }) and type(floor.Z) == "number" then
            -- above the floor (standing on something) counts as standing: only a Pal under it is misplaced
            if at.Z - half >= floor.Z - 50 then return true, nil end
            return false, { X = at.X, Y = at.Y, Z = floor.Z + half }
        end
        return false, nil
    end

    local function idKey(id)
        local ok, k = pcall(function()
            local g = id.InstanceId or id
            return string.format("%d:%d:%d:%d", g.A, g.B, g.C, g.D)
        end)
        return ok and k or nil
    end

    -- Where each Pal the game counts as WORKING at a station has that station (assignment State 2, WorkingState 2):
    -- id key -> world location. Only stations whose place the game has cached; never a transport job, whose worker walks
    -- across the whole base, nor a tree (its place is not cached).
    local function stations(time)
        local out = {}
        for _, assign in ipairs(cached("PalWorkAssign", time)) do
            if valid(assign) and assign.State == 2 and assign.WorkingState == 2 then
                local work = assign:GetOuter()
                if valid(work) and not work:GetFullName():find("TransportItem", 1, true) then
                    local t = work.Transform
                    if valid(t) then
                        local cls = t:GetClass():GetFName():ToString()
                        local at
                        if cls == "PalWorkProgressTransformStatic" then at = t.Transform.Translation
                        elseif cls == "PalWorkProgressTransformMapObject" and t.bCached then at = t.TransformCache.Translation end
                        local k = idKey(assign.AssignedIndividualId)
                        if at and k and (at.X ~= 0 or at.Y ~= 0) then
                            out[k] = { X = at.X, Y = at.Y, Z = at.Z, name = work:GetFullName():match("^(%S+)") }
                        end
                    end
                end
            end
        end
        return out
    end

    -- Walkable ground next to a station, where the Pal stands; nil when there is none.
    local function besideStation(model, actor, station)
        local nav = find(NAV)
        if not nav then return nil end
        local ground = {}
        if not nav:K2_ProjectPointToNavigation(model, { X = station.X, Y = station.Y, Z = station.Z }, ground, nil, nil,
            { X = 300.0, Y = 300.0, Z = 600.0 }) or type(ground.Z) ~= "number" then
            return nil
        end
        local capsule = actor.CapsuleComponent
        local half = valid(capsule) and capsule:GetScaledCapsuleHalfHeight() or 0
        return { X = ground.X, Y = ground.Y, Z = ground.Z + half }
    end

    local function sweepBases(time)
        local bases = cached(BASE, time) -- first: the bases are the one list a look cannot do without
        local working = stations(time)
        for _, model in ipairs(bases) do
            local list, director = workers(model)
            local spawn = #list > 0 and director.SpawnTransform.Translation
            for _, w in ipairs(list) do
                local at = w.actor:K2_GetActorLocation()
                local action, onNavmesh = aiAction(w.actor)
                -- in the column of the Palbox spawn point, at any height: on the floor in the pile, or under it
                local atSpawn = math.sqrt((at.X - spawn.X) ^ 2 + (at.Y - spawn.Y) ^ 2) <= cfg.spawnRadius
                local idle, misplaced, floor = false, false, nil
                if atSpawn then
                    local actions = w.actor.ActionComponent
                    local kind = valid(actions) and actions:GetCurrentActionType(false) or nil
                    idle = isIdle(kind)
                    if not isDown(kind) then
                        local standing
                        standing, floor = footing(model, director, w.actor, at)
                        misplaced = not standing
                    end
                end
                local walking = isWalking(action)
                local stranded, below, under = false, nil, nil
                if misplaced then under = true end
                if onNavmesh == false and not misplaced then
                    local actions = w.actor.ActionComponent
                    if valid(actions) and not mayFloat(actions:GetCurrentActionType(false)) then
                        local where
                        below, where = nearGround(model, director, w.actor, at)
                        if where then under = where == "under" or where == "none" end -- nil: could not be told
                        stranded = not walking and under == true
                    end
                end
                -- under a floor or under the map: nothing in the game frees it, so it is moved sooner
                local buried = misplaced or stranded
                local waited = buried and math.min(cfg.buriedSeconds, cfg.stuckSeconds) or cfg.stuckSeconds
                local station = w.id and working[idKey(w.id)] or nil
                local remote = station ~= nil and math.sqrt((at.X - station.X) ^ 2 + (at.Y - station.Y) ^ 2 + (at.Z - station.Z) ^ 2) > cfg.remoteDistance
                local verdict = observe(time, w.key,
                    { x = at.X, y = at.Y, z = at.Z, walking = walking, onNavmesh = onNavmesh, atSpawn = atSpawn, idle = idle,
                      working = isWorking(action), misplaced = misplaced, stranded = stranded, remote = remote, buried = buried,
                      below = under })
                if verdict == "ground" and stranded and not atSpawn then floor = below end
                local beside = verdict == "station" and besideStation(model, w.actor, station) or nil
                if verdict == "station" and beside then
                    local moved = w.actor:K2_SetActorLocation(beside, false, {}, true)
                    F.rescued = F.rescued + 1
                    log(string.format("Pal rescue: %s worked %s from %.0f m away for %d s, at (%.0f, %.0f, %.0f); %s beside it (%.0f, %.0f, %.0f)",
                        w.kind, tostring(station.name), math.sqrt((at.X - station.X) ^ 2 + (at.Y - station.Y) ^ 2) / 100,
                        waited, at.X, at.Y, at.Z, moved and "moved" or "the game refused the move",
                        beside.X, beside.Y, beside.Z))
                elseif verdict == "station" then
                    -- nothing walkable beside the station: leave the Pal where it is
                elseif verdict == "ground" and floor then
                    -- Only its height changes: it keeps its place and what it is doing.
                    local moved = w.actor:K2_SetActorLocation(floor, false, {}, true)
                    F.rescued = F.rescued + 1
                    log(string.format("Pal rescue: %s stood still for %d s off the ground %s (%s) at (%.0f, %.0f, %.0f); %s on the ground where it was (%.0f, %.0f, %.0f)",
                        w.kind, waited, atSpawn and "at the Palbox spawn point" or "at its work",
                        tostring(action), at.X, at.Y, at.Z,
                        moved and "set" or "the game refused to set it", floor.X, floor.Y, floor.Z))
                elseif verdict == "rescue" or verdict == "ground" then
                    local to, where = landing(model, director, w.actor)
                    local moved = w.actor:K2_SetActorLocation(to, false, {}, true)
                    F.rescued = F.rescued + 1
                    local why = (walking and onNavmesh == false) and "off the walkable ground while walking"
                        or (verdict == "ground" and atSpawn) and "off the ground at the Palbox spawn point"
                        or verdict == "ground" and "off the ground at its work, with no floor near it"
                        or "in the pile at the Palbox spawn point"
                    log(string.format("Pal rescue: %s stood still for %d s %s (%s) at (%.0f, %.0f, %.0f); %s to %s (%.0f, %.0f, %.0f)",
                        w.kind, waited, why, tostring(action), at.X, at.Y, at.Z,
                        moved and "moved" or "the game refused the move", where, to.X, to.Y, to.Z))
                elseif verdict == "gave-up" then
                    log(string.format("Pal rescue: %s is trapped again after %d rescues in %d s; left alone for %d min",
                        w.kind, cfg.maxPerWindow, cfg.windowSeconds, cfg.restSeconds // 60))
                end
            end
        end
        -- Pals that were not looked at in this sweep are forgotten (despawned, boxed, dead).
        for key, p in pairs(pals) do
            if p.seen ~= time then pals[key] = nil end
        end
    end

    -- Where the game is decided: a dedicated server, or the host. Known once a base exists.
    local function hasAuthority(time)
        if authority ~= nil then return authority end
        local base = cached(BASE, time)[1]
        local kismet = find(KISMET)
        if not base or not kismet then return nil end
        authority = kismet:IsServer(base) == true
        log(authority and "Pal rescue: this is where the world is hosted; a base Pal stuck under a floor or in the ground is put back on it"
            or "Pal rescue: this is a client of a server; the bases are the server's and nothing is done here")
        return authority
    end

    function F.sweep()
        local time = now()
        searched = false
        local go = hasAuthority(time)
        if not go then return go end
        sweepBases(time)
        if not announced then
            announced = true
            log(string.format("Pal rescue: first look done, every %d s", cfg.sweepSeconds))
        end
        return true
    end

    -- A new map (a hosted game that is left and loaded again, a player who then joins a server): the kept lists hold
    -- objects of the old world, which the loader can still call valid once their memory is used again, and the answer to
    -- "is this the server" may have changed. Everything is forgotten; the bases are searched again 15 s later at the
    -- earliest, when the old world is gone.
    function F.forget()
        local time = now()
        pals = {}
        cache = { [BASE] = { at = time, list = {} }, PalWorkAssign = { at = time, list = {} } }
        searched, baseWait, empty, authority, announced = false, FIRST, 0, nil, false
    end
    F.forget()
    cache = {} -- at load nothing is known: the first look searches the bases at once

    function F.start()
        if not cfg.enabled then return false end
        if E.onMapLoad then E.onMapLoad(F.forget) end
        E.every(cfg.sweepSeconds * 1000, F.sweep)
        return true
    end

    return F
end
