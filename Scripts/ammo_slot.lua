-- The ammo slot in the equipment screen, when the server runs Palatable with its ammo slot on.
-- Palatable's server reserves one slot of the player's Common container for ammo (the slot index travels in the
-- handshake record, palatable_link.lua). The game keeps and counts ammo in Common only, so that slot is an ordinary
-- slot of the inventory grid; this module shows it where the player expects it: a sixth section of the equipment
-- screen's right column under the Sphere Module, with a title and one slot button bound to that slot, and takes the
-- slot's button out of the grid so that it is not drawn twice. The screen binds its own slots the same way (see
-- the notes of Palatable's ammo-slot research): WBP_PalItemSlotButtonBase:Setup(<PalItemSlot>).
-- Without a record, or with no ammo slot in it, nothing is drawn and nothing is hidden.
-- Writes: the section's widgets, the grid button's visibility. Never an item, a slot or a container.
-- A click is a call of the game's own InventoryModel:SelectItemSlot, as the equipment screen's food slots make it
-- (OnClickedFoodSlot); that part, and the grid button's hiding, are only proved against a fake engine.
local INVENTORY = "/Game/Pal/Blueprint/UI/UserInterface/MainMenu/InventoryEquipment/WBP_InventoryEquipment.WBP_InventoryEquipment_C"
local CLASS = "WBP_InventoryEquipment_C"
local CLICKED = "/Game/Pal/Blueprint/UI/Thumbnails/Item/Base/WBP_PalItemSlotButtonBase.WBP_PalItemSlotButtonBase_C:OnClicked_Internal"
local LIST = "/Game/Pal/Blueprint/UI/Inventory/WBP_PalPlayerInventoryScrollList.WBP_PalPlayerInventoryScrollList_C"
local EQUIP = "/Game/Pal/Blueprint/UI/Thumbnails/Item/Base/WBP_PalItemSlotButtonBase.WBP_PalItemSlotButtonBase_C:TryEquipSlot"
local BUTTON = "/Game/Pal/Blueprint/UI/Thumbnails/Item/Base/WBP_PalItemSlotButtonBase.WBP_PalItemSlotButtonBase_C"
local CHANGED = "/Script/Pal.PalPlayerInventoryData:OnUpdateInventoryContainer"
local TEXTS = "/Game/Pal/DataTable/Text/DT_UI_Common_Text_Common.DT_UI_Common_Text_Common"
local LOCALIZER = "/Script/Pal.Default__PalMasterDataTablesUtility" -- the game's own reader of its UI words (a /Script object: cheap)
local UI_COMMON = 1 -- EPalLocalizeTextCategory::UICommon, as WBP_PalCraftInfo passes it to GetLocalizedText
local KEY = "COMMON_ITEMTYPE_A_Ammo" -- the game's word for ammo ("Ammo" in English), the item type's own name
local UTILITY = "/Script/Pal.Default__PalUtility"
local WIDGETS = "/Script/UMG.Default__WidgetBlueprintLibrary"
local VERTICAL, HORIZONTAL, SIZEBOX = "/Script/UMG.VerticalBox", "/Script/UMG.HorizontalBox", "/Script/UMG.SizeBox"
local IMAGE, SPACER = "/Script/UMG.Image", "/Script/UMG.Spacer"
local PANEL, USER, WRAP, CANVAS = "/Script/UMG.PanelWidget", "/Script/UMG.UserWidget", "/Script/UMG.WrapBox", "/Script/UMG.CanvasPanelSlot"
local BOX, ROW, SIZE = "VerticalBox_PalishedAmmo", "HorizontalBox_PalishedAmmo", "SizeBox_PalishedAmmo"
local COLLAPSED = 1 -- ESlateVisibility
local WALK = 3000 -- widgets looked at, at most, in one walk of the inventory list

local M = {}
local later, link
local windows, byButton = {}, {} -- the screens we built: window address -> entry, button address -> entry
local hooked, said, failure = {}, {}, nil
local caption -- the title's text and where it came from, read once
local built -- called with the screen when a section is made on it (the layout re-aligns then)

