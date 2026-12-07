-- Behavioral harness: hardwood.lua on a fake engine.
-- The construction menu asks IsEnoughMaterials of each build; the game answers through an out value, and the mod's
-- hook (the loader runs it after the game's function) may turn "not enough" into "enough" when the Palatable record
-- says the server swaps hardwood for the missing wood and the player's counts cover it. The counts are the menu's
-- own CachedControllableItemNumMap. The record comes from a fake link; the loader's hooks, timers and objects are fakes.
local root = arg[1] or "./"
package.path = root .. "Scripts/?.lua;" .. package.path
local realprint = print
local function check(c, what) assert(c, what) end

local logs = {}
function print(s) assert(s:find("^%[Palished%] ") and s:sub(-1) == "\n", "log tag: " .. s); logs[#logs + 1] = (s:gsub("^%[Palished%] ", ""):gsub("\n$", "")) end
local function logged(text) local n = 0 for _, l in ipairs(logs) do if l:find(text, 1, true) then n = n + 1 end end return n end

local MENU = "/Game/Pal/Blueprint/UI/UserInterface/IngameMenu/Construction/WBP_IngameMenu_Construction_Menu.WBP_IngameMenu_Construction_Menu_C"
local ENOUGH, PRESS, REQUEST = MENU .. ":IsEnoughMaterials", "/Script/Pal.PalUIBuildingModel:BuildObject", "/Script/Pal.PalNetworkPlayerComponent:RequestBuild_ToServer"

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
function StaticFindObject(path) if loaded[path] then return object({}) end end
function RegisterHook(path, first, second) assert(type(first) == "function", "hook callback"); assert(not hooks[path], "hooked twice: " .. path); hooks[path] = {first = first, second = second} end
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
notices[MENU](object({})); run(100)
check(hooks[ENOUGH], "the menu's IsEnoughMaterials hooked once its class is there")
check(type(hooks[ENOUGH].first) == "function" and type(hooks[ENOUGH].second) == "function", "callback first, empty one second (the call shape proved on 5 Dec)")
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

-- ---------------------------------------------------------------- 6. the key and the request that tell the in-game try
do
    reset(); link.record = FEATURE
    local touched = 0
    local id = {get = function() touched = touched + 1; return FName("Workbench") end}
    -- a new world: nothing told yet
    for _, f in ipairs(mapHooks) do f() end
    hooks[PRESS].first({get = function() end})
    hooks[REQUEST].first({get = function() end}, id)
    check(#logs == 0 and touched == 0, "no hardwood answer yet: key and request are not logged, the id not read")
    ask(menu({Wood = 0, Wood_Fine = 9}), SHOP)
    logs = {}
    hooks[PRESS].first({get = function() end})
    check(logged("build key pressed (the menu's last hardwood answer was for Workbench)") == 1, "the key press names the build")
    hooks[REQUEST].first({get = function() end}, id)
    check(logged("build request sent to the server for Workbench") == 1, "the request that left is named")
    hooks[REQUEST].first({get = function() end}, {get = function() return FName("Foundation") end})
    check(logged("build request sent") == 1, "a request for a build the menu was not told about is not logged")
    hooks[REQUEST].first({get = function() end}, {get = function() error("unreadable") end})
    check(logged("build request sent") == 1 and logged("ERROR") == 0, "an id that cannot be read is skipped quietly")
    -- a map load forgets what was told
    for _, f in ipairs(mapHooks) do f() end
    logs = {}
    hooks[PRESS].first({get = function() end}); hooks[REQUEST].first({get = function() end}, id)
    check(#logs == 0, "after a map load: nothing told, nothing logged")
end

print = realprint
print("PASS: hardwood.lua on a fake engine: hooks put in when their functions exist (once); without the record or its hardwood bit nothing is read or"
    .. " changed; short wood covered by spare hardwood (counts as numbers or wrapped) becomes 'enough', logged once per build; refused when hardwood does"
    .. " not cover, another material is missing, wood is not short, or the build's own hardwood is short; dead widget and errors harmless; key and"
    .. " request lines only for builds the menu was told about, forgotten at a map load.")
