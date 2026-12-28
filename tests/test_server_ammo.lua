-- The ammo slot (the LAST slot of each player's Common container) through the real server_ammo.lua and pal_rules.lua,
-- on a fake engine: players whose Common container is a list of slots (stack, item, Permission struct), the item data map that raises on an unknown key, a server
-- whose Permission can be made to ignore or refuse each way of writing, and a login that resets every Permission.
-- The only property the mod may write is a slot's Permission; any other write is a failed check.
-- Run: lua tests/test_ammo_slot.lua ./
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

local KINDS = { Arrow = 7, ShotgunBullet = 7, Stone = 1, Wood = 0, PalSphere = 2, Lantern = 9 }
local W

local function copy(a) local out = {}; for i = 1, #a do out[i] = a[i] end; return out end

-- One Common slot: a stack of an item (or nothing) and a Permission the mod can write in two ways.
local function newSlot(index)
    local s = { index = index, name = nil, count = 0, A = {}, B = {}, ids = {}, writes = {} }
    local perm = object("permission", setmetatable({}, { __index = function(_, k)
        if k == "PermissionTypeA" then return copy(s.A) end
        if k == "PermissionTypeB" then return copy(s.B) end
        if k == "PermissionItemStaticIds" then return copy(s.ids) end
    end }), { PermissionTypeA = function(v)
        s.writes[#s.writes + 1] = "field"
        assert(type(v) == "table" and ((#v == 1 and v[1] == 7) or #v == 0), "TypeA = {7}, or {} to clear")
        if W.fieldMode == "raises" then error("the field refused") end
        if W.fieldMode ~= "ignored" then s.A = copy(v) end
    end })
    s.object = object("slot" .. index, setmetatable({}, { __index = function(_, k)
        if k == "SlotIndex" then return s.index end
        if k == "StackCount" then W.stackReads=(W.stackReads or 0)+1; return s.count end
        if k == "ItemId" then return { StaticId = { ToString = function() assert(s.name, "the name of an empty slot was read"); return s.name end } } end
        if k == "Permission" then return perm end
    end }), { Permission = function(v)
        s.writes[#s.writes + 1] = "struct"
        assert(type(v) == "table" and type(v.PermissionTypeA) == "table" and type(v.PermissionTypeB) == "table"
            and type(v.PermissionItemStaticIds) == "table" and ((#v.PermissionTypeA == 1 and v.PermissionTypeA[1] == 7) or #v.PermissionTypeA == 0)
            and #v.PermissionTypeB == 0 and #v.PermissionItemStaticIds == 0, "the whole struct is TypeA {7} (or {} to clear) and two empty lists")
        if W.structMode == "raises" then error("the struct refused") end
        if W.structMode ~= "ignored" then s.A, s.B, s.ids = copy(v.PermissionTypeA), {}, {} end
    end })
    return s
end

local function newPlayer(n, size)
    local p = { n = n, slots = {}, writes = 0 }
    for i = 0, size - 1 do p.slots[#p.slots + 1] = newSlot(i) end
    p.array = {}
    for i, s in ipairs(p.slots) do p.array[i] = s.object end
    p.common = object("common" .. n, { ID = { ID = guid(2000 + n) }, ItemSlotArray = p.array })
    p.other = object("essential" .. n, { ID = { ID = guid(1000 + n) }, ItemSlotArray = {} })
    p.containers = { p.other, NULL, p.common }
    p.data = object("inventoryData" .. n, {
        MyInventoryInfo = { CommonContainerId = { ID = guid(2000 + n) } },
        InventoryMultiHelper = object("helper" .. n, { Containers = p.containers }),
    })
    p.account = object("account" .. n, { PlayerUId = guid(n), InventoryData = p.data })
    return p
end
local function put(p, index, name, count)
    local s = p.slots[index + 1]
    s.name, s.count = count > 0 and name or nil, count
end
local function last(p) return p.slots[#p.slots] end
-- the filter of slot `index`; the last slot (the ammo slot) when none is given
local function filter(p, index) local s = p.slots[(index or (#p.slots - 1)) + 1]; return table.concat(s.A, ",") end
local function resetAll(p) for _, s in ipairs(p.slots) do s.A, s.B, s.ids = {}, {}, {} end end
-- A login: the game makes a new Common container object (same id, same slots) with an empty Permission.
local function login(p)
    resetAll(p)
    p.common = object("common" .. p.n, { ID = { ID = guid(2000 + p.n) }, ItemSlotArray = p.array })
    p.containers[3] = p.common
end

local function newWorld(opts)
    W = { clock = 0, server = true, logs = {}, loops = {}, players = {}, finds = 0, assetLoaded = true, time = 1000, forgetters = {}, offers = {}, lookups = 0 }
    for k, v in pairs(opts or {}) do W[k] = v end
    local map = { Find = function(self, key)
        assert(type(self) == "table" and type(key) == "table" and key.fname, "Find takes an FName, with a colon")
        W.lookups = W.lookups + 1
        local t = KINDS[key.fname]
        if t == nil then error("Map key not found.") end
        return param(object("item " .. key.fname, { TypeA = t }))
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
        W.finds = W.finds + 1
        if W.noManager then return nil end
        return { default, manager }
    end
    -- The sort keeper (server_ammo_sort.lua) hooks the game's sort from the first tick: the game has the hook function; its own suite is test_server_ammo_sort.lua.
    _G.RegisterHook = function() end
    _G.StaticFindObject = function(path)
        if path == "/Game/Pal/DataAsset/Item/DA_StaticItemDataAsset.DA_StaticItemDataAsset" then return W.assetLoaded and asset or NULL end
        if path == "/Script/Engine.Default__KismetSystemLibrary" then return kismet end
        error("unexpected StaticFindObject " .. tostring(path))
    end
    local config = W.config or {}
    local env = {
        settings = R.settings(config),
        valid = function(o) return o ~= nil and o:IsValid() end,
        log = function(s) W.logs[#W.logs + 1] = s end,
        every = function(ms, fn) W.loops[#W.loops + 1] = { ms = ms, fn = fn } end,
        onMapLoad = function(fn) W.forgetters[#W.forgetters + 1] = fn end,
        now = function() return W.time end,
        clock = function() local v = W.clock; W.clock = W.clock + (W.step or 0); return v end,
    }
    if not W.noLink then
        env.link = { offer = function(name, slot)
            W.offers[#W.offers + 1] = { name = name, slot = slot, loops = #W.loops }
            if W.linkRefuses then error("link: unknown feature") end
            return true
        end }
    end
    W.F = dofile(root .. "Scripts/server_ammo.lua")(env)
    return W.F
end
local function ticks(n) for _ = 1, n do W.F.tick() end end
local function logged(pattern)
    local n = 0
    for _, l in ipairs(W.logs) do if l:find(pattern) then n = n + 1 end end
    return n
end
local function drop(pattern)
    local keep = {}
    for _, l in ipairs(W.logs) do if not l:find(pattern) then keep[#keep + 1] = l end end
    W.logs = keep
end

-- settings: on by default; a wrong kind is refused and keeps the default
do
    local s, refused = R.settings(nil)
    eq(s.ammoSlot.enabled, true, "on by default"); eq(#refused, 0, "nothing refused")
    s, refused = R.settings({ ammoSlot = { enabled = false } }); eq(s.ammoSlot.enabled, false, "can be turned off")
    for _, bad in ipairs({ "yes", 1, 0 }) do
        s, refused = R.settings({ ammoSlot = { enabled = bad } })
        eq(s.ammoSlot.enabled, true, "enabled = " .. tostring(bad) .. " is refused and keeps the default"); eq(table.concat(refused, ","), "ammoSlot.enabled", "and named")
    end
    s, refused = R.settings({ ammoSlot = false }); eq(s.ammoSlot.enabled, true, "a whole section of the wrong kind keeps its defaults")
    eq(table.concat(refused, ","), "ammoSlot", "and is named")
    s, refused = R.settings({ ammoSlot = { enabled = true, slot = 3 } }); eq(#refused, 0, "an unknown key is ignored"); eq(s.ammoSlot.slot, nil, "and not kept")
    -- Palished: the shipped config.lua carries the switch, on, and server.lua turns it into the module's settings
    local config = dofile(root .. "config.lua")
    check(config.ammoSlot == true, "config.lua carries the switch, on")
    local S = dofile(root .. "Scripts/server.lua")
    check(S.settings(config).ammoSlot.enabled == true and S.settings({ ammoSlot = false }).ammoSlot.enabled == false, "server.lua maps it")
end

-- 1. The usual case: the last slot of each player gets the whitelist, once, and nothing else is written or moved.
do
    local F = newWorld()
    local one, two = newPlayer(1, 66), newPlayer(2, 42)
    put(one, 65, "Arrow", 30); put(one, 7, "Wood", 5); put(two, 3, "ShotgunBullet", 12)
    W.players = { one, two }
    check(F.start(), "starts when turned on"); eq(#W.loops, 1, "one loop"); eq(W.loops[1].ms, 1000, "every second"); eq(#W.forgetters, 1, "told about a new map")
    ticks(1)
    eq(filter(one), "7", "player 1: the last slot takes TypeA 7"); eq(filter(two), "7", "player 2 too")
    for _, p in ipairs({ one, two }) do
        for i = 1, #p.slots - 1 do eq(#p.slots[i].writes, 0, "no other slot is written") end
        eq(#last(p).writes, 1, "the last slot written once, one way: the whole struct")
    end
    eq(last(one).count, 30, "the arrow stack stays where it is"); eq(one.slots[8].count, 5, "and so does the rest")
    eq(logged("^Ammo slot: player 1: slot 65 filter at first sight: TypeA {}, 0 TypeB, 0 item ids$"), 1, "the state found is logged, once")
    eq(logged("^Ammo slot: player 1: slot 65 filter written %(whole struct%) and read back: TypeA {7}, 0 TypeB, 0 item ids$"), 1, "the way that held is logged, once")
    eq(logged("^Ammo slot: player 2: slot 41 filter written %(whole struct%) and read back"), 1, "for each player")
    eq(logged("^Ammo slot: player 1 seen: 66 slots, slot 65 holds Arrow x30, ammo stacks in slots 65$"), 1, "the first look says where the ammo sits")
    eq(logged("^Ammo slot: player 2 seen: 42 slots, slot 41 holds nothing, ammo stacks in slots 3$"), 1, "also for a player with an empty last slot")
    local before = #W.logs
    ticks(60)
    eq(#W.logs, before, "a minute later nothing is said and nothing is written again"); eq(#last(one).writes, 1, "still one write")
    eq(W.finds, 1, "the player manager was found once")
    -- the item kinds are looked up once per name, not once per second
    eq(W.lookups, 3, "three distinct items, three lookups in all")
end

-- 2. Permission is not saved: a login resets it, and it is written again (said for the first three, then silent).
do
    local F = newWorld()
    local p = newPlayer(1, 42); W.players = { p }
    ticks(1)
    for i = 1, 5 do resetAll(p); ticks(2) end
    eq(filter(p), "7", "written again after each reset"); eq(#last(p).writes, 6, "six writes in all")
    eq(logged("was gone and is written again"), 2, "said for the second and third write only"); eq(logged("filter written"), 1, "the first write has its own line")
    -- it keeps being reset (another mod?): left alone after 20 rewrites, said once
    for i = 1, 40 do resetAll(p); ticks(1) end
    eq(#last(p).writes, 20, "20 writes at most for one player"); eq(logged("was reset 20 times; it is left alone"), 1, "said once")
    eq(F.rewrites, 20, "counted")
end

-- 2b. The cap is for one login, not for the run: a long-lived server sees many logins of one player.
do
    local F = newWorld()
    local p = newPlayer(1, 42); W.players = { p }
    local held = {}
    for i = 1, 22 do
        W.time = W.time + 3600
        login(p); ticks(2)
        held[#held + 1] = filter(p) == "7" and "y" or "N"
    end
    eq(table.concat(held), string.rep("y", 22), "all 22 logins get the filter")
    eq(#last(p).writes, 22, "one write per login"); eq(F.rewrites, 22, "counted for the run")
    eq(logged("slot 41 filter at first sight"), 22, "the state at login is said at each login")
    eq(logged("the slot 41 filter was reset"), 0, "and nothing was given up")
    -- a fight within one login still stops at 20, and the next login starts clean and says so again
    for i = 1, 30 do resetAll(p); ticks(1) end
    eq(#last(p).writes, 22 + 19, "the login that was fought over stops at 20 writes (one was made at login)")
    eq(logged("was reset 20 times; it is left alone"), 1, "said once")
    login(p); ticks(1)
    eq(filter(p), "7", "the next login is served again"); eq(logged("slot 41 filter at first sight"), 23, "and said")
    for i = 1, 30 do resetAll(p); ticks(1) end
    eq(logged("was reset 20 times; it is left alone"), 2, "the second fight is said again, once")
    -- a write that failed is said once per login, and tried at once at the next login
    newWorld({ structMode = "raises", fieldMode = "ignored" })
    local q = newPlayer(1, 42); W.players = { q }
    ticks(1); eq(logged("could not be written"), 1, "said")
    W.structMode, W.fieldMode = nil, nil
    login(q); ticks(1); eq(filter(q), "7", "a new login does not wait for the retry delay")
    -- a new map starts the count again too
    local G = newWorld()
    local r = newPlayer(1, 42); W.players = { r }; G.start(); ticks(1)
    for i = 1, 40 do resetAll(r); ticks(1) end
    eq(#last(r).writes, 20, "capped")
    W.forgetters[1](); W.time = W.time + 31; resetAll(r); ticks(2)
    eq(#last(r).writes, 21, "a new map lifts the cap")
end

-- 2c. A filter the game already set to something else is overwritten, not taken for ours.
do
    for _, other in ipairs({ { 2 }, { 7, 9 }, { 9 } }) do
        newWorld()
        local p = newPlayer(1, 42); W.players = { p }
        last(p).A = copy(other)
        ticks(2)
        eq(filter(p), "7", "TypeA {" .. table.concat(other, ",") .. "} is replaced by {7}"); eq(#last(p).writes, 1, "by one write")
        eq(logged("filter at first sight: TypeA {" .. table.concat(other, ",") .. "}"), 1, "and the state found is said")
    end
end

-- 3. The write is found by trying: the first way ignored, the second holds; the one that held goes first next time.
do
    newWorld({ structMode = "ignored" })
    local p = newPlayer(1, 42); W.players = { p }
    ticks(1)
    eq(filter(p), "7", "the second way held"); eq(table.concat(last(p).writes, ","), "struct,field", "both were tried, in order")
    eq(logged("^Ammo slot: player 1: slot 41 filter written %(TypeA field%) and read back: TypeA {7}"), 1, "the log names the way that held")
    resetAll(p); ticks(1)
    eq(table.concat(last(p).writes, ","), "struct,field,field", "after a reset the way that held is tried first, and holds: one call")
    -- another player, same run: the same way first
    local q = newPlayer(2, 42); W.players = { p, q }; ticks(1)
    eq(table.concat(last(q).writes, ","), "field", "and for the next player")
    -- the first way raises
    newWorld({ structMode = "raises" })
    p = newPlayer(1, 42); W.players = { p }; ticks(1)
    eq(filter(p), "7", "a way that raises does not stop the next one"); eq(logged("%(TypeA field%) and read back"), 1, "said")
end

-- 4. No way holds: said once per player with the reason of each way, tried again every 30 s, never raises.
do
    newWorld({ structMode = "raises", fieldMode = "ignored" })
    local p, q = newPlayer(1, 42), newPlayer(2, 42); W.players = { p, q }
    ticks(1)
    eq(filter(p), "", "nothing took")
    eq(logged("^Ammo slot: player 1: the slot 41 filter could not be written: whole struct: .*the struct refused; TypeA field: written but not read back %(TypeA {}, 0 TypeB, 0 item ids%) %(tried again every 30 s, said once%)$"), 1,
        "the reason of each way is logged")
    eq(logged("could not be written"), 2, "once per player")
    ticks(29); eq(#last(p).writes, 2, "no new attempt for 29 s")
    ticks(1); eq(#last(p).writes, 4, "tried again at 30 s"); eq(logged("could not be written"), 2, "without a new line")
    W.structMode, W.fieldMode = nil, nil
    ticks(30); eq(filter(p), "7", "and when the game allows it, it is written")
    eq(logged("slot 41 filter written %(whole struct%)"), 2, "said as a normal first write")
end

-- 5. Where the ammo lands: each arrival and each change is a line; bounded.
do
    newWorld()
    local p = newPlayer(1, 66); W.players = { p }
    put(p, 4, "Arrow", 100)
    ticks(1); drop("^Ammo slot: player 1 seen")
    put(p, 5, "ShotgunBullet", 30); ticks(1)
    eq(logged("^Ammo slot: ShotgunBullet %+30 landed in slot 5 %(slot 65 held nothing; player 1%)$"), 1, "a new stack: the arrival, with what the ammo slot held")
    put(p, 4, "Arrow", 120); ticks(1)
    eq(logged("^Ammo slot: Arrow %+20 landed in slot 4 %(slot 65 held nothing; player 1%)$"), 1, "a top-up: the difference")
    put(p, 4, "Arrow", 100); ticks(3)
    local n = #W.logs
    put(p, 4, "Arrow", 80); ticks(2); eq(#W.logs, n, "a stack that shrinks (a reload) is not logged")
    put(p, 65, "Arrow", 40); ticks(1)
    eq(logged("^Ammo slot: Arrow %+40 landed in slot 65 %(slot 65 held Arrow x40; player 1%)$"), 1, "ammo that lands in the ammo slot says so")
    put(p, 65, "Arrow", 0); ticks(1)
    eq(logged("^Ammo slot: Arrow x40 left slot 65 %(slot 65 holds nothing; player 1%)$"), 1, "a stack that goes away is said")
    -- a stack that moves from slot 5 to slot 9 (a sort): left, then landed
    put(p, 5, "ShotgunBullet", 0); put(p, 9, "ShotgunBullet", 30); ticks(1)
    eq(logged("ShotgunBullet x30 left slot 5"), 1, "moved: left"); eq(logged("ShotgunBullet %+30 landed in slot 9"), 1, "and landed")
    -- a different kind in the same slot
    put(p, 9, "Arrow", 7); ticks(1)
    eq(logged("Arrow %+7 landed in slot 9"), 1, "another kind in the slot is an arrival, not a top-up")
    eq(logged("ShotgunBullet x30 left slot 9"), 1, "and the old one left")
    -- something that is not ammo is not an arrival
    n = #W.logs
    put(p, 12, "Wood", 50); put(p, 13, "PalSphere", 9); ticks(2); eq(#W.logs, n, "other items are not ammo")
end

-- 6. A non-ammo item in the last slot: said once, again only when it is another one (or it came back).
do
    newWorld()
    local p = newPlayer(1, 42); W.players = { p }
    put(p, 41, "Stone", 3)
    ticks(5)
    eq(logged("^Ammo slot: slot 41 of player 1 holds Stone x3, which is not ammo %(the filter does not move it out%)$"), 1, "said once")
    eq(last(p).count, 3, "and left where it is")
    put(p, 41, "Wood", 9); ticks(3); eq(logged("holds Wood x9, which is not ammo"), 1, "another item: another line")
    put(p, 41, "Wood", 0); ticks(1); put(p, 41, "Wood", 9); ticks(3); eq(logged("holds Wood x9, which is not ammo"), 2, "back after a gap: said again")
    put(p, 41, "Arrow", 9); ticks(1); eq(logged("which is not ammo"), 3, "ammo in the ammo slot is not a complaint")
end

-- 7. The log stays small: at most 300 arrival lines in a run, then one line saying so.
do
    newWorld()
    local p = newPlayer(1, 42); W.players = { p }
    ticks(1)
    local before = #W.logs
    for i = 1, 400 do
        put(p, 5, "Arrow", i); ticks(1)
        if i % 2 == 0 then put(p, 5, "Arrow", 0); ticks(1) end
    end
    eq(logged("landed in slot") + logged("left slot"), 300, "300 arrival and departure lines and no more")
    eq(logged("lines written; the rest of this run is not logged"), 1, "and the line that says so"); eq(#W.logs - before, 301, "nothing else in the log")
    W.stackReads = 0
    resetAll(p); ticks(10)
    eq(W.stackReads, 0, "no more diagnostic scans")
    eq(filter(p), "7", "the permission is still repaired")
    login(p); ticks(2)
    eq(W.stackReads, 42, "one fresh snapshot after login even past the limit")
end

-- 8. Server only: a client of a server writes nothing.
do
    newWorld({ server = false })
    local p = newPlayer(1, 42); W.players = { p }; put(p, 41, "Arrow", 5)
    ticks(5)
    eq(filter(p), "", "no filter written on a client"); eq(#last(p).writes, 0, "no write at all"); eq(logged("this is a client of a server"), 1, "said once")
    eq(logged("seen"), 0, "and nothing watched")
end

-- 9. Waiting for the game: no manager yet, no item data yet, an inventory not there yet, no slot yet.
do
    newWorld({ noManager = true })
    local p = newPlayer(1, 42); W.players = { p }
    ticks(5); eq(#W.logs, 0, "no player manager yet: nothing said"); eq(filter(p), "", "nothing written")

    newWorld({ assetLoaded = false })
    p = newPlayer(1, 42); W.players = { p }; put(p, 3, "Arrow", 5)
    ticks(4)
    eq(filter(p), "7", "the filter does not wait for the item data"); eq(logged("seen"), 0, "but nothing is watched without it")
    W.assetLoaded = true; ticks(1)
    eq(logged("^Ammo slot: player 1 seen: 42 slots, slot 41 holds nothing, ammo stacks in slots 3$"), 1, "watched as soon as the data is there, with no false arrival")
    eq(logged("landed"), 0, "")

    newWorld()
    local early = newPlayer(1, 42)
    early.account = object("account1", { PlayerUId = guid(1), InventoryData = NULL })
    W.players = { early }
    ticks(3); eq(#W.logs - logged("^Ammo slot: hooked RequestSortInventory_ToServer"), 0, "an inventory that is not there yet: nothing (but the sort keeper's own line)")
    early.account = object("account1", { PlayerUId = guid(1), InventoryData = early.data })
    ticks(1); eq(filter(early), "7", "served once it exists")

    newWorld()
    local empty = newPlayer(1, 0); W.players = { empty }
    ticks(3); eq(logged("^Ammo slot: player 1: the Common container has no last slot yet %(0 slots%); waiting$"), 1, "no slot: said once")
    empty.slots = { newSlot(0) }; empty.array[1] = empty.slots[1].object
    ticks(1); eq(filter(empty), "7", "written when the slot appears")

    -- the array is not in slot order: the slot that says it is the last (4) is the one
    newWorld()
    local odd = newPlayer(1, 5)
    odd.array[1], odd.array[5] = odd.array[5], odd.array[1]
    W.players = { odd }; ticks(1)
    eq(filter(odd, 4), "7", "the last slot is found by its own index"); eq(filter(odd, 0), "", "not by its place in the list")
end

-- 10. An item the data does not know: said once, not ammo, the rest is watched.
do
    newWorld()
    local p = newPlayer(1, 42); W.players = { p }; put(p, 2, "ModdedThing", 4)
    ticks(3)
    eq(logged("^Ammo slot: ModdedThing is not in the item data, so it is not counted as ammo$"), 1, "said once")
    put(p, 6, "Arrow", 5); ticks(1); eq(logged("Arrow %+5 landed in slot 6"), 1, "and the ammo is still watched")
end

-- 11. The module offers its feature to the link only once it started; off means no loop and no offer.
do
    local F = newWorld({ config = { ammoSlot = { enabled = false } } })
    check(not F.start(), "off: not started"); eq(#W.loops, 0, "no loop"); eq(#W.offers, 0, "no offer"); eq(#W.forgetters, 0, "nothing to forget")
    F = newWorld()
    eq(#W.offers, 0, "built, not started: no offer yet")
    check(F.start(), "started"); eq(#W.offers, 1, "one offer"); eq(W.offers[1].name, "ammoSlot", "the ammo slot"); eq(W.offers[1].slot, 4094, "AMMO_LAST (4094): the last slot of each player"); eq(W.offers[1].loops, 1, "after its loop was registered")
    F = newWorld({ linkRefuses = true })
    check(F.start(), "a link that refuses does not stop the module"); eq(logged("the link refused the offer, so Palished is not told: .*unknown feature"), 1, "said")
    F = newWorld({ noLink = true })
    check(F.start(), "no link in the run: still started"); eq(logged("no link in this run"), 1, "said")
end

-- 12. A new map: the manager is forgotten and searched again 30 s later; what was seen is seen again, with no false arrival.
do
    local F = newWorld()
    local p = newPlayer(1, 42); W.players = { p }; put(p, 4, "Arrow", 10)
    F.start(); ticks(2)
    local finds = W.finds
    eq(W.finds, 1, "found once")
    W.forgetters[1]()
    local fresh = newPlayer(1, 42); put(fresh, 4, "Arrow", 99); last(fresh).A = {} -- the new world's container, a filter not yet set
    W.players = { fresh }
    W.time = W.time + 5; ticks(20); eq(W.finds, finds, "right after the new map: nothing searched")
    W.time = W.time + 31; ticks(2)
    eq(W.finds, finds + 1, "31 s later: one search")
    eq(filter(fresh), "7", "the filter is written in the new world"); eq(logged("landed"), 0, "and the stack there is no arrival: it is seen again from a clean slate")
    eq(logged("seen"), 2, "said again for the new world")
    W.server = false; W.forgetters[1](); W.time = W.time + 31; ticks(2)
    eq(logged("this is a client of a server"), 1, "the role is asked again")
end

-- 13. A player who comes later gets his number and his filter; a dead account is skipped.
do
    newWorld()
    local one = newPlayer(1, 42); W.players = { one }; ticks(2)
    local late = newPlayer(2, 42); W.players[2] = late; ticks(1)
    eq(filter(late), "7", "served when the account appears"); eq(logged("^Ammo slot: player 2 seen"), 1, "as player 2")
    kill(one.account); ticks(3); eq(logged("ERROR"), 0, "a dead account is skipped, nothing raised")
end

-- 14. The cost of a tick is said once a minute (every minute for ten minutes, then only a slow one), at most 30 lines.
do
    local F = newWorld({ step = 0.0005 })
    local p = newPlayer(1, 42); W.players = { p }
    ticks(1); eq(logged("tick cost"), 0, "nothing before a minute has passed")
    W.time = W.time + 30; ticks(1); eq(logged("tick cost"), 0, "30 s is not a minute")
    W.time = W.time + 30; ticks(1)
    eq(logged("^Ammo slot: tick cost in the last 60 s: worst 0%.50 ms, mean 0%.50 ms over 3 ticks, 1 players in the last$"), 1, "a minute: worst, mean, count, players")
    W.time = W.time + 60; W.step = 0.003; ticks(1)
    eq(logged("worst 3%.00 ms, mean 3%.00 ms over 1 ticks"), 1, "the next window starts clean")
    -- after ten minutes only a slow window is said
    W.time = W.time + 600; W.step = 0.0005; ticks(1); local n = logged("tick cost")
    W.time = W.time + 60; ticks(1); eq(logged("tick cost"), n, "a fast minute after ten minutes is not said")
    W.time = W.time + 60; W.step = 0.0025; ticks(1); eq(logged("tick cost"), n + 1, "a slow one is")
    -- bounded
    for i = 1, 100 do W.time = W.time + 60; ticks(1) end
    eq(logged("tick cost"), 30, "30 lines at most in a run")
    -- a client times nothing and says nothing
    newWorld({ server = false, step = 0.01 }); W.players = { newPlayer(1, 42) }
    for i = 1, 5 do W.time = W.time + 60; ticks(1) end
    eq(logged("tick cost"), 0, "idle on a client")
end

-- 15. The container grows within one login (the extra slot, a new pouch): the filter moves to the new last slot and
-- is cleared on the old one, read back; one line; nothing is moved; the new slot starts its own rewrite count.
do
    local function grow(p, n) for _ = 1, n do local s = newSlot(#p.slots); p.slots[#p.slots + 1] = s; p.array[#p.array + 1] = s.object end end
    local F = newWorld()
    local p = newPlayer(1, 42); W.players = { p }
    put(p, 41, "Arrow", 30); put(p, 5, "Wood", 4)
    ticks(2)
    eq(filter(p, 41), "7", "before: slot 41 is the ammo slot"); drop("")
    grow(p, 1); put(p, 42, "Stone", 8)
    ticks(1)
    eq(filter(p, 42), "7", "the new last slot takes the ammo filter"); eq(filter(p, 41), "", "the old slot is cleared and reads back clear")
    eq(#p.slots[42].writes, 2, "the old slot: the ammo filter, then the clear (one write each, the whole struct)")
    eq(p.slots[42].count, 30, "the ammo in the old slot stays"); eq(p.slots[43].count, 8, "and what is in the new slot"); eq(p.slots[6].count, 4, "and the rest")
    eq(logged("^Ammo slot: player 1: the inventory grew to 43 slots; the ammo slot moves from slot 41 to slot 42 %(ammo already in slot 41 stays there until the player moves it; its filter is cleared %(whole struct%) and read back: TypeA {}, 0 TypeB, 0 item ids%)$"), 1,
        "one line says the move, the clear and that nothing is moved")
    eq(logged("the inventory"), 1, "and it is the only move line")
    eq(logged("^Ammo slot: player 1: slot 42 filter written %(whole struct%) and read back: TypeA {7}"), 1, "the new slot's own first write is said as usual")
    eq(logged("slot 42 of player 1 holds Stone x8, which is not ammo"), 1, "a non-ammo item in the new last slot is said")
    eq(p.slots[43].count, 8, "and stays where it is (nothing moved, created or removed)")
    local n = #W.logs; ticks(30); eq(#W.logs, n, "then nothing more is said"); eq(#p.slots[42].writes, 2, "nor written")
    -- the old slot takes anything again; another growth moves it again
    grow(p, 3); ticks(1)
    eq(filter(p, 45), "7", "a new pouch: the filter follows to slot 45"); eq(filter(p, 42), "", "slot 42 is cleared"); eq(logged("the inventory grew to 46 slots; the ammo slot moves from slot 42 to slot 45"), 1, "said")
    eq(logged("the inventory"), 2, "one line per move")
    -- the new slot's rewrite count starts afresh: the old slot was fought over to the cap, the new one is written
    for i = 1, 25 do resetAll(p); ticks(1) end
    eq(#p.slots[46].writes, 20, "20 rewrites at most, as for any slot")
    grow(p, 1); resetAll(p); ticks(1)
    eq(filter(p, 46), "7", "after a move the count is afresh: the new slot is written although the old one reached the cap (20)")
    eq(logged("was reset 20 times; it is left alone"), 1, "(said once: slot 46 was fought over to the cap before the move)")
    -- a new login forgets the slot: first sight again, no move line, the last slot of the new container
    local moves = logged("the inventory")
    login(p); ticks(1)
    eq(logged("the inventory"), moves, "a login is not a move"); eq(logged("^Ammo slot: player 1: slot 46 filter at first sight"), 1, "the first sight is said again, for the current last slot")
    eq(filter(p, 46), "7", "and the filter is written there")
end

-- 15b. A clear that does not hold is said, not hidden; a slot that was already clear needs no write.
do
    newWorld()
    local p = newPlayer(1, 42); W.players = { p }
    ticks(1)
    W.structMode, W.fieldMode = "ignored", "ignored"
    local s = newSlot(42); p.slots[43] = s; p.array[43] = s.object
    ticks(1)
    eq(logged("moves from slot 41 to slot 42 %(ammo already in slot 41 stays there until the player moves it; its filter could not be cleared: whole struct: written but not read back %(TypeA {7}, 0 TypeB, 0 item ids%); TypeA field: written but not read back"), 1,
        "a clear that did not read back is said, with the reason of each way")
    eq(logged("the inventory"), 1, "still one move line"); eq(filter(p, 41), "7", "the old filter is still there, and said so")
    -- already clear: no write
    newWorld()
    local q = newPlayer(1, 42); W.players = { q }; ticks(1)
    resetAll(q); local before = #q.slots[42].writes
    local t = newSlot(42); q.slots[43] = t; q.array[43] = t.object
    ticks(1)
    eq(#q.slots[42].writes, before, "an old slot that reads clear is not written"); eq(logged("its filter was already clear"), 1, "and the line says so")
end

print("test_ammo_slot: " .. checks .. " checks passed")
