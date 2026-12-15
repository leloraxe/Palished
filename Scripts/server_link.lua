-- The server's link to the players' games (brought over from Palatable, 2026-12-11): the server tells them which
-- server features it runs, so that Palished shows what belongs to them (the ammo slot) and nothing else. The format
-- is palatable_wire.lua, shared word for word with Palatable's link_wire.lua: a server that runs Palatable and a
-- server that runs Palished's server part write the same record. The record is carried by one bare SceneComponent that this module
-- adds to the game state actor and marks replicated (the technique Growing Grounds uses on the Palbox).
-- Server only: a client of a server, and a game that is not the authority, publish nothing. A feature is in the
-- record once its module offered it, which a module does only after it started without error. The game state is
-- found once (a FindAllOf walks every object, about 27 ms on the server) and kept until the next map.
return function(E)
    local valid, log = E.valid, E.log
    local W = require("palatable_wire")
    local KISMET = "/Script/Engine.Default__KismetSystemLibrary"
    local STATE_CLASSES = { "BP_PalGameStateInGame_C", "PalGameStateInGame" }
    local FAST_SEARCHES, SLOW_SECONDS = 12, 30 -- a minute of searches every 5 s while there is no game state, then every 30 s
    local MAX_FAILURES = 10
    local F = { offers = {}, published = 0, changed = 0 }
    local state, authority, ours, oursOwner, adopted
    local searches, searchedAt, holdUntil, failures, said = 0, nil, nil, 0, {}

    local function now() return (E.now or os.time)() end
    local function find(path)
        local ok, o = pcall(StaticFindObject, path)
        return ok and valid(o) and o or nil
    end
    local function sayOnce(key, text)
        if said[key] then return end
        said[key] = true
        log(text)
    end

    -- A module offers a feature once it started without error. The ammo slot travels with its slot index; the other
    -- features (hardwood) are a bare bit.
    function F.offer(name, slot)
        if W.FEATURES[name] == nil then error("link: unknown feature " .. tostring(name), 2) end
        if name == "ammoSlot" and not (math.type(slot) == "integer" and slot >= 0 and slot < W.NO_SLOT) then
            error("link: the ammo slot needs a whole slot index from 0 to " .. (W.NO_SLOT - 1), 2)
        end
        F.offers[name] = slot == nil and true or slot
        return true
    end

    local function describe(features, slot)
        local parts = {}
        for name in pairs(W.FEATURES) do
            if features[name] then parts[#parts + 1] = name .. (name == "ammoSlot" and (" (slot " .. (slot == require("palished").AMMO_LAST and "last" or tostring(slot)) .. ")") or "") end
        end
        table.sort(parts)
        return #parts > 0 and table.concat(parts, ", ") or "no feature"
    end

    local function gameState()
        -- With no map hook to tell us about a new world a kept object could be a freed one: search each time then.
        if state ~= nil and E.mapLoadKnown ~= false and valid(state) then return state end
        state = nil
        local t = now()
        if holdUntil and t < holdUntil then return nil end
        if searches >= FAST_SEARCHES and searchedAt and t - searchedAt < SLOW_SECONDS then return nil end
        searches, searchedAt = searches + 1, t
        for _, class in ipairs(STATE_CLASSES) do
            local ok, list = pcall(FindAllOf, class)
            if ok and type(list) == "table" then
                for _, o in ipairs(list) do
                    if valid(o) and not o:GetFullName():find("Default__", 1, true) then
                        state, searches = o, 0
                        return state
                    end
                end
            end
        end
        return nil
    end

    -- The wanted record content: the link version (E.version, major 0 as the wire asks), the features offered, the ammo slot index.
    local function wanted()
        local features, slot = {}, nil
        for name, value in pairs(F.offers) do
            features[name] = true
            if name == "ammoSlot" then slot = value end
        end
        return features, slot
    end

    local function same(record, features, slot)
        for i = 1, 3 do if record.version[i] ~= E.version[i] then return false end end
        if (record.features.ammoSlot == true) ~= (features.ammoSlot == true) then return false end
        -- every other feature is a bare bit
        for name in pairs(W.FEATURES) do
            if name ~= "ammoSlot" and (record.features[name] == true) ~= (features[name] == true) then return false end
        end
        return record.ammoSlot == (features.ammoSlot and slot or nil)
    end

    local function create(class, loc, scale)
        assert(state.bReplicates, "the game state is not replicated")
        -- Wake the existing channel before a replicated subobject is created or changed; the dormancy policy stays.
        state:FlushNetDormancy()
        local c = state:AddComponentByClass(class, true, {
            Rotation = { X = 0, Y = 0, Z = 0, W = 1 }, Translation = { X = 0, Y = 0, Z = 0 }, Scale3D = { X = 1, Y = 1, Z = 1 },
        }, false)
        assert(valid(c), "the component was not created")
        local ok, err = pcall(function()
            c:SetMobility(2)
            c:SetComponentTickEnabled(false)
            c:SetVisibility(false, false)
            c:SetHiddenInGame(true, false)
            c:K2_SetRelativeLocation(loc, false, {}, true)
            c:SetRelativeScale3D(scale)
            c:SetIsReplicated(true)
        end)
        if not ok then
            pcall(function() c:K2_DestroyComponent(state) end)
            error(err, 0)
        end
        state:ForceNetUpdate()
        return c
    end

    local function rewrite(c, loc, scale)
        state:FlushNetDormancy()
        c:K2_SetRelativeLocation(loc, false, {}, true)
        c:SetRelativeScale3D(scale)
        state:ForceNetUpdate()
    end

    -- A failure is said once per kind; after MAX_FAILURES in a row nothing more is tried in this world.
    local function fail(kind, text)
        failures = failures + 1
        sayOnce(kind, text)
        if failures == MAX_FAILURES then log("Link: given up after " .. MAX_FAILURES .. " failures; nothing more is tried in this world") end
    end

    function F.tick()
        if failures >= MAX_FAILURES then return end
        local gs = gameState()
        if not gs then return end
        if authority == nil then
            local kismet = find(KISMET)
            if not kismet then return end
            local ok, answer = pcall(function() return kismet:IsServer(gs) end)
            if not ok then return end
            authority = answer == true
            if not authority then
                log("Link: this is a client of a server; the link belongs to the server and nothing is published here")
            end
        end
        if not authority then return end
        local class = find(W.COMPONENT)
        if not class then return end
        local features, slot = wanted()
        local record, component = W.read(gs, class)
        if record and same(record, features, slot) then
            if not adopted then
                adopted = true
                log(string.format("Link: our record was already on the game state and is kept, %s, revision %d", describe(features, slot), record.revision))
            end
            return
        end
        -- A record that is not read back after a write must not make a second component: rewrite our own.
        local reused = component ~= nil
        if not component and ours ~= nil and oursOwner == gs and valid(ours) then component, reused = ours, true end
        local revision = record and (record.revision + 1) % 4096 or 0
        local loc, scale = W.encode(E.version, features, slot, revision)
        if not loc then
            fail("encode", "Link: the record cannot be encoded (" .. tostring(scale) .. "); nothing is published")
            return
        end
        local ok, err = pcall(function()
            if component then rewrite(component, loc, scale) else component = create(class, loc, scale) end
        end)
        if not ok then
            fail("write" .. tostring(err), "Link: the record could not be written: " .. tostring(err))
            return
        end
        ours, oursOwner = component, gs
        local back = W.read(gs, class)
        if not (back and same(back, features, slot) and back.revision == revision) then
            fail("readback", "Link: the record was written but not read back on the server; tried again at the next look")
            return
        end
        failures, adopted = 0, true
        local version = string.format("%d.%d.%d", E.version[1], E.version[2], E.version[3])
        if record then
            F.changed = F.changed + 1
            log(string.format("Link: changed: link %s, %s, revision %d -> %d", version, describe(features, slot), record.revision, revision))
        else
            F.published = F.published + 1
            log(string.format("Link: published on the game state: link %s, %s, revision %d (%s component)",
                version, describe(features, slot), revision, reused and "reused" or "new"))
        end
    end

    -- A new map: the game state and our component belong to the old world. Searched again 10 s later at the earliest
    -- (the old actor can still answer for a moment), and "is this the server" is asked again.
    function F.forget()
        state, authority, ours, oursOwner, adopted = nil, nil, nil, nil, nil
        searches, failures, said = 0, 0, {}
        holdUntil = now() + 10
    end

    function F.start()
        if E.onMapLoad then E.onMapLoad(F.forget) end
        E.every(5000, F.tick)
        return true
    end

    return F
end
