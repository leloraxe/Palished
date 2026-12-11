-- Hardwood for wood while building, when the server runs Palatable with its hardwood feature on.
-- Palatable's server part swaps the missing wood for hardwood before the game handles a build request (1 hardwood for
-- 1 missing wood); this is the player's half, in two steps.
-- 1. The menu: it asks IsEnoughMaterials of each build and the game answers "not enough" while wood is short. After that
--    answer, when the handshake record says the server has the feature (palatable_link.lua), the answer is turned into
--    "enough" if every other material is there and the spare hardwood (what the build itself does not need) covers the
--    missing wood. Without the record bit nothing is touched. The counts come from the widget's own
--    CachedControllableItemNumMap (what the player carries and the boxes near); proved by the solo try of 5 Dec 2026.
-- 2. The build key: that is not enough, because PalBuilderComponent::BuildObject (C++) checks the materials again, shows
--    the failure and sends nothing (the 5 Dec log: a key press with no request between the hook's before and after; every
--    request there was the probe's own). So after the key, when the game refused for want of wood that the menu said
--    hardwood covers and the placement is valid (IsEnableBuild == 62), the mod sends the request itself, through the
--    local player's own PalNetworkPlayerComponent, with the preview's place and its turn as a quaternion (the probe's
--    clienthook.lua; its quaternion matched the game's on the one turn checked). The server then swaps and builds.
-- Writes: the out value of IsEnoughMaterials and that one request. Never an item, a slot or a container.
-- The in-game try reads like this (client lines; the server's own SWAP line in Palatable's log is the surest sign):
--   "Hardwood: the menu is told 'enough' ..."      the menu half worked (once per build)
--   "Hardwood: build key pressed for X"             the key, for a build the menu was told about
--   "Hardwood: the game refused X, sending ..."     the game refused for wood, the mod sends the request
--   "Hardwood: build request sent ..."              the hook on RequestBuild_ToServer saw a request for such a build; on a
--                                                   pure client it may not appear (a remote call need not run the hooked thunk)
local MENU = "/Game/Pal/Blueprint/UI/UserInterface/IngameMenu/Construction/WBP_IngameMenu_Construction_Menu.WBP_IngameMenu_Construction_Menu_C"
local ENOUGH = MENU .. ":IsEnoughMaterials"
local PRESS = "/Script/Pal.PalUIBuildingModel:BuildObject"
local REQUEST = "/Script/Pal.PalNetworkPlayerComponent:RequestBuild_ToServer"
local UTILITY = "/Script/Pal.Default__PalUtility"
local BUILD_TABLE = "/Game/Pal/DataTable/MapObject/Building/DT_BuildObjectDataTable.DT_BuildObjectDataTable"
local WOOD, HARDWOOD = "Wood", "Wood_Fine" -- the game's item ids
local MATERIALS = 4 -- a build has four material slots (Material1_Id ... Material4_Id)
local PLACEABLE = 62 -- PalBuilderComponent:IsEnableBuild() while the preview sits where the build may go (5 Dec 2026 log)
local LOOKUPS = 3 -- how many times per world the player's own components are searched for (each search walks every object)

local M = {}
local later, link
local hooked, said, failure = {}, {}, nil
-- What the menu was told in this world: the builds it was told "enough" for (and the latest answer for each), the
-- menu widget that told it, the local player's own components once found, the build the key press is to send.
local function fresh() return {ids = {}, seen = {}, widget = nil, own = nil, lookups = 0, pending = nil, screen = nil} end
local told = fresh()

local function valid(o) return o and o:IsValid() end
local function log(s) print("[Palished] " .. tostring(s) .. "\n") end
local function once(s) if not said[s] then said[s] = true; log(s) end end
local function guarded(fn, ...)
    local ok, result = pcall(fn, ...)
    if not ok and failure ~= tostring(result) then
        failure = tostring(result)
        log("ERROR hardwood for wood: " .. failure)
    end
    if ok then return result end
end

-- A parameter or a map value as a plain value: the loader hands some as wrappers with :get().
local function plain(x)
    local ok, value = pcall(function() return x:get() end)
    if ok then return value end
    return x
end

-- Every entry of an array the game hands over, in order. Two shapes come: a plain Lua table, or the loader's own array
-- (a hook's array parameter). The loader's array is walked with its ForEach, as bed_count.lua walks the slots: it has
-- no Num(), and a name it does not know is read as a place in the array, which fails with "TArray index out of range"
-- (PK's game, 9 Dec 2026: list:Num() failed at each recipe a workbench showed). A place past its end would make the
-- loader grow the game's array, so no place is asked for.
local function each(list, fn)
    if list == nil then return end
    if type(list) == "table" then
        for i = 1, #list do fn(list[i]) end
    else
        list:ForEach(function(_, entry) fn(plain(entry)) end)
    end
end

-- How much hardwood the player carries himself (the menu's map counts the base's chests too, and the server turns only what
-- he carries), or nil when the count cannot be read. `ctx` is any live widget.
local function carried(ctx)
    local n
    pcall(function()
        local got = StaticFindObject(UTILITY):GetLocalInventoryData(ctx):CountItemNum(FName(HARDWOOD))
        if math.type(got) == "integer" then n = got end
    end)
    return n
end

-- Whether the menu's answer for this build is to become "enough": returns the counts to log and a plan (what the
-- rows show), or nil. `widget` is the construction menu, `data` the build's row.
local function covered(widget, data)
    local map = widget.CachedControllableItemNumMap
    local function have(id)
        local found
        pcall(function() found = plain(map:Find(FName(id))) end)
        return tonumber(found) or 0
    end
    local needWood, needHardwood = 0, 0
    for i = 1, MATERIALS do
        local id = data["Material" .. i .. "_Id"]:ToString()
        local count = data["Material" .. i .. "_Count"]
        if id == WOOD then needWood = needWood + count
        elseif id == HARDWOOD then needHardwood = needHardwood + count
        elseif id ~= "None" and have(id) < count then return end -- something else is missing: not ours to cover
    end
    local missing = needWood - have(WOOD)
    if missing <= 0 then return end -- wood is not short (the game said no for another reason)
    local spare = have(HARDWOOD) - needHardwood -- the build's own hardwood comes first
    -- The server turns only what the player carries (the map counts the base's chests too): no more than that.
    local mine = carried(widget)
    if mine and mine < spare then spare = mine end
    if spare < missing then return end
    return string.format("wood %d/%d, hardwood %d (the build itself needs %d)", have(WOOD), needWood, have(HARDWOOD), needHardwood),
        {wood = have(WOOD), missing = missing, hardwood = mine or have(HARDWOOD), own = needHardwood}
end

local function afterEnough(context, data, enough)
    local row = plain(data)
    if plain(enough) then -- the game said yes: an older "enough" of ours for this build no longer holds
        if next(told.ids) then told.ids[row.MapObjectId:ToString()] = nil end
        return
    end
    local widget = context:get()
    local record = valid(widget) and link.current(widget)
    if not (record and record.features and record.features.hardwood) then return end
    local id = row.MapObjectId:ToString()
    local counts = covered(widget, row)
    if not counts then told.ids[id] = nil; return end
    enough:set(true)
    told.widget = widget
    told.ids[id] = true
    if not told.seen[id] then
        told.seen[id] = true
        log("Hardwood: the menu is told 'enough' for " .. id .. " thanks to hardwood: " .. counts)
    end
end

-- ---------------------------------------------------------------- the build key
-- The game's own C++ check refuses a build the menu was told is fine, and sends nothing; the mod then sends it.

local function same(a, b)
    local ok, equal = pcall(function() return a:GetAddress() == b:GetAddress() end)
    return ok and equal == true
end
-- Whether `component` hangs under one of `owners`: its owner, that owner's owner, and so on up to four steps.
local function belongsTo(component, owners)
    local node = component
    for _ = 1, 4 do
        local ok, up = pcall(function() return node:GetOwner() end)
        if not ok or not valid(up) then return false end
        for _, owner in ipairs(owners) do if same(up, owner) then return true end end
        node = up
    end
    return false
end
-- The first live component of the class that belongs to the local player (never just the first one in the world).
local function mineOf(class, owners)
    for _, component in ipairs(FindAllOf(class) or {}) do
        if valid(component) and belongsTo(component, owners) then return component end
    end
end

-- The local player's builder and network components, kept for the world (found again when one went stale).
local function player(model)
    local own = told.own
    if own and valid(own.builder) and valid(own.net) then return own end
    told.own = nil
    if told.lookups >= LOOKUPS then return end
    told.lookups = told.lookups + 1
    local utility = StaticFindObject(UTILITY)
    if not valid(utility) then return end
    local controller
    for _, from in ipairs({told.widget, model}) do -- the menu may be gone by now: the model is the other world object at hand
        if valid(from) then
            local ok, got = pcall(function() return utility:GetLocalPlayerController(from) end)
            if ok and valid(got) then controller = got; break end
        end
    end
    if not controller then once("Hardwood: the local player controller was not found, the build request cannot be sent"); return end
    local owners = {controller}
    local okp, pawn = pcall(function() return controller.Pawn end)
    if okp and valid(pawn) then owners[2] = pawn end
    local builder, net = mineOf("PalBuilderComponent", owners), mineOf("PalNetworkPlayerComponent", owners)
    if not (builder and net) then
        once("Hardwood: the local player's " .. (builder and "network" or "builder") .. " component was not found, the build request cannot be sent")
        return
    end
    told.own = {builder = builder, net = net}
    return told.own
end

local function buildRow(id)
    local table_ = StaticFindObject(BUILD_TABLE)
    if not valid(table_) then return end
    local ok, row = pcall(function() return table_:FindRow(id) end) -- a plain Lua string: an FName crashed the game
    if ok and row ~= nil then return row end
end

-- Before the game handles the key: a build the menu was told "enough" for, that the game's own check would refuse
-- while the placement is valid, is marked to be sent once the game is done.
local function pressedBefore(context)
    told.pending = nil
    if not next(told.ids) then return end -- no hardwood answer in this world: this key is not ours
    local mine = player(plain(context))
    if not mine then return end
    local answer = {}
    mine.builder:GetSelectedBuildObjectId(answer)
    local id = answer.OutSelectedBuildObjectId:ToString()
    if not told.ids[id] then return end
    log("Hardwood: build key pressed for " .. id)
    local row = buildRow(id)
    if not row then once("Hardwood: no row for " .. id .. " in the build table, the build request cannot be sent"); return end
    if mine.builder:IsEnableBuild() == PLACEABLE and mine.builder:IsExistsMaterialForBuildObject(row) == false then
        told.pending = id
    end
end

-- A rotator (degrees) as the quaternion the game's own request carries (the probe's: it matched the game's).
local function quaternion(r)
    local d = math.pi / 360
    local sp, cp = math.sin(r.Pitch * d), math.cos(r.Pitch * d)
    local sy, cy = math.sin(r.Yaw * d), math.cos(r.Yaw * d)
    local sr, cr = math.sin(r.Roll * d), math.cos(r.Roll * d)
    return {X = cr * sp * sy - sr * cp * cy, Y = -cr * sp * cy - sr * cp * sy, Z = cr * cp * sy - sr * sp * cy, W = cr * cp * cy + sr * sp * sy}
end
M.quaternion = quaternion

-- After the game handled the key and refused: the request goes out with the preview's own place and turn.
local function pressedAfter()
    local id = told.pending
    told.pending = nil
    local mine = id and told.own
    if not (mine and valid(mine.builder) and valid(mine.net)) then return end
    local target = mine.builder.InstallChecker.TargetBuildObject
    if not valid(target) then once("Hardwood: no preview to place " .. id .. ", the build request cannot be sent"); return end
    local at, turn = target:K2_GetActorLocation(), target:K2_GetActorRotation()
    log("Hardwood: the game refused " .. id .. " for want of wood, sending the build request (the server swaps hardwood for the wood)")
    mine.net:RequestBuild_ToServer(FName(id), {X = at.X, Y = at.Y, Z = at.Z}, quaternion(turn), {}, {})
end

-- A request that leaves the game, seen by the hook. On a pure client this may never appear: a remote call does not
-- necessarily run the hooked function here. The server's own log tells for sure.
local function sent(_, id)
    if not next(told.ids) then return end
    local ok, name = pcall(function() return plain(id):ToString() end) -- the id only: the turn parameter fails to read
    if ok and told.ids[name] then log("Hardwood: build request sent to the server for " .. name) end
end

-- What the two other halves (craft convert, rows and tiles) share with this one.
local parts = {}
local function stockOf(tech, id) -- the count the workbench screen itself shows for an item (its own GetStockNum)
    local out = {}
    local ok = pcall(function() tech:GetStockNum(FName(id), true, out) end)
    local n = ok and out.Stock
    if math.type(n) == "integer" then return n end
end
local api = {
    valid = valid, plain = plain, each = each, log = log, once = once, guarded = guarded, carried = carried, covered = covered,
    told = function() return told end,
    clock = function() return os.clock() end,
    stock = stockOf,
    -- the Tecnology widget of the workbench screen that was seen last (the one that counts what the recipe needs)
    techOf = function()
        local screen = told.screen
        if not valid(screen) then return end
        local ok, tech = pcall(function() return screen.WBP_InventoryEquipment_ItemInfo_Tecnology end)
        if ok and valid(tech) then return tech end
    end,
    -- The handshake record when the server runs Palatable with the hardwood feature (and, for crafting, a version that
    -- understands the convert request: 0.3.0 and later), or nil.
    gate = function(ctx, crafting)
        local record = valid(ctx) and link.current(ctx)
        if not (record and record.features and record.features.hardwood) then return end
        if crafting then
            local v = record.version
            if type(v) ~= "table" then return end
            for i, least in ipairs({0, 3, 0}) do
                if (v[i] or 0) ~= least then
                    if (v[i] or 0) < least then return end
                    break
                end
            end
        end
        return record
    end,
}

-- The callbacks are made once, not at each try: a failed RegisterHook leaves the loader a reference to its callback.
local specs
local function makeSpecs()
    local list = {}
    local function spec(path, fn, ...) list[#list + 1] = {path = path, fn = fn, rest = {...}} end
    -- The same call shape as the solo try of 5 Dec 2026, where the menu answer was changed (callback first).
    spec(ENOUGH, function(...) guarded(afterEnough, ...) end, function() end)
    spec(PRESS, function(...) guarded(pressedBefore, ...) end, function() guarded(pressedAfter) end)
    spec(REQUEST, function(...) guarded(sent, ...) end)
    for _, part in ipairs(parts) do
        for _, h in ipairs(part.hooks) do spec(h.path, function(...) return guarded(h.fn, ...) end, function() end) end
    end
    return list
end

-- class: when given, only the hooks of that class, whose object was just made (its package is loaded), and the /Script
-- ones, which are always there; a /Game function of a class not loaded yet would cost a lookup of about 17 ms at each try
-- (JEU.md), in the frame of the screen opening. RegisterHook looks the function up itself and throws when it is
-- missing, so that is the only lookup. Each failed try leaves the loader a reference to the callback and a thread, so a
-- path is tried TRIES times at most, over all the notices of a session.
local TRIES = 6
local tries = {}
local function installHooks(class)
    specs = specs or makeSpecs()
    for _, item in ipairs(specs) do
        local path = item.path
        local mine = not class or path:sub(1, 7) == "/Script" or path:sub(1, #class + 1) == class .. ":"
        if mine and not hooked[path] and (tries[path] or 0) < TRIES then
            tries[path] = (tries[path] or 0) + 1
            if pcall(RegisterHook, path, item.fn, table.unpack(item.rest)) then
                hooked[path] = true
                log("Hardwood: hooked " .. path)
            else
                once("Hardwood: " .. path .. " is not loaded yet, will look again when its screen opens")
            end
        end
    end
end

return function(timer, shared)
    later, link = timer, shared
    api.later, api.link = timer, shared
    M.clock = function(fn) api.clock = fn end -- tests only: the time source of the tile counts
    for _, name in ipairs({"hardwood_craft", "hardwood_rows"}) do parts[#parts + 1] = require(name)(api) end
    RegisterLoadMapPreHook(function() -- the world being left: forget its objects (JEU.md)
        told = fresh()
        for _, part in ipairs(parts) do part.forget() end
    end)
    -- The hooks of a class go in at its object's creation notice, before that object's first call, so that the first
    -- screen of a session is drawn in the game's frame too (PK, 2026-12-10: "load up" against the vanilla's instant);
    -- 100 ms later the same class is tried again, not every class (the others are not loaded yet).
    NotifyOnNewObject(MENU, function()
        guarded(installHooks, MENU)
        later(100, function() guarded(installHooks, MENU) end)
    end)
    for _, part in ipairs(parts) do
        for _, class in ipairs(part.classes) do
            NotifyOnNewObject(class, function(object)
                if class == part.screen and valid(object) then told.screen = object end
                guarded(installHooks, class)
                later(100, function() guarded(installHooks, class) end)
            end)
        end
    end
    -- A mod loaded in the middle of a game finds the menu class that already exists (see main.lua).
    later(1000, function() guarded(installHooks) end)
    log("Loaded: hardwood for wood (the construction menu and the workbench screen count spare hardwood for missing wood, when the server runs Palatable with it)")
    return M
end
