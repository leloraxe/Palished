-- The ammo slot keeps its ammo when the player sorts the inventory. Server side, called by server_ammo.lua.
-- Why it is needed (Nexus report and a probe on Palworld 1.1, solo host, 19 Dec 2026): the game's sort packs the CONTENTS of the
-- slots in the Common container's list from the first slot, and the ammo slot is the last one, so Arrow x9 in slot 45 of 46 was in
-- slot 7 after one sort, and the last slot was empty (it kept its filter). A player's sort runs on the game thread as: pre-hook
-- of PalPlayerInventoryData:RequestSortInventory, pre-hook of PalNetworkPlayerComponent:RequestSortInventory_ToServer, the sort,
-- then both post-hooks. The sort is finished when the _ToServer post-hook runs. The sort moves contents between slot objects that
-- stay at their index; it never reads a slot that is not in the list.
-- How: in the _ToServer pre-hook the slot list of the sorter's Common container is rebuilt ONE SHORTER, the way
-- server_slot_back.lua's dropLast does it (Empty, then the same objects back, all but the last), so that the game sorts only the
-- other slots; in the post-hook the SAME slot object is appended again, so the list has its size and the ammo slot its stack.
-- Tried by hand in the probe: the game closed the gap in the grid, the list read 46 again with the same last address, Arrow x9,
-- SlotIndex 45 and the filter, and the inventory screen showed it all right. No item content is ever written (no ItemId, no
-- StackCount): only the list of slot objects changes, and the same object goes back.
-- Between the two hooks the slot object is in no list. That window must not outlive the call: the record of a slot taken out
-- keeps the WHOLE snapshot of the list (every slot object and address); the post-hook puts the slot back, and, if that never runs,
-- the next tick of server_ammo or a map load does (with an ERROR line), after which this module stops for the run. Whenever the
-- list is not exactly the snapshot's first slots, in order, the whole list is rebuilt from the snapshot, never one slot appended.
-- Why server_slot_back.lua's sort is untouched: this module hooks only RequestSortInventory_ToServer, and server_slot_back calls
-- RequestSortInventory_ServerInternal itself from Lua, which does not go through that hook. Separately, the probe saw that a hook
-- on _ServerInternal does not fire for a player's own sort, so it was not used.
-- Acts only where the ammo slot runs (server_ammo.lua starts it: ammoSlot on, the machine that hosts the world, never with
-- Palatable), and only when the last slot holds ammo and is the one server_ammo has filtered; else the game's sort runs as it does.
-- Seen with this module in game (solo host, a click on the inventory's Sort button, 19 Dec 2026): the slot kept Arrow x9, the
-- player was found by the owner chain, and the slot still held the stack a second later.
-- Not observed yet: a dedicated server with a joined client, a full grid, the slot kept outside the list across a garbage
-- collection. The success line says which way found the player; it is said for the first sorts of each player, then once that
-- the rest is not logged.
-- A = what server_ammo.lua lends: authority(), typeA(name), commonOfData(data), addressOf(object), playerOfCommon(address),
-- playerByUId(uid).
local Palished = require("palished")
return function(E, A)
    local valid, log = E.valid, E.log
    local HOOK = "/Script/Pal.PalNetworkPlayerComponent:RequestSortInventory_ToServer"
    local CONTROLLERS = "PalPlayerController"
    local AMMO = 7                    -- EPalItemTypeA::Ammo
    local MAX_TRIES = 3               -- tries to register the hook, then one line and no more
    local RETRY_TICKS = 30            -- ticks (one a second) between two tries
    local MAX_KEPT_LINES = 3          -- kept sorts said per player and login, then one line saying the rest is not
    local X = { held = {}, said = {}, keptBy = {}, registered = false, tries = 0, ticks = 0, gaveUp = false, stopped = nil, kept = 0 }
    local addressOf = A.addressOf

    local function read(fn)
        local ok, v = pcall(fn)
        if ok then return v end
        return nil
    end
    local function once(tag, text)
        if X.said[tag] then return end
        X.said[tag] = true
        log(text)
    end
    -- Said once per player and per login: a new login makes a new container, hence another address.
    local function oncePlayer(P, tag, text)
        local mark = tag .. P.n
        if X.said[mark] == P.commonAt then return end
        X.said[mark] = P.commonAt
        log(text)
    end
    local function stop(why)
        if not X.stopped then X.stopped = why end
    end
    local function nameOf(slot) return slot.ItemId.StaticId:ToString() end

    -- The list holds exactly `n` slot objects, the ones at addresses `at`.
    local function sameList(arr, at, n)
        local ok, same = pcall(function()
            if #arr ~= n then return false end
            for i = 1, n do if addressOf(arr[i]) ~= at[i] then return false end end
            return true
        end)
        return ok and same
    end
    local function contains(arr, address)
        for i = 1, #arr do if addressOf(arr[i]) == address then return true end end
        return false
    end
    -- The whole list as it was before the rebuild (dropLast's putBack): true when it reads back, all `size` slot objects at their
    -- addresses. Sound after a sort too: the game's sort moves contents and leaves the slot objects at their index.
    local function putBack(H)
        if not valid(H.common) then return false end
        for i = 1, H.size do if not valid(H.keep[i]) then return false end end
        local arr = H.common.ItemSlotArray
        pcall(function()
            if #arr ~= 0 then arr:Empty() end
            for i = 1, H.size do arr[i] = H.keep[i] end
        end)
        return sameList(arr, H.at, H.size)
    end

    -- The first kept sorts of a player (per login) are said, then one line says the rest is not.
    local function saidKept(H, n)
        local at = H.P.commonAt
        local rec = X.keptBy[H.P.n]
        if not rec or rec.at ~= at then rec = { at = at, n = 0 }; X.keptBy[H.P.n] = rec end
        rec.n = rec.n + 1
        if rec.n <= MAX_KEPT_LINES then
            log(string.format("Ammo slot: player %d: the sort kept %s x%d in the ammo slot, slot %d (list of %d slots; the player was found by %s)",
                H.P.n, H.name, H.count, H.index, n + 1, H.how))
        elseif rec.n == MAX_KEPT_LINES + 1 then
            log(string.format("Ammo slot: player %d: %d sorts kept the ammo in its slot; further kept sorts are not logged", H.P.n, MAX_KEPT_LINES))
        end
    end

    -- The slot goes back at the end of its list. Called by the post-hook (`who` = "post"), by the pre-hook when its shorter list
    -- did not read back ("pre"), by a hook that raised ("raise"), by the next tick and by a map load. The record always keeps the
    -- whole snapshot: when the list is not exactly the snapshot's first slots, in order, the WHOLE list is rebuilt from the snapshot
    -- (never one slot appended to a list in an unknown state), read back, and the module stops with an ERROR line.
    -- Returns true only for the quiet, expected case.
    local function finish(H, who)
        X.held[H] = nil
        local where = string.format("player %d, slot %d (%s x%d)", H.P.n, H.index, H.name, H.count)
        if not valid(H.common) then
            stop("its container went away")
            log(string.format("Ammo slot: ERROR the sort took the ammo out of its list for %s and the container is gone, so it cannot be put back by this module", where))
            return false
        end
        local arr = H.common.ItemSlotArray
        local n = #arr
        local says = who == "post" and string.format("the list of the sort was %d slots when its post-hook ran, not %d", n, H.size - 1)
            or who == "pre" and "the list of his Common container did not read back one slot shorter"
            or who == "raise" and string.format("a sort hook raised with the list at %d slots", n)
            or who == "tick" and "the post-hook of a sort never ran"
            or "a map loaded before the post-hook of a sort ran"
        local reason
        if sameList(arr, H.at, H.size - 1) then
            if not valid(H.slot) then
                stop("the slot object is gone")
                log(string.format("Ammo slot: ERROR the slot object of %s is gone and cannot be put back (%d slots in the list)", where, n))
                return false
            end
            local appended, err = pcall(function() arr[n + 1] = H.slot end)
            local back = appended and #arr == H.size and read(function() return arr[n + 1] end)
            local good = back and valid(back) and addressOf(back) == H.addr
                and read(function() return nameOf(back) end) == H.name and read(function() return back.StackCount end) == H.count
            if good then
                -- The game counted the carried weight during the sort, without this slot (in game, 19 Dec 2026: NowItemWeight read
                -- 855.58 after a kept sort of Arrow x9 and 855.80 again once the game's own OnUpdateSlotContent was called on the
                -- slot): it is asked to count the slot again. A game call, not a write.
                local told, why = pcall(function() H.common:OnUpdateSlotContent(H.slot) end)
                if not told then
                    once("recount", "Ammo slot: the game's recount after a kept sort failed (" .. tostring(why):gsub("%s+", " ")
                        .. "): the carried weight may lack the ammo slot's stack until the inventory next changes; said once")
                end
                if who == "post" then
                    X.kept = X.kept + 1
                    saidKept(H, n)
                    return true
                end
                stop("a slot taken out did not come back as expected")
                log(string.format("Ammo slot: ERROR %s; the slot of %s was added again at the end of its list (now %d slots, same object, same stack); the ammo slot keeps nothing more through a sort in this run",
                    says, where, #arr))
                return false
            end
            reason = says .. "; the slot did not read back after it was added again (" .. tostring(err) .. ")"
        elseif contains(arr, H.addr) then
            reason = says .. string.format("; the slot of %s is already in its list (%d slots) and is not added twice", where, n)
        else
            reason = says .. string.format("; the list is not the one the slot was taken from (%d slots), for %s", n, where)
        end
        stop("a slot taken out did not come back as expected")
        local whole = putBack(H)
        -- A rebuild that failed stays on record while a later call of the same sort (its post-hook) can still try again.
        if not whole and (who == "pre" or who == "raise") then X.held[H] = true end
        log(string.format("Ammo slot: ERROR %s; the whole list was rebuilt from its record (%d slots; %s); the ammo slot keeps nothing more through a sort in this run",
            reason, H.size, whole and "it reads back whole, same objects in the same order" or "it does NOT read back whole: check the inventory"))
        return false
    end
    local function finishAll(who)
        local all = {}
        for H in pairs(X.held) do all[#all + 1] = H end
        for _, H in ipairs(all) do
            local ok, err = pcall(finish, H, who)
            if not ok then
                stop("a put back raised")
                local whole = read(function() return putBack(H) end)
                log(string.format("Ammo slot: ERROR the slot of player %d could not be put back: %s; the whole list was rebuilt from its record and %s", H.P.n, tostring(err),
                    whole and "reads back whole" or "does NOT read back whole: check the inventory"))
            end
        end
    end

    -- The player who asked, from the hook's component: the owner of its transmitter, else the controller holding that transmitter
    -- (as Growing Grounds' smart_chests.lua does). A controller counts only when ITS transmitter is the component's owner, by
    -- address, on both ways. Returns the controller and how, or nil and why.
    local function controllerOf(component)
        local transmitter = read(function() return component:GetOwner() end)
        if not valid(transmitter) then return nil, "the component has no owner" end
        local wanted = addressOf(transmitter)
        if wanted == nil then return nil, "its transmitter has no address" end
        local function holds(c)
            return valid(c) and read(function()
                local t = c.Transmitter
                return valid(t) and addressOf(t) or nil
            end) == wanted
        end
        local pc = read(function() return transmitter:GetOwner() end)
        if holds(pc) and valid(read(function() return pc.PlayerState end)) then return pc, "the owner chain" end
        local all = read(function() return FindAllOf(CONTROLLERS) end) or {}
        for _, c in ipairs(all) do
            if holds(c) then return c, "a scan of the player controllers" end
        end
        return nil, "no player controller holds its transmitter"
    end
    -- server_ammo's record of the sorting player, his Common container and how he was found; or nil and why.
    local function resolve(component)
        local pc, how = controllerOf(component)
        if not pc then return nil, how end
        local state = read(function() return pc.PlayerState end)
        if not valid(state) then return nil, "the controller has no player state" end
        local data = read(function() return state:GetInventoryData() end)
        local common = valid(data) and read(function() return A.commonOfData(data) end) or nil
        if not common then
            -- the inventory data is not read from the state: the player's id leads to the container server_ammo saw at its last tick
            local P = read(function() return A.playerByUId(state.PlayerUId) end)
            common = P and valid(P.common) and P.common or nil
            if common then how = how .. " and his player id" end
        end
        if not valid(common) then return nil, "his Common container is not found" end
        local at = addressOf(common)
        local P = at ~= nil and A.playerOfCommon(at) or nil
        if not P then return nil, "his Common container is not one server_ammo knows" end
        return P, common, how
    end

    local function onPre(ctx)
        if X.stopped or A.authority() ~= true then return end
        local component = ctx:get()
        local P, common, how = resolve(component)
        if not P then
            once("resolve", "Ammo slot: a player's sort was left to the game: the sorting player is not found (" .. tostring(common) .. "); said once")
            return
        end
        local arr = common.ItemSlotArray
        local size = #arr
        if size < 1 or P.slot ~= size - 1 then return end
        for H in pairs(X.held) do if addressOf(H.common) == P.commonAt then return end end
        local slot = arr[size]
        if not valid(slot) then return end
        local count = slot.StackCount
        if type(count) ~= "number" or count <= 0 then return end
        local name = nameOf(slot)
        local t = A.typeA(name)
        if t == nil then return end
        if t ~= AMMO then
            oncePlayer(P, "foreign", string.format("Ammo slot: player %d: the last slot holds %s x%d, which is not ammo, so the game's sort packs it as it does", P.n, name, count))
            return
        end
        local keep, at = {}, {}
        for i = 1, size do
            keep[i] = arr[i]
            at[i] = valid(keep[i]) and addressOf(keep[i]) or nil
            if at[i] == nil then
                once("list", "Ammo slot: a player's sort was left to the game: slot " .. (i - 1) .. " of his list is not readable; said once")
                return
            end
        end
        local H = { common = common, slot = slot, addr = at[size], at = at, keep = keep, size = size, name = name, count = count, P = P, how = how, index = size - 1 }
        X.held[H] = true
        -- No pcall: a raise goes to guard(), which rebuilds the whole list from the record (finish "raise").
        arr:Empty()
        for i = 1, size - 1 do arr[i] = keep[i] end
        if sameList(arr, at, size - 1) then return end
        finish(H, "pre")   -- the shorter list did not read back: the whole list goes back, and the game sorts it as it does
    end
    local function onPost()
        finishAll("post")
    end
    -- A hook that raises must not leave a slot out of its list.
    local function guard(label, fn, ...)
        local ok, err = pcall(fn, ...)
        if ok then return end
        stop(label .. " raised")
        log(string.format("Ammo slot: ERROR the sort hook (%s) raised: %s", label, tostring(err)))
        finishAll("raise")
    end
    local function pre(ctx) guard("pre", onPre, ctx) end
    local function post() guard("post", onPost) end

    -- Called at the start of each tick of server_ammo, once the authority is known to be this machine: the net under the window,
    -- then the registration of the hooks (never at load: a dedicated server may refuse the hook there).
    function X.tick()
        guard("tick", function() finishAll("tick") end)
        if X.stopped or X.registered or X.gaveUp then return end
        X.ticks = X.ticks + 1
        if X.nextTry and X.ticks < X.nextTry then return end
        X.tries = X.tries + 1
        X.nextTry = X.ticks + RETRY_TICKS
        local ok, err = pcall(RegisterHook, HOOK, pre, post)
        if ok then
            X.registered = true
            log(string.format("Ammo slot: hooked %s (try %d)", HOOK:match(":(.+)$"), X.tries))
        elseif X.tries >= MAX_TRIES then
            X.gaveUp = true
            log(string.format("Ammo slot: the sort could not be hooked after %d tries (%s); a sort moves the ammo out of its slot as it did before", X.tries, tostring(err)))
        end
    end

    -- A new map: a slot still out of its list goes back, with an ERROR line.
    function X.forget()
        finishAll("forget")
    end

    X.pre, X.post = pre, post
    return X
end
