-- The ammo slot as one slot MORE: each player's Common inventory container gets one slot beyond what the game gives
-- him (42 plus his pouches), so that the ammo slot, his LAST slot, takes none of his own. Server side, called by server_ammo.lua.
-- Why this way: a slot the game saves and sends to the players is made by the game's own code only
-- (UPalContainerBase::RequestExtendSlotNum_ServerInternal, read in the 1.0.5 executable), and nothing a Lua mod can
-- call reaches it but the count of the pouches: PalPlayerInventoryData:OnUpdateEssentialContainer counts 42 plus
-- FloatValue1 of each kind of pouch among the player's key items, and makes his inventory that big when it is
-- smaller. So, for a player whose inventory is not yet one more than that count, one of the pouches he owns is worth
-- one slot more for the time of that one call, and has its value back before anything else runs (all of this is on
-- the game thread). The game makes the slot, at the end of the inventory; nothing is moved, and that new last slot becomes the
-- ammo slot (server_ammo.lua moves the filter to it at its next look, and clears the old one). The game never takes a slot
-- back by itself: turning ammoExtraSlot off does (server_slot_back.lua).
-- A player who owns no pouch has nothing the count can be raised with: his ammo slot stays one of his 42 slots
-- until he owns one. A new pouch makes the game count again without the extra slot; the next look adds it again.
return function(E)
    local valid, log = E.valid, E.log
    local ASSET = "/Game/Pal/DataAsset/Item/DA_StaticItemDataAsset.DA_StaticItemDataAsset"
    local BASE, POUCH_TYPE = 42, 66   -- slots without a pouch; EPalItemTypeB::Essential_AdditionalInventory
    local MAX_VALUE = 16              -- a pouch said to give more slots than this is not counted with (the game gives 3)
    local FIRST_TICKS = 3             -- ticks (one a second) a player is seen before the first look: the pouch
                                      -- change of the same start writes its values first
    local RECHECK_TICKS = 60          -- a verdict is looked at again this often, and at once when the inventory changes size
    local RETRY_TICKS, MAX_TRIES = 30, 3 -- a count that did not give the slot: tried again after this long, this often per login
    local X = { grown = 0, broken = false }
    local pouchName = {}              -- item name -> whether the item data calls it a pouch
    local asset = nil                 -- the item data, kept between looks and forgotten at each new map: finding it
                                      -- takes 3.5 ms of the server's game thread (measured on a copy of PK's server)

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

    -- The player's inventory data and his key item container, or nil while they are not there yet.
    local function keyItemsOf(account)
        local data = account.InventoryData
        if not valid(data) then return nil end
        local helper = data.InventoryMultiHelper
        if not valid(helper) then return nil end
        local wanted = key(data.MyInventoryInfo.EssentialContainerId)
        local containers = helper.Containers
        for i = 1, #containers do
            local c = containers[i]
            if valid(c) and key(c.ID) == wanted then return data, c end
        end
        return nil
    end

    -- What the game gives this player, counted as the game counts: 42 plus FloatValue1 of each kind of pouch among
    -- his key items, once per kind whatever the stack. Returns the count and the pouches he owns (name, item object,
    -- value); nil while the item data is not loaded; false and the reason when a pouch carries a value this mod does
    -- not count with.
    local function gameCount(essential)
        if not (asset ~= nil and valid(asset)) then asset = find(ASSET) end
        if not asset then return nil end
        local map = asset.StaticItemDataMap
        local total, owned, seen = BASE, {}, {}
        local slots = essential.ItemSlotArray
        -- The key items sit at the front of their 230 slots: the game says where the last one is, and nothing is
        -- read past it (measured on a copy of PK's server: 0.1 ms for his 25 key items, 0.5 ms for all 230 slots).
        local last = #slots
        local told, index = pcall(function() return essential:GetLastNotEmptyIndex() end)
        if told and type(index) == "number" and index >= -1 and index < last then last = math.floor(index) + 1 end
        for i = 1, last do
            local s = slots[i]
            if valid(s) and s.StackCount > 0 then
                local name = s.ItemId.StaticId:ToString()
                if not seen[name] then
                    seen[name] = true
                    if pouchName[name] ~= false then
                        local ok, item = pcall(function() return value(map:Find(FName(name))) end)
                        local isPouch = ok and valid(item) and item.TypeB == POUCH_TYPE
                        pouchName[name] = isPouch
                        if isPouch then
                            local v = item.FloatValue1
                            if type(v) ~= "number" or v ~= math.floor(v) or v < 0 or v > MAX_VALUE then
                                return false, string.format("%s gives %s slots", name, tostring(v))
                            end
                            total = total + math.floor(v)
                            owned[#owned + 1] = { name = name, item = item, value = v }
                        end
                    end
                end
            end
        end
        return total, owned
    end

    -- The game's own count, with one owned pouch worth one slot more while it runs. Returns whether the call was
    -- made and went through, and the reason when not. The pouch has its value back in every case; if it does not
    -- take it back, that is said and nothing more is asked of the game in this run.
    local function countWithOneMore(data, essential, pouch)
        local item, old = pouch.item, pouch.value
        pcall(function() item.FloatValue1 = old + 1.0 end)
        if item.FloatValue1 ~= old + 1 then
            if item.FloatValue1 ~= old then pcall(function() item.FloatValue1 = old + 0.0 end) end
            if item.FloatValue1 == old then
                return false, pouch.name .. " did not take one slot more for the count"
            end
        end
        local called, err = false, nil
        if item.FloatValue1 == old + 1 then
            local ok, why = pcall(function() data:OnUpdateEssentialContainer(essential) end)
            called, err = true, (not ok) and ("the call failed: " .. tostring(why)) or nil
            pcall(function() item.FloatValue1 = old + 0.0 end)
        end
        if item.FloatValue1 ~= old then
            X.broken = true
            log(string.format("Ammo slot: ERROR %s did not take its value back (%s instead of %s): every owner of that pouch gets one slot more at the game's next count. The extra slot is stopped for this run",
                pouch.name, tostring(item.FloatValue1), tostring(old)))
        end
        return called, err
    end

    local function given(total, owned)
        return string.format("the %d the game gives him (%d + %d from %d pouch%s)", total, BASE, total - BASE, #owned, #owned == 1 and "" or "es")
    end

    -- One player, at each tick of the ammo slot. P is the ammo slot's own record of him (n, tick); what this
    -- module remembers of him is P.extra, which the ammo slot forgets at each login and each new map.
    function X.serve(P, account, common)
        if X.broken then return end
        local e = P.extra
        if not e then e = { since = P.tick - 1, tries = 0 }; P.extra = e end -- this tick is the first he is seen in
        local size = #common.ItemSlotArray
        if not e.at then
            if P.tick - e.since < FIRST_TICKS then return end
        elseif e.failedAt then
            if e.tries >= MAX_TRIES or P.tick - e.failedAt < RETRY_TICKS then return end
        elseif size == e.size and P.tick - e.at < RECHECK_TICKS then
            return
        end
        local data, essential = keyItemsOf(account)
        if not data then return end
        local total, owned = gameCount(essential)
        if total == nil then return end
        e.at, e.size = P.tick, size
        if total == false then
            if e.said ~= owned then
                e.said = owned
                log(string.format("Ammo slot: player %d: %s, not a number this mod counts with: his inventory is left as it is", P.n, owned))
            end
            return
        end
        local want = total + 1
        if size >= want then
            e.failedAt, e.tries = nil, 0
            local verdict = size .. "/" .. total
            if e.said ~= verdict then
                e.said = verdict
                log(string.format("Ammo slot: player %d has %d inventory slots, %s more than %s: the ammo slot takes none of them", P.n, size,
                    size == want and "one" or tostring(size - total), given(total, owned)))
            end
            return
        end
        if #owned == 0 then
            if e.said ~= "no pouch" then
                e.said = "no pouch"
                log(string.format("Ammo slot: player %d owns no inventory pouch, so the game's count (%d) has nothing this mod can raise: the ammo slot stays one of his %d slots until he owns one", P.n, total, size))
            end
            return
        end
        local called, why = countWithOneMore(data, essential, owned[1])
        local after = #common.ItemSlotArray
        e.size = after
        if after >= want then
            e.failedAt, e.tries, e.said = nil, 0, after .. "/" .. total
            X.grown = X.grown + 1
            log(string.format("Ammo slot: player %d went from %d to %d inventory slots: one more than %s, so the ammo slot takes none of them%s", P.n, size, after,
                given(total, owned), after == want and "" or string.format(" (expected %d)", want)))
        elseif not called then
            e.tries, e.failedAt = e.tries + 1, P.tick
            log(string.format("Ammo slot: player %d: %s; try %d of %d, %s", P.n, why or "the pouch value could not be written", e.tries, MAX_TRIES,
                e.tries >= MAX_TRIES and "he is left alone until his next login" or "the next in " .. RETRY_TICKS .. " s"))
        else
            e.tries, e.failedAt = e.tries + 1, P.tick
            log(string.format("Ammo slot: player %d: the game's count left %d inventory slots where %d were expected%s; try %d of %d, %s", P.n, after, want,
                why and (" (" .. why .. ")") or "", e.tries, MAX_TRIES,
                e.tries >= MAX_TRIES and "he is left alone until his next login" or "the next in " .. RETRY_TICKS .. " s"))
        end
    end

    -- The count, for the way back (server_slot_back.lua): the same reading, so that both agree on what the game gives.
    X.keyItemsOf, X.gameCount, X.given = keyItemsOf, gameCount, given

    -- A new map: the kept item data is of the old world's run of the game, and is found again.
    function X.forget() asset = nil end

    return X
end
