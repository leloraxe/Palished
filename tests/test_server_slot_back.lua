-- The way back from the extra slot (server_slot_back.lua) on a fake engine whose slot list acts as the loader's did on the
-- Palworld 1.1 server copy (15 Dec 2026): it grows when a place one past its end is written, empties with Empty(), and a
-- READ one past its end adds an empty place too, so any such read shows up as a list one longer than it should be.
-- The count is a fake of server_ammo_extra.lua's (E.count): each player says what the game gives him.
-- Run: lua tests/test_server_slot_back.lua ./
local root = arg[1] or "./"
package.path = root .. "Scripts/?.lua;" .. root .. "tests/support/?.lua;" .. package.path
local checks = 0
local function check(cond, what) checks = checks + 1; if not cond then error("FAILED: " .. what, 2) end end
local function eq(a, b, what) check(a == b, what .. " (got " .. tostring(a) .. ", wanted " .. tostring(b) .. ")") end

local addresses = 0
local function object(name, members)
    addresses = addresses + 1
    local state = { alive = true, address = 0x10000 + addresses * 8 }
    local proxy = {}
    setmetatable(proxy, {
        __index = function(_, k)
            if k == "IsValid" then return function(self) assert(self == proxy, "IsValid called with a dot"); return state.alive end end
            assert(state.alive, "a dead object was used: " .. name .. "." .. tostring(k))
            if k == "GetFullName" then return function() return name end end
            if k == "GetAddress" then return function(self) assert(self == proxy, "GetAddress called with a dot"); return state.address end end
            local v = members[k]
            assert(v ~= nil, "unknown member " .. name .. "." .. tostring(k))
            if type(v) == "function" then return function(self, ...) assert(self == proxy, k .. " called with a dot"); return v(...) end end
            return v
        end,
        __newindex = function(_, k) error("the mod may not write " .. name .. "." .. tostring(k)) end,
        __state = state,
    })
    return proxy
end
local NULL = object("null", {}); getmetatable(NULL).__state.alive = false
local function param(v) return { get = function() return v end } end
local function guid(n) return { A = n, B = -n, C = 7, D = 0x7FFFFFFF } end

local W
-- The loader's TArray of slot objects, as seen on the server copy.
local function newList(items)
    local list = { items = items, pastEndReads = 0 }
    local proxy = {}
    setmetatable(proxy, {
        __len = function() return #list.items end,
        __index = function(_, k)
            if k == "Empty" then return function(self) assert(self == proxy, "Empty called with a dot"); list.items = {} end end
            if type(k) ~= "number" then error("TArray index out of range.") end
            local n = #list.items
            if k >= 1 and k <= n then return list.items[k] end
            if k == n + 1 then list.pastEndReads = list.pastEndReads + 1; list.items[n + 1] = NULL; return NULL end
            error("TArray index out of range.")
        end,
        __newindex = function(_, k, v)
            local n = #list.items
            if W.listMode == "refuses" and k == n + 1 then error("TArray index out of range.") end
            -- a rebuild that loses a place without saying so: once, or ("dropsAlways") also when the list is put back
            if (W.listMode == "drops" and not W.dropped or W.listMode == "dropsAlways") and n == 2 and k == 3 then W.dropped = true; return end
            if k >= 1 and k <= n + 1 then list.items[k] = v; return end
            error("TArray index out of range.")
        end,
    })
    list.proxy = proxy
    return list
end

local function newSlot(index)
    local s = { index = index, name = nil, count = 0 }
    s.object = object("slot" .. index, setmetatable({}, { __index = function(_, k)
        if k == "SlotIndex" then return s.index end
        if k == "StackCount" then return s.count end
        if k == "ItemId" then return { StaticId = { ToString = function() return s.name end } } end
    end }))
    return s
end

