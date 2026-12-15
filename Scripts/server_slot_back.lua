-- The way back from the extra slot (PK, 15 Dec 2026: turning ammoExtraSlot off gives the slot back). With
-- ammoExtraSlot = false in config.lua, each player whose Common inventory holds exactly one slot more than the game gives
-- him (42 plus his pouches, counted as server_ammo_extra.lua counts) gets that last slot taken off, so that he is back at
-- the game's own count and can leave Palished. Server side, once per player and per world load: at a dedicated server's
-- start every player is looked at while nobody is connected; a player who joins later is looked at as he joins.
-- How: the game has no call that makes a container smaller (it only extends it), so the slot list itself is rebuilt
-- one shorter from Lua: a check that the list can grow first (nothing is emptied before that holds), then the list is
-- emptied and the same slot objects put back in the same order, all but the last, in one call on the game thread; the
-- result is read back, and on any mismatch the whole list is put back as it was and the way back stops for the run.
-- Proven on the Palworld 1.1 server copy (15 Dec 2026): the shorter list is saved, and loads again at its new size.
-- Nothing is ever lost: only an EMPTY last slot goes. When it holds something, the game's own sort runs once
-- (PalPlayerInventoryData:RequestSortInventory_ServerInternal: it packs the inventory from the first slot), and the
-- slot goes if that freed it; a full inventory keeps the slot until a later load.
-- Only exactly one slot more, and only with a pouch: that is all Palished's extra slot ever makes. Another count is
-- left alone and said once. With Palatable beside, which gives pouches slots of its own, server.lua does not start this.
return function(E)
    local valid, log = E.valid, E.log
    local KISMET = "/Script/Engine.Default__KismetSystemLibrary"
    local FIRST_TICKS = 3             -- ticks (one a second) a player is seen before his look: his key items load first
    local GIVE_UP_TICKS = 120         -- a player still not readable after this long is left for the next load
    local B = { given = 0, kept = 0, broken = false }
    local count = E.count or require("server_ammo_extra")(E)
    local authority, players, ordinal, summarized = nil, {}, 0, false

    local function find(path)
        local ok, o = pcall(StaticFindObject, path)
        return ok and valid(o) and o or nil
    end
    local function value(v)
        local ok, inner = pcall(function() return v:get() end)
        if ok then return inner end
        return v
    end
    local function key(id)
        local g = id.ID
        return string.format("%d:%d:%d:%d", g.A, g.B, g.C, g.D)
    end
    local function addressOf(o)
        local ok, a = pcall(function() return o:GetAddress() end)
        if ok then return a end
        return nil
    end
    local manager, managerAt = nil, nil
    local function playerManager()
        if manager ~= nil and valid(manager) then return manager end
        local t = (E.now or os.time)()
        if managerAt and t - managerAt < 30 then return nil end
        managerAt = t
        local ok, list = pcall(FindAllOf, "PalPlayerManager")
        manager = nil
        if ok and type(list) == "table" then
            for _, o in ipairs(list) do
                if valid(o) and not o:GetFullName():find("Default__", 1, true) then manager = o; break end
            end
        end
        return manager
    end
    local function isServer()
        if authority ~= nil then return authority end
        local mgr, kismet = playerManager(), find(KISMET)
        if not mgr or not kismet then return nil end
        authority = kismet:IsServer(mgr) == true
        return authority
    end
    local function commonOf(data)
        local helper = data.InventoryMultiHelper
        if not valid(helper) then return nil end
        local wanted = key(data.MyInventoryInfo.CommonContainerId)
        local containers = helper.Containers
        for i = 1, #containers do
            local c = containers[i]
            if valid(c) and key(c.ID) == wanted then return c end
        end
        return nil
    end
    local function empty(slot) return valid(slot) and slot.StackCount == 0 end

    -- The list of `common` one shorter: true, or false and why. The last slot must be empty when this runs.
    local function dropLast(common, size)
        local arr = common.ItemSlotArray
        local keep, at = {}, {}
        for i = 1, size do keep[i] = arr[i]; at[i] = addressOf(keep[i]) end
        local function same(n)
            if #arr ~= n then return false end
            for i = 1, n do if addressOf(arr[i]) ~= at[i] then return false end end
            return true
        end
        local function putBack()
            pcall(function()
                if #arr ~= 0 then arr:Empty() end
                for i = 1, size do arr[i] = keep[i] end
            end)
            return same(size)
        end
        if not empty(keep[size]) then return false, "its last slot is not empty" end
        local grew, err = pcall(function() arr[size + 1] = keep[size] end)
        if not grew or #arr ~= size + 1 then
            if #arr == size and same(size) then return false, "the slot list cannot grow from Lua here (" .. tostring(err) .. ")" end
            return false, "the slot list cannot grow from Lua here (" .. tostring(err) .. "); " ..
                (putBack() and "it is as it was" or "ERROR: it could not be put back as it was")
        end
        local ok, why = pcall(function()
            arr:Empty()
            for i = 1, size - 1 do arr[i] = keep[i] end
        end)
        if ok and same(size - 1) then return true end
        return false, "the rebuilt list did not read back (" .. tostring(why) .. "); " ..
            (putBack() and "it is put back as it was" or "ERROR: it could not be put back as it was")
    end

    local function look(P, account)
        local data = account.InventoryData
        if not valid(data) then return false end
        local common = commonOf(data)
        if not common then return false end
        local kdata, essential = count.keyItemsOf(account)
        if not kdata then return false end
        local total, owned = count.gameCount(essential)
        if total == nil then return false end
        if total == false then
            log(string.format("Ammo slot: player %d: %s, not a number this mod counts with: his inventory is left as it is", P.n, owned))
            return true
        end
        local size = #common.ItemSlotArray
        if size <= total then return true end
        if size ~= total + 1 or #owned == 0 then
            log(string.format("Ammo slot: player %d has %d inventory slots, %d more than %s: not the one extra slot Palished makes, so they stay",
                P.n, size, size - total, count.given(total, owned)))
            return true
        end
        local sorted = false
        if not empty(common.ItemSlotArray[size]) then
            local ok, err = pcall(function() data:RequestSortInventory_ServerInternal() end)
            sorted = true
            if not ok then
                log(string.format("Ammo slot: player %d: his last slot holds something and the game's sort failed (%s): his extra slot stays until a later load", P.n, tostring(err)))
                B.kept = B.kept + 1
                return true
            end
        end
        if not empty(common.ItemSlotArray[size]) then
            log(string.format("Ammo slot: player %d: his inventory is full, so his extra slot stays until a later load with a slot free", P.n))
            B.kept = B.kept + 1
            return true
        end
        local done, why = dropLast(common, size)
        if done then
            B.given = B.given + 1
            log(string.format("Ammo slot: the extra slot is given back: player %d went from %d to %d inventory slots, %s%s", P.n, size, size - 1,
                count.given(total, owned), sorted and " (the game's sort ran first, to free his last slot)" or ""))
        else
            B.broken = true
            log(string.format("Ammo slot: player %d: his extra slot could not be given back: %s. The way back stops for this run", P.n, why))
        end
        return true
    end

    function B.tick()
        if B.broken or not isServer() then return end
        local mgr = playerManager()
        if not mgr then return end
        local accounts = {}
        mgr.PlayerAccountMap:ForEach(function(_, v) accounts[#accounts + 1] = value(v) end)
        local pending = 0
        for _, account in ipairs(accounts) do
            if valid(account) then
                local id = key({ ID = account.PlayerUId })
                local P = players[id]
                if not P then ordinal = ordinal + 1; P = { n = ordinal, ticks = 0 }; players[id] = P end
                if not P.done then
                    P.ticks = P.ticks + 1
                    if P.ticks > FIRST_TICKS then
                        local ok, finished = pcall(look, P, account)
                        if not ok then
                            P.done = true
                            log(string.format("Ammo slot: player %d: the way back failed: %s", P.n, tostring(finished)))
                        elseif finished or P.ticks > GIVE_UP_TICKS then
                            P.done = true
                        end
                    end
                    if not P.done then pending = pending + 1 end
                end
                if B.broken then return end
            end
        end
        if pending == 0 and #accounts > 0 and not summarized then
            summarized = true
            log(string.format("Ammo slot: the way back looked at every player of this world: %d got the extra slot back, %d keep it until a later load",
                B.given, B.kept))
        end
    end

    -- A new map: another world, or the same one loaded again; every player is looked at again.
    function B.forget()
        manager, managerAt, authority, players, summarized = nil, (E.now or os.time)(), nil, {}, false
        if count.forget then count.forget() end
    end

    function B.start()
        if not E.settings.ammoSlot.giveBack then return false end
        if E.onMapLoad then E.onMapLoad(B.forget) end
        E.every(1000, B.tick)
        log("Ammo slot: the extra slot is off: each player who has it gets it back at this load (the last slot, emptied first by the game's sort if it holds something)")
        return true
    end

    return B
end
