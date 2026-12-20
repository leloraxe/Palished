-- The ammo slot keeps its ammo through the inventory's sort (server_ammo_sort.lua), through the real server_ammo.lua on a fake
-- engine. The fake game sorts as the probe saw it on Palworld 1.1 (19 Dec 2026): a player's sort calls the pre-hook of
-- PalNetworkPlayerComponent:RequestSortInventory_ToServer, packs the CONTENTS of the slot objects that are in the Common list
-- at that moment toward the first slots (the objects and their Permission stay where they are), then calls the post-hook.
-- The loader's list is a TArray double: Empty(), a write one past the end grows it, a read one past the end adds a place.
-- The only property the mod may write on a slot is its Permission: no item content is ever written.
-- Run: lua tests/test_server_ammo_sort.lua ./
local root = arg[1] or "./"
package.path = root .. "Scripts/?.lua;" .. root .. "tests/support/?.lua;" .. package.path
local R = require("pal_rules")
local checks = 0
local function check(cond, what) checks = checks + 1; if not cond then error("FAILED: " .. what, 2) end end
local function eq(a, b, what) check(a == b, what .. " (got " .. tostring(a) .. ", wanted " .. tostring(b) .. ")") end

local HOOK = "/Script/Pal.PalNetworkPlayerComponent:RequestSortInventory_ToServer"
local addresses = 0
local function object(name, members, writable)
    addresses = addresses + 1
    local state = { alive = true, address = 0x10000 + addresses * 8 }
    local proxy = {}
    setmetatable(proxy, {
        __index = function(_, k)
            if k == "IsValid" then return function(self) assert(self == proxy, "IsValid called with a dot"); return state.alive end end
            assert(state.alive, "a dead object was used: " .. name .. "." .. tostring(k))
            if k == "GetFullName" then return function(self) assert(self == proxy); return name end end
            if k == "GetAddress" then return function(self) assert(self == proxy, "GetAddress called with a dot"); return state.address end end
            local v = members[k]
            assert(v ~= nil, "unknown member " .. name .. "." .. tostring(k))
            if type(v) == "function" then
                return function(self, ...) assert(self == proxy, k .. " called with a dot"); return v(...) end
            end
            return v
        end,
        __newindex = function(_, k, v)
            assert(writable and writable[k], "the mod may not write " .. name .. "." .. tostring(k))
            writable[k](v)
        end,
        __state = state,
    })
    return proxy
end
local NULL = object("null", {}); getmetatable(NULL).__state.alive = false
local function param(v) return { get = function(self) assert(type(self) == "table"); return v end } end
local function guid(n) return { A = n, B = -n, C = 7, D = 0x7FFFFFFF } end
_G.FName = function(s) return { fname = s, ToString = function() return s end } end

local KINDS = { Arrow = 7, ShotgunBullet = 7, Stone = 1, Wood = 0 }
local W
local function copy(a) local out = {}; for i = 1, #a do out[i] = a[i] end; return out end

-- The loader's TArray of slot objects.
local function newList(items)
    local list = { items = items, pastEndReads = 0, empties = 0 }
    local proxy = {}
    setmetatable(proxy, {
        __len = function() return #list.items end,
        __index = function(_, k)
            if k == "Empty" then return function(self)
                assert(self == proxy, "Empty called with a dot"); list.empties = list.empties + 1; list.items = {}
                if W.emptyRaises then W.emptyRaises = nil; error("Empty failed") end   -- the list IS empty, and the call raised
            end end
            if type(k) ~= "number" then error("TArray index out of range.") end
            local n = #list.items
            if k >= 1 and k <= n then return list.items[k] end
            if k == n + 1 then list.pastEndReads = list.pastEndReads + 1; list.items[n + 1] = NULL; return NULL end
            error("TArray index out of range.")
        end,
        __newindex = function(_, k, v)
            local n = #list.items
            -- a rebuild that loses a place without saying so, once
            if W.listMode == "drops" and not W.dropped and n == 44 and k == 45 then W.dropped = true; return end
            -- the add at the end of a list one slot short, which reads back as nothing, once
            if W.dropAppend and n == 45 and k == 46 then W.dropAppend = nil; return end
            -- writes that raise: the first `failWrites` of them
            if (W.failWrites or 0) > 0 then W.failWrites = W.failWrites - 1; error("TArray write failed") end
            if k >= 1 and k <= n + 1 then list.items[k] = v; return end
            error("TArray index out of range.")
        end,
    })
    list.proxy = proxy
    return list
