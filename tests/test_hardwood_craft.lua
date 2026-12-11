-- Behavioral harness: the craft convert of hardwood.lua / hardwood_craft.lua on a fake engine.
-- The workbench screen: Start is pressed, the game's own check refuses for want of wood (the hook runs after the game's
-- StartProduce), the mod sends the game's own dispose request for exactly the missing hardwood with a marker id, waits
-- for the wood, and presses Start once more. Everything the loader and the game give is a fake.
local root = arg[1] or "./"
package.path = root .. "Scripts/?.lua;" .. package.path
local realprint = print
local function check(c, what) if not c then error(what, 2) end end

local logs = {}
function print(s) assert(s:find("^%[Palished%] ") and s:sub(-1) == "\n", "log tag: " .. s); logs[#logs + 1] = (s:gsub("^%[Palished%] ", ""):gsub("\n$", "")) end
local function logged(text) local n = 0 for _, l in ipairs(logs) do if l:find(text, 1, true) then n = n + 1 end end return n end

local WORKSPACE = "/Game/Pal/Blueprint/UI/UserInterface/IngameMenu/WBP_IngameMenu_WorkSpace.WBP_IngameMenu_WorkSpace_C"
local START = WORKSPACE .. ":StartProduce"
local UTILITY = "/Script/Pal.Default__PalUtility"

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
-- The loader's own array (UE4SS 3.0.1, 2281fa31, LuaTArray.cpp): a userdata counted by `#` or GetArrayNum and walked by
-- ForEach(place from 1, wrapped entry). It has no Num(): a key that is not one of its own methods is read as a place,
-- and a name reads as place 0, "TArray index out of range." (PK's game, 9 Dec 2026, on the workbench rows). A place
-- past the end would make the loader GROW the game's array: the fake refuses it.
local loaders, rawtype = setmetatable({}, {__mode = "k"}), type
function type(v) return loaders[v] and "userdata" or rawtype(v) end
local function tarray(items)
    local methods = {
        GetArrayNum = function() return #items end,
        IsValid = function() return true end,
        ForEach = function(_, fn) for i = 1, #items do fn(i, {get = function() return items[i] end}) end end,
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
local function run(ms) -- the clock moves in small steps, so that a job that sets another job is followed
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

local link = {record = nil}
function link.current() return link.record end
local FEATURE = {version = {0, 3, 0}, features = {hardwood = true}}

-- ---------------------------------------------------------------- the game
local S -- the scenario: what the screen shows and what the player carries
local requests, presses, startState
local function slotOf(n, id, count)
    return object({GetItemId = function() return {StaticId = FName(id)} end, GetStackCount = function() return count end, GetSlotId = function() return "slot" .. n end})
end
local function scenario(o)
    S = {
        recipe = o.recipe or {{"Wood", 5}, {"Stone", 2}},
        stock = o.stock or {Wood = 2, Stone = 2},
        slots = o.slots or {4, 2}, -- hardwood stacks carried
        amount = o.amount or 1,
        activated = true,
    }
    requests, presses, startState = {}, 0, 4
    local carried = 0
    for _, n in ipairs(S.slots) do carried = carried + n end
    S.carried = carried
    local list = {}
    for _, m in ipairs(S.recipe) do list[#list + 1] = {StaticItemId = FName(m[1]), Num = m[2]} end
    local model = object({
        CanStartProduction = function() return startState end,
        ProductSettingModel = object({GetRequiredMaterialInfos = function(_, out, flag) assert(flag == false); out.RequiredMaterialInfos = o.loaderArray and tarray(list) or list end}),
    })
    local tech = object({GetStockNum = function(_, name, with, out) assert(with == true); out.Stock = S.stock[name.name] or 0 end})
    local screen
    screen = object({
        IsActivated = function() return S.activated end,
        ["Convert Item Model"] = model,
        CurrentProductAmount = S.amount,
        LastSelectedSlot = {RecipeId = FName(o.name or "Recipe_Axe")},
        WBP_InventoryEquipment_ItemInfo_Tecnology = tech,
        StartProduce = function() presses = presses + 1; if o.refuseAgain then startState = 4 end; hooks[START].first({get = function() return screen end}) end, -- the hook sees our own press too
    })
    local boxSlots = {[0] = slotOf(99, "Stone", 50)} -- a slot of something else comes first in the same box
    for i, n in ipairs(S.slots) do boxSlots[i] = slotOf(i, "Wood_Fine", n) end
    local box = object({Num = function() return #S.slots + 1 end, Get = function(_, i) return boxSlots[i] end})
    local item = object({RequestDispose_ToServer = function(_, id, what)
        if o.failDispose then error("boom") end
        requests[#requests + 1] = {id = id, what = what}
    end})
    found[UTILITY] = object({
        GetLocalInventoryData = function(_, ctx)
            assert(ctx:IsValid())
            return object({CountItemNum = function(_, name) assert(name.name == "Wood_Fine"); return S.carried end,
                           TryGetContainerFromStaticItemID = function(_, name, out) assert(name.name == "Wood_Fine"); out.OutContainer = box end})
        end,
        GetLocalPlayerController = function() return object({Transmitter = object({GetItem = function() return item end})}) end,
    })
    return screen
end
local function press(screen) hooks[START].first({get = function() return screen end}) end

-- ---------------------------------------------------------------- install
local M = loadfile(root .. "Scripts/hardwood.lua")()(later, link)
check(M and #mapHooks == 1 and notices[WORKSPACE], "one map hook, a notice for the workbench screen")
loaded[START] = true
local screen = scenario({})
notices[WORKSPACE](screen); run(100)
check(hooks[START] and type(hooks[START].first) == "function", "StartProduce hooked once the screen class exists")
check(logged("hooked " .. START) == 1, "hook line")
run(1000) -- the load pass tries the other paths and says so once
local function fresh() logs = {}; end

-- ---------------------------------------------------------------- 1. nothing without the record, its bit or its version
for _, rec in ipairs({false, {version = {0, 3, 0}}, {version = {0, 3, 0}, features = {ammoSlot = true}}, {version = {0, 2, 9}, features = {hardwood = true}},
        {version = {0, 2, 99}, features = {hardwood = true}}, {features = {hardwood = true}}}) do
    scenario({}); notices[WORKSPACE](screen); fresh()
    link.record = rec or nil
    local s = scenario({}); press(s); run(5000)
    check(#requests == 0 and presses == 0 and #logs == 0, "no marker without the record, the hardwood bit or version 0.3.0")
end

-- ---------------------------------------------------------------- 2. the happy path: exact counts, marker, one second press
do
    link.record = FEATURE
    local s = scenario({}); fresh(); notices[WORKSPACE](s)
    press(s)
    check(#requests == 1, "one request: the shortfall (3 wood) fits in the first stack of 4")
    local r = requests[1]
    check(r.id.A == 0x50414C54 and r.id.B == 0x48415244 and r.id.C == 1 and type(r.id.D) == "number", "the marker id")
    check(r.what.SlotId == "slot1" and r.what.Num == 3, "exactly the missing hardwood from the slot")
    for _, q in ipairs(requests) do check(q.what.SlotId ~= "slot99", "no request names the foreign slot") end
    check(logged("start refused for recipe Recipe_Axe, short of 3 wood") == 1 and logged("converting 3") == 1, "the counts are logged")
    check(logged("dispose request sent for 3 hardwood from slot slot1") == 1, "the request is logged")
    run(250); check(presses == 0, "wood not there yet: no second press")
    press(s) -- the player presses again while the hardwood is on its way
    check(#requests == 1 and logged("on its way, ignored") == 1, "a Start pressed meanwhile sends nothing")
    startState = 0 -- the wood arrived
    run(250)
    check(presses == 1, "Start pressed again once")
    check(logged("pressing Start again") == 1 and logged("Start pressed again for recipe Recipe_Axe") == 1, "both lines")
    check(#requests == 1, "our own second press, seen by the hook, sent nothing more")
    run(5000); check(presses == 1 and #requests == 1 and #jobs == 0, "nothing further, no timer left")
end

-- The recipe's materials as the loader's own array instead of a plain table (which of the two the loader gives for an
-- out array is not known from a game session): the same request goes out.
do
    link.record = FEATURE
    local s = scenario({loaderArray = true}); fresh(); notices[WORKSPACE](s)
    press(s)
    check(logged("ERROR") == 0, "the loader's own array is read without an error: " .. table.concat(logs, " | "))
    check(#requests == 1 and requests[1].what.SlotId == "slot1" and requests[1].what.Num == 3, "the same request for the 3 missing wood")
    startState = 0; run(250); check(presses == 1, "and Start pressed again once")
    run(5000); check(#jobs == 0, "no timer left")
end

-- two stacks, the second marker id differs
do
    link.record = FEATURE
    local s = scenario({stock = {Wood = 0, Stone = 2}, slots = {4, 3}}); fresh()
    press(s)
    check(#requests == 2 and requests[1].what.Num == 4 and requests[2].what.Num == 1 and requests[2].what.SlotId == "slot2", "5 missing: 4 from the first stack, 1 from the second")
    check(requests[2].id.D == requests[1].id.D + 1, "each request has its own counter")
    startState = 0; run(250); check(presses == 1, "one second press")
end

-- the product count multiplies the recipe
do
    local s = scenario({recipe = {{"Wood", 2}}, stock = {Wood = 1}, amount = 3, slots = {9}}); fresh()
    press(s)
    check(#requests == 1 and requests[1].what.Num == 5, "3 products of 2 wood = 6, 1 in stock: 5 hardwood")
    startState = 0; run(250)
end

-- ---------------------------------------------------------------- 3. the cases that send nothing
local function silent(o, why, line)
    link.record = FEATURE
    local s = scenario(o); fresh()
    press(s); run(5000)
    check(#requests == 0 and presses == 0, why)
    check(logged("converting") == 0 and logged("ERROR") == 0 and logged("dispose request") == 0, why .. ": no conversion started, no error")
    if line then check(logged(line) == 1, why .. ": the reason is logged (" .. line .. ")") end
    return s
end
silent({stock = {Wood = 2, Stone = 1}}, "another material short as well: nothing converted", "but also of Stone (1/2)")
silent({slots = {2}}, "carried hardwood does not cover: nothing", "only 2 hardwood is spare")
silent({recipe = {{"Wood", 5}, {"Wood_Fine", 2}}, stock = {Wood = 2}, slots = {4}}, "the recipe's own hardwood comes first", "only 2 hardwood is spare (carried 4, the recipe needs 2 itself)")
do -- the recipe needs hardwood itself and enough is spare: converts the wood only
    link.record = FEATURE
    local s = scenario({recipe = {{"Wood", 5}, {"Wood_Fine", 2}}, stock = {Wood = 2}, slots = {5}}); fresh()
    press(s)
    check(#requests == 1 and requests[1].what.Num == 3, "5 carried, 2 for the recipe, 3 converted")
    startState = 0; run(250)
end
silent({recipe = {{"Stone", 2}}, stock = {Stone = 0}}, "a recipe without wood is not ours")
silent({stock = {Wood = 5, Stone = 2}}, "wood is not short (the game refused for another reason, state 4): not ours")
do
    link.record = FEATURE
    local s = scenario({}); startState = 0; press(s); check(#requests == 0, "the game's own check passes: nothing")
    s = scenario({}); startState = 5; press(s); check(#requests == 0, "a refusal for energy or another reason: nothing")
    s = scenario({}); S.activated = false; press(s); check(#requests == 0, "the game started the craft and closed the screen: nothing")
    s = scenario({}); press(object({})); check(#requests == 0, "no model: nothing")
end

-- ---------------------------------------------------------------- 4. the wait is bounded, the retry is once
do
    link.record = FEATURE
    local s = scenario({}); fresh()
    press(s); run(250 * 12 + 1000)
    check(presses == 0 and #requests == 1 and #jobs == 0, "no wood ever: no press, no second request, no timer left")
    check(logged("gave up for recipe Recipe_Axe") == 1, "the end is logged")
    press(s); check(#requests == 2, "a new Start press after the end may convert again")
    startState = 0; run(250); check(presses == 1, "and press again once")
    -- the game's own start refuses a second time (state back to 4): nothing more
    startState = 4; run(5000); check(presses == 1 and #requests == 2, "never a third press")
end

-- the game's own check refuses the second press as well: our press is not taken for the player's
do
    link.record = FEATURE
    local s = scenario({refuseAgain = true}); fresh()
    press(s); startState = 0; run(250)
    check(presses == 1 and #requests == 1, "the second press, refused again, does not start another conversion")
    run(5000); check(presses == 1 and #requests == 1 and #jobs == 0, "and nothing follows")
end

-- the screen closes before the wood arrives
do
    link.record = FEATURE
    local s = scenario({}); fresh()
    press(s); S.activated = false; run(250)
    check(presses == 0 and logged("closed before the wood arrived") == 1 and #jobs == 0, "closed screen: ends quietly")
end

-- ---------------------------------------------------------------- 5. failures are said, never raised
do
    link.record = FEATURE
    local s = scenario({failDispose = true}); fresh()
    press(s)
    check(#requests == 0 and logged("the dispose request failed") == 1 and #jobs == 0, "a failing request is logged, no wait")
    s = scenario({}); fresh(); found[UTILITY] = object({GetLocalInventoryData = function() error("no inventory") end})
    press(s)
    check(logged("could not be built") == 1 or logged("not readable") >= 1, "an unreadable inventory is logged")
    local s2 = scenario({}); press(s2)
    check(#requests == 1, "after the failure the next press works")
    startState = 0; run(250)
end

-- ---------------------------------------------------------------- 6. a map load forgets the wait
do
    link.record = FEATURE
    local s = scenario({}); fresh()
    press(s)
    for _, f in ipairs(mapHooks) do f() end
    s.alive = false -- the old world's screen is gone
    run(250)
    check(presses == 0 and #jobs == 0, "the old screen's wait ends without a press")
    s = scenario({}); press(s)
    check(#requests == 1, "after a map load a new conversion may start at once")
    startState = 0; run(5000)
    -- the old screen's memory is valid again in the next world (JEU.md): its wait must not look at it nor press
    link.record = FEATURE
    s = scenario({}); fresh(); press(s)
    local before = presses
    for _, f in ipairs(mapHooks) do f() end
    startState = 0 -- the reused object would now answer "go"
    run(5000)
    check(presses == before and #jobs == 0 and logged("pressing Start again") == 0 and logged("gave up") == 0 and logged("closed before") == 0,
        "a wait started before the map load stops without touching the reused screen")
end

print = realprint
print("PASS: hardwood craft convert on a fake engine: the marker dispose request goes out only with the record (hardwood bit, version 0.3.0 or later), for exactly the "
    .. "missing wood (product count included, the recipe's own hardwood kept, one request per slot), only when wood is the only shortfall and the "
    .. "carried hardwood covers it; Start is pressed again once when the game's own check passes, the wait is bounded; nothing for the game's own start, "
    .. "other refusals, closed screens; failures are logged, a map load forgets the wait.")
