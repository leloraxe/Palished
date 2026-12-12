-- A Pal sleeps in its bed (brought over from Palatable, 2026-12-12; PK: "Oui, le lit"): a bed can count a Pal as its
-- sleeper while that Pal sleeps somewhere else, beside the bed, under a floor, across the base. That Pal is laid on its
-- bed with the game's own call, PalCharacter.FixSleepingLocation_ToAll, which lays it there on the server and in every
-- player's game. Where the world is hosted only (the dedicated server, or the game of a solo or co-op host): in the
-- game of a player who joins a server this stays idle. Nothing is created, no save is edited, a player needs nothing.
-- Seen by Palatable on a copy of a 1.0.5 dedicated server (2026-11-29): at a restart every Pal of a base appears in
-- the same instant at the Palbox; the engine pushes some of them through the floor, and a bed still takes one of
-- them as its sleeper at night, which then sleeps where it stands.
-- The rule is Palatable's, run on PK's server since then: every `sweepSeconds` each bed is looked at. A sleeper that
-- sleeps further than `distance` from where its bed lays a Pal, at `confirmSweeps` looks in a row (the game gets the
-- first try), is laid on the bed. After `maxTries` of the same sleeper on the same bed it is left alone, said once.
-- The beds are found with FindAllOf, which walks every object (about 27 ms of the server's game thread on PK's world,
-- measured 2026-11-29): the list is kept and searched again every minute (a bed built since is seen within a minute);
-- while there is no bed, less and less often. Each bed of the list is checked as valid where it is used.
return function(E)
    local valid, log, cfg = E.valid, E.log, E.settings.beds
    local now = E.now or os.time
    local BED = "PalMapObjectMedicalPalBedModel"
    local BED_SPOT = "/Script/Pal.PalMapObjectMedicalPalBedPalLocationComponent"
    local KISMET = "/Script/Engine.Default__KismetSystemLibrary"
    local SLEEP = 1 -- EPalActionType::Sleep
    local REFRESH, FIRST, EMPTY_MAX = 60, 15, 600 -- seconds between two searches: beds known, none yet, at most
    local F = { snapped = 0, searches = 0 }
    local list, searchedAt, wait, empty, authority, spotClass = {}, nil, FIRST, 0, nil, nil
    local state = {} -- bed key -> { sleeper, count, tries, gaveUp }

    local function find(path)
        local ok, o = pcall(StaticFindObject, path)
        return ok and valid(o) and o or nil
    end

    local function beds(time)
        if not searchedAt or time - searchedAt >= wait or time < searchedAt then
            searchedAt = time
            F.searches = F.searches + 1
            local found = {}
            local ok, all = pcall(FindAllOf, BED)
            if ok and type(all) == "table" then
                for _, o in ipairs(all) do
                    if valid(o) and not o:GetFullName():find("Default__", 1, true) then found[#found + 1] = o end
                end
            end
            list = found
            if #found > 0 then
                wait, empty = REFRESH, 0
            else
                empty = empty + 1
                wait = empty > 3 and math.min(wait * 2, EMPTY_MAX) or FIRST
            end
        end
        local out = {}
        for _, o in ipairs(list) do
            if valid(o) then out[#out + 1] = o end
        end
        return out
    end

    -- Asked once a bed stands in the world, with the bed itself as the world: whether this machine decides.
    local function isServer(found)
        if authority ~= nil then return authority end
        local kismet = find(KISMET)
        if not kismet then return nil end
        for _, bed in ipairs(found) do
            local actor = bed:GetActor()
            if valid(actor) then
                authority = kismet:IsServer(actor) == true
                log(authority and "Pal beds: this is where the world is hosted; a Pal that sleeps away from its bed is laid on it"
                    or "Pal beds: this is a client of a server; the beds are the server's and nothing is done here")
                return authority
            end
        end
    end

    -- How far a sleeper is from where its bed lays it; nil when it is on the bed. The game lays a Pal its capsule's
    -- half height above the bed's Pal location.
    local function farFromBed(spot, pal, half)
        local flat = math.sqrt((pal.X - spot.X) ^ 2 + (pal.Y - spot.Y) ^ 2)
        local up = math.abs(pal.Z - (spot.Z + half))
        if flat <= cfg.distance and up <= cfg.distance then return nil end
        return math.sqrt(flat ^ 2 + up ^ 2)
    end

    -- One bed: its sleeper, when it sleeps away from it, and where the bed lays it.
    local function look(bed)
        local handle = bed:GetSleepingHandle()
        if not valid(handle) then return end
        local actor, bedActor = handle:TryGetIndividualActor(), bed:GetActor()
        if not valid(actor) or not valid(bedActor) then return end
        spotClass = valid(spotClass) and spotClass or find(BED_SPOT)
        local spot = spotClass and bedActor:GetComponentByClass(spotClass)
        local actions = actor.ActionComponent
        if not valid(spot) or not valid(actions) or actions:GetCurrentActionType(false) ~= SLEEP then return end
        local capsule = actor.CapsuleComponent
        local half = valid(capsule) and capsule:GetScaledCapsuleHalfHeight() or 0
        local far = farFromBed(spot:K2_GetComponentLocation(), actor:K2_GetActorLocation(), half)
        if far then return actor, spot, far end
    end

    local function kindOf(actor)
        local full = actor:GetFullName()
        return full:match("^BP_([%w_]-)_C ") or full:match("^(%S+)") or "?"
    end

    function F.sweep()
        if authority == false then return end
        local time = now()
        local found = beds(time)
        if #found == 0 or not isServer(found) then return end
        local seen = {}
        for _, bed in ipairs(found) do
            local key = bed:GetFullName()
            seen[key] = true
            local actor, spot, far = look(bed)
            local b = state[key]
            if not actor then
                state[key] = nil
            else
                local sleeper = actor:GetFullName()
                if not b or b.sleeper ~= sleeper then
                    b = { sleeper = sleeper, count = 0, tries = 0 }
                    state[key] = b
                end
                b.count = b.count + 1
                if b.count >= cfg.confirmSweeps then
                    if b.tries < cfg.maxTries then
                        b.tries, b.count = b.tries + 1, 0
                        -- The game's own call: it lays the Pal on this transform, on the server and in every game.
                        local t = spot:K2_GetComponentToWorld()
                        actor:FixSleepingLocation_ToAll({
                            Rotation = { X = t.Rotation.X, Y = t.Rotation.Y, Z = t.Rotation.Z, W = t.Rotation.W },
                            Translation = { X = t.Translation.X, Y = t.Translation.Y, Z = t.Translation.Z },
                            Scale3D = { X = 1.0, Y = 1.0, Z = 1.0 },
                        })
                        F.snapped = F.snapped + 1
                        log(string.format("Pal beds: %s slept %.1f m from its bed; laid on the bed at (%.0f, %.0f, %.0f)",
                            kindOf(actor), far / 100, t.Translation.X, t.Translation.Y, t.Translation.Z))
                    elseif not b.gaveUp then
                        b.gaveUp = true
                        log(string.format("Pal beds: %s is still %.1f m from its bed after %d tries; left alone",
                            kindOf(actor), far / 100, cfg.maxTries))
                    end
                end
            end
        end
        for key in pairs(state) do
            if not seen[key] then state[key] = nil end
        end
    end

    -- A new map (a hosted game left and loaded again, a player who then joins a server): the beds of the old world are
    -- forgotten, and "does this machine decide" is asked again. No search before 15 s: the old world may still be there.
    function F.forget()
        list, searchedAt, wait, empty, authority, spotClass, state = {}, now(), FIRST, 0, nil, nil, {}
    end

    function F.start()
        if not cfg.enabled then return false end
        if E.onMapLoad then E.onMapLoad(F.forget) end
        E.every(cfg.sweepSeconds * 1000, F.sweep)
        return true
    end

    return F
end
