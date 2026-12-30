-- Resolve AMMO_LAST at bind time because pouches change capacity.
-- Only the button moves. Reloads still use the Common container.
local Palished = require("palished")
local valid, live, child, Visibility = Palished.valid, Palished.live, Palished.child, Palished.Visibility
local copySlot = Palished.copySlot
local log, once = Palished.logger()
local inventory
local CLICKED = "/Game/Pal/Blueprint/UI/Thumbnails/Item/Base/WBP_PalItemSlotButtonBase.WBP_PalItemSlotButtonBase_C:OnClicked_Internal"
local LIST = "/Game/Pal/Blueprint/UI/Inventory/WBP_PalPlayerInventoryScrollList.WBP_PalPlayerInventoryScrollList_C"
local EQUIP = "/Game/Pal/Blueprint/UI/Thumbnails/Item/Base/WBP_PalItemSlotButtonBase.WBP_PalItemSlotButtonBase_C:TryEquipSlot"
local BUTTON = "/Game/Pal/Blueprint/UI/Thumbnails/Item/Base/WBP_PalItemSlotButtonBase.WBP_PalItemSlotButtonBase_C"
local CHANGED = "/Script/Pal.PalPlayerInventoryData:OnUpdateInventoryContainer"
local LOCALIZER = "/Script/Pal.Default__PalMasterDataTablesUtility" -- the game's own reader of its UI words (a /Script object: cheap)
local UI_COMMON = 1 -- EPalLocalizeTextCategory::UICommon, as WBP_PalCraftInfo passes it to GetLocalizedText
local KEY = "COMMON_ITEMTYPE_A_Ammo" -- the game's word for ammo ("Ammo" in English), the item type's own name
local UTILITY = "/Script/Pal.Default__PalUtility"
local WIDGETS = "/Script/UMG.Default__WidgetBlueprintLibrary"
local VERTICAL, HORIZONTAL, SIZEBOX = "/Script/UMG.VerticalBox", "/Script/UMG.HorizontalBox", "/Script/UMG.SizeBox"
local IMAGE, SPACER = "/Script/UMG.Image", "/Script/UMG.Spacer"
local PANEL, USER, WRAP, CANVAS = "/Script/UMG.PanelWidget", "/Script/UMG.UserWidget", "/Script/UMG.WrapBox", "/Script/UMG.CanvasPanelSlot"
local BOX, ROW, SIZE = "VerticalBox_PalishedAmmo", "HorizontalBox_PalishedAmmo", "SizeBox_PalishedAmmo"
local WALK = 3000 -- widgets looked at, at most, in one walk of the inventory list

local M = {}
local later, link
local windows, byButton = {}, {} -- the screens we built: window address -> entry, button address -> entry
local hooks, failure = Palished.hooks(), nil
local caption -- the title's text, given once by the game

local classOf, still = Palished.classOf, Palished.hasClass
-- Find the parent section positioned by the equipment canvas.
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

local function named(index, slot)
    if index ~= Palished.AMMO_LAST then return tostring(index) end
    local ok, at = pcall(function() return slot.SlotIndex end)
    return ok and type(at) == "number" and ("last (" .. at .. ")") or "last"
end

-- Resolve the index only after the Common container replicates.
local AMMO = 7 -- EPalItemTypeA::Ammo
local function commonSlot(window, index)
    local utility = StaticFindObject(UTILITY)
    local inventory = utility:GetLocalInventoryData(window)
    if not valid(inventory) then return end
    local common = utility:GetItemContainerManager(window):GetContainer(inventory.MyInventoryInfo.CommonContainerId)
    if not valid(common) then return end
    local size = common:Num()
    local at = index == Palished.AMMO_LAST and size - 1 or index
    if at < 0 or at >= size then
        once("Ammo slot: the Common container has " .. size .. " slots, none at index " .. named(index) .. "; nothing drawn")
        return
    end
    local slot = common:Get(at)
    if valid(slot) then
        -- Wait for the local ammo filter. The server advertises AMMO_LAST before it arrives.
        if index == Palished.AMMO_LAST then
            local types = slot.Permission.PermissionTypeA
            if #types ~= 1 or types[1] ~= AMMO then return end
        end
        return slot
    end
end

-- Retry missing translations on the next screen.
local function title(window)
    if caption then return caption end
    local ok, word, given = pcall(function()
        local w = StaticFindObject(LOCALIZER):GetLocalizedText(window, UI_COMMON, FName(KEY))
        return w, w:ToString()
    end)
    if ok and type(given) == "string" and given ~= "" then
        caption = word
        log("Ammo slot: title from the game's GetLocalizedText " .. KEY .. " = '" .. given .. "'")
        return caption
    end
    once("Ammo slot: title 'Ammo', the game gave no word for " .. KEY .. " (" .. (ok and "empty" or tostring(word)) .. ")")
    return FText("Ammo")
end

-- Reuse the Sphere Module title style.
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
        copySlot(o, s, true)
        copy:SetVisibility(c:GetVisibility())
    end
    return row
end

