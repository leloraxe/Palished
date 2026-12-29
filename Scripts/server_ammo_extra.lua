-- Ask Palworld to grow Common to its normal capacity plus one. Only the game's
-- own recount appends a slot that it can replicate and save. It never shrinks
-- the container. server_slot_back.lua handles the explicit opt-out.
local Palished = require("palished")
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

    local find, value, key = Palished.find, Palished.value, Palished.guidKey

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

    -- A starter has no pouch to count. Supply a detached inventory for the
    -- recount. Its only link to the player is the Common container to grow.
    -- No key item, slot or helper is ever swapped into the player's inventory.
    local function starter(data, essential, common)
        local name = "AdditionalInventory_001"
        local item = value(asset.StaticItemDataMap:Find(FName(name)))
        assert(valid(item) and item.TypeB == POUCH_TYPE, "starter pouch unavailable")
        local old = item.FloatValue1
        assert(old >= 0 and old <= MAX_VALUE and old % 1 == 0, "unexpected starter pouch value")
        local counter = StaticConstructObject(data:GetClass(), data:GetOuter())
        local helper = StaticConstructObject(data.InventoryMultiHelper:GetClass(), counter)
        local keys = StaticConstructObject(essential:GetClass(), helper)
        local slot = StaticConstructObject(essential:Get(0):GetClass(), keys)
        slot.ItemId.StaticId, slot.StackCount = FName(name), 1
        keys.ItemSlotArray[1] = slot
        counter.MyInventoryInfo.CommonContainerId = common.ID
        counter.MyInventoryInfo.EssentialContainerId = keys.ID
        helper.Containers[1] = common
        helper.Containers[2] = keys
        counter.InventoryMultiHelper = helper
        return counter, keys, {name = name, item = item, value = old}
    end

    -- The item definition is shared. Keep the change synchronous on the game
    -- thread and restore it even if the engine rejects the recount.
    local function countWithOneMore(data, essential, common, pouch)
        local amount = pouch and pouch.value + 1.0 or 1.0
        if not pouch then data, essential, pouch = starter(data, essential, common) end
        local item, old = pouch.item, pouch.value
        local called = false
        local ok, err = pcall(function()
            item.FloatValue1 = amount
            if item.FloatValue1 ~= amount then return end
            called = true
            data:OnUpdateEssentialContainer(essential)
        end)
        if item.FloatValue1 ~= old then pcall(function() item.FloatValue1 = old + 0.0 end) end
        if item.FloatValue1 ~= old then
            X.broken = true
            log(string.format("Ammo slot: ERROR %s could not restore %s (now %s). The extra slot is stopped for this run",
                pouch.name, tostring(old), tostring(item.FloatValue1)))
        end
        if not called then return false, pouch.name .. " did not take one slot more for the count" end
        return true, not ok and ("the call failed: " .. tostring(err)) or nil
    end

    local function given(total, owned)
        return string.format("the %d the game gives him (%d + %d from %d pouch%s)", total, BASE, total - BASE, #owned, #owned == 1 and "" or "es")
    end

    -- One player, at each tick of the ammo slot. P is the ammo slot's own record of him (n, tick); what this
    -- module remembers of him is P.extra, which the ammo slot forgets at each login and each new map.
    function X.serve(P, account, common, releaseFilter)
        if X.broken then return end
        local size = #common.ItemSlotArray
        if size < BASE then return end
        local e = P.extra
        if not e then
            -- 1.8.4 could save an ammo-only restriction in the last regular
            -- starter slot. A preview may already have added the extra slot.
            releaseFilter(P, common, BASE - 1)
            e = { since = P.tick - 1, tries = 0 }
            P.extra = e
        end
        if not e.at then
            if P.tick - e.since < FIRST_TICKS then return end
        elseif size ~= e.size then
            e.failedAt, e.tries = nil, 0
        elseif e.failedAt then
            if e.tries >= MAX_TRIES or P.tick - e.failedAt < RETRY_TICKS then return end
        elseif P.tick - e.at < RECHECK_TICKS then
            return e.ready
        end
        local data, essential = keyItemsOf(account)
        if not data then return end
        local total, owned = gameCount(essential)
        if total == nil then return end
        e.at, e.size, e.ready = P.tick, size, false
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
            e.ready = true
            return true
        end
        local ok, called, why = pcall(countWithOneMore, data, essential, common, owned[1])
        if not ok then called, why = false, tostring(called) end
        local after = #common.ItemSlotArray
        e.size = after
        if after >= want then
            e.failedAt, e.tries, e.said = nil, 0, after .. "/" .. total
            e.ready = true
            X.grown = X.grown + 1
            log(string.format("Ammo slot: player %d went from %d to %d inventory slots: one more than %s, so the ammo slot takes none of them%s", P.n, size, after,
                given(total, owned), after == want and "" or string.format(" (expected %d)", want)))
            return true
        end
        e.tries, e.failedAt = e.tries + 1, P.tick
        if called then
            why = string.format("the game's count left %d inventory slots where %d were expected%s", after, want,
                why and (" (" .. why .. ")") or "")
        end
        log(string.format("Ammo slot: player %d: %s; try %d of %d, %s", P.n, why, e.tries, MAX_TRIES,
            e.tries >= MAX_TRIES and "he is left alone until his next login" or "the next in " .. RETRY_TICKS .. " s"))
    end

    -- The count, for the way back (server_slot_back.lua): the same reading, so that both agree on what the game gives.
    X.keyItemsOf, X.gameCount, X.given = keyItemsOf, gameCount, given

    -- A new map: the kept item data is of the old world's run of the game, and is found again.
    function X.forget() asset = nil end

    return X
end