-- A player: `size` Common slots; the game gives him `total` with `pouches` pouches (or `total` false: a pouch with an odd value).
local function newPlayer(n, size, total, pouches)
    local p = { n = n, slots = {}, total = total, pouches = pouches == nil and 4 or pouches, sorts = 0 }
    local items = {}
    for i = 0, size - 1 do p.slots[#p.slots + 1] = newSlot(i); items[#items + 1] = p.slots[#p.slots].object end
    p.list = newList(items)
    p.common = object("common" .. n, { ID = { ID = guid(2000 + n) }, ItemSlotArray = p.list.proxy })
    p.data = object("inventoryData" .. n, {
        MyInventoryInfo = { CommonContainerId = { ID = guid(2000 + n) } },
        InventoryMultiHelper = object("helper" .. n, { Containers = { NULL, p.common } }),
        -- The game's sort: the stacks packed from the first slot, in slot order; nothing made or lost.
        RequestSortInventory_ServerInternal = function()
            p.sorts = p.sorts + 1
            if W.sortMode == "raises" then error("the sort refused") end
            local held = {}
            for _, s in ipairs(p.slots) do if s.count > 0 then held[#held + 1] = { s.name, s.count }; s.name, s.count = nil, 0 end end
            for i, h in ipairs(held) do p.slots[i].name, p.slots[i].count = h[1], h[2] end
        end,
    })
    p.account = object("account" .. n, { PlayerUId = guid(n), InventoryData = p.data })
    return p
end
local function put(p, index, name, count) p.slots[index + 1].name, p.slots[index + 1].count = name, count end
local function totals(p)
    local t, out = {}, {}
    for _, s in ipairs(p.slots) do if s.count > 0 then t[s.name] = (t[s.name] or 0) + s.count end end
    for name, c in pairs(t) do out[#out + 1] = name .. "=" .. c end
    table.sort(out)
    return table.concat(out, " ")
end
-- The list's objects are the first `n` slots, in order.
local function firstSlots(p, n)
    local items = p.list.items
    if #items ~= n then return false end
    for i = 1, n do if items[i] ~= p.slots[i].object then return false end end
    return true
end

local function newWorld(opts)
    W = { server = true, logs = {}, loops = {}, players = {}, forgetters = {}, time = 1000, countReady = true }
    for k, v in pairs(opts or {}) do W[k] = v end
    local manager = object("PalPlayerManager /Game/Pal/Maps/MainWorld.PalPlayerManager_1", {
        PlayerAccountMap = { ForEach = function(self, fn)
            for _, p in ipairs(W.players) do fn(param(guid(p.n)), param(p.account)) end
        end },
    })
    local default = object("PalPlayerManager /Script/Pal.Default__PalPlayerManager", {})
    local kismet = object("Default__KismetSystemLibrary", { IsServer = function(ctx) assert(ctx == manager); return W.server end })
    _G.FindAllOf = function(class) assert(class == "PalPlayerManager", "unexpected FindAllOf " .. tostring(class)); return { default, manager } end
    _G.StaticFindObject = function(path)
        if path == "/Script/Engine.Default__KismetSystemLibrary" then return kismet end
        error("unexpected StaticFindObject " .. tostring(path))
    end
    local byAccount = function(account) for _, p in ipairs(W.players) do if p.account == account then return p end end end
    local count = {
        keyItemsOf = function(account) local p = byAccount(account); return p.data, p end,
        gameCount = function(p)
            if not W.countReady then return nil end
            if p.total == false then return false, "AdditionalInventory_001 gives 2.5 slots" end
            local owned = {}
            for i = 1, p.pouches do owned[i] = { name = "pouch" .. i } end
            return p.total, owned
        end,
        given = function(total, owned) return string.format("the %d the game gives him (%d pouches)", total, #owned) end,
        forget = function() W.countForgot = (W.countForgot or 0) + 1 end,
    }
    local env = {
        settings = { ammoSlot = { giveBack = W.giveBack ~= false } },
        valid = function(o) return o ~= nil and o:IsValid() end,
        log = function(s) W.logs[#W.logs + 1] = s end,
        every = function(ms, fn) W.loops[#W.loops + 1] = { ms = ms, fn = fn } end,
        onMapLoad = function(fn) W.forgetters[#W.forgetters + 1] = fn end,
        now = function() return W.time end,
        count = count,
    }
    W.B = dofile(root .. "Scripts/server_slot_back.lua")(env)
    return W.B
end
local function ticks(n) for _ = 1, n do W.B.tick() end end
local function logged(pattern)
    local n = 0
    for _, l in ipairs(W.logs) do if l:find(pattern) then n = n + 1 end end
    return n
end

-- settings: off is the way back; on, or a missing line, keeps the slot; the shipped config.lua keeps it on
do
    local S = dofile(root .. "Scripts/server.lua")
    eq(S.settings({ ammoSlot = true, ammoExtraSlot = false }).ammoSlot.giveBack, true, "ammoExtraSlot = false gives the slot back")
    eq(S.settings({ ammoSlot = true, ammoExtraSlot = true }).ammoSlot.giveBack, false, "on keeps it")
    eq(S.settings({ ammoSlot = true }).ammoSlot.giveBack, false, "a missing line keeps it")
    eq(S.settings({ ammoSlot = false, ammoExtraSlot = false }).ammoSlot.giveBack, true, "the ammo slot off does not stop the way back")
    eq(dofile(root .. "config.lua").ammoExtraSlot, true, "the shipped config.lua keeps the extra slot on")
end

-- 1. Off: no loop, nothing said, nothing touched
do
    local B = newWorld({ giveBack = false })
    local p = newPlayer(1, 67, 66); W.players = { p }
    eq(B.start(), false, "does not start"); eq(#W.loops, 0, "no loop"); eq(#W.logs, 0, "nothing said")
end

-- 2. One slot more, the last one empty: it goes after the first ticks; the same slot objects stay, in order
do
    local B = newWorld()
    local p = newPlayer(1, 67, 66); put(p, 0, "Arrow", 30); put(p, 40, "Wood", 5); W.players = { p }
    local before = totals(p)
    check(B.start(), "starts"); eq(#W.loops, 1, "one loop"); eq(W.loops[1].ms, 1000, "once a second")
    eq(logged("^Ammo slot: the extra slot is off: each player who has it gets it back at this load"), 1, "said at start")
    ticks(3); eq(#p.list.items, 67, "not at once: his key items load first")
    ticks(1)
    check(firstSlots(p, 66), "the list is the first 66 slot objects, in order")
    eq(totals(p), before, "every item where it was"); eq(p.sorts, 0, "no sort for an empty last slot")
    eq(logged("^Ammo slot: the extra slot is given back: player 1 went from 67 to 66 inventory slots, the 66 the game gives him %(4 pouches%)$"), 1, "said")
    eq(logged("^Ammo slot: the way back looked at every player of this world: 1 got the extra slot back, 0 keep it until a later load$"), 1, "summed up")
    ticks(100); eq(#p.list.items, 66, "once: 66 stays 66"); eq(#W.logs, 3, "nothing more said")
    eq(p.list.pastEndReads, 0, "the list is never read past its end")
end

-- 3. The last slot holds something (PK's copy: money in the last slot): the game's sort frees it, then it goes; nothing lost
do
    local B = newWorld()
    local p = newPlayer(1, 67, 66); put(p, 0, "Arrow", 3499); put(p, 11, "PalSphere", 127); put(p, 66, "Money", 3867166); W.players = { p }
    local before = totals(p)
    B.start(); ticks(4)
    eq(p.sorts, 1, "the game's sort ran once"); check(firstSlots(p, 66), "66 slots, the same objects")
    eq(totals(p), before, "every item kept"); eq(p.slots[3].name, "Money", "the money is moved forward by the sort")
    eq(logged("went from 67 to 66 inventory slots, .* %(the game's sort ran first, to free his last slot%)$"), 1, "said, with the sort")
end

-- 4. A full inventory: the sort cannot free the last slot, so it stays, and that is said; the sum says one kept it
do
    local B = newWorld()
    local p = newPlayer(1, 67, 66); W.players = { p }
    for i = 0, 66 do put(p, i, "Stone", 9) end
    local before = totals(p)
    B.start(); ticks(4)
    eq(p.sorts, 1, "the sort was tried"); check(firstSlots(p, 67), "67 slots stay"); eq(totals(p), before, "nothing moved out")
    eq(logged("^Ammo slot: player 1: his inventory is full, so his extra slot stays until a later load with a slot free$"), 1, "said")
    eq(logged("0 got the extra slot back, 1 keep it until a later load$"), 1, "summed up")
end

-- 5. The sort fails: the slot stays, said
do
    local B = newWorld({ sortMode = "raises" })
    local p = newPlayer(1, 67, 66); put(p, 66, "Money", 5); W.players = { p }
    B.start(); ticks(4)
    check(firstSlots(p, 67), "67 slots stay"); eq(p.slots[67].count, 5, "the money stays in the last slot")
    eq(logged("^Ammo slot: player 1: his last slot holds something and the game's sort failed %(.*the sort refused.*%): his extra slot stays until a later load$"), 1, "said")
end

-- 6. Not Palished's one slot: the game's own count, two or more slots more, or one more without any pouch: nothing touched
do
    local B = newWorld()
    local exact, more, nopouch = newPlayer(1, 66, 66), newPlayer(2, 67, 54), newPlayer(3, 43, 42, 0)
    W.players = { exact, more, nopouch }
    B.start(); ticks(10)
    check(firstSlots(exact, 66) and firstSlots(more, 67) and firstSlots(nopouch, 43), "all three untouched")
    eq(logged("^Ammo slot: player 2 has 67 inventory slots, 13 more than the 54 the game gives him %(4 pouches%): not the one extra slot Palished makes, so they stay$"), 1, "the 13 more said")
    eq(logged("^Ammo slot: player 3 has 43 inventory slots, 1 more than the 42 the game gives him %(0 pouches%): not the one extra slot"), 1, "no pouch: said")
    eq(logged("player 1"), 0, "the game's own count: nothing to say")
    eq(logged("0 got the extra slot back, 0 keep it until a later load$"), 1, "summed up")
end

-- 7. A pouch value this mod does not count with: left alone, said once
do
    local B = newWorld()
    local p = newPlayer(1, 67, false); W.players = { p }
    B.start(); ticks(20)
    check(firstSlots(p, 67), "untouched")
    eq(logged("^Ammo slot: player 1: AdditionalInventory_001 gives 2.5 slots, not a number this mod counts with: his inventory is left as it is$"), 1, "said once")
end

-- 8. The list cannot grow from Lua: nothing is emptied, the list is as it was, and the way back stops for the run
do
    local B = newWorld({ listMode = "refuses" })
    local a, b = newPlayer(1, 67, 66), newPlayer(2, 67, 66); W.players = { a, b }
    B.start(); ticks(10)
    check(firstSlots(a, 67) and firstSlots(b, 67), "both lists as they were")
    eq(logged("^Ammo slot: player 1: his extra slot could not be given back: the slot list cannot grow from Lua here %(.*%)%. The way back stops for this run$"), 1, "said")
    eq(logged("player 2"), 0, "and the next player is not tried")
end

-- 9. A rebuild that does not read back: the whole list is put back as it was, said, and the way back stops
do
    local B = newWorld({ listMode = "drops" })
    local p = newPlayer(1, 4, 3); put(p, 0, "Arrow", 2); W.players = { p }
    local before = totals(p)
    B.start(); ticks(4)
    check(firstSlots(p, 4), "the four slots are back, in order"); eq(totals(p), before, "nothing lost")
    eq(logged("could not be given back: the rebuilt list did not read back %(.*%); it is put back as it was%. The way back stops for this run$"), 1, "said")
end

-- 9b. Even the put-back fails: that is said as an ERROR, and nothing more is tried
do
    local B = newWorld({ listMode = "dropsAlways" })
    local p = newPlayer(1, 4, 3); W.players = { p }
    B.start(); ticks(10)
    eq(logged("did not read back %(.*%); ERROR: it could not be put back as it was%. The way back stops for this run$"), 1, "said as an error")
    eq(logged("way back looked at every player"), 0, "no sum after a stop")
end

-- 10. A client of a server: nothing
do
    local B = newWorld({ server = false })
    local p = newPlayer(1, 67, 66); W.players = { p }
    B.start(); ticks(20)
    check(firstSlots(p, 67), "untouched"); eq(#W.logs, 1, "only the start line")
end

-- 11. The item data is not loaded yet: wait; past the limit the player is left for the next load
do
    local B = newWorld({ countReady = false })
    local p = newPlayer(1, 67, 66); W.players = { p }
    B.start(); ticks(50)
    check(firstSlots(p, 67), "waiting")
    W.countReady = true; ticks(1)
    check(firstSlots(p, 66), "then given back")
    local B2 = newWorld({ countReady = false })
    local q = newPlayer(1, 67, 66); W.players = { q }
    B2.start(); ticks(121); W.countReady = true; ticks(5)
    check(firstSlots(q, 67), "past two minutes he is left for the next load")
end

-- 12. A player who joins later is looked at as he joins; a new map looks at everyone again
do
    local B = newWorld()
    local a = newPlayer(1, 66, 66); W.players = { a }
    B.start(); ticks(5)
    eq(logged("1 got") + logged("0 got"), 1, "first sum")
    local b = newPlayer(2, 67, 66); W.players = { a, b }
    ticks(3); check(firstSlots(b, 67), "not at once"); ticks(1); check(firstSlots(b, 66), "the joiner gets it back")
    W.forgetters[1]()
    eq(W.countForgot, 1, "the count forgets its item data too")
    local c = newPlayer(3, 67, 66); W.players = { c }
    W.time = W.time + 31; ticks(4); check(firstSlots(c, 66), "a new world is looked at again")
end

print("test_server_slot_back: " .. checks .. " checks passed")
