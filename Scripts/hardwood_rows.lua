-- Hardwood for wood, what the player sees: wherever a material row shows Wood short but the hardwood he carries covers
-- it, the game's own rows say so instead of showing red.
--   * Construction (WBP_IngameMenu_Construction_Info): each wood row alternates every ~1.5 s between the wood row (shown
--     as enough) and a hardwood row (the game's own icon and name, the hardwood count); the "Insufficient materials"
--     banner (Overlay_Caution, through IsExistsMaterial) is not shown for such a build. A locked blueprint keeps the
--     game's own caution: only IsExistsMaterial is answered, never the lock.
--   * Workbench screen (WBP_InventoryEquipment_ItemInfo_Tecnology, rows made by SetDetails): the same crossfade, through
--     the row's own SetInfo(Name, Num, Icon, Stock).
--   * Recipe tiles (WBP_PalConvertItemMenu_RecipeSlotButton:UpdateSufficient): not greyed for a recipe that hardwood covers.
-- One timer drives every visible row; it stops when nothing is left. Rows are put back as the game showed them when
-- the hardwood no longer covers, the record is gone or the row is hidden. Only widgets' own display calls are made:
-- never an item, a slot or a container.
-- Crafting displays need the record with the hardwood bit and version 0.3.0 or later (the convert request); building
-- displays need the bit only.
local INFO = "/Game/Pal/Blueprint/UI/UserInterface/IngameMenu/Construction/WBP_IngameMenu_Construction_Info.WBP_IngameMenu_Construction_Info_C"
local TECH = "/Game/Pal/Blueprint/UI/UserInterface/MainMenu/InventoryEquipment/WBP_InventoryEquipment_ItemInfo_Tecnology.WBP_InventoryEquipment_ItemInfo_Tecnology_C"
local TILE = "/Game/Pal/Blueprint/UI/CovertItemMenu/WBP_PalConvertItemMenu_RecipeSlotButton.WBP_PalConvertItemMenu_RecipeSlotButton_C"
local UTILITY = "/Script/Pal.Default__PalUtility"
local UI_UTILITY = "/Script/Pal.Default__PalUIUtility"
local WOOD, HARDWOOD = "Wood", "Wood_Fine"
local ITEMS = {"WBP_IngameMenuConstruction_InfoItem", "WBP_IngameMenuConstruction_InfoItem_1", "WBP_IngameMenuConstruction_InfoItem_2", "WBP_IngameMenuConstruction_InfoItem_3"}
local PERIOD = 1500 -- ms between the wood row and the hardwood row
local FRESH = 0.5 -- seconds a count read for the tiles stays good
local MATERIALS = 4
local DISABLED, HIDDEN, SHOWN = 4, 2, 4 -- ESlateVisibility: SelfHitTestInvisible, Hidden, SelfHitTestInvisible

return function(api)
    local valid, plain, log, once = api.valid, api.plain, api.log, api.once
    local M = {classes = {INFO, TECH, TILE}, hooks = {}}
    local rows, running, phase, applying = {}, false, false, false
    local looks, said = {}, {}
    local cache = {at = nil, stocks = {}, carried = nil}

    function M.forget() rows, running, phase, applying, looks, said, cache = {}, false, false, false, {}, {}, {at = nil, stocks = {}, carried = nil} end

    local function key(widget)
        local ok, address = pcall(function() return widget:GetAddress() end)
        return ok and tostring(address) or tostring(widget)
    end
    local function each(list, fn)
        if list == nil then return end
        local n = type(list) == "table" and #list or list:Num()
        for i = 1, n do fn(list[i], i) end
    end

    -- The game's own name and icon of an item, read once per world (the craft rows need them to say "Wood" or "Hardwood").
    local function look(ctx, id)
        if looks[id] then return looks[id] end
        local entry
        local ok, err = pcall(function()
            local out = {}
            StaticFindObject(UI_UTILITY):GetItemName(ctx, FName(id), out)
            local data = StaticFindObject(UTILITY):GetItemIDManager(ctx):GetStaticItemData(FName(id))
            if out.outName ~= nil and valid(data) then entry = {name = out.outName, icon = data.IconTexture} end
        end)
        if not entry then once("Hardwood rows: the name and icon of " .. id .. " could not be read" .. (ok and "" or (": " .. tostring(err)))) end
        looks[id] = entry or false
        return entry
    end

    -- ---------------------------------------------------------------- the rows and their timer
    local function show(row, hard)
        applying = true
        local ok, err = pcall(function()
            if row.kind == "build" then
                if hard then row.widget:Setup(FName(HARDWOOD), row.short, row.hardwood)
                else row.widget:Setup(FName(WOOD), row.need, row.need) end
            else
                local wood, fine = look(row.widget, WOOD), look(row.widget, HARDWOOD)
                if not (wood and fine) then error("no name or icon", 0) end
                if hard then row.widget:SetInfo(fine.name, row.short, fine.icon, row.hardwood)
                else row.widget:SetInfo(wood.name, row.need, wood.icon, row.need) end
            end
        end)
        applying = false
        if not ok then error(err, 0) end
    end
    local function restore(row)
        applying = true
        pcall(function()
            if row.kind == "build" then row.widget:Setup(FName(WOOD), row.need, row.has)
            else
                local wood = look(row.widget, WOOD)
                if wood then row.widget:SetInfo(wood.name, row.need, wood.icon, row.has) end
            end
        end)
        applying = false
    end

    local tick
    local function arm()
        if running or not next(rows) then return end
        running = true
        api.later(PERIOD, function() tick() end)
    end
    tick = function()
        local ok = api.guarded(function()
            phase = not phase
            local mine -- the hardwood carried, read once per tick
            for k, row in pairs(rows) do
                local live = valid(row.widget)
                local visible = live and row.widget:IsVisible()
                if not live or not visible then
                    rows[k] = nil
                else
                    mine = mine or api.carried(row.widget)
                    if not (api.gate(row.widget, row.kind == "craft") and mine and mine - row.own >= row.short) then
                        restore(row); rows[k] = nil
                    else
                        row.hardwood = mine
                        show(row, phase)
                    end
                end
            end
            return true
        end)
        if not ok then rows = {} end -- the rows go back to the game's own display
        running = false
        arm()
    end
    local function add(row)
        local k = key(row.widget)
        local had = rows[k] ~= nil
        rows[k] = row
        if not running then phase = false end -- a new run of the timer starts on the wood row
        local ok, err = pcall(show, row, phase)
        if not ok then rows[k] = nil; error(err, 0) end -- nothing is left to the timer
        local said_key = k .. ":" .. row.need .. ":" .. row.short
        if not had and not said[said_key] then
            said[said_key] = true
            log(string.format("Hardwood rows: %s row shows wood %d/%d as covered by %d hardwood (alternating every %d ms)",
                row.kind == "build" and "construction" or "workbench", row.has, row.need, row.hardwood, PERIOD))
        end
        arm()
    end

    -- ---------------------------------------------------------------- construction: banner and rows
    local function build(panel)
        if applying or not valid(panel) then return end
        local widget = api.told().widget
        if not valid(widget) then return end
        local row = plain(panel["Build Object Data"])
        local text, plan = api.covered(widget, row)
        return text, plan, row
    end
    -- IsExistsMaterial: the game's answer for the banner. A build the menu was told "enough" for is not "insufficient".
    -- A Blueprint function's return value is set from what the post hook returns (it gets no return parameter): true
    -- for a covered build, nil to leave the game's answer.
    M.hooks[#M.hooks + 1] = {path = INFO .. ":IsExistsMaterial", fn = function(context, data)
        local panel = plain(context)
        if not api.gate(panel, false) then return end
        local row = plain(data)
        local widget = api.told().widget
        if not valid(widget) then return end
        local text = api.covered(widget, row)
        if not text then return end
        local id = row.MapObjectId:ToString()
        once("Hardwood rows: the 'Insufficient materials' banner is not shown for " .. id .. " (" .. text .. ")")
        return true
    end}
    M.hooks[#M.hooks + 1] = {path = INFO .. ":UpdateDetail", fn = function(context)
        local panel = plain(context)
        if applying then return end
        -- The game has just re-run Setup on this panel's four items for the build now shown: whatever row we kept for
        -- them is gone from the screen. Only what the current build needs is added again.
        if valid(panel) then
            for i = 1, MATERIALS do
                local item = panel[ITEMS[i]]
                if valid(item) then rows[key(item)] = nil end
            end
        end
        if not api.gate(panel, false) then return end
        local _, plan, data = build(panel)
        if not plan then return end
        for i = 1, MATERIALS do
            local id, need = data["Material" .. i .. "_Id"]:ToString(), data["Material" .. i .. "_Count"]
            local item = panel[ITEMS[i]]
            if id == WOOD and need > 0 and valid(item) and plan.wood < need then
                add({kind = "build", widget = item, need = need, has = plan.wood, short = math.min(need, plan.missing),
                    hardwood = plan.hardwood, own = plan.own or 0})
            end
        end
    end}

    -- ---------------------------------------------------------------- workbench: the material rows of a recipe
    M.hooks[#M.hooks + 1] = {path = TECH .. ":SetDetails", fn = function(context, details, withStock)
        local tech = plain(context)
        if applying or plain(withStock) ~= true or not api.gate(tech, true) then return end
        local infos = {}
        each(plain(details), function(info)
            local id = info.StaticItemId:ToString()
            if id ~= "None" and id ~= "" then infos[#infos + 1] = {id = id, num = info.Num} end
        end)
        local wood, own, others = {}, 0, true
        local stock = {}
        for i, info in ipairs(infos) do
            stock[info.id] = stock[info.id] or api.stock(tech, info.id)
            if info.id == HARDWOOD then own = own + info.num end
        end
        for i, info in ipairs(infos) do
            local have = stock[info.id]
            if not have then return end
            if info.id == WOOD then
                if have < info.num then wood[#wood + 1] = {child = i, num = info.num, have = have} end
            elseif info.id ~= HARDWOOD and have < info.num then others = false end
        end
        if #wood == 0 or not others then return end
        local mine = api.carried(tech)
        if not mine then return end
        local box = tech.VerticalBox_TechDetails
        if not valid(box) then return end
        for _, w in ipairs(wood) do
            local short = w.num - w.have
            local child = box:GetChildAt(w.child - 1)
            if mine - own >= short and valid(child) then
                add({kind = "craft", widget = child, need = w.num, has = w.have, short = short, hardwood = mine, own = own})
            end
        end
    end}

    -- ---------------------------------------------------------------- workbench: the recipe tiles
    local function fresh(ctx)
        local now = api.clock()
        if cache.at and now - cache.at < FRESH then return end
        cache = {at = now, stocks = {}, carried = nil}
    end
    M.hooks[#M.hooks + 1] = {path = TILE .. ":UpdateSufficient", fn = function(context)
        local tile = plain(context)
        if applying or not valid(tile) then return end
        local grey = tile.Image_Disable
        if not valid(grey) or grey:GetVisibility() ~= DISABLED then return end -- the game says enough already
        local needs = {}
        tile.MatMap:ForEach(function(k, v) needs[plain(k):ToString()] = plain(v) end)
        local needWood = needs[WOOD]
        if not needWood or not api.gate(tile, true) then return end
        local tech = api.techOf()
        if not tech then return end
        fresh(tile)
        local function stock(id)
            if cache.stocks[id] == nil then cache.stocks[id] = api.stock(tech, id) or false end
            return cache.stocks[id]
        end
        local have = stock(WOOD)
        if not have or have >= needWood then return end
        for id, n in pairs(needs) do
            if id ~= WOOD and id ~= HARDWOOD then
                local got = stock(id)
                if not got or got < n then return end
            end
        end
        cache.carried = cache.carried or api.carried(tile) or false
        local own = needs[HARDWOOD] or 0
        if not cache.carried or cache.carried - own < needWood - have then return end
        grey:SetVisibility(HIDDEN)
        tile.CanvasPanelRarety:SetVisibility(SHOWN)
        tile.WBP_PalInGameMenuItemIcon:SetColorAndOpacity({R = 1, G = 1, B = 1, A = 1})
        local id = tile.RecipeId:ToString()
        once("Hardwood rows: the recipe tile " .. id .. " is not greyed, hardwood covers its missing wood (wood " .. have .. "/" .. needWood .. ", hardwood " .. cache.carried .. ")")
    end}
    return M
end
