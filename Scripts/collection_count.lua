-- Inventory: the effigies and notes the player has picked up, out of all the world holds.
-- Picked up: the player's own record, read as the game's Statue of Power menu reads it (PalUtility:GetLocalRecordData).
-- It keeps one flag per effigy picked up, in one list per kind of effigy (RelicObtainForInstanceFlag_<kind>), and one
-- per note (NoteObtainForInstanceFlag). Spending effigies at the statue does not take a flag away.
-- Totals: the effigies and notes placed on the world map, counted in the game's files (see TOTAL below).
-- Two rows above the money, made from the game's own money row (WBP_MainMenu_Money), so they look the same:
-- the title on the left where the coin is, the count on the right where the money is.
-- Writes only its two rows; the game's money row and the inventory are left as they are.
local INVENTORY = "/Game/Pal/Blueprint/UI/UserInterface/MainMenu/InventoryEquipment/WBP_InventoryEquipment.WBP_InventoryEquipment_C"
local MONEY = "/Game/Pal/Blueprint/UI/UserInterface/MainMenu/WBP_MainMenu_Money.WBP_MainMenu_Money_C"
local UPDATE = MONEY .. ":UpdateMoney"
local UTILITY = "/Script/Pal.Default__PalUtility"
local WIDGETS = "/Script/UMG.Default__WidgetBlueprintLibrary"
local TEXTBLOCK = "/Script/UMG.TextBlock"
local KINDS = {"CapturePower", "HungerReduction", "SwimSpeed", "FoodDecayReduction", "JumpPower", "GliderSpeed",
    "ClimbSpeed", "StatusAilmentResist", "StaminaReduction", "SphereHoming", "ExpBonus", "RainbowPassiveRate",
    "MoveSpeed"} -- EPalRelicType, Max left out
-- Placed in the world, counted in the game's files (build 25246127, Pal-Windows.pak of 2026-09-16): every effigy and
-- note actor of the world map's cells and of every other map. Effigies: 155 Lifmunk, 30 of each of eight other kinds,
-- 4 of each of three more (407). Notes: 64, one for each row of the game's note list (DT_NoteMasterDataTable).
-- A game update that places more leaves these numbers behind.
local TOTAL = {effigies = 407, notes = 64}
local GAP = 8 -- between two rows, in the inventory's units
local COLLAPSED, SEEN = 1, 3 -- ESlateVisibility: Collapsed, HitTestInvisible

local current = {} -- the inventory window that has our rows: its address, and each row with the count it shows
local hooked, utility, widgets, failure = false, nil, nil, nil
local function valid(o) return o and o:IsValid() end
local function log(s) print("[Palished] " .. tostring(s) .. "\n") end

local function picked(flags)
    local n = 0
    flags.Items:ForEach(function(_, element)
        if element:get().Value == true then n = n + 1 end
    end)
    return n
end

-- Effigies of every kind, notes, and the effigies by kind for the log; nil while the record has not reached this
-- client. A note's flag is named after its row of the note list (the player's save, 2026-12-01), so a note counts once.
local function counts(context)
    local record = utility:GetLocalRecordData(context)
    if not valid(record) then return end
    local effigies, kinds = 0, {}
    for _, kind in ipairs(KINDS) do
        local n = picked(record["RelicObtainForInstanceFlag_" .. kind])
        effigies = effigies + n
        if n > 0 then kinds[#kinds + 1] = kind .. " " .. n end
    end
    return effigies, picked(record.NoteObtainForInstanceFlag), table.concat(kinds, ", ")
end

-- One of our rows, never the game's own money row: same address as one we made, and not the window's own name.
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

-- The coin is not a variable of the money row (only Text_Money is): it is found by name beside the count.
local function child(canvas, name)
    for i = 0, canvas:GetChildrenCount() - 1 do
        local c = canvas:GetChildAt(i)
        if valid(c) and c:GetFName():ToString() == name then return c end
    end
end

local function row(window, money, above, title, shown)
    local copy = widgets:Create(window, money:GetClass(), utility:GetLocalPlayerController(window))
    assert(valid(copy) and valid(copy.Text_Money), "Could not create a collection row")
    local inner = copy.Text_Money:GetParent()
    local coin = valid(inner) and child(inner, "IconMoney")
    assert(coin, "No coin in the money row")
    local r = {widget=copy, shown=shown}
    current[#current + 1] = r
    local place, slot = money.Slot, money:GetParent():AddChildToCanvas(copy)
    local at, size = place:GetPosition(), place:GetSize()
    slot:SetAnchors(place:GetAnchors())
    slot:SetAlignment(place:GetAlignment())
    slot:SetSize(size)
    slot:SetPosition({X=at.X, Y=at.Y - above * (size.Y + GAP)})
    slot:SetZOrder(place:GetZOrder())
    copy:SetVisibility(SEEN)
    -- the title, in the money's own font, where the coin is
    coin:SetVisibility(COLLAPSED)
    local label = StaticConstructObject(StaticFindObject(TEXTBLOCK), copy.WidgetTree, FName("PalishedCollectionTitle"))
    assert(valid(label), "Could not create a collection title")
    local corner = inner:AddChildToCanvas(label)
    corner:SetAnchors({Minimum={X=0, Y=0.5}, Maximum={X=0, Y=0.5}})
    corner:SetAlignment({X=0, Y=0.5})
    corner:SetPosition({X=10, Y=0})
    corner:SetAutoSize(true)
    label:SetFont(copy.Text_Money.Font)
    label:SetText(FText(title))
    copy.Text_Money:SetText(FText(shown))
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
    local effigies, notes, kinds = counts(window)
    if not effigies then return end
    if not hooked and valid(StaticFindObject(UPDATE)) then
        RegisterHook(UPDATE, after)
        hooked = true
    end
    current = {window=window:GetAddress()}
    row(window, money, 2, "Effigies", effigies .. " / " .. TOTAL.effigies)
    row(window, money, 1, "Notes", notes .. " / " .. TOTAL.notes)
    log("Collection: effigies " .. effigies .. " / " .. TOTAL.effigies .. ", notes " .. notes .. " / " .. TOTAL.notes
        .. " (effigies by kind: " .. (kinds == "" and "none" or kinds) .. ")")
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
    log("Loaded: effigies and notes picked up, out of the world's " .. TOTAL.effigies .. " and " .. TOTAL.notes
        .. ", above the money in the inventory")
end
