-- Behavioral harness: hardwood.lua on a fake engine.
-- The construction menu asks IsEnoughMaterials of each build; the game answers through an out value, and the mod's
-- hook (the loader runs it after the game's function) may turn "not enough" into "enough" when the Palatable record
-- says the server swaps hardwood for the missing wood and the player's counts cover it. The counts are the menu's
-- own CachedControllableItemNumMap. The game's own check then refuses the build in C++ and sends nothing: after the build key
-- the mod sends the request itself through the local player's own network component. The record comes from a fake link;
-- the loader's hooks, timers and objects are fakes.
local root = arg[1] or "./"
package.path = root .. "Scripts/?.lua;" .. package.path
local realprint = print
local function check(c, what) assert(c, what) end

local logs = {}
function print(s) assert(s:find("^%[Palished%] ") and s:sub(-1) == "\n", "log tag: " .. s); logs[#logs + 1] = (s:gsub("^%[Palished%] ", ""):gsub("\n$", "")) end
local function logged(text) local n = 0 for _, l in ipairs(logs) do if l:find(text, 1, true) then n = n + 1 end end return n end

local MENU = "/Game/Pal/Blueprint/UI/UserInterface/IngameMenu/Construction/WBP_IngameMenu_Construction_Menu.WBP_IngameMenu_Construction_Menu_C"
local ENOUGH, PRESS, REQUEST = MENU .. ":IsEnoughMaterials", "/Script/Pal.PalUIBuildingModel:BuildObject", "/Script/Pal.PalNetworkPlayerComponent:RequestBuild_ToServer"
local UTILITY = "/Script/Pal.Default__PalUtility"
local BUILD_TABLE = "/Game/Pal/DataTable/MapObject/Building/DT_BuildObjectDataTable.DT_BuildObjectDataTable"

-- ---------------------------------------------------------------- the loader
local loaded, hooks, notices, mapHooks, jobs, now = {}, {}, {}, {}, {}, 0
local function object(fields) -- an engine object: IsValid, and nothing else unless given
    local o = {alive = true}
    return setmetatable(o, {__index = function(t, k)
        if k == "IsValid" then return function() return rawget(t, "alive") end end
        return fields[k]
    end})
end
function FName(s) return {name = s, ToString = function() return s end} end
local found, lists, scans = {}, {}, 0
local looked, tried = {}, {}
function StaticFindObject(path) looked[path] = true; if found[path] then return found[path] end end
function FindAllOf(class) scans = scans + 1; return lists[class] end
function RegisterHook(path, first, second)
    tried[path] = (tried[path] or 0) + 1
    assert(not looked[path], "the hook path is not looked up by the script: RegisterHook does it (17 ms): " .. path)
    -- the loader refuses a function whose package is not loaded (no UFunction with the specified name)
    if not loaded[path] then error("no UFunction " .. path) end
    assert(type(first) == "function", "hook callback"); assert(not hooks[path], "hooked twice: " .. path); hooks[path] = {first = first, second = second}
end
function NotifyOnNewObject(path, fn) notices[path] = fn end
function RegisterLoadMapPreHook(fn) mapHooks[#mapHooks + 1] = fn end
local function later(ms, fn) jobs[#jobs + 1] = {at = now + ms, fn = fn} end
local function run(ms)
    now = now + ms
    local again = true
    while again do
        again = false
        for i, j in ipairs(jobs) do if j.at <= now then table.remove(jobs, i); j.fn(); again = true; break end end
    end
end

-- ---------------------------------------------------------------- the game's data
local reads = 0
local function menu(counts)
    local map = {Find = function(_, name) reads = reads + 1; local n = counts[name.name]; if n then return {get = function() return n end} end end}
    return object({CachedControllableItemNumMap = map})
end
-- a build's row: up to four materials {id, count}
local function row(id, materials)
    local d = {MapObjectId = FName(id)}
    for i = 1, 4 do
        local m = materials[i]
        d["Material" .. i .. "_Id"] = FName(m and m[1] or "None")
        d["Material" .. i .. "_Count"] = m and m[2] or 0
    end
    return d
end
local function param(v) return {get = function() return v end} end
local function out(v) local o = {value = v, sets = 0}; function o.get() return o.value end; function o.set(_, x) o.value = x; o.sets = o.sets + 1 end; return o end
local asked
local link = {record = nil}
function link.current(given) asked = given; return link.record end

local function ask(widget, data, was)
    local enough = out(was or false)
    hooks[ENOUGH].first({get = function() return widget end}, param(data), enough)
    return enough
end

-- ---------------------------------------------------------------- 1. install: hooks when their functions exist
local boot = loadfile(root .. "Scripts/hardwood.lua")
local M = boot()(later, link)
check(M and #mapHooks == 1 and notices[MENU], "registered: map hook, notice for the menu class")
run(1000)
check(next(hooks) == nil, "nothing hooked while no function is loaded")
check(logged("is not loaded yet") >= 1, "said that the functions are not loaded")
loaded[PRESS], loaded[REQUEST] = true, true
notices[MENU](object({})); run(100) -- each new menu looks again
-- the native functions are hooked as soon as they exist, the menu's when its class has loaded
check(hooks[PRESS] and hooks[REQUEST] and not hooks[ENOUGH], "native functions hooked, menu function not yet")
loaded[ENOUGH] = true
-- at a menu's creation notice: the menu's own hook at once, before its first call (PK, 2026-12-10: "load up" against
-- the vanilla's instant), and no lookup of another class's function (about 17 ms each in the game, JEU.md)
local finder, finds = StaticFindObject, {}
StaticFindObject = function(path) finds[#finds + 1] = path; return finder(path) end
notices[MENU](object({}))
check(hooks[ENOUGH], "the menu's IsEnoughMaterials hooked at its creation notice")
for _, path in ipairs(finds) do check(path:sub(1, #MENU + 1) == MENU .. ":", "looked up at the notice: " .. path) end
StaticFindObject = finder
run(100)
check(type(hooks[ENOUGH].first) == "function" and type(hooks[ENOUGH].second) == "function", "callback first, empty one second (the call shape proved on 5 Dec)")
check(type(hooks[PRESS].first) == "function" and type(hooks[PRESS].second) == "function", "the build key: a callback before and one after")
check(logged("hooked " .. ENOUGH) == 1, "hook line")
notices[MENU](object({})); run(100)
check(logged("hooked " .. ENOUGH) == 1, "never hooked twice")

local function reset() logs = {}; reads = 0; asked = nil end
local FEATURE = {version = {0, 3, 0}, features = {hardwood = true}}
local SHOP = row("Workbench", {{"Wood", 2}})

-- ---------------------------------------------------------------- 2. without the record bit the hook does nothing
do
    reset()
    link.record = nil
    local e = ask(menu({Wood = 0, Wood_Fine = 9}), SHOP)
    check(e.value == false and e.sets == 0 and #logs == 0, "no record: untouched")
    link.record = {version = {0, 3, 0}, features = {ammoSlot = true}, ammoSlot = 0}
    e = ask(menu({Wood = 0, Wood_Fine = 9}), SHOP)
    check(e.value == false and e.sets == 0 and #logs == 0, "record without the hardwood bit: untouched")
    link.record = {version = {0, 3, 0}}
    e = ask(menu({Wood = 0, Wood_Fine = 9}), SHOP)
    check(e.value == false and #logs == 0, "record without features: untouched")
    check(reads == 0, "the counts are not even read without the bit")
end

-- ---------------------------------------------------------------- 3. what the menu answers
do
    reset(); link.record = FEATURE
    local w = menu({Wood = 0, Wood_Fine = 9})
    local e = ask(w, SHOP, true)
    check(e.value == true and e.sets == 0 and reads == 0 and asked == nil, "enough wood already: the game's yes left alone, nothing read")
    e = ask(w, SHOP)
    check(asked ~= nil and asked:IsValid(), "the link is asked from the menu widget")
    check(e.value == true and e.sets == 1, "short wood covered by spare hardwood: enough")
    check(logged("the menu is told 'enough' for Workbench thanks to hardwood: wood 0/2, hardwood 9 (the build itself needs 0)") == 1, "named line, with the counts")
    ask(w, SHOP); ask(w, SHOP)
    check(logged("the menu is told 'enough' for Workbench") == 1, "once per build id")
    ask(w, row("Stone_Foundation", {{"Wood", 3}}))
    check(logged("the menu is told 'enough' for") == 2, "another build, another line")
    -- partly short: 1 wood of 3, so 2 hardwood are missing
    reset()
    e = ask(menu({Wood = 1, Wood_Fine = 2}), row("Wall_Wood", {{"Wood", 3}}))
    check(e.value == true, "1 hardwood for 1 missing wood: 2 missing, 2 spare")
    e = ask(menu({Wood = 1, Wood_Fine = 1}), row("Wall_Wood2", {{"Wood", 3}}))
    check(e.value == false and e.sets == 0, "not covered: 2 missing, 1 spare")
    check(logged("Wall_Wood2") == 0, "no line for a build that stays refused")
    -- the count may come as a plain number, not wrapped
    local plainMap = object({CachedControllableItemNumMap = {Find = function(_, name) return ({Wood = 0, Wood_Fine = 4})[name.name] end}})
    e = ask(plainMap, row("Plain", {{"Wood", 4}}))
    check(e.value == true, "plain numbers from Find read too")
    -- absent from the map is zero
    e = ask(menu({}), SHOP)
    check(e.value == false, "no hardwood at all: refused")
end

-- ---------------------------------------------------------------- 3b. hardwood in a base chest does not count: the server
-- turns only what the player carries, so the menu does not promise more
do
    reset(); link.record = FEATURE
    local carried = 1
    found[UTILITY] = object({GetLocalInventoryData = function(_, from)
        assert(from:IsValid(), "asked from a live widget")
        return {CountItemNum = function(_, name) assert(name.name == "Wood_Fine"); return carried end}
    end})
    local e = ask(menu({Wood = 0, Wood_Fine = 9}), row("Carried_A", {{"Wood", 2}}))
    check(e.value == false and e.sets == 0, "9 hardwood around but 1 carried: 2 missing, not enough")
    carried = 2
    e = ask(menu({Wood = 0, Wood_Fine = 9}), row("Carried_B", {{"Wood", 2}}))
    check(e.value == true, "2 carried cover 2 missing")
    found[UTILITY] = nil
end

-- ---------------------------------------------------------------- 4. the other cases
do
    reset(); link.record = FEATURE
    local e = ask(menu({Wood = 0, Wood_Fine = 9, Stone = 1}), row("Furnace", {{"Wood", 2}, {"Stone", 3}}))
    check(e.value == false and e.sets == 0, "another material missing: not ours to cover")
    e = ask(menu({Wood = 0, Wood_Fine = 9, Stone = 3}), row("Furnace2", {{"Wood", 2}, {"Stone", 3}}))
    check(e.value == true, "the other material there: covered")
    e = ask(menu({Wood = 5, Wood_Fine = 9, Stone = 1}), row("Furnace3", {{"Wood", 2}, {"Stone", 3}}))
    check(e.value == false, "wood is not short and the game refused for stone: untouched")
    e = ask(menu({Wood = 5}), row("Free", {}))
    check(e.value == false and e.sets == 0, "a build with no material: nothing to cover")
    -- the build itself needs hardwood: that comes first
    e = ask(menu({Wood = 0, Wood_Fine = 4}), row("Fine1", {{"Wood", 2}, {"Wood_Fine", 3}}))
    check(e.value == false and e.sets == 0, "hardwood 4, the build keeps 3: 1 spare for 2 missing")
    e = ask(menu({Wood = 0, Wood_Fine = 5}), row("Fine2", {{"Wood", 2}, {"Wood_Fine", 3}}))
    check(e.value == true, "hardwood 5, the build keeps 3: 2 spare for 2 missing")
    check(logged("hardwood 5 (the build itself needs 3)") == 1, "the line names what the build itself needs")
    e = ask(menu({Wood = 2, Wood_Fine = 1}), row("Fine3", {{"Wood", 2}, {"Wood_Fine", 3}}))
    check(e.value == false and e.sets == 0, "wood there but the build's own hardwood short: not ours")
    -- two wood slots in one build add up
    e = ask(menu({Wood = 1, Wood_Fine = 3}), row("Two", {{"Wood", 2}, {"Wood", 2}}))
    check(e.value == true, "two wood materials: 3 missing, 3 spare")
end

-- ---------------------------------------------------------------- 5. a menu that died, a build that cannot be read
do
    reset(); link.record = FEATURE
    local dead = menu({Wood = 0, Wood_Fine = 9}); dead.alive = false
    local e = ask(dead, row("Ghost", {{"Wood", 2}}))
    check(e.value == false and #logs == 0 and asked == nil, "a dead widget is not touched")
    e = ask(menu({Wood = 0, Wood_Fine = 9}), {MapObjectId = FName("Broken")}) -- no material fields: a Lua error, said once
    check(e.value == false and logged("ERROR hardwood for wood") == 1, "an error is logged, not raised")
    ask(menu({Wood = 0, Wood_Fine = 9}), {MapObjectId = FName("Broken")})
    check(logged("ERROR hardwood for wood") == 1, "the same error is said once")
end

-- ---------------------------------------------------------------- 6. the build key: the game's own check refuses, the mod sends
-- Two players in the world, the other one's components listed first: the request must leave through ours.
local requests, selected, has, enable, target
local pc1, pawn1, builder1, net1
local function thing(name, owner, fields)
    fields = fields or {}
    fields.GetAddress = function() return name end
    fields.GetOwner = function() return owner end
    return object(fields)
end
local function world(opts)
    opts = opts or {}
    requests, selected, has, enable = {}, "Workbench", false, 62
    target = object({K2_GetActorLocation = function() return {X = 10.5, Y = 20.5, Z = 30.5} end,
                     K2_GetActorRotation = function() return {Pitch = 5.0, Yaw = 123.1, Roll = -1.4} end})
    local function builderOf(owner, name)
        return thing(name, owner, {
            GetSelectedBuildObjectId = function(_, out) if selected == "unreadable" then error("no id") end; out.OutSelectedBuildObjectId = FName(selected) end,
            IsEnableBuild = function() return enable end,
            IsExistsMaterialForBuildObject = function(_, row) assert(row.MapObjectId:ToString() == selected, "the build's row is asked about"); return has end,
            InstallChecker = {TargetBuildObject = target}})
    end
    local pc2 = thing("pc2"); local pawn2 = thing("pawn2", pc2); pc2.Pawn = pawn2
    local builder2, net2 = builderOf(pawn2, "b2"), thing("n2", thing("t2", pc2), {RequestBuild_ToServer = function() error("the other player's component was used") end})
    pc1 = thing("pc1"); pawn1 = thing("pawn1", pc1); pc1.Pawn = pawn1
    builder1 = builderOf(pawn1, "b1")
    net1 = thing("n1", thing("t1", pc1), {RequestBuild_ToServer = function(_, id, loc, rot, a, b) requests[#requests + 1] = {id = id, loc = loc, rot = rot, a = a, b = b} end})
    lists = opts.nothing and {} or {PalBuilderComponent = {builder2, builder1}, PalNetworkPlayerComponent = {net2, net1}}
    found[UTILITY] = object({GetLocalPlayerController = function(_, from) assert(from:IsValid(), "a live object to ask from"); return pc1 end})
    found[BUILD_TABLE] = object({FindRow = function(_, id) assert(type(id) == "string", "FindRow takes a plain string"); return row(id, {{"Wood", 2}}) end})
    scans = 0
    for _, f in ipairs(mapHooks) do f() end -- a new world
end
local model = {get = function() return object({}) end}
local function press(afterToo)
    hooks[PRESS].first(model)
    if afterToo ~= false then hooks[PRESS].second(model) end
end

do
    reset(); link.record = FEATURE
    local touched = 0
    local id = {get = function() touched = touched + 1; return FName("Workbench") end}
    world()
    press()
    hooks[REQUEST].first({get = function() end}, id)
    check(#logs == 0 and touched == 0 and scans == 0 and #requests == 0, "no hardwood answer yet: key and request are not logged, the id not read, no object search")
    local w = menu({Wood = 0, Wood_Fine = 9})
    ask(w, SHOP)
    logs = {}
    press()
    check(scans == 2, "the player's builder and network components are searched once")
    check(logged("build key pressed for Workbench") == 1, "the key press names the selected build")
    check(logged("the game refused Workbench for want of wood, sending the build request") == 1, "the refusal and the send are logged")
    check(#requests == 1, "one request leaves, through the local player's own component")
    local r = requests[1]
    check(r.id:ToString() == "Workbench" and r.loc.X == 10.5 and r.loc.Y == 20.5 and r.loc.Z == 30.5, "with the build id and the preview's place")
    local q = M.quaternion({Pitch = 5.0, Yaw = 123.1, Roll = -1.4})
    check(math.abs(q.X - 0.044) < 0.002 and math.abs(q.Y + 0.010) < 0.002 and math.abs(q.Z - 0.879) < 0.002 and math.abs(q.W - 0.475) < 0.002, "the quaternion matches the game's own for the one turn checked")
    local want = M.quaternion({Pitch = 5.0, Yaw = 123.1, Roll = -1.4})
    check(r.rot.X == want.X and r.rot.Y == want.Y and r.rot.Z == want.Z and r.rot.W == want.W, "the turn is sent as that quaternion")
    check(type(r.a) == "table" and type(r.b) == "table" and next(r.a) == nil and next(r.b) == nil, "the two trailing parameters are empty tables, as in the probe")
    hooks[REQUEST].first({get = function() end}, id)
    check(logged("build request sent to the server for Workbench") == 1, "the hook's line for the request that left")
    hooks[REQUEST].first({get = function() end}, {get = function() return FName("Foundation") end})
    check(logged("build request sent") == 1, "a request for a build the menu was not told about is not logged")
    hooks[REQUEST].first({get = function() end}, {get = function() error("unreadable") end})
    check(logged("build request sent") == 1 and logged("ERROR") == 0, "an id that cannot be read is skipped quietly")
    -- the next presses reuse the components
    press(); press()
    check(scans == 2 and #requests == 3, "later presses do not search again")
    -- the game said yes in the meantime (wood arrived): the old answer no longer holds
    ask(w, SHOP, true)
    logs = {}; press()
    check(#requests == 3 and #logs == 0, "after the game's own yes for the build: no key line, no request")
    -- covered again, then the counts drop below what hardwood covers
    ask(w, SHOP)
    ask(menu({Wood = 0, Wood_Fine = 1}), SHOP)
    logs = {}; press()
    check(#requests == 3 and #logs == 0, "after a menu answer that hardwood no longer covers: nothing")
end

-- the cases where the request does not leave
do
    reset(); link.record = FEATURE
    world(); ask(menu({Wood = 0, Wood_Fine = 9}), SHOP); logs = {}
    has = true
    press()
    check(#requests == 0 and logged("build key pressed for Workbench") == 1, "the game's check passes (the game sends its own): the key is logged, nothing is sent")
    has = false; enable = 28
    press()
    check(#requests == 0, "the placement is not valid (enable ~= 62): nothing is sent")
    enable = 62; selected = "Foundation"; logs = {}
    press()
    check(#requests == 0 and #logs == 0, "another build is selected, one the menu was not told about: no line, no request")
    selected = "Workbench"
    -- the game's key hook ran, but our after-hook finds the player's components gone
    press(false)
    builder1.alive = false
    hooks[PRESS].second(model)
    check(#requests == 0, "a stale builder at the after-hook: nothing is sent")
    -- the pre-hook error is said once, never raised; the pending send is dropped
    builder1.alive = true; selected = "unreadable"; logs = {}
    press()
    check(#requests == 0 and logged("ERROR hardwood for wood") == 1, "an unreadable selection is logged, not raised")
end

-- a stale component is looked for again; the searches are limited
do
    reset(); link.record = FEATURE
    world(); ask(menu({Wood = 0, Wood_Fine = 9}), SHOP); logs = {}
    press(); check(scans == 2 and #requests == 1, "first press")
    builder1.alive = false
    lists.PalBuilderComponent = {} -- the world has no live builder of ours
    press()
    check(scans == 4 and #requests == 1 and logged("builder component was not found") == 1, "a stale builder: searched again, said when not found")
    press(); press(); press()
    check(scans == 6 and logged("component was not found") == 1, "the searches stop after a few tries, the line is said once")
    -- no local controller at all
    reset(); world(); found[UTILITY] = object({GetLocalPlayerController = function() return nil end})
    ask(menu({Wood = 0, Wood_Fine = 9}), SHOP); press()
    check(#requests == 0 and scans == 0 and logged("local player controller was not found") <= 1, "no local controller: no search, no request")
    -- components that belong to somebody else only
    reset(); world({nothing = true}); ask(menu({Wood = 0, Wood_Fine = 9}), SHOP); press()
    check(#requests == 0, "no component of ours in the world: nothing is sent")
    -- a build row that cannot be found
    reset(); world(); found[BUILD_TABLE] = nil; ask(menu({Wood = 0, Wood_Fine = 9}), SHOP); logs = {}; press()
    check(#requests == 0 and logged("no row for Workbench") == 1, "no row for the selected build: said, nothing sent")
end

-- a map load forgets what was told, and the components
do
    reset(); link.record = FEATURE
    world(); ask(menu({Wood = 0, Wood_Fine = 9}), SHOP); press()
    check(#requests == 1, "sent in this world")
    for _, f in ipairs(mapHooks) do f() end
    logs = {}; scans = 0
    press(); hooks[REQUEST].first({get = function() end}, {get = function() return FName("Workbench") end})
    check(#logs == 0 and scans == 0 and #requests == 1, "after a map load: nothing told, nothing logged, nothing searched, nothing sent")
end

print = realprint
print("PASS: hardwood.lua on a fake engine: hooks put in when their functions exist (once); without the record or its hardwood bit nothing is read or"
    .. " changed; short wood covered by spare hardwood (counts as numbers or wrapped) becomes 'enough', logged once per build; refused when hardwood does"
    .. " not cover, another material is missing, wood is not short, or the build's own hardwood is short; dead widget and errors harmless; key and"
    .. " the build key sends the request itself, through the local player's own components, only when the game's check refused a build the menu"
    .. " was told about and the placement is valid; lines only for such builds; everything forgotten at a map load.")
