-- Inventory: the effigies of each kind and the notes the player has picked up, out of all the world holds.
-- Picked up: the player's own record, read as the game's Statue of Power menu reads it (PalUtility:GetLocalRecordData).
-- It keeps one flag per effigy picked up, in one list per kind of effigy (RelicObtainForInstanceFlag_<kind>), and one
-- per note (NoteObtainForInstanceFlag). Spending effigies at the statue does not take a flag away.
-- Totals: the effigies and notes placed on the world map, counted in the game's files (see EFFIGIES and NOTES below).
-- A grid of boxes above the money, made from the game's own money row (WBP_MainMenu_Money) so they look the same:
-- the effigy's own item picture where the coin is, "picked/total" where the money is. Lifmunk's "155/155" needs the
-- whole width; the eleven other kinds and the notes go three to a row under it. The notes have no picture in the game
-- (they are terminals): theirs is Icons/collection-note.png, in the coin's blue.
-- To make room, the stats box moves up into the space under the gauge and loses the empty bottom under its last row.
-- Writes its boxes and the stats box's place; the game's money row is left as it is.
local INVENTORY = "/Game/Pal/Blueprint/UI/UserInterface/MainMenu/InventoryEquipment/WBP_InventoryEquipment.WBP_InventoryEquipment_C"
local MONEY = "/Game/Pal/Blueprint/UI/UserInterface/MainMenu/WBP_MainMenu_Money.WBP_MainMenu_Money_C"
local UPDATE = MONEY .. ":UpdateMoney"
local UTILITY = "/Script/Pal.Default__PalUtility"
local WIDGETS = "/Script/UMG.Default__WidgetBlueprintLibrary"
local RENDERING = "/Script/Engine.Default__KismetRenderingLibrary"
local PICTURES = "/Game/Others/InventoryItemIcon/Texture/"
-- EPalRelicType, its item's picture (the item list's rows Relic, Relic_01 ... follow the kinds' order), and how many
-- the world holds: every effigy actor of the world map's cells and of every other map (build 25246127,
-- Pal-Windows.pak of 2026-09-16). MoveSpeed (Mimog, Relic_12) is left out: none is placed in the world.
local EFFIGIES = {
    {"CapturePower", "T_itemicon_Relic", 155}, -- Lifmunk
    {"HungerReduction", "T_itemicon_Relic_01", 30},
    {"SwimSpeed", "T_itemicon_Relic_02", 30},
    {"FoodDecayReduction", "T_itemicon_Relic_03", 30},
    {"JumpPower", "T_itemicon_Relic_04", 30},
    {"GliderSpeed", "T_itemicon_Relic_05", 30},
    {"ClimbSpeed", "T_itemicon_Relic_06", 30},
    {"StatusAilmentResist", "T_itemicon_Relic_07", 30},
    {"StaminaReduction", "T_itemicon_Relic_08", 30},
    {"SphereHoming", "T_itemicon_Relic_09", 4},
    {"ExpBonus", "T_itemicon_Relic_10", 4},
    {"RainbowPassiveRate", "T_itemicon_Relic_11", 4},
}
local NOTES = 64 -- one for each row of the game's note list (DT_NoteMasterDataTable), all placed in the world
-- A game update that places more leaves these numbers behind.

-- In the inventory's units. The grid runs from the stats rows' left edge to the money's right edge (490 to 780).
local WIDTH, COLUMNS, LINES = 290, 3, 5
local ROW, GAP = 28, 6 -- as tall as a stats row; GAP between boxes and between the grid and the money
local CELL = (WIDTH - (COLUMNS - 1) * GAP) / COLUMNS
local ICON, FONT = 26, 14 -- the money's are 30 and 16: "30/30" then fits beside its picture in a third
-- The stats box (Canvas_StatusPoint) as the game places it, and how far it moves up and shrinks. Its last row ends
-- 294 down; the Enhance Stats button hangs under its bottom edge.
local STATS_TOP, STATS_HEIGHT, RAISE, SHRINK = 288, 380, 24, 70
local COLLAPSED = 1 -- ESlateVisibility

