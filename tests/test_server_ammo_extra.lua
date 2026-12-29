-- The ammo slot as one slot MORE, through the real ammo_slot.lua, ammo_extra.lua and pal_rules.lua, on a fake engine
-- that counts the pouches the way the game does (read in the 1.0.5 executable, function 0x1431af380): 42 plus the
-- whole part of FloatValue1 of each kind of pouch (TypeB 66) among the player's key items, once per kind; when that
-- is more than the Common container holds, slots are appended at the end, and never taken back.
-- On live objects only the filter and a pouch definition may change. The definition
-- must recover its original value after the count. A detached counter owns its own key slots.
-- Run: lua tests/test_server_ammo_extra.lua ./
local root = arg[1] or "./"
package.path = root .. "Scripts/?.lua;" .. root .. "tests/support/?.lua;" .. package.path
local R = require("pal_rules")
local checks = 0
local function check(cond, what) checks = checks + 1; if not cond then error("FAILED: " .. what, 2) end end
local function eq(a, b, what) check(a == b, what .. " (got " .. tostring(a) .. ", wanted " .. tostring(b) .. ")") end

local addresses = 0
local function object(name, members, writable)
    addresses = addresses + 1
    local state = { alive = true, address = 0x10000 + addresses * 8 }
    local proxy = {}
    setmetatable(proxy, {
        __index = function(_, k)
            if k == "IsValid" then return function(self) assert(self == proxy, "IsValid called with a dot"); return state.alive end end
            assert(state.alive, "a dead object was used: " .. name .. "." .. tostring(k))
            if k == "GetClass" then return function() return name end end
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
local function kill(o) getmetatable(o).__state.alive = false end
local NULL = object("null", {}); kill(NULL)
local function param(v) return { get = function(self) assert(type(self) == "table"); return v end } end
local function guid(n) return { A = n, B = -n, C = 7, D = 0x7FFFFFFF } end
_G.FName = function(s) return { fname = s, ToString = function() return s end } end

local P1, P2, P3, P4 = "AdditionalInventory_001", "AdditionalInventory_002", "AdditionalInventory_003", "AdditionalInventory_004"
local W
local function copy(a) local out = {}; for i = 1, #a do out[i] = a[i] end; return out end

-- The item data: name -> EPalItemTypeA, EPalItemTypeB and, for a pouch, the slots it gives (FloatValue1).
local function newItems(perPouch)
    local items = {
        Arrow = { a = 7, b = 30 }, Stone = { a = 1, b = 10 }, Wood = { a = 1, b = 10 },
        Lantern = { a = 9, b = 60, value = 1 }, Saddle = { a = 9, b = 61, value = 2 },
    }
    for _, id in ipairs({ P1, P2, P3, P4 }) do items[id] = { a = 9, b = 66, value = perPouch } end
    for name, it in pairs(items) do
        it.name, it.writes = name, {}
        it.object = object("item " .. name, setmetatable({}, { __index = function(_, k)
            if k == "TypeA" then return it.a end
            if k == "TypeB" then return it.b end
            if k == "ID" then return { ToString = function() return name end } end
            if k == "FloatValue1" then
                if it.value == nil then return 0.0 end
                return it.value
            end
        end }), { FloatValue1 = function(v)
            assert(it.b == 66, "FloatValue1 is written on a pouch only, not on " .. name)
            assert(math.type(v) == "float", "FloatValue1 is written as a float")
            it.writes[#it.writes + 1] = v
            if W.valueMode == "raises" then error("the value refused") end
            if W.valueMode == "ignored" then return end
            if W.valueMode == "sticks" and #it.writes >= 2 then return end -- takes the raise, refuses the way back
            it.value = v
        end })
    end
    return items
end

local function newSlot(index, onRead)
    local s = { index = index, name = nil, count = 0, A = {}, B = {}, ids = {}, writes = {} }
    local perm = object("permission", setmetatable({}, { __index = function(_, k)
        if k == "PermissionTypeA" then return copy(s.A) end
        if k == "PermissionTypeB" then return copy(s.B) end
        if k == "PermissionItemStaticIds" then return copy(s.ids) end
    end }), {})
    s.object = object("slot" .. index, setmetatable({}, { __index = function(_, k)
        if k == "SlotIndex" then return s.index end
        if k == "StackCount" then if onRead then onRead() end; return s.count end
        if k == "ItemId" then return { StaticId = { ToString = function() assert(s.name, "the name of an empty slot was read"); return s.name end } } end
        if k == "Permission" then return perm end
    end }), { Permission = function(v) s.writes[#s.writes + 1] = "struct"; s.A, s.B, s.ids = copy(v.PermissionTypeA), {}, {} end })
    return s
end

-- Only the common container links the temporary counter to real slots.
_G.StaticConstructObject = function(class, outer)
    if class:match("^inventoryData") then
        local p = outer
        return {MyInventoryInfo = {}, OnUpdateEssentialContainer = function(self, keys)
            local containers = self.InventoryMultiHelper.Containers
            assert(containers[1] == p.common and containers[2] == keys and keys ~= p.essential)
            assert(self.MyInventoryInfo.CommonContainerId.ID.A == p.common.ID.ID.A)
            assert(self.MyInventoryInfo.EssentialContainerId == keys.ID)
            local slot = keys.ItemSlotArray[1]
            assert(#keys.ItemSlotArray == 1 and slot.StackCount == 1 and slot.ItemId.StaticId.fname == P1)
            assert(p.containers[1] == p.essential and #p.keys == 230)
            p.recounts = p.recounts + 1
            if W.recountMode == "raises" then error("the count refused") end
            p.gameCount(W.items[P1].value)
        end}
    end
    if class:match("^helper") then return {Containers = {}} end
    if class:match("^essential") then return {ID = {}, ItemSlotArray = {}} end
    assert(class == "slot0")
    return {ItemId = {}}
end

-- A player: a Common container of `size` slots, the key items he owns, and the game's own count behind
-- OnUpdateEssentialContainer.
local function newPlayer(n, size, keyItems)
    local p = { n = n, slots = {}, keys = {}, recounts = 0, seenValues = {}, scans = 0, keyReads = 0 }
    p.array, p.keyArray = {}, {}
    for i = 0, size - 1 do p.slots[#p.slots + 1] = newSlot(i); p.array[#p.array + 1] = p.slots[#p.slots].object end
    for i = 0, 229 do p.keys[#p.keys + 1] = newSlot(i, function() p.keyReads = p.keyReads + 1 end); p.keyArray[#p.keyArray + 1] = p.keys[#p.keys].object end
    for i, name in ipairs(keyItems or {}) do p.keys[i * 3].name, p.keys[i * 3].count = name, 1 end
    -- as the loader's array: a place past the end is an error, not nil
    setmetatable(p.keyArray, { __index = function(_, i) error("TArray index out of range: " .. tostring(i)) end })
    local function build()
        p.common = object("common" .. n, { ID = { ID = guid(2000 + n) }, ItemSlotArray = p.array })
        p.essential = object("essential" .. n, setmetatable({}, { __index = function(_, k)
            if k == "Get" then return function(index) return p.keyArray[index + 1] end end
            if k == "ID" then return { ID = guid(1000 + n) } end
            if k == "ItemSlotArray" then p.scans = p.scans + 1; return p.keyArray end
            if k == "GetLastNotEmptyIndex" then return function()
                if W.lastIndexMode == "raises" then error("no such function") end
                if W.lastIndexMode == "odd" then return 5000 end
                local last = -1
                for i, s in ipairs(p.keys) do if s.count > 0 then last = i - 1 end end
                return last
            end end
        end }))
        p.containers = { p.essential, NULL, p.common }
        p.data = object("inventoryData" .. n, {
            GetOuter = function() return p end,
            MyInventoryInfo = { CommonContainerId = { ID = guid(2000 + n) }, EssentialContainerId = { ID = guid(1000 + n) } },
            InventoryMultiHelper = object("helper" .. n, setmetatable({}, { __index = function(_, k)
                if k == "Containers" then return p.containers end
            end })),
            OnUpdateEssentialContainer = function(container)
                assert(container == p.essential, "the game's handler is given the player's own key item container")
                p.recounts = p.recounts + 1
                local seen = {}
                for _, id in ipairs({ P1, P2, P3, P4 }) do seen[id] = W.items[id].value end
                p.seenValues[#p.seenValues + 1] = seen
                if W.recountMode == "raises" then error("the count refused") end
                if W.recountMode == "idle" then return end
                p.gameCount()
            end,
        })
        p.account = object("account" .. n, { PlayerUId = guid(n), InventoryData = p.data })
    end
    -- The game's count, as the executable does it. Also what the game runs by itself when the key items change.
    function p.gameCount(starter)
        local total, seen = 42 + (starter or 0), {}
        for _, s in ipairs(p.keys) do
            if s.count > 0 and s.name and not seen[s.name] then
                local it = W.items[s.name]
                if it and it.b == 66 then
                    seen[s.name] = true
                    total = total + math.floor(it.value)
                end
            end
        end
        for i = #p.array, total - 1 do
            p.slots[#p.slots + 1] = newSlot(i)
            p.array[#p.array + 1] = p.slots[#p.slots].object
        end
        return total
    end
    function p.gain(name)
        for _, s in ipairs(p.keys) do
            if s.count == 0 then s.name, s.count = name, 1; break end
        end
        p.gameCount()
    end
    -- A login, or a restart of the server on the saved world: new objects, the same slots and items.
    function p.login()
        for _, s in ipairs(p.slots) do s.A, s.B, s.ids = {}, {}, {} end
        build()
    end
    build()
    return p
end
local function put(p, index, name, count)
    local s = p.slots[index + 1]
    s.name, s.count = count > 0 and name or nil, count
end
local function layout(p)
    local out = {}
    for _, s in ipairs(p.slots) do if s.count > 0 then out[#out + 1] = s.index .. ":" .. s.name .. "x" .. s.count end end
    return table.concat(out, " ")
end
local function values()
    local out = {}
    for _, id in ipairs({ P1, P2, P3, P4 }) do out[#out + 1] = tostring(W.items[id].value) end
    return table.concat(out, ",")
end
local function valueWrites()
    local n = 0
    for _, id in ipairs({ P1, P2, P3, P4 }) do n = n + #W.items[id].writes end
    return n
end

local function newWorld(opts)
    W = { server = true, logs = {}, loops = {}, players = {}, assetLoaded = true, time = 1000, forgetters = {}, perPouch = 6.0, assetFinds = 0 }
    for k, v in pairs(opts or {}) do W[k] = v end
    W.items = newItems(W.perPouch)
    local map = { Find = function(self, key)
        assert(type(self) == "table" and type(key) == "table" and key.fname, "Find takes an FName, with a colon")
        local it = W.items[key.fname]
        if it == nil then error("Map key not found.") end
        return param(it.object)
    end }
    local asset = object("DA_StaticItemDataAsset", { StaticItemDataMap = map })
    local manager = object("PalPlayerManager /Game/Pal/Maps/MainWorld.PalPlayerManager_1", {
        PlayerAccountMap = { ForEach = function(self, fn)
            for _, p in ipairs(W.players) do
                local r = fn(param(guid(p.n)), param(p.account))
                assert(r == nil, "a ForEach callback returns nothing")
            end
        end },
    })
    local default = object("PalPlayerManager /Script/Pal.Default__PalPlayerManager", {})
    local kismet = object("Default__KismetSystemLibrary", { IsServer = function(ctx) assert(ctx == manager); return W.server end })
    _G.FindAllOf = function(class)
        assert(class == "PalPlayerManager", "unexpected FindAllOf " .. tostring(class))
        return { default, manager }
    end
    -- The sort keeper (server_ammo_sort.lua) hooks the game's sort from the first tick: the game has the hook function; its own suite is test_server_ammo_sort.lua.
    _G.RegisterHook = function() end
    _G.StaticFindObject = function(path)
        if path == "/Game/Pal/DataAsset/Item/DA_StaticItemDataAsset.DA_StaticItemDataAsset" then
            W.assetFinds = W.assetFinds + 1
            return W.assetLoaded and asset or NULL
        end
        if path == "/Script/Engine.Default__KismetSystemLibrary" then return kismet end
        error("unexpected StaticFindObject " .. tostring(path))
    end
    local config = W.config or { ammoSlot = { extraSlot = true } }
    local env = {
        settings = R.settings(config),
        valid = function(o) return o ~= nil and o:IsValid() end,
        log = function(s) W.logs[#W.logs + 1] = s end,
        every = function(ms, fn) W.loops[#W.loops + 1] = { ms = ms, fn = fn } end,
        onMapLoad = function(fn) W.forgetters[#W.forgetters + 1] = fn end,
        now = function() return W.time end,
        clock = function() return 0 end,
        link = { offer = function() return true end },
    }
    package.loaded["server_ammo_extra"] = nil
    W.F = dofile(root .. "Scripts/server_ammo.lua")(env)
    return W.F
end
local function ticks(n) for _ = 1, n do W.F.tick() end end
local function logged(pattern)
    local n = 0
    for _, l in ipairs(W.logs) do if l:find(pattern) then n = n + 1 end end
    return n
end
local ALL = { P1, P2, P3, P4 }

-- settings: off unless asked for (it cannot be undone); a wrong kind is refused and keeps it off
do
    local s, refused = R.settings(nil)
    eq(s.ammoSlot.extraSlot, false, "off by default"); eq(#refused, 0, "nothing refused")
    s, refused = R.settings({ ammoSlot = { extraSlot = true } }); eq(s.ammoSlot.extraSlot, true, "can be turned on"); eq(s.ammoSlot.enabled, true, "the ammo slot keeps its default")
    for _, bad in ipairs({ "yes", 1, 0 }) do
        s, refused = R.settings({ ammoSlot = { extraSlot = bad } })
        eq(s.ammoSlot.extraSlot, false, "extraSlot = " .. tostring(bad) .. " is refused and stays off"); eq(table.concat(refused, ","), "ammoSlot.extraSlot", "and named")
    end
    -- Palished: the shipped config.lua carries the switch, on (PK chose the dedicated slot, 2026-12-11), and server.lua maps it
    local config = dofile(root .. "config.lua")
    check(config.ammoExtraSlot == true, "config.lua carries the switch, on")
    local S = dofile(root .. "Scripts/server.lua")
    check(S.settings(config).ammoSlot.extraSlot == true and S.settings({ ammoSlot = true }).ammoSlot.extraSlot == false, "server.lua maps it")
end

-- 1. Off: nothing is counted, nothing is written, the game's count is never called. The ammo slot works as before.
do
    local F = newWorld({ config = {} })
    local p = newPlayer(1, 66, ALL); put(p, 0, "Arrow", 30); W.players = { p }
    check(F.start(), "the ammo slot starts"); ticks(200)
    eq(#p.array, 66, "66 slots stay 66"); eq(p.recounts, 0, "the game's count is not called"); eq(valueWrites(), 0, "no pouch value is written")
    eq(p.scans, 0, "the key items are not even read"); eq(table.concat(p.slots[66].A, ","), "7", "the filter is written as before, on the last slot")
    eq(logged("one slot more") + logged("inventory slots"), 0, "and nothing is said about an extra slot")
end

-- 2. On, PK's case: four pouches at 6, 66 slots. The game's own count makes it 67; nothing moves; said.
do
    local F = newWorld()
    local p = newPlayer(1, 66, ALL)
    put(p, 0, "Arrow", 30); put(p, 7, "Wood", 5); put(p, 65, "Stone", 9)
    W.players = { p }
    local before = layout(p)
    check(F.start(), "starts"); eq(#W.loops, 1, "still one loop")
    eq(logged("^Ammo slot: the extra slot is on: each player's inventory gets one slot more than the game gives %(turn ammoExtraSlot off to give it back%)$"), 1, "said at start, with the warning")
    ticks(2); eq(#p.array, 66, "not at once: the pouch change of the same start gets to write its values first")
    ticks(1)
    eq(#p.array, 67, "66 slots become 67"); eq(p.recounts, 1, "by one call of the game's own count")
    eq(values(), "6.0,6.0,6.0,6.0", "every pouch is back at its value")
    local seen, raised = p.seenValues[1], 0
    for _, id in ipairs(ALL) do
        if seen[id] == 7 then raised = raised + 1 else eq(seen[id], 6.0, id .. " kept its value during the count") end
    end
    eq(raised, 1, "during the count exactly one pouch was worth one slot more"); eq(valueWrites(), 2, "two writes: up, and back")
    eq(layout(p), before, "no stack moved: every item is in the slot it was in")
    eq(p.slots[67].index, 66, "the new slot is the last one"); eq(p.slots[67].count, 0, "and empty")
    eq(table.concat(p.slots[67].A, ","), "7", "the new last slot is filtered immediately")
    eq(#p.slots[67].writes, 1, "one write on the new slot")
    for i = 1, 66 do eq(#p.slots[i].writes, 0, "every regular slot stays untouched") end
    eq(logged("^Ammo slot: player 1 went from 66 to 67 inventory slots: one more than the 66 the game gives him %(42 %+ 24 from 4 pouches%), so the ammo slot takes none of them$"), 1, "said, with the count")
    eq(F.extra.grown, 1, "counted")
    -- 3. Stable: an hour later nothing more was asked of the game and nothing more is said.
    local lines = #W.logs
    ticks(3600)
    eq(#p.array, 67, "67 stay 67"); eq(p.recounts, 1, "no second call"); eq(valueWrites(), 2, "no other write"); eq(#W.logs, lines, "nothing said")
    check(p.scans <= 2 + 3600 / 60, "the key items are read once a minute at most (" .. p.scans .. " reads)")
    -- finding the item data costs 3.5 ms on the server: once for this module, once for each of the three item kinds
    -- the ammo slot met in the inventory, and not once a look
    eq(W.assetFinds, 4, "the item data is found once and kept")
    -- the game counts again by itself (a key item gained): still 67, the game never takes the slot back
    p.gain("Lantern"); ticks(120)
    eq(#p.array, 67, "the game's own count keeps the 67"); eq(p.recounts, 1, "and the mod asks nothing more")
    -- 4. A restart on the saved world, or a login: 67 found, nothing asked, said once.
    p.login(); ticks(5)
    eq(#p.array, 67, "67 after a login"); eq(p.recounts, 1, "no call")
    eq(logged("^Ammo slot: player 1 has 67 inventory slots, one more than the 66 the game gives him %(42 %+ 24 from 4 pouches%): the ammo slot takes none of them$"), 1, "said once")
    ticks(600); eq(logged("player 1 has 67 inventory slots"), 1, "not said again")
end

-- 5. The game's values (pouches left at 3), then a pouch gained: the game makes its count, the mod adds the one again.
do
    newWorld({ perPouch = 3.0 })
    local p = newPlayer(1, 45, { P1 }); put(p, 0, "Arrow", 10); W.players = { p }
    ticks(3)
    eq(#p.array, 46, "45 + 1"); eq(logged("went from 45 to 46 inventory slots: one more than the 45 the game gives him %(42 %+ 3 from 1 pouch%)"), 1, "said, singular")
    eq(values(), "3.0,3.0,3.0,3.0", "values back")
    p.gain(P2)
    eq(#p.array, 48, "the game's count for two pouches: 48 (the extra slot is inside it)")
    ticks(1)
    eq(#p.array, 49, "one more again, at the very next look"); eq(p.recounts, 2, "one call"); eq(values(), "3.0,3.0,3.0,3.0", "values back")
    eq(logged("went from 48 to 49 inventory slots: one more than the 48 the game gives him %(42 %+ 6 from 2 pouches%)"), 1, "said")
    eq(layout(p), "0:Arrowx10", "nothing moved")
end

-- 5b. Two stacks of one kind of pouch count once, as in the game: 48 + 1, not 54 + 1.
do
    newWorld()
    local p = newPlayer(1, 48, { P1, P1 }); W.players = { p }
    ticks(3)
    eq(#p.array, 49, "48 + 1"); eq(p.recounts, 1, "one call")
    eq(logged("went from 48 to 49 inventory slots: one more than the 48 the game gives him %(42 %+ 6 from 1 pouch%)"), 1, "one kind, counted once")
end

-- 5c. Only the slots up to the last key item are read; when the game does not say where that is, all 230 are.
do
    newWorld()
    local p = newPlayer(1, 66, ALL); W.players = { p } -- four pouches in the key item slots 2, 5, 8 and 11
    ticks(3)
    eq(#p.array, 67, "served"); eq(p.keyReads, 12, "12 key item slots read, not 230")
    local none = newPlayer(2, 42, {}); W.players = { none }
    ticks(3); eq(none.keyReads, 0, "no key item: no slot read"); eq(#none.array, 43, "empty starter gains one slot")
    for _, mode in ipairs({ "raises", "odd" }) do
        newWorld({ lastIndexMode = mode })
        p = newPlayer(1, 66, ALL); W.players = { p }
        ticks(3)
        eq(#p.array, 67, mode .. ": served all the same"); eq(p.keyReads, 230, "by reading every slot")
    end
end

-- 6. A full starter inventory stays intact across login and the first pouch.
do
    newWorld({ perPouch = 3.0 })
    local p = newPlayer(1, 42, { "Lantern", "Saddle" }); W.players = { p }
    for i = 0, 41 do put(p, i, "Stone", 1) end
    local before = layout(p)
    ticks(2)
    eq(#p.slots[42].writes, 0, "no filter during startup")
    ticks(600)
    eq(#p.array, 43, "a real extra slot"); eq(p.recounts, 1, "only one recount")
    eq(layout(p), before, "all 42 stacks kept"); eq(#p.slots[42].writes, 0, "slot 42 remains ordinary")
    eq(p.slots[43].A[1], 7, "only slot 43 takes ammo"); eq(valueWrites(), 2, "value changed and restored")
    p.login(); ticks(5); eq(p.recounts, 1, "no second starter slot")
    p.gain(P3); ticks(1)
    eq(#p.array, 46, "43 -> 45 by the game, 46 by the mod"); eq(p.recounts, 2, "one call per expansion")
    eq(#p.slots[43].A, 0, "old filter released"); eq(p.slots[46].A[1], 7, "new slot reserved")
    eq(W.items[P3].writes[1], 4.0, "the pouch he owns is the one raised"); eq(values(), "3.0,3.0,3.0,3.0", "and put back")
    -- a key item that is not a pouch is never written, whatever its FloatValue1
    eq(#W.items.Lantern.writes + #W.items.Saddle.writes, 0, "other key items are left alone")
end

do
    newWorld({ recountMode = "raises" })
    local p = newPlayer(1, 42, {}); W.players = { p }
    ticks(200)
    eq(p.recounts, 3, "bounded retries"); eq(#p.array, 42, "no invented capacity")
    eq(#p.slots[42].writes, 0, "no regular slot reserved on failure")
    eq(values(), "6.0,6.0,6.0,6.0", "failed detached recount restores the definition")
end

-- Occupied starter slots can carry the old ammo restriction across a save.
do
    newWorld()
    local old, preview, mixed = newPlayer(1, 42, {}), newPlayer(2, 43, {}), newPlayer(3, 42, {})
    W.players = { old, preview, mixed }
    for _, p in ipairs(W.players) do
        put(p, 41, "Arrow", 9)
        p.slots[42].A = {7}
    end
    mixed.slots[42].B = {11}
    ticks(5)
    for _, p in ipairs({old, preview}) do
        eq(#p.array, 43, "exactly 43 after upgrade")
        eq(layout(p), "41:Arrowx9", "original ammo stays put")
        eq(#p.slots[42].A, 0, "saved ammo filter released on the former last slot")
        eq(p.slots[43].A[1], 7, "only the new slot takes ammo")
        eq(#p.slots[42].writes, 1, "released once")
    end
    eq(#mixed.slots[42].writes, 0, "another mod's mixed restrictions stay intact")
end

-- 7. An inventory already bigger than the game's count (grown at 6 per pouch, the values back at 3): nothing to add.
do
    newWorld({ perPouch = 3.0 })
    local p = newPlayer(1, 66, ALL); W.players = { p }
    ticks(300)
    eq(#p.array, 66, "66 stay 66"); eq(p.recounts, 0, "no call"); eq(valueWrites(), 0, "no write")
    eq(logged("^Ammo slot: player 1 has 66 inventory slots, 12 more than the 54 the game gives him %(42 %+ 12 from 4 pouches%): the ammo slot takes none of them$"), 1, "said once")
end

-- 8. The pouch change writes its values after the first look (66 slots, values still 3): seen within a minute.
do
    newWorld({ perPouch = 3.0 })
    local p = newPlayer(1, 66, ALL); W.players = { p }
    ticks(10); eq(#p.array, 66, "nothing to add yet")
    for _, id in ipairs(ALL) do W.items[id].value = 6.0 end -- pouches.lua wrote its four values
    ticks(60)
    eq(#p.array, 67, "the next look counts 66 and adds the one"); eq(p.recounts, 1, "one call"); eq(values(), "6.0,6.0,6.0,6.0", "values back")
end

-- 9. Two players with the same pouches: each ends exactly one above the game's count, never two.
do
    newWorld()
    local a, b, c = newPlayer(1, 66, ALL), newPlayer(2, 66, ALL), newPlayer(3, 54, { P1, P4 })
    W.players = { a, b, c }
    ticks(5)
    eq(#a.array, 67, "player 1: 67"); eq(#b.array, 67, "player 2: 67, not 68"); eq(#c.array, 55, "player 3: 42 + 12 + 1")
    eq(a.recounts + b.recounts + c.recounts, 3, "one call each")
    for _, p in ipairs({ a, b, c }) do
        local n = 0
        for _, id in ipairs(ALL) do if p.seenValues[1][id] ~= 6.0 then n = n + 1 end end
        eq(n, 1, "one pouch raised during the count of player " .. p.n)
    end
    eq(values(), "6.0,6.0,6.0,6.0", "all values back")
    ticks(600); eq(#a.array + #b.array + #c.array, 67 + 67 + 55, "stable")
end

-- 10. The game's count fails or does nothing: the value is back, three tries a login 30 s apart, said, then left alone.
do
    for _, mode in ipairs({ "raises", "idle" }) do
        newWorld({ recountMode = mode })
        local p = newPlayer(1, 66, ALL); W.players = { p }
        ticks(3)
        eq(#p.array, 66, mode .. ": still 66"); eq(p.recounts, 1, "one call"); eq(values(), "6.0,6.0,6.0,6.0", "the value is back whatever the call did")
        eq(logged("^Ammo slot: player 1: the game's count left 66 inventory slots where 67 were expected" .. (mode == "raises" and " %(the call failed: .*the count refused%)" or "") .. "; try 1 of 3, the next in 30 s$"), 1, "said")
        ticks(29); eq(p.recounts, 1, "no new try for 29 s")
        ticks(1); eq(p.recounts, 2, "the second at 30 s")
        ticks(30); eq(p.recounts, 3, "the third")
        eq(logged("try 3 of 3, he is left alone until his next login$"), 1, "the last one says so")
        ticks(600); eq(p.recounts, 3, "then nothing more in this login"); eq(valueWrites(), 6, "six writes in all: up and back, three times")
        W.recountMode = nil
        p.login(); ticks(3)
        eq(#p.array, 67, "the next login is served"); eq(values(), "6.0,6.0,6.0,6.0", "values back")
    end
end

-- 11. The pouch value cannot be written: the game's count is not called at all.
do
    for _, mode in ipairs({ "raises", "ignored" }) do
        newWorld({ valueMode = mode })
        local p = newPlayer(1, 66, ALL); W.players = { p }
        ticks(3)
        eq(p.recounts, 0, mode .. ": no call without the raised value"); eq(#p.array, 66, "66 stay"); eq(values(), "6.0,6.0,6.0,6.0", "values untouched")
        eq(logged("^Ammo slot: player 1: AdditionalInventory_00%d did not take one slot more for the count"), 1, "said")
    end
end

-- 12. The pouch does not take its value back: said as an ERROR, and nothing more is tried in this run, for anyone.
do
    newWorld({ valueMode = "sticks" })
    local p, q = newPlayer(1, 66, ALL), newPlayer(2, 66, ALL); W.players = { p, q }
    ticks(3)
    eq(p.recounts, 1, "the call was made"); eq(q.recounts, 0, "the next player is not served")
    eq(logged("^Ammo slot: ERROR AdditionalInventory_00%d could not restore 6%.0 %(now 7%.0%). The extra slot is stopped for this run$"), 1, "said once, plainly")
    W.valueMode = nil
    ticks(600); p.login(); q.login(); ticks(600)
    eq(p.recounts + q.recounts, 1, "nothing more in this run, logins included")
end

-- 13. A pouch whose value is not the game's kind of number (another mod): left alone, said once.
do
    for _, odd in ipairs({ 2.5, 99.0, -1.0 }) do
        newWorld()
        local p = newPlayer(1, 66, ALL); W.players = { p }
        W.items[P2].value = odd
        ticks(300)
        eq(p.recounts, 0, tostring(odd) .. ": no call"); eq(valueWrites(), 0, "no write"); eq(#p.array, 66, "66 stay")
        eq(logged("^Ammo slot: player 1: AdditionalInventory_002 gives " .. tostring(odd):gsub("[%.%-]", "%%%0") .. " slots, not a number this mod counts with: his inventory is left as it is$"), 1, "said once")
    end
end

-- 14. Waiting for the game: no item data yet, no key item container yet. No verdict, then served.
do
    newWorld({ assetLoaded = false })
    local p = newPlayer(1, 66, ALL); W.players = { p }
    ticks(30); eq(p.recounts, 0, "no item data: nothing"); eq(logged("inventory slots"), 0, "and no verdict")
    W.assetLoaded = true; ticks(1); eq(#p.array, 67, "served as soon as the data is there")

    newWorld()
    p = newPlayer(1, 66, ALL); W.players = { p }
    local essential = p.containers[1]; p.containers[1] = NULL
    ticks(30); eq(p.recounts, 0, "no key item container: nothing"); eq(logged("inventory slots"), 0, "and no verdict")
    p.containers[1] = essential; ticks(1); eq(#p.array, 67, "served once it exists")
end

-- 15. A client of a server does nothing; a new map looks again.
do
    newWorld({ server = false })
    local p = newPlayer(1, 66, ALL); W.players = { p }
    ticks(100); eq(p.recounts, 0, "client: no call"); eq(valueWrites(), 0, "no write"); eq(p.scans, 0, "nothing read")

    local F = newWorld()
    p = newPlayer(1, 66, ALL); W.players = { p }
    F.start(); ticks(3); eq(#p.array, 67, "served")
    eq(W.assetFinds, 1, "the item data was found once")
    W.forgetters[1]()
    local again = newPlayer(1, 66, ALL); W.players = { again } -- the new world: another save, another container
    W.time = W.time + 31; ticks(5)
    eq(#again.array, 67, "a new map is looked at again"); eq(again.recounts, 1, "one call")
    eq(W.assetFinds, 2, "and the item data is found again, not kept across the map change")
end

-- 15b. The list gets shorter under the ammo slot (the extra slot given back, server_slot_back.lua): the ammo slot moves to the
-- new last slot, and the old place is never read. The loader answers a read one past the end by adding an empty place to the
-- game's list (seen on the 1.1 server copy, 15 Dec 2026), so this list does the same, and must stay at 66.
do
    local F = newWorld({ config = {} })
    local p = newPlayer(1, 67, ALL); W.players = { p }
    setmetatable(p.array, { __index = function(t, i)
        if type(i) == "number" and i == #t + 1 then rawset(t, i, NULL); return NULL end
    end })
    F.start(); ticks(3)
    eq(table.concat(p.slots[67].A, ","), "7", "the filter is on the last of 67")
    table.remove(p.array); table.remove(p.slots)
    ticks(3)
    eq(#p.array, 66, "the list stays at 66: the old place is not read")
    eq(table.concat(p.slots[66].A, ","), "7", "the filter is on the new last slot")
    eq(logged("^Ammo slot: player 1: the inventory shrank to 66 slots; the ammo slot moves from slot 66 to slot 65 %(the old slot is not there to clear%)$"), 1, "said")
end

-- 16. The extra slot fails to load: the inventory stays intact.
do
    local real = package.searchers or package.loaders
    local saved = real[2]
    real[2] = function(name) if name == "server_ammo_extra" then return "\n\tno ammo_extra in this build" end return saved(name) end
    local ok, err = pcall(function()
        local F = newWorld()
        local p = newPlayer(1, 66, ALL); put(p, 0, "Arrow", 3); W.players = { p }
        check(F.start(), "the ammo slot starts without it"); ticks(10)
        eq(#p.slots[66].writes, 0, "no filter without the extra slot"); eq(#p.array, 66, "no slot added"); eq(p.recounts, 0, "no call")
        eq(logged("^Ammo slot: the extra slot could not be loaded %(.*no ammo_extra in this build.*%); the inventory is left alone$"), 1, "said")
    end)
    real[2] = saved
    if not ok then error(err, 0) end
end

print("test_ammo_extra: " .. checks .. " checks passed")