-- Place the ammo section one row below the Sphere Module.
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
    slot:SetLayout(from:GetLayout()) -- anchors, alignment and size, then the step
    slot:SetAutoSize(from:GetAutoSize())
    slot:SetPosition({X = at.X, Y = at.Y + step})
    slot:SetZOrder(from:GetZOrder())
    local head, frame = source:GetChildAt(0), source:GetChildAt(1)
    local row = titleRow(window, tree, head)
    local rs = box:AddChildToVerticalBox(row)
    copySlot(head.Slot, rs)
    local holder = StaticConstructObject(StaticFindObject(SIZEBOX), tree, FName(SIZE))
    assert(valid(holder), "Could not make the ammo slot's size box")
    if frame.WidthOverride and frame.WidthOverride > 0 then holder:SetWidthOverride(frame.WidthOverride) end
    if frame.HeightOverride and frame.HeightOverride > 0 then holder:SetHeightOverride(frame.HeightOverride) end
    local hs = box:AddChildToVerticalBox(holder)
    copySlot(frame.Slot, hs)
    local utility = StaticFindObject(UTILITY)
    local button = StaticFindObject(WIDGETS):Create(window, modifier:GetClass(), utility:GetLocalPlayerController(window))
    assert(valid(button), "Could not make the ammo slot button")
    -- Enable drops or the player must click twice.
    button.IsEnableDragDrop = modifier.IsEnableDragDrop == true
    local bs, o = holder:AddChild(button), modifier.Slot
    if valid(o) and bs then copySlot(o, bs) end
    return box, button
end

-- Stop at slot buttons, including those nested inside user widgets.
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

-- Collapse the wrap-box child so the remaining slots close the gap.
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
            if node:GetVisibility() ~= Visibility.Collapsed then node:SetVisibility(Visibility.Collapsed) end
            hidden = hidden + 1
        end
    end
    return hidden, #found, budget.n
end

-- Container updates can recreate the button in any open list.
local lists = {}

local function hideGrid(entry, slot)
    local list = entry.window.WBP_PalPlayerInventoryScrollList
    local state = "no inventory list"
    if valid(list) then
        -- Setup can run before the ammo section exists.
        local key = list:GetAddress()
        local seen = lists[key]
        if not seen or not still(list, seen.class) then lists[key] = {list = list, class = classOf(list)} end
        local hidden, found, looked = collapse(list, slot:GetAddress())
        state = hidden > 0 and ("hidden (" .. hidden .. " of " .. found .. " list buttons)")
            or ("not in the list yet (" .. found .. " list buttons, " .. looked .. " widgets looked at)")
    end
    if entry.grid ~= state then
        entry.grid = state
        log("Ammo slot: Common slot " .. named(entry.index, slot) .. " in the inventory grid: " .. state)
    end
end

-- Chests and workbenches share this list. Hide the duplicate ammo button there too.
local function hideList(list)
    if failure or not live(list) then return end
    local record = link.current(list)
    local index = record and record.ammoSlot
    if not index then return end
    local slot = commonSlot(list, index)
    if not slot then return end
    local key = list:GetAddress()
    local seen = lists[key]
    if not seen or not still(list, seen.class) then seen = {class = classOf(list)}; lists[key] = seen end
    seen.list = list
    local hidden, found = collapse(list, slot:GetAddress())
    local state = hidden > 0 and "hidden" or ("not in it (" .. found .. " list buttons)")
    if seen.state ~= state then
        seen.state = state
        local outer = list:GetOuter()
        log("Ammo slot: Common slot " .. named(index, slot) .. " in an inventory list of "
            .. (valid(outer) and outer:GetFName():ToString() or "a screen") .. ": " .. state)
    end
end

-- Walking the grid is expensive. Repeat it only for a new section or a changed slot.
local function refresh(entry, walk)
    local window = entry.window
    if not valid(window) or not valid(entry.button) then return end
    local slot = commonSlot(window, entry.index)
    if not slot then return end
    local target = entry.button.MyItemSlotWidget.targetSlot
    if not valid(target) or target:GetAddress() ~= slot:GetAddress() then
        entry.button:Setup(slot)
        log("Ammo slot: button bound to Common slot " .. named(entry.index, slot))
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

-- Remove the old button mapping before its address can be reused.
local function register(key, entry)
    local old = windows[key]
    if old and old.at and byButton[old.at] == old then byButton[old.at] = nil end
    entry.at = entry.button:GetAddress()
    entry.class = classOf(entry.window)
    windows[key] = entry
    byButton[entry.at] = entry
end

-- Check the live tree before creating another section.
local function build(window)
    if failure or not live(window) then return end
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
        log("Ammo slot: section built under the Sphere Module, button bound to Common slot " .. named(index, slot)
            .. " (" .. describe(slot) .. "), drag and drop " .. (button.IsEnableDragDrop and "on" or "off"))
        fresh = true
    elseif not entry or not valid(entry.window) or entry.button:GetAddress() ~= button:GetAddress() then
        entry = {window = window, box = box, button = button, index = index}
        register(key, entry)
    end
    entry.index = index
    -- Handle a grid built before the server record arrived.
    refresh(entry, fresh)
    return button
