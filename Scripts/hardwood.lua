-- Hardwood for wood while building, when the server runs Palatable with its hardwood feature on.
-- Palatable's server part swaps the missing wood for hardwood before the game handles a build request (1 hardwood for
-- 1 missing wood); this is the player's half: the construction menu asks IsEnoughMaterials of each build, and the game
-- answers "not enough" while wood is short. After that answer, when the handshake record says the server has the
-- feature (palatable_link.lua), the answer is turned into "enough" if every other material is there and the spare
-- hardwood (what the build itself does not need) covers the missing wood. Without the record bit nothing is touched.
-- Writes: the out value of IsEnoughMaterials, nothing else. Never an item, a slot or a container.
-- The counts come from the widget's own CachedControllableItemNumMap (what the player carries and the boxes near);
-- the proof of the menu half is the solo try of 5 Dec 2026 (the menu let the build go). What is NOT known is whether
-- the player's game, online, refuses the build later in its C++ check (PalBuilderComponent::BuildObject, which
-- calls the same material test and shows the failure without sending anything). Three lines of the log tell:
--   "Hardwood: the menu is told 'enough' ..."   the menu half worked (once per build)
--   "Hardwood: build key pressed ..."           the game's BuildObject was called after that
--   "Hardwood: build request sent ..."          RequestBuild_ToServer left the player's game for that build
-- A key line with no request line after it means the C++ check refused the build before sending it.
local MENU = "/Game/Pal/Blueprint/UI/UserInterface/IngameMenu/Construction/WBP_IngameMenu_Construction_Menu.WBP_IngameMenu_Construction_Menu_C"
local ENOUGH = MENU .. ":IsEnoughMaterials"
local PRESS = "/Script/Pal.PalUIBuildingModel:BuildObject"
local REQUEST = "/Script/Pal.PalNetworkPlayerComponent:RequestBuild_ToServer"
local WOOD, HARDWOOD = "Wood", "Wood_Fine" -- the game's item ids
local MATERIALS = 4 -- a build has four material slots (Material1_Id ... Material4_Id)

local M = {}
local later, link
local hooked, said, failure = {}, {}, nil
local told = {last = nil, ids = {}} -- the builds the menu was told "enough" for in this world, and the latest one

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

-- Whether the menu's answer for this build is to become "enough": returns the build's id and the counts to log, or
-- nil. `widget` is the construction menu, `data` the build's row.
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
    if spare < missing then return end
    return data.MapObjectId:ToString(), string.format("wood %d/%d, hardwood %d (the build itself needs %d)",
        have(WOOD), needWood, have(HARDWOOD), needHardwood)
end

local function afterEnough(context, data, enough)
    if plain(enough) then return end -- the game said yes already
    local widget = context:get()
    local record = valid(widget) and link.current(widget)
    if not (record and record.features and record.features.hardwood) then return end
    local id, counts = covered(widget, plain(data))
    if not id then return end
    enough:set(true)
    told.last = id
    if not told.ids[id] then
        told.ids[id] = true
        log("Hardwood: the menu is told 'enough' for " .. id .. " thanks to hardwood: " .. counts)
    end
end

-- The build key and the request that leaves the game are logged only for a build the menu was told about.
local function pressed()
    if told.last then log("Hardwood: build key pressed (the menu's last hardwood answer was for " .. told.last .. ")") end
end
local function sent(_, id)
    if not next(told.ids) then return end
    local ok, name = pcall(function() return plain(id):ToString() end) -- the id only: the turn parameter fails to read
    if ok and told.ids[name] then log("Hardwood: build request sent to the server for " .. name) end
end

local function installHooks()
    local function hook(path, fn, ...)
        if hooked[path] then return end
        if not valid(StaticFindObject(path)) then
            once("Hardwood: " .. path .. " is not loaded yet, will look again when the construction menu opens")
            return
        end
        RegisterHook(path, fn, ...)
        hooked[path] = true
        log("Hardwood: hooked " .. path)
    end
    -- The same call shape as the solo try of 5 Dec 2026, where the menu answer was changed (callback first).
    hook(ENOUGH, function(...) guarded(afterEnough, ...) end, function() end)
    hook(PRESS, function() guarded(pressed) end)
    hook(REQUEST, function(...) guarded(sent, ...) end)
end

return function(timer, shared)
    later, link = timer, shared
    RegisterLoadMapPreHook(function() told = {last = nil, ids = {}} end) -- the world being left (JEU.md)
    NotifyOnNewObject(MENU, function() later(100, function() guarded(installHooks) end) end)
    -- A mod loaded in the middle of a game finds the menu class that already exists (see main.lua).
    later(1000, function() guarded(installHooks) end)
    log("Loaded: hardwood for wood (the construction menu counts spare hardwood for missing wood, when the server runs Palatable with it)")
    return M
end