end

-- One Common slot: a stack of an item (or nothing) and a Permission the mod can write (the whole struct only).
local function newSlot(index)
    local s = { index = index, name = nil, count = 0, A = {}, B = {}, ids = {} }
    local perm = object("permission", setmetatable({}, { __index = function(_, k)
        if k == "PermissionTypeA" then return copy(s.A) end
        if k == "PermissionTypeB" then return copy(s.B) end
        if k == "PermissionItemStaticIds" then return copy(s.ids) end
    end }))
    s.object = object("slot" .. index, setmetatable({}, { __index = function(_, k)
        if k == "SlotIndex" then return s.index end
        if k == "StackCount" then return s.count end
        if k == "ItemId" then return { StaticId = { ToString = function() assert(s.name, "the name of an empty slot was read"); return s.name end } } end
        if k == "Permission" then return perm end
    end }), { Permission = function(v) s.A, s.B, s.ids = copy(v.PermissionTypeA), {}, {} end })
    return s
end

local function newPlayer(n, size)
    local p = { n = n, slots = {}, byObject = {}, sorts = 0, updates = {} }
    local items = {}
    for i = 0, size - 1 do
        local s = newSlot(i)
        p.slots[#p.slots + 1] = s; p.byObject[s.object] = s; items[#items + 1] = s.object
    end
    p.list = newList(items)
    p.common = object("common" .. n, { ID = { ID = guid(2000 + n) }, ItemSlotArray = p.list.proxy,
        -- the game's own recount of a slot (weight, ammo count): which slot it was asked for, and whether it refuses
        OnUpdateSlotContent = function(slot) p.updates[#p.updates + 1] = slot; if p.updateRaises then error("update refused") end end })
    p.data = object("inventoryData" .. n, {
        MyInventoryInfo = { CommonContainerId = { ID = guid(2000 + n) } },
        InventoryMultiHelper = object("helper" .. n, { Containers = { NULL, p.common } }),
        -- The game's own sort, as server_slot_back.lua asks for it: no hook sees this call.
        RequestSortInventory_ServerInternal = function() p.sorts = p.sorts + 1; W.gameSort(p) end,
    })
    p.account = object("account" .. n, { PlayerUId = guid(n), InventoryData = p.data })
    p.state = object("playerState" .. n, { PlayerUId = guid(n), GetInventoryData = function()
        if W.noStateData then return NULL end
        return p.data
    end })
    p.transmitter = object("transmitter" .. n, { GetOwner = function()
        if W.noOwner then return NULL end
        return W.ownerOf and W.ownerOf[n] or p.controller
    end })
    p.controller = object("controller" .. n, { PlayerState = p.state, Transmitter = p.transmitter })
    p.component = object("component" .. n, { GetOwner = function() return p.transmitter end })
    return p
end
local function put(p, index, name, count)
    local s = p.slots[index + 1]
    s.name, s.count = count > 0 and name or nil, count
end
local function grow(p)
    local s = newSlot(#p.slots)
    p.slots[#p.slots + 1] = s; p.byObject[s.object] = s
    p.list.items[#p.list.items + 1] = s.object
    return s
end
local function last(p) return p.slots[#p.slots] end
-- What is in the LIST, not in the player's table of slots: a slot object that fell out of the list is not counted.
local function totals(p)
    local t, out = {}, {}
    for _, o in ipairs(p.list.items) do
        local s = p.byObject[o]
        if s and s.count > 0 then t[s.name] = (t[s.name] or 0) + s.count end
    end
    for name, c in pairs(t) do out[#out + 1] = name .. "=" .. c end
    table.sort(out)
    return table.concat(out, " ")
end
-- The list is the player's slot objects, in order, all of them.
local function whole(p)
    local items = p.list.items
    if #items ~= #p.slots then return false end
    for i = 1, #items do if items[i] ~= p.slots[i].object then return false end end
    return true
end
local function grid(p, upTo)
    local out = {}
    for i = 1, upTo do local s = p.slots[i]; out[#out + 1] = s.count > 0 and (s.name .. s.count) or "-" end
    return table.concat(out, " ")
end

local function newWorld(opts)
    W = { server = true, logs = {}, loops = {}, players = {}, forgetters = {}, time = 1000, hooks = {}, hookCalls = 0, pre = 0 }
    for k, v in pairs(opts or {}) do W[k] = v end
    -- The game's sort: the contents of the objects in the list, packed toward the first of them; objects and Permission stay.
    function W.gameSort(p)
        local held = {}
        for _, o in ipairs(p.list.items) do
            local s = p.byObject[o]
            if s.count > 0 then held[#held + 1] = { s.name, s.count }; s.name, s.count = nil, 0 end
        end
        for i, h in ipairs(held) do local s = p.byObject[p.list.items[i]]; s.name, s.count = h[1], h[2] end
    end
    local map = { Find = function(self, key)
        local t = KINDS[key.fname]
        if t == nil then error("Map key not found.") end
        return param(object("item " .. key.fname, { TypeA = t }))
    end }
    local asset = object("DA_StaticItemDataAsset", { StaticItemDataMap = map })
    local manager = object("PalPlayerManager /Game/Pal/Maps/MainWorld.PalPlayerManager_1", {
        PlayerAccountMap = { ForEach = function(self, fn)
            for _, p in ipairs(W.players) do fn(param(guid(p.n)), param(p.account)) end
        end },
    })
    local default = object("PalPlayerManager /Script/Pal.Default__PalPlayerManager", {})
    local kismet = object("Default__KismetSystemLibrary", { IsServer = function(ctx) assert(ctx == manager); return W.server end })
    _G.FindAllOf = function(class)
        if class == "PalPlayerController" then
            local out = {}
            for _, p in ipairs(W.players) do out[#out + 1] = p.controller end
            return out
        end
        assert(class == "PalPlayerManager", "unexpected FindAllOf " .. tostring(class))
        return { default, manager }
    end
    _G.StaticFindObject = function(path)
        if path == "/Game/Pal/DataAsset/Item/DA_StaticItemDataAsset.DA_StaticItemDataAsset" then return asset end
        if path == "/Script/Engine.Default__KismetSystemLibrary" then return kismet end
        error("unexpected StaticFindObject " .. tostring(path))
    end
    _G.RegisterHook = function(path, pre, post)
        W.hookCalls = W.hookCalls + 1
        if W.hookRaises then error("no such function") end
        W.hooks[path] = { pre = pre, post = post }
    end
    local env = {
        settings = R.settings({ ammoSlot = { enabled = true, extraSlot = false } }),
        valid = function(o) return o ~= nil and o:IsValid() end,
        log = function(s) W.logs[#W.logs + 1] = s end,
        every = function(ms, fn) W.loops[#W.loops + 1] = { ms = ms, fn = fn } end,
        onMapLoad = function(fn) W.forgetters[#W.forgetters + 1] = fn end,
        now = function() return W.time end,
    }
    W.env = env
    W.F = dofile(root .. "Scripts/server_ammo.lua")(env)
    return W.F
end
local function ticks(n) for _ = 1, n do W.F.tick() end end
local function logged(pattern)
    local n = 0
    for _, l in ipairs(W.logs) do if l:find(pattern) then n = n + 1 end end
    return n
end
-- One player's sort, through the hooks the mod registered (none registered: the game's sort alone).
local function sort(p, opts)
    local h = W.hooks[HOOK]
    local ctx = param(p.component)
    if h then h.pre(ctx) end
    W.gameSort(p)
    if opts and opts.between then opts.between(p) end
    if h and not (opts and opts.noPost) then h.post(ctx) end
end
-- A world with one player: 46 slots, Arrow x9 in the last, a gap in the grid, the hook registered, the filter written.
local function usual(opts)
    local F = newWorld(opts)
    local p = newPlayer(1, 46)
    put(p, 45, "Arrow", 9); put(p, 10, "Wood", 5); put(p, 20, "Stone", 3); put(p, 30, "Wood", 2)
    W.players = { p }
    check(F.start(), "starts")
    ticks(1)
    return F, p
end

-- 1. Ammo in the last slot, a gap in the grid: the sort packs the grid, the last slot keeps the same object, item and count.
do
    local _, p = usual()
    local object, before = last(p).object, totals(p)
    eq(p.slots[46].A[1], 7, "the last slot has the ammo filter")
    sort(p)
    check(p.list.items[46] == object, "the last slot is the same object")
    eq(last(p).name, "Arrow", "it still holds Arrow"); eq(last(p).count, 9, "x9")
    eq(last(p).A[1], 7, "and its filter")
    eq(grid(p, 4), "Wood5 Stone3 Wood2 -", "the grid is packed from the first slot")
    eq(totals(p), before, "every item total is unchanged")
    check(whole(p), "the list has all its slots, in order"); eq(#p.list.items, 46, "46 again")
    eq(p.list.pastEndReads, 0, "no read past the end of the list")
    eq(logged("^Ammo slot: player 1: the sort kept Arrow x9 in the ammo slot, slot 45 %(list of 46 slots; the player was found by the owner chain%)$"), 1, "one success line")
    eq(logged("ERROR"), 0, "and no ERROR")
    -- the game counted the weight without the slot during the sort: it is asked to count that slot again, once
    eq(#p.updates, 1, "the game's recount is asked once"); check(p.updates[1] == object, "for the ammo slot's object")
    -- it holds for the next sorts, and the tick finds nothing out of place
    sort(p); sort(p)
    eq(#p.updates, 3, "and once per kept sort")
    eq(logged("the sort kept Arrow x9"), 3, "each sort says so"); eq(last(p).count, 9, "still there")
    local n = #W.logs; ticks(30); eq(#W.logs, n, "nothing else is said")
    eq(logged("^Ammo slot: hooked RequestSortInventory_ToServer %(try 1%)$"), 1, "the hook is registered, and said")
    eq(W.hookCalls, 1, "registered once")
end

-- 1b. The game's recount refuses: the slot is kept all the same, and the weight's doubt is said once.
do
    local _, p = usual()
    p.updateRaises = true
    local object = last(p).object
    sort(p); sort(p)
    check(p.list.items[46] == object, "the last slot is the same object"); eq(last(p).count, 9, "with its stack")
    eq(logged("the sort kept Arrow x9"), 2, "both sorts kept it")
    eq(logged("^Ammo slot: the game's recount after a kept sort failed %(.*update refused.*%): the carried weight may lack the ammo slot's stack until the inventory next changes; said once$"), 1, "the doubt is said once")
    eq(logged("ERROR"), 0, "no ERROR: nothing is out of its list")
end
-- 2. An empty last slot: nothing is rebuilt, and nothing is said.
do
    local _, p = usual()
    put(p, 45, "Arrow", 0)
    local n = #W.logs
    sort(p)
    eq(p.list.empties, 0, "the list is not rebuilt"); eq(#W.logs, n, "nothing is said")
    eq(grid(p, 3), "Wood5 Stone3 Wood2", "the game's sort ran")
end

-- 3. A non-ammo item in the last slot: nothing is rebuilt, the game's sort stands, said once per player.
do
    local _, p = usual()
    put(p, 45, "Stone", 4)
    sort(p); sort(p)
    eq(p.list.empties, 0, "the list is not rebuilt")
    eq(last(p).count, 0, "the game's sort packed the stone away from the last slot")
    eq(logged("^Ammo slot: player 1: the last slot holds Stone x4, which is not ammo"), 1, "said once, not at each sort")
end

-- 4. The filter is not on the last slot yet (the list just grew): nothing is rebuilt.
do
    local _, p = usual()
    grow(p); put(p, 46, "Arrow", 4)
    sort(p)
    eq(p.list.empties, 0, "the list is not rebuilt"); eq(#p.list.items, 47, "47 slots")
    eq(logged("the sort kept"), 0, "no success line")
    ticks(1); eq(p.slots[47].A[1], 7, "the next tick moves the filter")
    put(p, 46, "Arrow", 4)   -- (the game's sort took it away; put it in the new last slot for the next sort)
    sort(p)
    eq(logged("the sort kept Arrow x4 in the ammo slot, slot 46"), 1, "after the tick it is kept")
end

-- 5. The post-hook never fires: the next tick puts the slot back, says ERROR, and later sorts are left to the game.
do
    local _, p = usual()
    local object = last(p).object
    sort(p, { noPost = true })
    eq(#p.list.items, 45, "between the hooks the list is one shorter")
    ticks(1)
    check(whole(p), "the next tick puts the slot back"); check(p.list.items[46] == object, "the same object, last")
    eq(last(p).name, "Arrow", "with its stack"); eq(last(p).count, 9, "x9")
    eq(logged("^Ammo slot: ERROR the post%-hook of a sort never ran; the slot of player 1, slot 45 %(Arrow x9%) was added again at the end of its list %(now 46 slots, same object, same stack%)"), 1, "ERROR, once")
    local empties = p.list.empties
    sort(p)
    eq(p.list.empties, empties, "later sorts are not rebuilt")
    eq(last(p).count, 0, "the game's sort ran on the full list, as it did before")
    eq(logged("ERROR"), 1, "no second ERROR")
end

-- 5b. A map load while a slot is out: the same put back and ERROR.
do
    local _, p = usual()
    sort(p, { noPost = true })
    W.forgetters[1]()
    check(whole(p), "put back at the map load"); eq(last(p).count, 9, "with its stack")
    eq(logged("^Ammo slot: ERROR a map loaded before the post%-hook of a sort ran; the slot of player 1"), 1, "ERROR")
    W.time = W.time + 31; ticks(2); local empties = p.list.empties; sort(p)
    eq(p.list.empties, empties, "and the module is stopped for the run")
end

-- 6. The shorter list does not read back (a write is lost without a raise): the whole list is put back, ERROR, the sort runs on the full list.
do
    local _, p = usual({ listMode = "drops" })
    sort(p)
    check(whole(p), "the whole list is back, in order"); eq(#p.list.items, 46, "46 slots")
    eq(logged("^Ammo slot: ERROR the list of his Common container did not read back one slot shorter"), 1, "ERROR, once")
    eq(logged("it reads back whole, same objects in the same order"), 1, "and says it is whole")
    eq(last(p).count, 0, "the sort ran on the full list: the game's own way")
    eq(totals(p), "Arrow=9 Stone=3 Wood=7", "nothing lost")
    local empties = p.list.empties
    put(p, 45, "Arrow", 5); sort(p)
    eq(p.list.empties, empties, "no later rebuild in this run")
    eq(logged("the sort kept"), 0, "no success line")
end

-- 7. Two players, one sorts: only the sorter's list is rebuilt.
do
    local _, one = usual()
    local two = newPlayer(2, 42); put(two, 41, "ShotgunBullet", 12); put(two, 5, "Wood", 1)
    W.players = { one, two }; ticks(1)
    sort(two)
    eq(one.list.empties, 0, "the other player's list is not touched")
    eq(two.list.empties, 1, "the sorter's is rebuilt"); check(whole(two), "and whole again")
    eq(last(two).name, "ShotgunBullet", "his stack stays in his last slot"); eq(last(two).count, 12, "x12")
    eq(logged("^Ammo slot: player 2: the sort kept ShotgunBullet x12 in the ammo slot, slot 41"), 1, "said for player 2")
    sort(one)
    eq(logged("^Ammo slot: player 1: the sort kept Arrow x9"), 1, "then player 1")
    eq(two.list.empties, 1, "player 2 is not rebuilt by it")
end

-- 8. server_slot_back with ammoExtraSlot = false still empties and drops the last slot: its own sort call goes by no hook.
do
    local F = newWorld()
    local p = newPlayer(1, 43)
    put(p, 42, "Arrow", 9); put(p, 10, "Wood", 5); put(p, 20, "Stone", 3)
    W.players = { p }
    check(F.start(), "starts"); ticks(1)
    check(W.hooks[HOOK] ~= nil, "the sort hook is in place")
    local count = {
        keyItemsOf = function() return p.data, p end,
        gameCount = function() return 42, { { name = "pouch1" } } end,
        given = function() return "the 42 the game gives him" end,
        forget = function() end,
    }
    local env = setmetatable({ settings = { ammoSlot = { giveBack = true } }, count = count }, { __index = W.env })
    local B = dofile(root .. "Scripts/server_slot_back.lua")(env)
    local before = totals(p)
    for _ = 1, 6 do ticks(1); B.tick() end
    eq(p.sorts, 1, "the game's sort ran once, called by the way back")
    eq(F.sort.kept, 0, "and the sort keeper saw none")
    eq(p.list.pastEndReads, 0, "no read past the end of the list")
    eq(#p.list.items, 42, "the last slot is dropped"); eq(totals(p), before, "nothing lost")
    for i = 1, 42 do check(p.list.items[i] == p.slots[i].object, "the first 42 slot objects, in order") end
    eq(logged("the extra slot is given back"), 1, "said")
    eq(logged("the sort kept"), 0, "the sort keeper did not act on it"); eq(logged("ERROR"), 0, "no ERROR")
end

-- 9. The player cannot be resolved: nothing is rebuilt, said once. Another way finds him when the first fails.
do
    local _, p = usual({ noOwner = true })
    p.controller = object("controller1", { PlayerState = p.state, Transmitter = NULL })   -- the scan finds no transmitter either
    sort(p); sort(p)
    eq(p.list.empties, 0, "nothing is rebuilt"); eq(last(p).count, 0, "the game's sort stands")
    eq(logged("^Ammo slot: a player's sort was left to the game: the sorting player is not found %(no player controller holds its transmitter%); said once$"), 1, "said once")
    -- the scan of the controllers
    local _, q = usual({ noOwner = true })
    sort(q)
    eq(last(q).count, 9, "the controller scan keeps the ammo too")
    eq(logged("the player was found by a scan of the player controllers%)$"), 1, "and the line says which way")
    -- the state does not give the inventory data: the player's id leads to the container seen at the last tick
    local _, r = usual({ noStateData = true })
    sort(r)
    eq(last(r).count, 9, "the player's id keeps the ammo too")
    eq(logged("the player was found by the owner chain and his player id%)$"), 1, "and the line says so")
    -- a player whose container the mod does not know
    local _, s = usual()
    local stranger = newPlayer(9, 46); put(stranger, 45, "Arrow", 2)
    sort(stranger); s = stranger
    eq(s.list.empties, 0, "a container the mod never saw is not rebuilt")
    eq(logged("his Common container is not one server_ammo knows"), 1, "said")
end

-- 10. RegisterHook raises: nothing at load, tried a few times from the tick, said once, the ammo slot works as before.
do
    local F = newWorld({ hookRaises = true })
    eq(W.hookCalls, 0, "no hook at load")
    local p = newPlayer(1, 46); put(p, 45, "Arrow", 9); W.players = { p }
    check(F.start(), "starts"); eq(W.hookCalls, 0, "no hook at start either")
    ticks(300)
    eq(W.hookCalls, 3, "three tries, then no more")
    eq(logged("^Ammo slot: the sort could not be hooked after 3 tries %(.-no such function%)"), 1, "said once")
    eq(p.slots[46].A[1], 7, "the filter is written as before"); eq(logged("filter written"), 1, "said as before")
    sort(p)
    eq(p.list.empties, 0, "a sort is the game's own"); eq(last(p).count, 0, "as before the fix")
    -- one that fails once and holds the next time
    newWorld({ hookRaises = true }); W.F.start(); W.players = { newPlayer(1, 46) }
    ticks(30); W.hookRaises = nil; ticks(2)
    eq(W.hookCalls, 2, "tried again later"); eq(logged("%(try 2%)$"), 1, "and said which try held")
end

-- 11. A client of a server does not hook; after a new map the hook waits until the machine is known to be the server.
do
    local F = newWorld({ server = false })
    W.players = { newPlayer(1, 46) }; F.start(); ticks(5)
    eq(W.hookCalls, 0, "a client registers nothing")
    local _, p = usual()
    W.forgetters[1]()
    sort(p)
    eq(p.list.empties, 0, "after a map load, before the tick has told the authority again, a sort is the game's")
    put(p, 45, "Arrow", 9)   -- (the game's sort packed it away)
    W.time = W.time + 31; ticks(1); sort(p)
    eq(p.list.empties, 1, "then it acts again")
end

-- 12. Palished's own filter and look are as before: the sort never writes anything but a slot's Permission (the doubles refuse).
do
    local _, p = usual()
    for _ = 1, 3 do sort(p) end
    eq(last(p).count, 9, "three sorts, the stack is where it was")
end

-- 13. Finding 1/2: whatever the list looks like when the post-hook runs, the WHOLE list is rebuilt from the snapshot, nothing
-- is lost, no success line is said, the ERROR says which case it was, and the module stops for the run.
local function brokenSort(between, what, pattern)
    local _, p = usual()
    local before = totals(p)
    sort(p, { between = between })
    check(whole(p), what .. ": the whole list is back, in order"); eq(#p.list.items, 46, what .. ": 46 slots")
    eq(totals(p), before, what .. ": every item total is unchanged")
    eq(logged("the sort kept"), 0, what .. ": no success line")
    eq(logged(pattern), 1, what .. ": the ERROR says which case it was")
    eq(logged("ERROR"), 1, what .. ": one ERROR")
    eq(logged("it reads back whole, same objects in the same order"), 1, what .. ": and says the list is whole")
    local empties = p.list.empties; sort(p)
    eq(p.list.empties, empties, what .. ": the module is stopped for the run")
    return p
end
brokenSort(function(p) p.list.items[#p.list.items + 1] = p.slots[2].object end, "a post-hook finding S slots (a duplicate)", "was 46 slots when its post%-hook ran, not 45")
brokenSort(function(p) p.list.items[#p.list.items] = nil end, "a post-hook finding S-2 slots", "was 44 slots when its post%-hook ran, not 45")
brokenSort(function(p) p.list.items[#p.list.items + 1] = p.slots[46].object end, "a slot already in the list", "is already in its list %(46 slots%) and is not added twice")

-- 13b. The add at the end does not read back: the whole list is rebuilt, no success line.
do
    local _, p = usual({ dropAppend = true })
    local before = totals(p)
    sort(p)
    check(whole(p), "the whole list is back"); eq(totals(p), before, "nothing lost")
    eq(logged("the sort kept"), 0, "no success line"); eq(logged("did not read back after it was added again"), 1, "the ERROR says so")
end

-- 13c. The pre-hook raises right after Empty(): the whole list is back at once, the game sorts it as before.
do
    local _, p = usual({ emptyRaises = true })
    local before = totals(p)
    sort(p)
    check(whole(p), "the whole list is back"); eq(totals(p), before, "nothing lost")
    eq(logged("^Ammo slot: ERROR the sort hook %(pre%) raised: .-Empty failed"), 1, "the raise is said")
    eq(logged("a sort hook raised with the list at 0 slots; .-the whole list was rebuilt from its record %(46 slots; it reads back whole"), 1, "and the list is rebuilt")
    eq(logged("the sort kept"), 0, "no success line"); eq(next(W.F.sort.held), nil, "no record left")
    local empties = p.list.empties; sort(p); eq(p.list.empties, empties, "stopped for the run")
end

-- 13d. The refill fails AND the first put back fails: the record stays, the post-hook rebuilds the whole list from the snapshot.
do
    local _, p = usual({ failWrites = 2 })
    local before = totals(p)
    sort(p)
    check(whole(p), "the whole list is back after the post-hook"); eq(totals(p), before, "nothing lost")
    eq(last(p).name, "Arrow", "the ammo slot is in its list, with its stack"); eq(last(p).count, 9, "x9")
    eq(logged("it does NOT read back whole: check the inventory"), 1, "the first put back says it failed")
    eq(logged("the list of the sort was 0 slots when its post%-hook ran, not 45; .-it reads back whole, same objects"), 1, "the post-hook rebuilt it")
    eq(logged("the sort kept"), 0, "no success line"); eq(next(W.F.sort.held), nil, "no record left")
end

-- 13e. Every put back fails: said each time, the record is dropped after the post-hook, and the tick does not say it again.
do
    local F, p = usual({ failWrites = 3 })
    sort(p)
    eq(logged("it does NOT read back whole: check the inventory"), 2, "the put backs say they failed")
    eq(next(F.sort.held), nil, "no record left"); eq(logged("the sort kept"), 0, "no success line")
    local e = logged("ERROR"); ticks(5); eq(logged("ERROR"), e, "the tick does not say it again (it may say what it sees of an empty list)")
end

-- 13f. A second pre-hook for a container whose slot is already out does not rebuild it again.
do
    local _, p = usual()
    local h, ctx = W.hooks[HOOK], param(p.component)
    h.pre(ctx)
    p.list.items[#p.list.items + 1] = p.slots[46].object   -- (a list of 46 again, ending in the slot that is out)
    h.pre(ctx)
    eq(p.list.empties, 1, "only the first pre-hook rebuilt the list")
    h.post(ctx)
    check(whole(p), "the post-hook leaves the whole list")
end

-- 14. Finding 3: the first three kept sorts of a player are said, then one line, then nothing; each player has his own count.
do
    local _, one = usual()
    local two = newPlayer(2, 42); put(two, 41, "ShotgunBullet", 12)
    W.players = { one, two }; ticks(1)
    for _ = 1, 8 do sort(one) end
    eq(logged("^Ammo slot: player 1: the sort kept Arrow x9"), 3, "three success lines")
    eq(logged("^Ammo slot: player 1: 3 sorts kept the ammo in its slot; further kept sorts are not logged$"), 1, "then one line")
    eq(W.F.sort.kept, 8, "all eight were kept")
    sort(two)
    eq(logged("^Ammo slot: player 2: the sort kept ShotgunBullet x12"), 1, "the other player's first is said")
    eq(logged("ERROR"), 0, "no ERROR")
end

-- 15. Finding 4: a controller found through the owner chain must hold the component's transmitter, or the scan finds the right one.
do
    local _, one = usual()
    local two = newPlayer(2, 42); put(two, 41, "ShotgunBullet", 12)
    W.players = { one, two }; ticks(1)
    W.ownerOf = { [2] = one.controller }   -- player 2's transmitter says player 1's controller owns it
    sort(two)
    eq(one.list.empties, 0, "the first player's list is never rebuilt")
    eq(two.list.empties, 1, "the sorter's is"); eq(last(two).count, 12, "his stack stays")
    eq(logged("^Ammo slot: player 2: the sort kept ShotgunBullet x12 .-found by a scan of the player controllers%)$"), 1, "found by the scan")
    eq(logged("player 1: the sort kept"), 0, "nothing said for player 1")
    -- no controller holds his transmitter: nothing is rebuilt, said once
    two.controller = object("controller2", { PlayerState = two.state, Transmitter = NULL })
    put(two, 41, "ShotgunBullet", 12)
    sort(two); sort(two)
    eq(one.list.empties, 0, "still not the first player's"); eq(two.list.empties, 1, "and not rebuilt again for the second")
    eq(logged("%(no player controller holds its transmitter%); said once$"), 1, "the reason is said once")
end

-- 16. Finding 5: the container read through the player's id is the one of the last tick, not one of a past login.
do
    local _, p = usual({ noStateData = true })
    sort(p)
    eq(p.list.empties, 1, "while the player is there, his id leads to his container"); eq(last(p).count, 9, "and the ammo stays")
    W.players = {}; ticks(1)   -- he left: the tick finds no container for him
    put(p, 45, "Arrow", 9)
    sort(p)
    eq(p.list.empties, 1, "once gone, his old container is not used")
    eq(logged("his Common container is not found"), 1, "said")
    W.players = { p }; ticks(1); put(p, 45, "Arrow", 9); sort(p)
    eq(p.list.empties, 2, "back, the next tick gives him his container again")
    -- a map load drops it too
    W.forgetters[1](); W.time = W.time + 31
    W.players = {}; ticks(1); W.players = { p }
    put(p, 45, "Arrow", 9); sort(p)
    eq(p.list.empties, 2, "and a map load before his first tick leaves the sort to the game")
end

print("test_server_ammo_sort: " .. checks .. " checks passed")