end

function M.build(window, pass)
    local button = guarded(build, window)
    if pass then pass.ammo = button end
    return button
end

function M.button(window)
    if failure or not valid(window) then return end
    local _, button = existing(window)
    return button
end

-- A recycled button address can belong to another screen.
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
    log("Ammo slot: click on the ammo slot, SelectItemSlot(Common slot " .. named(entry.index, slot) .. ", 0) called")
end

-- TryEquipSlot skips ammo. Replay the native merge or swap, returning displaced ammo.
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
local function inventoryModel(window)
    local panel = window.Model
    return valid(panel) and panel.InventoryModel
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
    local model = inventoryModel(window)
    if not valid(model) then return end
    -- Resolve both slots again before delayed clicks. Rebuilds can leave stale handles valid.
    local key, modelKey = window:GetAddress(), model:GetAddress()
    local fromKey, targetKey = from:GetAddress(), target:GetAddress()
    local function current()
        if windows[key] ~= entry or not still(window, entry.class) or not window:IsVisible() then return end
        local active = inventoryModel(window)
        if not valid(active) or active:GetAddress() ~= modelKey then return end
        local source, destination = commonSlot(window, index), commonSlot(window, entry.index)
        if not source or source:GetAddress() ~= fromKey or not destination or destination:GetAddress() ~= targetKey then return end
        return active, source, destination
    end
    model:SelectItemSlot(from:GetSlotId(), 0)
    later(0, function() guarded(function()
        local active, _, destination = current()
        if not active then return end
        if not lifted(window) then
            log("Ammo slot: right-click on " .. what .. " in Common slot " .. index .. ": the game did not pick it up; nothing moved")
            return
        end
        active:SelectItemSlot(destination:GetSlotId(), 0)
        later(0, function() guarded(function()
            local inventory, source = current()
            if not inventory then return end
            local back = lifted(window)
            if back then inventory:SelectItemSlot(source:GetSlotId(), 0) end
            log("Ammo slot: right-click put " .. what .. " from Common slot " .. index .. " into the ammo slot (it held "
                .. held .. (back and "; that went to slot " .. index or "") .. ")"
                .. (back and lifted(window) and "; something is still held" or ""))
        end) end)
    end) end)
end

-- Retry only the announced class. UE4SS retains callbacks even after a failed bind.
local specs
local pending = false
local function makeSpecs()
    local list = {}
    local function spec(path, fn) list[#list + 1] = {path = path, fn = fn} end
    spec(CLICKED, function(context)
        local entry = ours(context:get())
        -- OnDrop sends both clicks synchronously. Pick up the stack before the second click.
        if entry then guarded(choose, entry) end
    end)
    spec(EQUIP, function(context) -- a right-click on a grid item: the game tried to equip it
        local button = context:get()
        later(0, function() guarded(snap, button) end)
    end)
    -- Retry late slots after Setup.
    spec(LIST .. ":Setup", function(context) -- any screen's inventory list is (re)built
        local list = context:get()
        guarded(hideList, list) -- the list's buttons are made inside its own Setup, so they are found here
        later(100, function() guarded(hideList, list) end) -- the one late pass, for what the game fills after
    end)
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

local function installHooks(screen, only)
    specs = specs or makeSpecs()
    for _, item in ipairs(specs) do
        local path = item.path
        if not hooks[path] then
            local mine = not only
            if only then
                for _, class in ipairs(only) do mine = mine or path:sub(1, #class + 1) == class .. ":" end
            end
            if mine then
                if hooks.bind(path, item.fn) then
                    log("Ammo slot: hooked " .. path)
                elseif screen then once("Ammo slot: no function " .. path .. " to hook; that part is off")
                else once("Ammo slot: " .. path .. " is not loaded yet, will look again when the equipment screen opens") end
            end
        end
    end
end

return function(timer, shared, lifecycle)
    inventory = lifecycle or require("inventory")(timer)
    later, link = inventory.later, shared
    inventory.subscribe({
        name = "ammo slot",
        forget = function()
            windows, byButton, lists = {}, {}, {}
            pending = false -- a canceled container refresh cannot clear this itself
        end,
        notice = function() pcall(installHooks, true) end,
        Construct = M.build, Setup = M.build,
        pass100 = function(window, pass) guarded(installHooks, true); M.build(window, pass) end,
        pass600 = M.build,
        initial = function(screens) guarded(installHooks, #screens > 0) end,
        scan = M.build,
    })
    -- A chest can create the first inventory list.
    NotifyOnNewObject(LIST, function(list)
        pcall(installHooks, true, {LIST, BUTTON}) -- the list and its slot buttons; the equipment screen's 100 ms later
        -- Leave the first pass to Setup when its hook is ready.
        local covered = hooks[LIST .. ":Setup"]
        later(100, function()
            guarded(installHooks, true, {LIST, BUTTON})
            if not covered then guarded(hideList, list) end
        end)
    end)
    if not lifecycle then inventory.start() end
    log("Loaded: ammo slot (a sixth section under the Sphere Module when the server runs the ammo slot: Palished or Palatable there)")
    return M
end
