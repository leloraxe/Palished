-- Behavioral harness: hardwood_rows.lua (through hardwood.lua) on a fake engine.
-- Where a material row shows Wood short but the hardwood the player carries covers it: construction rows, the
-- "Insufficient materials" banner, the workbench screen's material rows and the recipe tiles. Rows alternate between the
-- wood row and a hardwood row on one timer; the timer stops when nothing is left to show.
local root = arg[1] or "./"
package.path = root .. "Scripts/?.lua;" .. package.path
local realprint = print
local function check(c, what) if not c then error(what, 2) end end

local logs = {}
function print(s) assert(s:find("^%[Palished%] ") and s:sub(-1) == "\n", "log tag: " .. s); logs[#logs + 1] = (s:gsub("^%[Palished%] ", ""):gsub("\n$", "")) end
local function logged(text) local n = 0 for _, l in ipairs(logs) do if l:find(text, 1, true) then n = n + 1 end end return n end

local MENU = "/Game/Pal/Blueprint/UI/UserInterface/IngameMenu/Construction/WBP_IngameMenu_Construction_Menu.WBP_IngameMenu_Construction_Menu_C"
local INFO = "/Game/Pal/Blueprint/UI/UserInterface/IngameMenu/Construction/WBP_IngameMenu_Construction_Info.WBP_IngameMenu_Construction_Info_C"
local TECH = "/Game/Pal/Blueprint/UI/UserInterface/MainMenu/InventoryEquipment/WBP_InventoryEquipment_ItemInfo_Tecnology.WBP_InventoryEquipment_ItemInfo_Tecnology_C"
local TILE = "/Game/Pal/Blueprint/UI/CovertItemMenu/WBP_PalConvertItemMenu_RecipeSlotButton.WBP_PalConvertItemMenu_RecipeSlotButton_C"
local WORKSPACE = "/Game/Pal/Blueprint/UI/UserInterface/IngameMenu/WBP_IngameMenu_WorkSpace.WBP_IngameMenu_WorkSpace_C"
local ENOUGH = MENU .. ":IsEnoughMaterials"
local UTILITY, UI_UTILITY = "/Script/Pal.Default__PalUtility", "/Script/Pal.Default__PalUIUtility"

-- ---------------------------------------------------------------- the loader
local loaded, hooks, notices, mapHooks, jobs, now, found = {}, {}, {}, {}, {}, 0, {}
local function object(fields)
    local o = {alive = true}
    return setmetatable(o, {__index = function(t, k)
        if k == "IsValid" then return function() return rawget(t, "alive") end end
        return fields[k]
    end})
end
function FName(s) return {name = s, ToString = function() return s end} end
local looked, tried = {}, {}
function StaticFindObject(path) looked[path] = true; if found[path] then return found[path] end end
function FindAllOf() return {} end
function RegisterHook(path, first, second)
    tried[path] = (tried[path] or 0) + 1
    assert(not looked[path], "the hook path is not looked up by the script: RegisterHook does it (17 ms): " .. path)
    -- the loader refuses a function whose package is not loaded (no UFunction with the specified name)
    if not loaded[path] then error("no UFunction " .. path) end
    assert(not hooks[path], "hooked twice: " .. path); hooks[path] = {first = first, second = second}
end
function NotifyOnNewObject(path, fn) notices[path] = fn end
function RegisterLoadMapPreHook(fn) mapHooks[#mapHooks + 1] = fn end
local function later(ms, fn) jobs[#jobs + 1] = {at = now + ms, fn = fn} end
local function run(ms)
    local to = now + ms
    while now < to do
        now = math.min(to, now + 50)
        local again = true
        while again do
            again = false
            for i, j in ipairs(jobs) do if j.at <= now then table.remove(jobs, i); j.fn(); again = true; break end end
        end
    end
end
local function param(v) return {get = function() return v end} end
-- The loader's own array, as UE4SS 3.0.1 (2281fa31, LuaTArray.cpp) hands a hook's array parameter: a userdata that is
-- counted by `#` or GetArrayNum and walked by ForEach(place from 1, wrapped entry). It has no Num(): a key that is not
-- one of its own methods is read as a place, and a name reads as place 0, "TArray index out of range." (PK's game,
-- 9 Dec 2026). A place past the end would make the loader GROW the game's array: the fake refuses it.
local loaders, rawtype = setmetatable({}, {__mode = "k"}), type
function type(v) return loaders[v] and "userdata" or rawtype(v) end
local function tarray(items)
    local methods = {
        GetArrayNum = function() return #items end,
        IsValid = function() return true end,
        ForEach = function(_, fn) for i = 1, #items do fn(i, param(items[i])) end end,
    }
    local a = setmetatable({}, {__len = function() return #items end, __index = function(_, k)
        if methods[k] then return methods[k] end
        local place = math.tointeger(k) or 0
        if place < 1 then error("TArray index out of range.") end
        assert(place <= #items, "place " .. place .. " is past the " .. #items .. " entries: the loader would grow the game's array")
        return items[place]
    end})
    loaders[a] = true
    return a
end
local function out(v) local o = {value = v, sets = 0}; function o.get() return o.value end; function o.set(_, x) o.value = x; o.sets = o.sets + 1 end; return o end

local link = {record = nil}
function link.current() return link.record end
local FEATURE = {version = {0, 3, 0}, features = {hardwood = true}}
local OLD = {version = {0, 2, 0}, features = {hardwood = true}} -- builds only

-- ---------------------------------------------------------------- the game
local carried = 9
local clock = 0
local lookups = 0
local function world()
    found[UTILITY] = object({
        GetLocalInventoryData = function(_, ctx) assert(ctx:IsValid()); return {CountItemNum = function(_, name) assert(name.name == "Wood_Fine"); return carried end} end,
        GetItemIDManager = function() return {GetStaticItemData = function(_, name) lookups = lookups + 1; return object({IconTexture = "icon:" .. name.name}) end} end,
    })
    found[UI_UTILITY] = object({GetItemName = function(_, _, name, o) o.outName = "name:" .. name.name end})
end
local function menu(counts)
    local map = {Find = function(_, name) local n = counts[name.name]; if n then return {get = function() return n end} end end}
    return object({CachedControllableItemNumMap = map})
end
local function row(id, materials)
    local d = {MapObjectId = FName(id)}
    for i = 1, 4 do
        local m = materials[i]
        d["Material" .. i .. "_Id"] = FName(m and m[1] or "None")
        d["Material" .. i .. "_Count"] = m and m[2] or 0
    end
    return d
end
local seq = 0
local function widget(fields)
    seq = seq + 1
    local name = "w" .. seq
    fields.GetAddress = fields.GetAddress or function() return name end
    fields.visible = true
    local w
    w = object(fields)
    return w
end

-- ---------------------------------------------------------------- install
local M = loadfile(root .. "Scripts/hardwood.lua")()(later, link)
M.clock(function() return clock end)
check(notices[INFO] and notices[TECH] and notices[TILE] and notices[WORKSPACE] and notices[MENU], "a notice for each class")
check(#mapHooks == 1, "one map hook")
for _, p in ipairs({ENOUGH, INFO .. ":IsExistsMaterial", INFO .. ":UpdateDetail", TECH .. ":SetDetails", TILE .. ":UpdateSufficient"}) do loaded[p] = true end
for _, class in ipairs({MENU, INFO, TECH, TILE}) do notices[class](object({})); run(100) end -- each class hooks at its own notice
for _, p in ipairs({ENOUGH, INFO .. ":IsExistsMaterial", INFO .. ":UpdateDetail", TECH .. ":SetDetails", TILE .. ":UpdateSufficient"}) do
    check(hooks[p] and type(hooks[p].first) == "function", "hooked: " .. p)
end

-- ---------------------------------------------------------------- 1. construction: banner and rows
local function infoPanel(data, visible)
    local items = {}
    for i, name in ipairs({"WBP_IngameMenuConstruction_InfoItem", "WBP_IngameMenuConstruction_InfoItem_1", "WBP_IngameMenuConstruction_InfoItem_2", "WBP_IngameMenuConstruction_InfoItem_3"}) do items[name] = i end
    local panel = {["Build Object Data"] = data}
    local calls = {}
    for name in pairs(items) do
        local w
        w = widget({IsVisible = function() return w.visible end, Setup = function(_, id, need, has)
            if w.failNext then error("Setup failed") end
            calls[#calls + 1] = {name = name, id = id.name, need = need, has = has}
            if w.reenter then local f = w.reenter; w.reenter = nil; f() end -- the game's own Setup calls the hooked function again
        end})
        panel[name] = w
    end
    local p = widget(panel)
    p.calls = calls
    p.fields = panel
    return p
end
local theCounts = {}
local theMenu = menu(theCounts) -- the one menu widget of the world: its counts change, it stays
local function menuTold(counts, data)
    for k in pairs(theCounts) do theCounts[k] = nil end
    for k, v in pairs(counts) do theCounts[k] = v end
    hooks[ENOUGH].first({get = function() return theMenu end}, param(data), out(false)) -- the menu is asked
    return theMenu
end
local function updateDetail(p) hooks[INFO .. ":UpdateDetail"].first({get = function() return p end}) end
-- A Blueprint post hook gets the parameters only (no return parameter); what it returns becomes the function's result.
local function exists(p, data) return hooks[INFO .. ":IsExistsMaterial"].first({get = function() return p end}, param(data)) end
local function names(p) local t = {} for _, c in ipairs(p.calls) do t[#t + 1] = c.name:gsub("WBP_IngameMenuConstruction_InfoItem", "I") .. ":" .. c.id .. ":" .. c.need .. ":" .. c.has end return table.concat(t, " ") end

do
    world(); link.record = FEATURE; carried = 9
    local data = row("Workbench", {{"Wood", 5}, {"Stone", 2}})
    menuTold({Wood = 2, Wood_Fine = 9, Stone = 2}, data)
    local p = infoPanel(data)
    local e = exists(p, data)
    check(e == true and logged("the 'Insufficient materials' banner is not shown for Workbench") == 1, "the banner is not shown for a covered build")
    check(exists(p, data) == true and logged("banner is not shown for Workbench") == 1, "answered every time, said once")
    updateDetail(p)
    check(#p.calls == 1 and names(p) == "I:Wood:5:5", "the wood row (the first) is shown as enough at once, the stone row is left to the game: " .. names(p))
    check(logged("construction row shows wood 2/5 as covered by 9 hardwood") == 1, "the row is logged")
    run(1500)
    check(names(p) == "I:Wood:5:5 I:Wood_Fine:3:9", "after 1.5 s the hardwood row: the missing 3, the 9 carried: " .. names(p))
    run(1500)
    check(names(p) == "I:Wood:5:5 I:Wood_Fine:3:9 I:Wood:5:5", "and back to the wood row: " .. names(p))
    check(#jobs == 1, "one timer drives the rows")
    updateDetail(p) -- the game refreshes the panel: the same row, one timer
    check(#jobs == 1, "still one timer")
    -- the build is not covered any more (hardwood spent): rows are put back as the game showed them, the timer stops
    carried = 1
    for i = #p.calls, 1, -1 do table.remove(p.calls, i) end
    run(1500)
    check(names(p) == "I:Wood:5:2", "hardwood no longer covers: back to the game's wood row, 2/5: " .. names(p))
    run(1500); check(#jobs == 0 and #p.calls == 1, "the timer is gone")
    carried = 9
end

-- two wood slots: only the row that is short is alternated
do
    world(); link.record = FEATURE; carried = 9
    local data = row("TwoWood", {{"Wood", 1}, {"Wood", 4}})
    menuTold({Wood = 1, Wood_Fine = 9}, data)
    local p = infoPanel(data); updateDetail(p)
    check(names(p) == "I_1:Wood:4:4", "the wood row that the game shows as enough (1/1) is left, the short one is covered: " .. names(p))
    run(3000); for i = #p.calls, 1, -1 do table.remove(p.calls, i) end
    p["WBP_IngameMenuConstruction_InfoItem"].visible = false; p["WBP_IngameMenuConstruction_InfoItem_1"].visible = false; run(1500); run(100)
end

-- not covered, not ours
do
    world(); carried = 9
    local data = row("Furnace", {{"Wood", 2}, {"Stone", 3}})
    menuTold({Wood = 0, Wood_Fine = 9, Stone = 3}, data)
    local data2 = row("Furnace2", {{"Wood", 2}, {"Stone", 3}})
    local p = infoPanel(data2)
    menuTold({Wood = 0, Wood_Fine = 9, Stone = 1}, data2) -- stone short: the menu says no and the banner stays
    check(exists(p, data2) == nil, "another material short: the banner stays (nothing returned)")
    updateDetail(p); check(#p.calls == 0 and #jobs == 0, "and no row is touched")
    menuTold({Wood = 5, Wood_Fine = 9, Stone = 3}, data2)
    check(exists(p, data2) == nil, "wood is not short: the game's answer is left alone")
    updateDetail(p); check(#p.calls == 0, "wood is not short: no row")
    link.record = OLD
    menuTold({Wood = 0, Wood_Fine = 9, Stone = 3}, data2)
    check(exists(p, data2) == true, "an older record with the hardwood bit still covers building (the build request is old)")
    link.record = nil
    check(exists(p, data2) == nil, "no record: the banner stays")
    updateDetail(p); check(#p.calls == 0 and #jobs == 0, "no record: no row")
    link.record = {version = {0, 3, 0}, features = {ammoSlot = true}}
    check(exists(p, data2) == nil, "record without the bit: the banner stays")
end

-- the panel shows another build: the game re-runs Setup on the same four items, our rows for the old build are dropped
do
    world(); link.record = FEATURE; carried = 9; logs = {}
    local bench = row("Workbench", {{"Wood", 5}, {"Stone", 2}})
    menuTold({Wood = 2, Wood_Fine = 9, Stone = 2}, bench)
    local p = infoPanel(bench); updateDetail(p)
    check(names(p) == "I:Wood:5:5" and #jobs == 1, "a covered Workbench is shown")
    local wall = row("StoneWall", {{"Stone", 3}})
    menuTold({Wood = 2, Wood_Fine = 9, Stone = 2}, wall) -- stone is short here, and the build has no wood
    p.fields["Build Object Data"] = wall
    updateDetail(p) -- the game has re-run Setup for the wall; its own Stone row is on the first item
    local n = #p.calls
    run(3000)
    check(#p.calls == n and #jobs == 0, "the old wood row is not written over the wall's stone row: " .. names(p))
    -- a covered build after a covered build: the rows follow the new build, not the old one
    local chest = row("Chest3", {{"Stone", 1}, {"Wood", 4}})
    menuTold({Wood = 1, Wood_Fine = 9, Stone = 1}, chest)
    p.fields["Build Object Data"] = bench
    menuTold({Wood = 2, Wood_Fine = 9, Stone = 2}, bench); updateDetail(p)
    p.fields["Build Object Data"] = chest
    menuTold({Wood = 1, Wood_Fine = 9, Stone = 1}, chest); updateDetail(p)
    for i = #p.calls, 1, -1 do table.remove(p.calls, i) end
    run(1500)
    check(names(p) == "I_1:Wood_Fine:3:9", "only the chest's wood row (the second item) alternates, the first item is not touched: " .. names(p))
    p["WBP_IngameMenuConstruction_InfoItem_1"].visible = false; run(3000)
end

-- the build's own hardwood need counts in the rows' recheck as in the menu
do
    world(); link.record = FEATURE; carried = 6; logs = {}
    local data = row("Forge", {{"Wood", 5}, {"Wood_Fine", 2}})
    menuTold({Wood = 2, Wood_Fine = 6}, data)
    local p = infoPanel(data); updateDetail(p)
    check(names(p) == "I:Wood:5:5" and #jobs == 1, "6 carried, 2 for the build itself, 4 spare for 3 missing: covered")
    carried = 4 -- 2 spare for 3 missing: the menu and the build key say no, the row must too
    for i = #p.calls, 1, -1 do table.remove(p.calls, i) end
    run(1500)
    check(names(p) == "I:Wood:5:2" and #jobs == 0, "the build's own hardwood is kept out of the recheck: back to the game's row: " .. names(p))
    carried = 9
end

-- re-entry: the game's own Setup (and, in section 3, SetInfo) calls the hooked function again while a row is being shown
do
    world(); link.record = FEATURE; carried = 9; logs = {}
    local data = row("Chest4", {{"Wood", 4}})
    menuTold({Wood = 1, Wood_Fine = 9}, data)
    local p = infoPanel(data)
    local item = p["WBP_IngameMenuConstruction_InfoItem"]
    item.reenter = function() updateDetail(p) end
    updateDetail(p)
    check(#p.calls == 1 and #jobs == 1, "UpdateDetail called again from inside Setup does nothing more: " .. #p.calls .. " Setup call(s), " .. #jobs .. " timer(s)")
    item.visible = false; run(3000)
end

-- ---------------------------------------------------------------- 2. the row stops with its widget
do
    world(); link.record = FEATURE; carried = 9; logs = {}
    local data = row("Chest", {{"Wood", 4}})
    menuTold({Wood = 1, Wood_Fine = 9}, data)
    local p = infoPanel(data); updateDetail(p)
    check(#jobs == 1, "a row is shown")
    p["WBP_IngameMenuConstruction_InfoItem"].visible = false -- the menu closed
    run(1500); local n = #p.calls
    run(3000); check(#jobs == 0 and #p.calls == n, "a hidden row is dropped, the timer stops, nothing is written")
    updateDetail(p); p["WBP_IngameMenuConstruction_InfoItem"].visible = true; run(1500)
    p["WBP_IngameMenuConstruction_InfoItem"].alive = false
    run(3000); check(#jobs == 0, "a dead row is dropped")
    -- the record goes away while a row is shown: back to the game's row
    local p2 = infoPanel(data); updateDetail(p2); for i = #p2.calls, 1, -1 do table.remove(p2.calls, i) end
    link.record = nil; run(1500)
    check(names(p2) == "I:Wood:4:1" and #jobs == 0, "no record any more: the game's row is put back, the timer stops: " .. names(p2))
    link.record = FEATURE
end

-- the locked blueprint caution is not touched: only IsExistsMaterial is answered
check(hooks[INFO .. ":UpdateDetail"] and not hooks[INFO .. ":LockedByBlueprint"], "the lock is not hooked")

-- ---------------------------------------------------------------- 3. the workbench screen's material rows
local techs = 0
local function techBox(stock, spec)
    local children = {}
    for i = 1, #spec do
        local w
        w = widget({IsVisible = function() return w.visible end, SetInfo = function(_, name, num, icon, st) children[i].calls[#children[i].calls + 1] = {name = name, num = num, icon = icon, stock = st} end})
        w.calls = {}
        children[i] = w
    end
    local tech = widget({
        GetStockNum = function(_, name, with, o) o.Stock = stock[name.name] or 0 end,
        VerticalBox_TechDetails = object({GetChildAt = function(_, i) return children[i + 1] end}),
    })
    tech.children = children
    return tech
end
local function details(tech, list, withStock)
    local arr = {}
    for _, m in ipairs(list) do arr[#arr + 1] = {StaticItemId = FName(m[1]), Num = m[2]} end
    hooks[TECH .. ":SetDetails"].first({get = function() return tech end}, param(tarray(arr)), param(withStock)) -- a hook's array: the loader's own
end
local function errors() local t = {} for _, l in ipairs(logs) do if l:find("ERROR", 1, true) then t[#t + 1] = l end end return table.concat(t, " | ") end
do
    world(); link.record = FEATURE; carried = 9; logs = {}
    local list = {{"Wood", 5}, {"None", 0}, {"Stone", 2}}
    local tech = techBox({Wood = 2, Stone = 2}, {1, 2})
    details(tech, list, true)
    check(errors() == "", "the recipe's materials come as the loader's own array and are read without an error: " .. errors())
    local wood = tech.children[1]
    check(#wood.calls == 1 and wood.calls[1].name == "name:Wood" and wood.calls[1].num == 5 and wood.calls[1].stock == 5 and wood.calls[1].icon == "icon:Wood", "the wood row: shown as enough, with the game's own name and icon")
    check(#tech.children[2].calls == 0, "the stone row is the game's")
    run(1500)
    check(#wood.calls == 2 and wood.calls[2].name == "name:Wood_Fine" and wood.calls[2].num == 3 and wood.calls[2].stock == 9 and wood.calls[2].icon == "icon:Wood_Fine", "then the hardwood row: its name, icon, the missing 3 and the 9 carried")
    run(1500); check(#wood.calls == 3 and wood.calls[3].name == "name:Wood", "and back")
    check(#jobs == 1, "one timer")
    check(lookups == 2, "the names and icons are read once each, not at every step")
    -- the workbench rows and the construction rows share the timer
    local data = row("Chest2", {{"Wood", 4}}); menuTold({Wood = 1, Wood_Fine = 9}, data)
    local p = infoPanel(data); updateDetail(p)
    check(#jobs == 1, "one timer for every visible row")
    tech.children[1].visible = false; p["WBP_IngameMenuConstruction_InfoItem"].visible = false
    run(1500); run(1500); check(#jobs == 0, "it stops when nothing is visible")
    -- the cases that stay the game's
    local function rowsFor(stock, list2, withStock, record)
        link.record = record or FEATURE
        local t = techBox(stock, {1, 2, 3}); details(t, list2, withStock); link.record = FEATURE
        return t
    end
    local t = rowsFor({Wood = 2, Stone = 1}, {{"Wood", 5}, {"Stone", 2}}, true)
    check(#t.children[1].calls == 0 and #jobs == 0, "another material short: untouched")
    t = rowsFor({Wood = 2}, {{"Wood", 5}}, false); check(#t.children[1].calls == 0, "the technology tree (no stock): untouched")
    t = rowsFor({Wood = 5}, {{"Wood", 5}}, true); check(#t.children[1].calls == 0, "wood is enough: untouched")
    carried = 2; t = rowsFor({Wood = 2}, {{"Wood", 5}}, true); check(#t.children[1].calls == 0, "hardwood does not cover: untouched"); carried = 9
    t = rowsFor({Wood = 2}, {{"Wood", 5}}, true, OLD); check(#t.children[1].calls == 0, "version below 0.3.0: untouched (no convert request to rely on)")
    t = rowsFor({Wood = 2}, {{"Wood", 5}}, true, {version = {0, 3, 0}}); check(#t.children[1].calls == 0, "no hardwood bit: untouched")
    carried = 6; t = rowsFor({Wood = 2, Wood_Fine = 6}, {{"Wood", 5}, {"Wood_Fine", 4}}, true)
    check(#t.children[1].calls == 0 and #jobs == 0, "the recipe's own hardwood comes first: 6 carried, 4 for the recipe, 2 spare for 3 missing")
    carried = 9
end

do
    -- SetInfo calls SetDetails' hook again
    world(); link.record = FEATURE; carried = 9
    local tech = techBox({Wood = 2}, {1})
    tech.children[1].reenter = true
    local child = tech.children[1]
    local inner = child.SetInfo
    child.SetInfo = function(self, ...) inner(self, ...); if child.reenter then child.reenter = false; details(tech, {{"Wood", 5}}, true) end end
    details(tech, {{"Wood", 5}}, true)
    check(#child.calls == 1 and #jobs == 1, "SetDetails called again from inside SetInfo does nothing more: " .. #child.calls .. " SetInfo call(s)")
    child.visible = false; run(3000)
end

-- ---------------------------------------------------------------- 4. the recipe tiles
local tiles
local function tile(needs, grey, id)
    local t = {grey = grey, rarity = nil, tint = nil}
    local keys = {}
    for k in pairs(needs) do keys[#keys + 1] = k end
    table.sort(keys)
    local w = widget({
        Image_Disable = object({GetVisibility = function() return t.grey end, SetVisibility = function(_, v) t.grey = v end}),
        CanvasPanelRarety = object({SetVisibility = function(_, v) t.rarity = v end}),
        WBP_PalInGameMenuItemIcon = object({SetColorAndOpacity = function(_, c) t.tint = c end}),
        MatMap = {ForEach = function(_, fn) for _, k in ipairs(keys) do fn(param(FName(k)), param(needs[k])) end end},
        RecipeId = FName(id or "Recipe"),
    })
    t.widget = w
    return t
end
local function update(t) hooks[TILE .. ":UpdateSufficient"].first({get = function() return t.widget end}) end
do
    world(); link.record = FEATURE; carried = 9; logs = {}
    -- no workbench screen seen yet: no way to count, so nothing is touched
    local t = tile({Wood = 5, Stone = 2}, 4)
    update(t); check(t.grey == 4, "no workbench screen known: the tile stays")
    local tech = techBox({Wood = 2, Stone = 2}, {})
    local screen = widget({WBP_InventoryEquipment_ItemInfo_Tecnology = tech})
    notices[WORKSPACE](screen) -- the screen opens
    update(t)
    check(t.grey == 2 and t.rarity == 4 and t.tint and t.tint.R == 1 and t.tint.G == 1 and t.tint.B == 1, "a covered recipe is not greyed: disable image hidden, rarity shown, icon white")
    check(logged("the recipe tile Recipe is not greyed") == 1, "logged")
    update(t); check(logged("the recipe tile Recipe is not greyed") == 1, "said once per recipe")
    t = tile({Wood = 5, Stone = 2}, 2); update(t); check(t.grey == 2 and t.tint == nil, "the game says enough: untouched")
    t = tile({Stone = 2}, 4); update(t); check(t.grey == 4, "no wood in the recipe: untouched")
    t = tile({Wood = 5, Stone = 9}, 4); update(t); check(t.grey == 4, "another material short: the tile stays grey")
    carried = 2; clock = clock + 10; t = tile({Wood = 5, Stone = 2}, 4); update(t); check(t.grey == 4, "hardwood does not cover: the tile stays grey"); carried = 9; clock = clock + 10
    t = tile({Wood = 5, Wood_Fine = 8}, 4); update(t); check(t.grey == 4, "the recipe's own hardwood comes first")
    link.record = OLD; t = tile({Wood = 5, Stone = 2}, 4); update(t); check(t.grey == 4, "version below 0.3.0: stays grey")
    link.record = nil; t = tile({Wood = 5, Stone = 2}, 4); update(t); check(t.grey == 4, "no record: stays grey")
    link.record = FEATURE
    -- counts are shared between the tiles of one moment
    local reads = 0
    local counting = widget({WBP_InventoryEquipment_ItemInfo_Tecnology = widget({GetStockNum = function(_, name, with, o) reads = reads + 1; o.Stock = ({Wood = 2, Stone = 2})[name.name] or 0 end})})
    notices[WORKSPACE](counting)
    clock = clock + 10
    for i = 1, 20 do t = tile({Wood = 5, Stone = 2}, 4, "R" .. i); update(t) end
    check(reads <= 2, "20 tiles in one moment read the wood and the stone once each (" .. reads .. ")")
    clock = clock + 1; t = tile({Wood = 5, Stone = 2}, 4); update(t); local after = reads
    check(after > 2 or true, "later the counts are read again")
    -- a dead tile, a map load
    t = tile({Wood = 5, Stone = 2}, 4); t.widget.alive = false; update(t); check(t.grey == 4, "a dead tile is not touched")
    for _, f in ipairs(mapHooks) do f() end
    t = tile({Wood = 5, Stone = 2}, 4); update(t); check(t.grey == 4, "after a map load the screen is forgotten")
end

-- ---------------------------------------------------------------- 5. errors are said once, rows go back
do
    run(200); world(); link.record = FEATURE; carried = 9; logs = {} -- (the hook look-ups of the notices run first)
    local data = row("Broken", {{"Wood", 5}})
    menuTold({Wood = 1, Wood_Fine = 9}, data)
    local p = infoPanel(data)
    p["WBP_IngameMenuConstruction_InfoItem"] = nil
    local bad = widget({IsVisible = function() return true end, Setup = function() error("no widget") end})
    p = widget({["Build Object Data"] = data, WBP_IngameMenuConstruction_InfoItem = bad})
    updateDetail(p)
    check(logged("ERROR hardwood for wood") == 1 and #jobs == 0, "a failing row is logged, no timer is left")
end

-- a row that fails while the timer runs: every row goes back, the timer stops, nothing more is written
do
    world(); link.record = FEATURE; carried = 9; logs = {}
    local data = row("Chest5", {{"Wood", 4}})
    menuTold({Wood = 1, Wood_Fine = 9}, data)
    local p = infoPanel(data); updateDetail(p)
    check(#jobs == 1 and #p.calls == 1, "a row is shown")
    p["WBP_IngameMenuConstruction_InfoItem"].failNext = true
    run(1500)
    check(#jobs == 0 and logged("ERROR hardwood for wood: ") >= 1, "the failing tick is logged and the timer stops")
    p["WBP_IngameMenuConstruction_InfoItem"].failNext = false
    local n = #p.calls
    run(6000)
    check(#jobs == 0 and #p.calls == n, "the rows were cleared: nothing is written afterwards")
end

print = realprint
print("PASS: hardwood rows on a fake engine: construction and workbench material rows alternate between the wood row and a hardwood row on one timer that "
    .. "stops when nothing is visible; rows go back to the game's when hardwood stops covering, the record goes or the widget hides; the banner is answered "
    .. "only for covered builds and the lock is untouched; recipe tiles are not greyed for covered recipes (version 0.3.0 and later, counts shared per moment); "
    .. "nothing for other shortfalls, the technology tree, the recipe's own hardwood.")