local current = {} -- the inventory window that has our boxes: its address, and each box with the count it shows
local hooked, utility, widgets, failure = false, nil, nil, nil
local said = {} -- log lines already written once
local function valid(o) return o and o:IsValid() end
local function log(s) print("[Palished] " .. tostring(s) .. "\n") end
local function once(s) if not said[s] then said[s] = true; log(s) end end

local function picked(flags)
    local n = 0
    flags.Items:ForEach(function(_, element)
        if element:get().Value == true then n = n + 1 end
    end)
    return n
end

-- Each kind's effigies (in EFFIGIES' order) and the notes; nil while the record has not reached this client.
-- A note's flag is named after its row of the note list (the player's save, 2026-12-01), so a note counts once.
local function counts(context)
    local record = utility:GetLocalRecordData(context)
    if not valid(record) then return end
    local effigies = {}
    for i, e in ipairs(EFFIGIES) do effigies[i] = picked(record["RelicObtainForInstanceFlag_" .. e[1]]) end
    return effigies, picked(record.NoteObtainForInstanceFlag)
end

-- One of our boxes, never the game's own money row: same address as one we made, and not the window's own name.
local function ours(widget)
    if not valid(widget) or widget:GetFName():ToString() == "WBP_MainMenu_Money" then return end
    local address = widget:GetAddress()
    for _, r in ipairs(current) do
        if valid(r.widget) and r.widget:GetAddress() == address then return r end
    end
end

-- The game's money row calls UpdateMoney when it is built and when the money changes: ours get their count back.
local function after(context)
    local ok, err = pcall(function()
        local r = ours(context:get())
        if r then r.widget.Text_Money:SetText(FText(r.shown)) end
    end)
    if not ok and failure ~= tostring(err) then
        failure = tostring(err)
        log("ERROR collection count: " .. failure)
    end
end

-- An effigy's item picture, found or loaded again for each window: a texture kept from an earlier window could have
-- been collected (the compass skull crashes of 2026-11-28, JEU.md). The box's image holds it while it is shown.
local function effigyPicture(name)
    local path = PICTURES .. name .. "." .. name
    local tex = StaticFindObject(path)
    if not valid(tex) then tex = LoadAsset(path) end
    if valid(tex) then return tex end
    once("Collection: picture not found, its box shows the count alone: " .. path)
end

-- The notes' picture, from the mod's folder (.../Palished/Icons), found from this script's own path; imported again
-- for each window, for the same reason. nil when absent or refused.
local function notePicture(context)
    local source = debug.getinfo(1, "S").source:gsub("^@", "")
    local root, sep = source:match("^(.*)([/\\])[Ss]cripts[/\\][^/\\]+$")
    local file = root and root .. sep .. "Icons" .. sep .. "collection-note.png"
    local f = file and io.open(file, "rb")
    if not f then
        once("Collection: collection-note.png not found next to the scripts (" .. tostring(file) .. ")")
        return
    end
    f:close()
    local lib = StaticFindObject(RENDERING)
    local tex = valid(lib) and lib:ImportFileAsTexture2D(context, file)
    if valid(tex) then return tex end
    once("Collection: the engine refused " .. file)
end

-- The coin is not a variable of the money row (only Text_Money is): it is found by name beside the count.
local function child(canvas, name)
    for i = 0, canvas:GetChildrenCount() - 1 do
        local c = canvas:GetChildAt(i)
        if valid(c) and c:GetFName():ToString() == name then return c end
    end
end