local function valid(o) return o and o:IsValid() end
-- A handle kept from an earlier moment is asked whether it is still its object before anything else is called on it.
-- The game destroys the widgets of a closed screen and gives their memory to other objects; IsValid then says yes
-- again for the old handle (JEU.md). PK's game, 9 Dec 2026: a kept list had become an object with no IsVisible, and
-- later another had become a piece of the landscape and was walked as a list. So the class of a screen or a list is
-- kept beside its handle, and an object of another class is no longer ours.
local function classOf(object) return object:GetClass():GetAddress() end
local function still(object, class)
    if not (class and valid(object)) then return false end
    local ok, now = pcall(classOf, object)
    return ok and now == class
end
local function log(s) print("[Palished] " .. tostring(s) .. "\n") end
local function once(s) if not said[s] then said[s] = true; log(s) end end
local function child(panel, name)
    for i = 0, panel:GetChildrenCount() - 1 do
        local c = panel:GetChildAt(i)
        if valid(c) and c:GetFName():ToString() == name then return c end
    end
end
-- The widget of `item`'s ancestors that sits in a canvas (the section of the screen it belongs to).
local function section(item)
    local node = item
    for _ = 1, 4 do
        if not valid(node) then return end
        if valid(node.Slot) and node.Slot:IsA(CANVAS) then return node end
        node = node:GetParent()
    end
end
local function guarded(fn, ...)
    local ok, result = pcall(fn, ...)
    if not ok and failure ~= tostring(result) then
        failure = tostring(result)
        log("ERROR ammo slot, off until the game restarts: " .. failure)
    end
    if ok then return result end
end

-- The player's Common slot `index`, from the game's own inventory data; nil when the container has no such slot yet.
local function commonSlot(window, index)
    local utility = StaticFindObject(UTILITY)
    local inventory = utility:GetLocalInventoryData(window)
    if not valid(inventory) then return end
    local common = utility:GetItemContainerManager(window):GetContainer(inventory.MyInventoryInfo.CommonContainerId)
    if not valid(common) then return end
    if index >= common:Num() then
        once("Ammo slot: the Common container has " .. common:Num() .. " slots, none at index " .. index .. "; nothing drawn")
        return
    end
    local slot = common:Get(index)
    if valid(slot) then return slot end
end

-- The screen's own Setup is running (its hook builds the section): nothing is loaded then. PK's game froze on 10 Dec
-- 2026 with a load inside the inventory's Setup (collection_count.lua).
local inHook = false

