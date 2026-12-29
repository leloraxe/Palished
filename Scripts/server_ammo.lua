-- The ammo slot, server side: the LAST slot of each player's Common inventory container only accepts ammo.
-- Why Common: reloading, the gun's ammo count and the HUD count ammo in that one container (read in the 1.0.5
-- executable: CountItemNum and the consume call pick Common for every item that is not a key item), and a ground
-- pickup puts ammo there too. The ammo gets there by the player's hand (a click, a right-click on a stack) or by the game's own
-- placing; nothing here moves it. Why the last and not slot 0 (PK, 15 Dec 2026): on
-- Palworld 1.1, with every mod removed, an ammo stack in slot 0 is the first cell of the grid and every item looks pushed over
-- by one; with the ammo in the last slot, which is the one server_ammo_extra.lua makes the game add at the end, removing
-- Palished moves nothing. The last slot is read at each tick (#ItemSlotArray - 1): the inventory has 42 slots, a pouch adds
-- some at the end, the extra slot one more. When it changes within one login, the slot moves: the ammo filter is written on the
-- new last slot and cleared on the old one (ammo already in the old slot stays there until the player moves it). The slot is told "only ammo"
-- through its Permission filter (PalItemPermission: TypeA, TypeB and item id lists; the game's check, read at 0x142fb1750, lets an item through when each non-empty list holds
-- its value, and an empty list holds everything). Occupied slots can retain Permission across saves.
-- Recheck the last slot each login and repair a missing filter.
-- The exe has no reflected setter for it (only GetPermission and OnRep_Permission), so the write is a property
-- write; each way is read back and the log says which one held. Nothing is created, moved or removed here: a
-- non-ammo item already in the ammo slot stays where it is until the player moves it. Palished (on the players' games)
-- draws the slot under the Sphere Module; this module tells it so through the link once it started, with the index
-- AMMO_LAST ("the last slot of each player's Common container", palished.lua; Palatable's own server sends a real index).
-- With ammoSlot.extraSlot on, server_ammo_extra.lua has the game add one slot at the end of each inventory, so that the
-- ammo slot (the last) takes none of the slots the game gives; turning ammoExtraSlot off gives it back (server_slot_back.lua).
local Palished = require("palished")
return function(E)
    local valid, log = E.valid, E.log
    local cfg = E.settings.ammoSlot
    local ASSET = "/Game/Pal/DataAsset/Item/DA_StaticItemDataAsset.DA_StaticItemDataAsset"
    local KISMET = "/Script/Engine.Default__KismetSystemLibrary"
    local AMMO_LAST = Palished.AMMO_LAST
    local AMMO = 7                    -- EPalItemTypeA::Ammo; the reserved slot is each player's last Common slot (P.slot)
    local MAX_LINES = 300             -- arrival and departure lines in one run, then one line saying the rest is not logged
    local MAX_REWRITES = 20           -- after this many rewrites for one player in one login the filter is left alone
    local RETRY_TICKS = 30            -- a write that failed is tried again after this many ticks (one per second)
    local COST_WINDOW = 60            -- seconds: the cost of a tick is said once per window
    local COST_ALWAYS = 600           -- seconds from the first tick of a run in which every window is said
    local COST_SLOW_MS = 2            -- after that only a window whose worst tick took this long or more is said
    local COST_MAX_LINES = 30         -- cost lines in one run, then none
    local F = { lines = 0, rewrites = 0 }
    local authority, players, ordinal = nil, {}, 0
    local clock = E.clock or os.clock
    local cost = { start = nil, at = nil, worst = 0, total = 0, ticks = 0, players = 0, lines = 0 }
    -- In extra-slot mode the filter waits for confirmed capacity.
    local extra = nil
    if cfg.extraSlot then
        local ok, made = pcall(function() return require("server_ammo_extra")(E) end)
        if ok then extra = made
        else log("Ammo slot: the extra slot could not be loaded (" .. tostring(made):gsub("%s+", " ") .. "); the inventory is left alone") end
    end
    F.extra = extra

    local find, value, key = Palished.find, Palished.value, Palished.guidKey
    local playerManager, forgetManager = Palished.playerManager(function() return (E.now or os.time)() end)

    -- The item kinds, from the game's static item data: name -> EPalItemTypeA, or false for a name the data does
    -- not know (said once, and counted as "not ammo"). nil: the data is not loaded yet, try again.
    local kinds = {}
    local function typeA(name)
        local known = kinds[name]
        if known ~= nil then return known end
        local asset = find(ASSET)
        if not asset then return nil end
        local ok, found = pcall(function() return value(asset.StaticItemDataMap:Find(FName(name))) end)
        if ok and valid(found) then
            local good, t = pcall(function() return found.TypeA end)
            if good and type(t) == "number" then kinds[name] = t; return t end
        end
        kinds[name] = false
        log("Ammo slot: " .. name .. " is not in the item data, so it is not counted as ammo")
        return false
    end

    -- The player's Common container, or nil while his inventory is not there yet.
    local commonOfData
    local function commonOf(account)
        return commonOfData(account.InventoryData)
    end
    function commonOfData(data)
        if not valid(data) then return nil end
        local helper = data.InventoryMultiHelper
        if not valid(helper) then return nil end
        local commonKey = key(data.MyInventoryInfo.CommonContainerId)
        local containers = helper.Containers
        for i = 1, #containers do
            local c = containers[i]
            if valid(c) and key(c.ID) == commonKey then return c end
        end
        return nil
    end

    -- Slot `index`: the array is in slot order, and a slot says its own index, so one look is enough. Never a place past the
    -- end: the loader answers that read by adding an empty place to the game's list (seen on the 1.1 server copy, 15 Dec 2026,
    -- when the old ammo slot was looked up after the extra slot was given back).
    local function slotAt(common, index)
        local slots = common.ItemSlotArray
        local size = #slots
        if index < 0 or index >= size then return nil end
        local first = slots[index + 1]
        if first ~= nil and valid(first) and first.SlotIndex == index then return first end
        for i = 1, size do
            local s = slots[i]
            if valid(s) and s.SlotIndex == index then return s end
        end
        return nil
    end

    -- ---- the Permission filter ----
    local function filterOf(slot)
        local p = slot.Permission
        local function list(a)
            local out = {}
            for i = 1, #a do out[i] = a[i] end
            return out
        end
        return list(p.PermissionTypeA), #p.PermissionTypeB, #p.PermissionItemStaticIds
    end
    local function holds(slot)
        local ok, a = pcall(filterOf, slot)
        return ok and #a == 1 and a[1] == AMMO
    end
    local function isClear(slot)
        local ok, a, b, c = pcall(filterOf, slot)
        return ok and #a == 0 and b == 0 and c == 0
    end
    local function describeFilter(slot)
        local ok, a, b, c = pcall(filterOf, slot)
        if not ok then return "unreadable (" .. tostring(a) .. ")" end
        return string.format("TypeA {%s}, %d TypeB, %d item ids", table.concat(a, ","), b, c)
    end
    -- The ways to write it, tried in this order; the one that held goes first next time.
    -- `types` is the TypeA list to write: { AMMO } for the ammo filter, {} to clear it (the other two lists are empty).
    local WAYS = {
        { name = "whole struct", write = function(slot, types)
            slot.Permission = { PermissionTypeA = types, PermissionTypeB = {}, PermissionItemStaticIds = {} }
        end },
        { name = "TypeA field", write = function(slot, types)
            local p = slot.Permission
            p.PermissionTypeA = types
        end },
    }
    -- True and the way's name when the filter reads back (`done(slot)`), else false and why, one reason per way.
    local function writeWith(slot, types, done)
        local why = {}
        for _, way in ipairs(WAYS) do
            local ok, err = pcall(way.write, slot, types)
            if done(slot) then
                if WAYS[1] ~= way then
                    for i, w in ipairs(WAYS) do if w == way then table.remove(WAYS, i); break end end
                    table.insert(WAYS, 1, way)
                end
                return true, way.name
            end
            why[#why + 1] = way.name .. ": " .. (ok and "written but not read back (" .. describeFilter(slot) .. ")" or tostring(err))
        end
        return false, table.concat(why, "; ")
    end
    local function writeFilter(slot) return writeWith(slot, { AMMO }, holds) end
    local function clearFilter(slot) return writeWith(slot, {}, isClear) end

    -- Only remove the exact restriction Palished writes. Leave item-specific
    -- rules or combined filters from other mods alone.
    local function releaseFilter(P, common, index)
        local slot = slotAt(common, index)
        if not slot then return end
        local ok, a, b, ids = pcall(filterOf, slot)
        if not ok or #a ~= 1 or a[1] ~= AMMO or b ~= 0 or ids ~= 0 then return end
        local cleared, why = clearFilter(slot)
        if not cleared then
            log(string.format("Ammo slot: player %d could not release slot %d (%s)", P.n, index, why))
        end
    end

    local function newPlayer()
        ordinal = ordinal + 1
        return { n = ordinal, tick = 0, rewrites = 0 }   -- P.slot: the player's ammo slot (his last), nil until seen
    end
    -- The cap on rewrites applies only to this login and container.
    local function fresh(P)
        P.rewrites, P.failedAt, P.seen, P.foreign = 0, nil, nil, nil
        P.saidGiveUp, P.saidFail, P.saidStart, P.saidNoSlot = nil, nil, nil, nil
        P.extra, P.slot = nil, nil
        P.common = nil   -- the container the sort keeper may read through the player's id: a new login has another
    end
    -- UE4SS proxies of one object are not equal under ==, so the container is told by its address.
    local function addressOf(common)
        local ok, a = pcall(function() return common:GetAddress() end)
        if ok and a ~= nil then return a end
        return nil
    end

    -- The ammo slot moves from `old` to `new` (the container has `size` slots): the filter is cleared on the old one,
    -- read back; the new one starts its own rewrite count and its own sayings. Nothing is moved: ammo in `old` stays.
    local function moveSlot(P, common, old, new, size)
        local cleared
        local was = slotAt(common, old)
        if not was then cleared = "the old slot is not there to clear"
        elseif isClear(was) then cleared = "its filter was already clear"
        else
            local done, how = clearFilter(was)
            cleared = done and ("its filter is cleared (" .. how .. ") and read back: " .. describeFilter(was))
                or ("its filter could not be cleared: " .. how)
        end
        P.rewrites, P.failedAt, P.foreign = 0, nil, nil
        P.saidGiveUp, P.saidFail, P.saidNoSlot = nil, nil, nil
        P.saidStart = true
        -- A slot that is gone keeps nothing (the extra slot is given back only empty, server_slot_back.lua).
        local kept = was and string.format("ammo already in slot %d stays there until the player moves it; ", old) or ""
        log(string.format("Ammo slot: player %d: the inventory %s to %d slots; the ammo slot moves from slot %d to slot %d (%s%s)",
            P.n, new > old and "grew" or "shrank", size, old, new, kept, cleared))
    end

    -- The player's ammo slot is his last Common slot, read at each tick.
    local function ensureFilter(P, common)
        local size = #common.ItemSlotArray
        local want = size - 1
        local slot = want >= 0 and slotAt(common, want) or nil
        if not slot then
            if not P.saidNoSlot then
                P.saidNoSlot = true
                log(string.format("Ammo slot: player %d: the Common container has no last slot yet (%d slots); waiting", P.n, size))
            end
            return
        end
        P.saidNoSlot = nil
        if P.slot ~= want then
            if P.slot ~= nil then moveSlot(P, common, P.slot, want, size) end
            P.slot = want
        end
        local SLOT = want
        if not P.saidStart then
            P.saidStart = true
            log(string.format("Ammo slot: player %d: slot %d filter at first sight: %s", P.n, SLOT, describeFilter(slot)))
        end
        if holds(slot) then P.failedAt = nil; return end
        if P.rewrites >= MAX_REWRITES then
            if not P.saidGiveUp then
                P.saidGiveUp = true
                log(string.format("Ammo slot: player %d: the slot %d filter was reset %d times; it is left alone for the rest of this run", P.n, SLOT, P.rewrites))
            end
            return
        end
        if P.failedAt and P.tick - P.failedAt < RETRY_TICKS then return end
        local wrote, how = writeFilter(slot)
        if wrote then
            P.failedAt = nil
            P.rewrites = P.rewrites + 1
            F.rewrites = F.rewrites + 1
            if P.rewrites == 1 then
                log(string.format("Ammo slot: player %d: slot %d filter written (%s) and read back: %s", P.n, SLOT, how, describeFilter(slot)))
            elseif P.rewrites <= 3 then
                log(string.format("Ammo slot: player %d: slot %d filter was gone and is written again (%s), %d times in this run", P.n, SLOT, how, P.rewrites))
            end
        else
            P.failedAt = P.tick
            if not P.saidFail then
                P.saidFail = true
                log(string.format("Ammo slot: player %d: the slot %d filter could not be written: %s (tried again every %d s, said once)", P.n, SLOT, how, RETRY_TICKS))
            end
        end
    end

    -- ---- where the ammo sits ----
    local function line(text)
        if F.lines < MAX_LINES then
            F.lines = F.lines + 1
            log(text)
            if F.lines == MAX_LINES then log("Ammo slot: " .. MAX_LINES .. " arrival lines written; the rest of this run is not logged") end
        end
    end
    local function held(entry)
        return entry and string.format("%s x%d", entry.name, entry.count) or "nothing"
    end

    -- Diagnostics only. Preserve the first snapshot per login, then stop
    -- reading stacks once this session can no longer log their changes.
    local function look(P, common)
        local SLOT = P.slot
        if SLOT == nil or (P.seen and F.lines >= MAX_LINES) then return end
        local slots = common.ItemSlotArray
        local now, inSlot = {order = {}}, nil
        for i = 1, #slots do
            local s = slots[i]
            if valid(s) then
                local count = s.StackCount
                if count > 0 then
                    local name = s.ItemId.StaticId:ToString()
                    local t = typeA(name)
                    if t == nil then return end -- retry once the data is ready
                    local index = i - 1
                    if t == AMMO or index == SLOT then
                        local entry = { name = name, count = count, ammo = t == AMMO }
                        if index == SLOT then inSlot = entry end
                        if entry.ammo then now[index] = entry; now.order[#now.order + 1] = index end
                    end
                end
            end
        end
        local before = P.seen
        P.seen = now
        if not before then
            log(string.format("Ammo slot: player %d seen: %d slots, slot %d holds %s, ammo stacks in slots %s", P.n, #slots, SLOT, held(inSlot),
                #now.order > 0 and table.concat(now.order, ", ") or "none"))
        else
            -- Both snapshots already follow the container's slot order.
            for _, index in ipairs(now.order) do
                local e, was = now[index], before[index]
                local added
                if not was or was.name ~= e.name then added = e.count
                elseif e.count > was.count then added = e.count - was.count end
                if added then
                    line(string.format("Ammo slot: %s +%d landed in slot %d (slot %d held %s; player %d)", e.name, added, index, SLOT, held(inSlot), P.n))
                end
            end
            for _, index in ipairs(before.order) do
                local was, e = before[index], now[index]
                if not e or e.name ~= was.name then
                    line(string.format("Ammo slot: %s x%d left slot %d (slot %d holds %s; player %d)", was.name, was.count, index, SLOT, held(inSlot), P.n))
                end
            end
        end
        if inSlot and not inSlot.ammo then
            if P.foreign ~= inSlot.name then
                P.foreign = inSlot.name
                line(string.format("Ammo slot: slot %d of player %d holds %s, which is not ammo (the filter does not move it out)", SLOT, P.n, held(inSlot)))
            end
        else
            P.foreign = nil
        end
    end

    local function isServer()
        if authority ~= nil then return authority end
        local mgr, kismet = playerManager(), find(KISMET)
        if not mgr or not kismet then return nil end
        authority = kismet:IsServer(mgr) == true
        if not authority then log("Ammo slot: this is a client of a server; the ammo slot belongs to the server and stays idle here") end
        return authority
    end

    -- The sort is its own file, as the extra slot is: one that does not load leaves the ammo slot as it was, and says so.
    -- Where the game's sort moves the ammo out of the last slot, it is put back (server_ammo_sort.lua, 19 Dec 2026). It is
    -- told what this file knows: the authority, the item kinds, the players by the address of their Common container.
    local sort = nil
    if cfg.enabled then
        local lend = {
            authority = function() return authority end,
            typeA = typeA, commonOfData = commonOfData, addressOf = addressOf,
            playerOfCommon = function(address)
                for _, P in pairs(players) do if P.commonAt == address then return P end end
                return nil
            end,
            playerByUId = function(uid) return players[key({ ID = uid })] end,
        }
        local ok, made = pcall(function() return require("server_ammo_sort")(E, lend) end)
        if ok then sort = made
        else log("Ammo slot: the sort keeper could not be loaded (" .. tostring(made):gsub("%s+", " ") .. "); a sort moves the ammo out of its slot as before") end
    end
    F.sort = sort

    -- The cost of the tick, said so that the first try in game can tell whether the one-second scan is cheap enough:
    -- the worst and the mean tick of each minute, every minute for the first ten minutes of a run, later only a
    -- minute that held a tick of COST_SLOW_MS or more, and at most COST_MAX_LINES lines in all.
    local function noteCost(seconds, count)
        local t = (E.now or os.time)()
        cost.start = cost.start or t
        cost.at = cost.at or t
        local ms = seconds * 1000
        cost.worst = math.max(cost.worst, ms)
        cost.total, cost.ticks, cost.players = cost.total + ms, cost.ticks + 1, count
        if t - cost.at < COST_WINDOW then return end
        if cost.lines < COST_MAX_LINES and (t - cost.start < COST_ALWAYS or cost.worst >= COST_SLOW_MS) then
            cost.lines = cost.lines + 1
            log(string.format("Ammo slot: tick cost in the last %d s: worst %.2f ms, mean %.2f ms over %d ticks, %d players in the last", t - cost.at,
                cost.worst, cost.total / cost.ticks, cost.ticks, cost.players))
        end
        cost.at, cost.worst, cost.total, cost.ticks = t, 0, 0, 0
    end

    function F.tick()
        if not isServer() then return end
        if sort then sort.tick() end
        -- P.common (set below, for the sort keeper's way through the player's id) lives one tick: a player the tick no longer finds
        -- a Common container for, or not at all, keeps no container from a previous login or world.
        for _, P in pairs(players) do P.common = nil end
        local mgr = playerManager()
        if not mgr then return end
        local began = clock()
        local accounts = {}
        mgr.PlayerAccountMap:ForEach(function(_, v) accounts[#accounts + 1] = value(v) end)
        local served = 0
        for _, account in ipairs(accounts) do
            if valid(account) then
                local id = key({ ID = account.PlayerUId })
                local common = commonOf(account)
                if common then
                    local P = players[id]
                    if not P then P = newPlayer(); players[id] = P end
                    local at = addressOf(common)
                    if at ~= nil and P.commonAt ~= at then
                        if P.commonAt ~= nil then fresh(P) end
                        P.commonAt = at
                    end
                    P.tick = P.tick + 1
                    P.common = common   -- for the sort's way through the player's id (server_ammo_sort.lua)
                    served = served + 1
                    local ready = not cfg.extraSlot
                    if extra then
                        local ok, result = pcall(extra.serve, P, account, common, releaseFilter)
                        if ok then ready = result
                        else
                            extra = nil
                            log("Ammo slot: the extra slot stopped for this run: " .. tostring(result))
                        end
                    end
                    if ready then
                        ensureFilter(P, common)
                        look(P, common)
                    elseif P.slot then
                        releaseFilter(P, common, P.slot)
                        P.slot = nil
                    end
                end
            end
        end
        noteCost(clock() - began, served)
    end

    -- A new map: the player manager of the old world is forgotten and searched again 30 s later at the earliest;
    -- "is this the server" is asked again; every container is new, so what was seen is seen again from a clean slate.
    function F.forget()
        forgetManager(); authority = nil
        if sort then sort.forget() end
        for _, P in pairs(players) do fresh(P); P.commonAt = nil end
        if extra then extra.forget() end
    end

    function F.start()
        if not cfg.enabled then return false end
        if E.onMapLoad then E.onMapLoad(F.forget) end
        E.every(1000, F.tick)
        if extra then log("Ammo slot: the extra slot is on: each player's inventory gets one slot more than the game gives (turn ammoExtraSlot off to give it back)") end
        -- Offered only now that everything above went well: Palished draws the slot when it reads this.
        if E.link then
            local ok, err = pcall(E.link.offer, "ammoSlot", AMMO_LAST)
            if not ok then log("Ammo slot: the link refused the offer, so Palished is not told: " .. tostring(err)) end
        else
            log("Ammo slot: no link in this run, so Palished is not told about the slot")
        end
        return true
    end

    return F
end