-- One box: column and line counted from the grid's top left, `span` columns wide. `white` shows the picture in its
-- own colours instead of the coin's blue.
local function box(window, money, column, line, span, tex, white, shown)
    local copy = widgets:Create(window, money:GetClass(), utility:GetLocalPlayerController(window))
    assert(valid(copy) and valid(copy.Text_Money), "Could not create a collection box")
    local inner = copy.Text_Money:GetParent()
    local coin = valid(inner) and child(inner, "IconMoney")
    assert(coin, "No coin in the money row")
    current[#current + 1] = {widget=copy, shown=shown}
    local place, slot = money.Slot, money:GetParent():AddChildToCanvas(copy)
    local at, size, align = place:GetPosition(), place:GetSize(), place:GetAlignment()
    local right, top = at.X + (1 - align.X) * size.X, at.Y - align.Y * size.Y -- the money's right edge and top
    local width = span * CELL + (span - 1) * GAP
    local left = right - WIDTH + column * (CELL + GAP)
    local y = top - (LINES - line) * (ROW + GAP)
    slot:SetAnchors(place:GetAnchors())
    slot:SetAlignment(align)
    slot:SetSize({X=width, Y=ROW})
    slot:SetPosition({X=left + align.X * width, Y=y + align.Y * ROW})
    slot:SetZOrder(place:GetZOrder())
    local text = copy.Text_Money
    text.Font.Size = FONT
    text:SetFont(text.Font)
    text:SetText(FText(shown))
    coin.Slot:SetSize({X=ICON, Y=ICON})
    if not tex then
        coin:SetVisibility(COLLAPSED)
        return
    end
    coin:SetBrushFromTexture(tex, false)
    if white then coin:SetColorAndOpacity({R=1, G=1, B=1, A=1}) end
end

-- Moves the stats box up and shortens it, once per window. False when it is not where this build of the game puts it.
local function room(window)
    local stats = window.Canvas_StatusPoint
    local slot = valid(stats) and stats.Slot
    if not valid(slot) then return false end
    local at, size = slot:GetPosition(), slot:GetSize()
    if at.Y == STATS_TOP - RAISE and size.Y == STATS_HEIGHT - SHRINK then return true end
    if at.Y ~= STATS_TOP or size.Y ~= STATS_HEIGHT then return false end
    slot:SetPosition({X=at.X, Y=at.Y - RAISE})
    slot:SetSize({X=size.X, Y=size.Y - SHRINK})
    return true
end

local function show(window)
    if failure or not valid(window) or window:HasAnyFlags(0x30) then return end -- not a class default or archetype
    utility = utility or StaticFindObject(UTILITY)
    widgets = widgets or StaticFindObject(WIDGETS)
    local money = window.WBP_MainMenu_Money
    if not valid(money) or not valid(money.Slot) then return end
    -- already done for this window (the 600 ms pass after the 100 ms one)
    local canvas = money:GetParent()
    if current.window == window:GetAddress() and valid(current[1] and current[1].widget)
        and current[1].widget:GetParent():GetAddress() == canvas:GetAddress() then return end
    local effigies, notes = counts(window)
    if not effigies then return end
    if not room(window) then
        once("Collection: the stats box is not where this build of the game puts it; no room, nothing shown")
        return
    end
    if not hooked and valid(StaticFindObject(UPDATE)) then
        RegisterHook(UPDATE, after)
        hooked = true
    end
    current = {window=window:GetAddress()}
    local sum, world, kinds = 0, 0, {}
    for i, e in ipairs(EFFIGIES) do
        local shown = effigies[i] .. "/" .. e[3]
        local n = i - 2 -- Lifmunk alone on the top line, the others three to a line under it
        if i == 1 then box(window, money, 0, 0, COLUMNS, effigyPicture(e[2]), true, shown)
        else box(window, money, n % COLUMNS, 1 + n // COLUMNS, 1, effigyPicture(e[2]), true, shown) end
        sum, world = sum + effigies[i], world + e[3]
        kinds[#kinds + 1] = e[1] .. " " .. shown
    end
    local n = #EFFIGIES - 1 -- the notes, in the last place
    box(window, money, n % COLUMNS, 1 + n // COLUMNS, 1, notePicture(window), false, notes .. "/" .. NOTES)
    log("Collection: effigies " .. sum .. "/" .. world .. ", notes " .. notes .. "/" .. NOTES .. " ("
        .. table.concat(kinds, ", ") .. ")")
end

return function(later)
    local function guarded(window)
        local ok, err = pcall(show, window)
        if not ok and failure ~= tostring(err) then
            failure = tostring(err)
            log("ERROR collection count, off until the game restarts: " .. failure)
        end
    end
    NotifyOnNewObject(INVENTORY, function(window)
        -- The notice can come before the widget tree is built (see equipment_layout.lua).
        later(100, function() guarded(window) end)
        later(600, function() guarded(window) end)
    end)
    local world = 0
    for _, e in ipairs(EFFIGIES) do world = world + e[3] end
    log("Loaded: effigies of each kind and notes picked up, out of the world's " .. world .. " and " .. NOTES
        .. ", above the money in the inventory")
end