-- The title: the game's own word for ammo. Asked of the game first (GetLocalizedText, native, nothing loaded); else from
-- its text table, which is loaded only outside the game's call. "Ammo" when neither gives it. Said once. Inside the
-- game's call with no answer from the game: "Ammo" for that screen, not kept, the table loaded at a later one.
local function title(window)
    if caption then return caption.text end
    local text, source, away
    local asked, native = pcall(function()
        return StaticFindObject(LOCALIZER):GetLocalizedText(window, UI_COMMON, FName(KEY))
    end)
    local given = asked and native and native:ToString()
    if type(given) == "string" and given ~= "" then
        text, source = native, "the game's GetLocalizedText " .. KEY .. " = '" .. given .. "'"
    else
        local ok, err = pcall(function()
            local table_ = StaticFindObject(TEXTS)
            if not valid(table_) then
                if inHook then away = true; return end
                table_ = LoadAsset(TEXTS)
            end
            -- FindRow takes a Lua string on this loader (as Reprisal calls it): given an FName it reads a null string
            -- and the game crashes, out of reach of pcall (PK's game, 6 Dec 2026, crash-1 of .local/ammo-slot-20261206).
            local row = valid(table_) and table_:FindRow(KEY)
            local found = row and row.TextData
            local word = found and found:ToString()
            if type(word) == "string" and word ~= "" then text, source = FText(word), "the game's text " .. KEY .. " = '" .. word .. "'" end
        end)
        if away then return FText("Ammo") end
        if not text then
            text = FText("Ammo")
            source = "fallback 'Ammo' (" .. (ok and KEY .. " not found in " .. TEXTS or tostring(err)) .. ")"
        end
    end
    caption = {text = text, source = source}
    log("Ammo slot: title from " .. source)
    return text
end

-- A copy of the title row of the Sphere Module's section (a picture, the text, a spacer), with its own text.
local function titleRow(window, tree, from)
    local row = StaticConstructObject(StaticFindObject(HORIZONTAL), tree, FName(ROW))
    assert(valid(row), "Could not make the ammo title row")
    for i = 0, from:GetChildrenCount() - 1 do
        local c = from:GetChildAt(i)
        local copy
        if c:IsA(IMAGE) then
            copy = StaticConstructObject(StaticFindObject(IMAGE), tree, FName("Image_PalishedAmmo" .. i))
            copy:SetBrush(c.Brush)
            copy:SetColorAndOpacity(c.ColorAndOpacity)
        elseif c:IsA(SPACER) then
            copy = StaticConstructObject(StaticFindObject(SPACER), tree, FName("Spacer_PalishedAmmo" .. i))
            copy:SetSize(c.Size)
        else
            copy = StaticConstructObject(c:GetClass(), tree, FName("Text_PalishedAmmo"))
            copy:SetFont(c.Font)
            copy:SetColorAndOpacity(c.ColorAndOpacity)
            copy:SetText(title(window))
        end
        assert(valid(copy), "Could not make an ammo title part")
        local s, o = row:AddChildToHorizontalBox(copy), c.Slot
        s:SetPadding(o.Padding)
        s:SetHorizontalAlignment(o.HorizontalAlignment)
        s:SetVerticalAlignment(o.VerticalAlignment)
        s:SetSize(o.Size)
        copy:SetVisibility(c:GetVisibility())
    end
    return row
end

-- The section: a vertical box in the canvas, like the Sphere Module's, one step below it; its title row, and a size
-- box holding one slot button of the class the screen uses. Returns the button.
local function make(window, modifier)
    local tree, canvas = window.WidgetTree, window.Canvas_EquipmentSlots
    assert(valid(tree), "No widget tree on the equipment screen")
    local source = section(modifier)
    assert(source and valid(source:GetChildAt(0)) and valid(source:GetChildAt(1)), "Unexpected Sphere Module section")
    local from, glider = source.Slot, section(window.WBP_ItemSlotButton_Glider)
    local box = StaticConstructObject(StaticFindObject(VERTICAL), tree, FName(BOX))
    assert(valid(box), "Could not make the ammo section")
    local slot = canvas:AddChildToCanvas(box)
    local at, size, anchors, align = from:GetPosition(), from:GetSize(), from:GetAnchors(), from:GetAlignment()
    -- one step below the Sphere Module: the step between the Glider's section and its own
    local step = size.Y * 1.2
    if glider then
        local g, ga = glider.Slot:GetPosition(), glider.Slot:GetAnchors()
        if ga.Minimum.Y == anchors.Minimum.Y and ga.Maximum.Y == anchors.Maximum.Y
            and glider.Slot:GetAlignment().Y == align.Y and at.Y - g.Y > 0 then step = at.Y - g.Y end
    end
    slot:SetAnchors(anchors)
    slot:SetAlignment(align)
    slot:SetAutoSize(from:GetAutoSize())
    slot:SetSize(size)
    slot:SetPosition({X = at.X, Y = at.Y + step})
    slot:SetZOrder(from:GetZOrder())
    local head, frame = source:GetChildAt(0), source:GetChildAt(1)
    local row = titleRow(window, tree, head)
    local rs = box:AddChildToVerticalBox(row)
    rs:SetPadding(head.Slot.Padding)
    rs:SetHorizontalAlignment(head.Slot.HorizontalAlignment)
    rs:SetVerticalAlignment(head.Slot.VerticalAlignment)
    local holder = StaticConstructObject(StaticFindObject(SIZEBOX), tree, FName(SIZE))
    assert(valid(holder), "Could not make the ammo slot's size box")
    if frame.WidthOverride and frame.WidthOverride > 0 then holder:SetWidthOverride(frame.WidthOverride) end
    if frame.HeightOverride and frame.HeightOverride > 0 then holder:SetHeightOverride(frame.HeightOverride) end
    local hs = box:AddChildToVerticalBox(holder)
    hs:SetPadding(frame.Slot.Padding)
    hs:SetHorizontalAlignment(frame.Slot.HorizontalAlignment)
    hs:SetVerticalAlignment(frame.Slot.VerticalAlignment)
    local utility = StaticFindObject(UTILITY)
    local button = StaticFindObject(WIDGETS):Create(window, modifier:GetClass(), utility:GetLocalPlayerController(window))
    assert(valid(button), "Could not make the ammo slot button")
    -- Drag and drop: the screen's designer turns it on for its own slot buttons, the class default leaves it off; a
    -- drop on a button without it does not finish (PK, 6 Dec 2026: "i have to click again to deposit it").
    button.IsEnableDragDrop = modifier.IsEnableDragDrop == true
    local bs, o = holder:AddChild(button), modifier.Slot
    if valid(o) and bs then
        bs:SetPadding(o.Padding)
        bs:SetHorizontalAlignment(o.HorizontalAlignment)
        bs:SetVerticalAlignment(o.VerticalAlignment)
    end
    return box, button
end

-- The slot buttons of the inventory list: panels walked down, user widgets through their own tree, a slot button
-- (the one with a MyItemSlotWidget) not entered.
local function buttons(node, found, budget, depth)
    if budget.n >= WALK or depth > 24 or not valid(node) then return end
    budget.n = budget.n + 1
    if valid(node.MyItemSlotWidget) then found[#found + 1] = node; return end
    if node:IsA(PANEL) then
        for i = 0, node:GetChildrenCount() - 1 do buttons(node:GetChildAt(i), found, budget, depth + 1) end
    elseif node:IsA(USER) and valid(node.WidgetTree) then
        buttons(node.WidgetTree.RootWidget, found, budget, depth + 1)
    end
end

-- Collapse the grid's button of the ammo slot: the list's child of the wrap box that holds it, so that the grid closes
-- ranks without a hole. Says what it did when that changes.
-- Collapses, in `list`, the button of the slot at `address`: the list's child of the wrap box that holds it, so that
-- the grid closes ranks without a hole. Returns how many were hidden, how many buttons were seen, widgets looked at.
local function collapse(list, address)
    local found, budget, hidden = {}, {n = 0}, 0
    buttons(list, found, budget, 0)
    for _, button in ipairs(found) do
        local target = button.MyItemSlotWidget.targetSlot
        if valid(target) and target:GetAddress() == address then
            local node, boxed = button, false
            for _ = 1, 4 do
                local parent = node:GetParent()
                if not valid(parent) then break end
                if parent:IsA(WRAP) then boxed = true; break end
                node = parent
            end
            if not boxed then node = button end
            if node:GetVisibility() ~= COLLAPSED then node:SetVisibility(COLLAPSED) end
            hidden = hidden + 1
        end
    end
    return hidden, #found, budget.n
end

-- Lists seen in this world, by address: the container update's pass hides the button again in each of them.
local lists = {}

local function hideGrid(entry, slot)
    local list = entry.window.WBP_PalPlayerInventoryScrollList
    local state = "no inventory list"
    if valid(list) then
        -- A list set up before the section existed was not entered by its own Setup; it is from now on, so that a
        -- container update hides its button again.
        local key = list:GetAddress()
        local seen = lists[key]
        if not seen or not still(list, seen.class) then lists[key] = {list = list, class = classOf(list)} end
        local hidden, found, looked = collapse(list, slot:GetAddress())
        state = hidden > 0 and ("hidden (" .. hidden .. " of " .. found .. " list buttons)")
            or ("not in the list yet (" .. found .. " list buttons, " .. looked .. " widgets looked at)")
    end
    if entry.grid ~= state then
        entry.grid = state
        log("Ammo slot: Common slot " .. entry.index .. " in the inventory grid: " .. state)
    end
end

-- Every other screen that lists the player's inventory (a chest, a workbench, a Pal's...) uses the same list widget:
-- the ammo slot is its own slot to the player (PK, 6 Dec 2026: "i shouldnt be seeing the munitions when they are in my
-- slot when i open any chest"), so it is taken out of each of them too.
local function hideList(list)
    if failure or not valid(list) or list:HasAnyFlags(0x10) then return end
    local record = link.current(list)
    local index = record and record.ammoSlot
    if not index then return end
    local slot = commonSlot(list, index)
    if not slot then return end
    local key = list:GetAddress()
    local seen = lists[key]
    -- The same address and class is the same list, whatever handle the call brought: the entry (and what it said) stays.
    if not seen or not still(list, seen.class) then seen = {class = classOf(list)}; lists[key] = seen end
    seen.list = list
    local hidden, found = collapse(list, slot:GetAddress())
    local state = hidden > 0 and "hidden" or ("not in it (" .. found .. " list buttons)")
    if seen.state ~= state then
        seen.state = state
        local outer = list:GetOuter()
        log("Ammo slot: Common slot " .. index .. " in an inventory list of "
            .. (valid(outer) and outer:GetFName():ToString() or "a screen") .. ": " .. state)
    end
end

-- Bind again when the slot object changed. The grid's button is walked for only when the slot is another one or the
-- section is new (`walk`): the list's own Setup hook and its passes hide the button at each opening (hideList), a walk
-- of the whole list at every build was most of the opening's cost.
local function refresh(entry, walk)
    local window = entry.window
    if not valid(window) or not valid(entry.button) then return end
    local slot = commonSlot(window, entry.index)
    if not slot then return end
    local target = entry.button.MyItemSlotWidget.targetSlot
    if not valid(target) or target:GetAddress() ~= slot:GetAddress() then
        entry.button:Setup(slot)
        log("Ammo slot: button bound to Common slot " .. entry.index)
        walk = true
    end
    if walk then hideGrid(entry, slot) end
end

local function describe(slot)
    local ok, text = pcall(function()
        if slot:IsEmpty() then return "empty" end
        return slot:GetItemId().StaticId:ToString() .. " x" .. slot.StackCount
    end)
    return ok and text or "unreadable"
end

local function existing(window)
    local canvas = window.Canvas_EquipmentSlots
    local box = valid(canvas) and child(canvas, BOX)
    local holder = box and child(box, SIZE)
    local button = holder and holder:GetChildAt(0)
    if valid(button) then return box, button end
end

-- Records `entry` for its window and its button; the button of the entry it replaces is forgotten, so that an address
-- the game hands out again can never find an old entry.
local function register(key, entry)
    local old = windows[key]
    if old and old.at and byButton[old.at] == old then byButton[old.at] = nil end
    entry.at = entry.button:GetAddress()
    entry.class = classOf(entry.window)
    windows[key] = entry
    byButton[entry.at] = entry
end

-- Draws the section on this equipment screen when the record says so; the screen's tree decides whether it exists
-- already, so that it is made once whoever asks. Returns the section's slot button, or nil.
local function build(window)
    if failure or not valid(window) or window:HasAnyFlags(0x10) then return end
    local canvas, modifier = window.Canvas_EquipmentSlots, window.WBP_ItemSlotButton_Modifier
    if not valid(canvas) or not valid(modifier) then return end
    local record = link.opening(window)
    local index = record and record.ammoSlot
    if not index then return end
    local box, button = existing(window)
    local key = window:GetAddress()
    local entry, fresh = windows[key], false
    if not box then
        local slot = commonSlot(window, index)
        if not slot then return end
        box, button = make(window, modifier)
        button:Setup(slot)
        entry = {window = window, box = box, button = button, index = index}
        register(key, entry)
        log("Ammo slot: section built under the Sphere Module, button bound to Common slot " .. index
            .. " (" .. describe(slot) .. "), drag and drop " .. (button.IsEnableDragDrop and "on" or "off"))
        fresh = true
    elseif not entry or not valid(entry.window) or entry.button:GetAddress() ~= button:GetAddress() then
        entry = {window = window, box = box, button = button, index = index}
        register(key, entry)
    end
    entry.index = index
    -- A new section hides the button once, for a list set up before it existed (its own Setup found no record then).
    refresh(entry, fresh)
    if fresh and built then built(window) end
    return button
end

function M.build(window) return guarded(build, window) end

-- `fn(window)` is called each time a section is made on a screen (the layout asks, to spread the column over it).
function M.afterBuild(fn) built = fn end

-- The section's slot button on this screen, built or not yet; used by the layout, which spreads the column.
function M.button(window)
    if failure or not valid(window) then return end
    local _, button = existing(window)
    return button
end

-- Whether `button` is the ammo button of a screen we built: the entry found by its address must still own it on its
-- screen (a screen made anew may get a game button at an address we saw before), and it must sit in our size box.
local function ours(button)
    local entry = valid(button) and byButton[button:GetAddress()]
    if not entry or not valid(entry.window) or not valid(entry.button) then return end
    local parent = button:GetParent()
    if not valid(parent) or parent:GetFName():ToString() ~= SIZE then return end
    local _, now = existing(entry.window)
    if valid(now) and now:GetAddress() == button:GetAddress() and entry.button:GetAddress() == button:GetAddress() then
        return entry
    end
end

-- A click on our button: the same call the equipment screen makes for a food slot.
local function choose(entry)
    local window = entry.window
    if not valid(window) or not valid(entry.button) then return end
    local slot = commonSlot(window, entry.index)
    if not slot then return end
    window.Model.InventoryModel:SelectItemSlot(slot:GetSlotId(), 0)
    log("Ammo slot: click on the ammo slot, SelectItemSlot(Common slot " .. entry.index .. ", 0) called")
end

-- Right-click on an ammo stack of the grid (PK, 6 Dec 2026: "when i right click on a piece of armor, it snap to the
-- slot, could the same be done for the ammos?"). A right-click on a grid item asks the game to equip it
-- (WBP_PalItemSlotButtonBase:TryEquipSlot); ammo has no equipment slot, so the game does nothing with it. We then do
-- what the player's hands would do, through the same call as a click: pick the stack up (SelectItemSlot on its slot),
-- put it down on the ammo slot (SelectItemSlot there; the same ammo merges), and when the game hands back what the ammo
-- slot held (other ammo), put that down where the clicked stack was. Nothing is moved by any other call.
local AMMO = 7 -- EPalItemTypeA::Ammo
local function lifted(window)
    local hud = StaticFindObject(UTILITY):GetHUDService(window)
    local model = valid(hud) and hud:GetLiftSlotModel()
    return valid(model) and model:IsLift() == true
end
local function isAmmo(window, slot)
    local data = StaticFindObject(UTILITY):GetItemIDManager(window):GetStaticItemData(slot:GetItemId().StaticId)
    return valid(data) and data.TypeA == AMMO
end
-- The visible equipment screen we built, if any (the grid's right-click happens there).
local function shown()
    for _, entry in pairs(windows) do
        if still(entry.window, entry.class) and valid(entry.button) and entry.window:IsVisible() then return entry end
    end
end
local function snap(button)
    local entry = shown()
    if not entry or not valid(button) or ours(button) then return end
    local widget = button.MyItemSlotWidget
    local from = valid(widget) and widget.targetSlot
    if not valid(from) or from:IsEmpty() then return end
    local window = entry.window
    local target = commonSlot(window, entry.index)
    if not target or target:GetAddress() == from:GetAddress() then return end
    -- only a stack of the player's own Common container (not a chest's, not the key items)
    local index = from.SlotIndex
    local same = type(index) == "number" and commonSlot(window, index)
    if not same or same:GetAddress() ~= from:GetAddress() then return end
    if not isAmmo(window, from) then return end
    if lifted(window) then log("Ammo slot: right-click on ammo while an item is held; left alone") return end
    local what, held = describe(from), describe(target)
    local model = window.Model.InventoryModel
    model:SelectItemSlot(from:GetSlotId(), 0)
    later(0, function() guarded(function()
        if not valid(window) or not valid(from) or not valid(target) then return end
        if not lifted(window) then
            log("Ammo slot: right-click on " .. what .. " in Common slot " .. index .. ": the game did not pick it up; nothing moved")
            return
        end
        model:SelectItemSlot(target:GetSlotId(), 0)
        later(0, function() guarded(function()
            if not valid(window) or not valid(from) then return end
            local back = lifted(window)
            if back then model:SelectItemSlot(from:GetSlotId(), 0) end
            log("Ammo slot: right-click put " .. what .. " from Common slot " .. index .. " into the ammo slot (it held "
                .. held .. (back and "; that went to slot " .. index or "") .. ")"
                .. (back and lifted(window) and "; something is still held" or ""))
        end) end)
    end) end)
end

-- screen: whether an equipment screen exists, so that the game's widget classes are loaded; a function missing before
-- that is only not loaded yet, and is looked for again when a screen opens.
-- only: when given, the classes whose object was just made (their packages are loaded); a function of another class
-- may not be loaded yet, and each try costs a lookup of about 17 ms (JEU.md), here in the frame of a screen opening.
-- The callbacks are made once (a failed RegisterHook leaves the loader a reference to its callback), not at each try.
local specs
local function makeSpecs()
    local list = {}
    local function spec(path, fn) list[#list + 1] = {path = path, fn = fn} end
    spec(CLICKED, function(context)
        local entry = ours(context:get())
        -- At once, not a tick later: a drag from our slot to the grid "clicks" the two buttons in one go (OnDrop of
        -- WBP_PalItemSlotButtonBase), and the pick-up must come before the put-down.
        if entry then guarded(choose, entry) end
    end)
    spec(EQUIP, function(context) -- a right-click on a grid item: the game tried to equip it
        local button = context:get()
        later(0, function() guarded(snap, button) end)
    end)
    -- Drawn in the frame the game fills the screen (PK, 2026-12-10: Palished's parts "load up" where the vanilla
    -- renders instantly): a hook on a Blueprint function runs after its body, so the list's buttons and the screen's
    -- slots are there. The later passes stay, for a list or a slot the game fills after its Setup.
    spec(LIST .. ":Setup", function(context) -- any screen's inventory list is (re)built
        local list = context:get()
        guarded(hideList, list) -- the list's buttons are made inside its own Setup, so they are found here
        later(100, function() guarded(hideList, list) end) -- the one late pass, for what the game fills after
    end)
    spec(INVENTORY .. ":Setup", function(context) -- the screen binds its slots and builds its list at each opening
        local window = context:get()
        inHook = true
        M.build(window) -- guarded: never leaves inHook set
        inHook = false
        later(100, function() M.build(window) end)
        later(600, function() M.build(window) end)
    end)
    local pending = false
    spec(CHANGED, function() -- a container changed: our slot object may be another, the list is made anew
        if pending or (next(windows) == nil and next(lists) == nil) then return end
        pending = true
        later(200, function()
            pending = false
            for address, entry in pairs(windows) do
                if still(entry.window, entry.class) then
                    if entry.window:IsVisible() then guarded(refresh, entry) end
                else
                    if entry.at and byButton[entry.at] == entry then byButton[entry.at] = nil end
                    windows[address] = nil
                end
            end
            for address, seen in pairs(lists) do
                if still(seen.list, seen.class) then
                    if seen.list:IsVisible() then guarded(hideList, seen.list) end
                else lists[address] = nil end
            end
        end)
    end)
    return list
end

local TRIES = 6 -- lookups of one path before it is given up: a path missing after that is not coming
local tries = {}
local function installHooks(screen, only)
    specs = specs or makeSpecs()
    for _, item in ipairs(specs) do
        local path = item.path
        if not hooked[path] and (tries[path] or 0) < TRIES then
            local mine = not only
            if only then
                for _, class in ipairs(only) do mine = mine or path:sub(1, #class + 1) == class .. ":" end
            end
            if mine then
                tries[path] = (tries[path] or 0) + 1
                -- RegisterHook looks the function up itself and refuses one whose package is not loaded yet: one lookup
                -- of the /Game path (about 17 ms, JEU.md), not two.
                if pcall(RegisterHook, path, item.fn) then
                    hooked[path] = true
                    log("Ammo slot: hooked " .. path)
                elseif screen then once("Ammo slot: no function " .. path .. " to hook; that part is off")
                else once("Ammo slot: " .. path .. " is not loaded yet, will look again when the equipment screen opens") end
            end
        end
    end
end

return function(timer, shared)
    later, link = timer, shared
    RegisterLoadMapPreHook(function() windows, byButton, lists = {}, {}, {} end) -- handles of the world being left (JEU.md)
    -- The class exists once its first object does: the hooks go in at the notice, before that object's first Setup.
    NotifyOnNewObject(INVENTORY, function(window)
        pcall(installHooks, true)
        -- The notice can come before the widget tree is built (see equipment_layout.lua).
        later(100, function() guarded(installHooks, true); M.build(window) end)
        later(600, function() M.build(window) end)
    end)
    -- A chest opened before the inventory: its list is made before any equipment screen, so it puts the hooks in too.
    NotifyOnNewObject(LIST, function(list)
        pcall(installHooks, true, {LIST, BUTTON}) -- the list and its slot buttons; the equipment screen's 100 ms later
        -- With the hook in, the list's own Setup (still to come) hides the button and has its late pass; only a list whose
        -- hook could not go in yet is hidden here.
        local covered = hooked[LIST .. ":Setup"]
        later(100, function()
            guarded(installHooks, true, {LIST, BUTTON})
            if not covered then guarded(hideList, list) end
        end)
    end)
    -- A mod loaded in the middle of a game finds the screen that already exists, one second after load (see main.lua).
    later(1000, function()
        local screens = FindAllOf(CLASS) or {}
        guarded(installHooks, #screens > 0)
        for _, window in ipairs(screens) do M.build(window) end
    end)
    log("Loaded: ammo slot (a sixth section under the Sphere Module when the server runs Palatable with it)")
    return M
end
