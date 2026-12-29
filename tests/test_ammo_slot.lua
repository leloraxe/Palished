-- Behavioral harness: ammo_slot.lua on a fake engine. The equipment screen's tree is the one of the game's
-- (Canvas_EquipmentSlots, sections of a vertical box with a title row and a size box holding a slot button), the
-- inventory list a scroll list of user widgets down to a wrap box of slot buttons. The record comes from a fake link.
local root = arg[1] or "./"
package.path = root .. "Scripts/?.lua;" .. package.path
local realprint = print
local checks = 0
local function check(c, what) checks = checks + 1; assert(c, what) end

local logs, jobs, now = {}, {}, 0
function print(s) assert(s:find("^%[Palished%] ") and s:sub(-1) == "\n", "log tag: " .. s); logs[#logs + 1] = (s:gsub("^%[Palished%] ", ""):gsub("\n$", "")) end
local function logged(text) local n = 0 for _, l in ipairs(logs) do if l:find(text, 1, true) then n = n + 1 end end return n end

-- ---------------------------------------------------------------- the widgets
local nextAddress = 0x1000
local PATHS = { -- what IsA answers, by kind
    VerticalBox = {"/Script/UMG.VerticalBox", "/Script/UMG.PanelWidget"},
    HorizontalBox = {"/Script/UMG.HorizontalBox", "/Script/UMG.PanelWidget"},
    SizeBox = {"/Script/UMG.SizeBox", "/Script/UMG.PanelWidget"},
    Canvas = {"/Script/UMG.CanvasPanel", "/Script/UMG.PanelWidget"},
    Wrap = {"/Script/UMG.WrapBox", "/Script/UMG.PanelWidget"},
    Overlay = {"/Script/UMG.Overlay", "/Script/UMG.PanelWidget"},
    Image = {"/Script/UMG.Image"}, Spacer = {"/Script/UMG.Spacer"}, Text = {"/Script/UMG.TextBlock"},
    Button = {"/Script/UMG.UserWidget"}, Block = {"/Script/UMG.UserWidget"},
    CanvasSlot = {"/Script/UMG.CanvasPanelSlot"}, BoxSlot = {"/Script/UMG.VerticalBoxSlot"},
}
local function copy(t) local c = {} for k, v in pairs(t) do c[k] = type(v) == "table" and copy(v) or v end return c end
local Methods = {}
local Widget = {__index = function(t, k) return Methods[k] end}
local function new(kind, name, props)
    nextAddress = nextAddress + 16
    local o = setmetatable({kind = kind, name = name, alive = true, address = nextAddress, vis = 0, writes = {}}, Widget)
    for k, v in pairs(props or {}) do o[k] = v end
    return o
end
function Methods.IsValid(o) return o.alive end
function Methods.GetAddress(o) return o.address end
function Methods.GetFName(o) local n = o.name return {ToString = function() return n end} end
function Methods.GetParent(o) return o.parent end
function Methods.IsA(o, path) for _, p in ipairs(PATHS[o.kind] or {}) do if p == path then return true end end return false end
function Methods.HasAnyFlags(o, mask) assert(math.type(mask) == "integer"); return (o.flags or 0) & mask ~= 0 end
function Methods.GetVisibility(o) return o.vis end
function Methods.SetVisibility(o, v) o.vis = v; o.writes[#o.writes + 1] = "SetVisibility" end
function Methods.IsVisible(o) return o.vis ~= 1 and o.vis ~= 2 end
local classes = {} -- one class object per kind, at its own address
function Methods.GetClass(o)
    local c = classes[o.kind]
    if not c then
        nextAddress = nextAddress + 16
        c = {kind = o.kind, address = nextAddress, IsValid = function() return true end, GetAddress = function(self) return self.address end}
        classes[o.kind] = c
    end
    return c
end
-- The game destroyed `o` and gave its memory to another object: the handle is the same and IsValid says yes again
-- (JEU.md), but it is an object of another class that answers only what `has` holds. Every other name asked of it is
-- kept in o.asked: a call on such an object is what failed in PK's game on 9 Dec 2026.
local function reuse(o, has)
    local address = o.address
    for k in pairs(o) do o[k] = nil end
    o.kind, o.address, o.alive, o.asked = "Reused", address, true, {}
    setmetatable(o, {__index = function(t, k)
        if k == "IsValid" or k == "GetAddress" or k == "GetClass" then return Methods[k] end
        t.asked[#t.asked + 1] = k
        return has[k]
    end})
end
function Methods.GetChildrenCount(o) return #(o.children or {}) end
function Methods.GetChildAt(o, i) return (o.children or {})[i + 1] end
function Methods.SetBrush(o, b) o.Brush = b end
function Methods.SetColorAndOpacity(o, c) o.ColorAndOpacity = c end
function Methods.SetFont(o, f) o.Font = f end
function Methods.SetText(o, t) o.text = t end
function Methods.SetSize(o, s) o.Size = s end
function Methods.SetWidthOverride(o, n) o.WidthOverride = n end
function Methods.SetHeightOverride(o, n) o.HeightOverride = n end
-- slots
local function slotOf(parent, child)
    local s = setmetatable({kind = parent.kind == "Canvas" and "CanvasSlot" or "BoxSlot", alive = true, address = 0, Parent = parent,
        Padding = {Left = 0, Top = 0, Right = 0, Bottom = 0}, HorizontalAlignment = 0, VerticalAlignment = 0, Size = {SizeRule = 0, Value = 1},
        pos = {X = 0, Y = 0}, size = {X = 100, Y = 100}, anchors = {Minimum = {X = 0, Y = 0}, Maximum = {X = 0, Y = 0}},
        align = {X = 0, Y = 0}, z = 0, auto = false, writes = {}}, Widget)
    child.Slot = s
    return s
end
for _, f in ipairs({"Padding", "HorizontalAlignment", "VerticalAlignment", "Size"}) do
    Methods["Set" .. f] = Methods["Set" .. f] or function(s, v) s[f] = v end
end
function Methods.SetPadding(s, v) s.Padding = copy(v) end
function Methods.SetHorizontalAlignment(s, v) s.HorizontalAlignment = v end
function Methods.SetVerticalAlignment(s, v) s.VerticalAlignment = v end
function Methods.GetPosition(s) return copy(s.pos) end
function Methods.GetSize(s) return copy(s.size) end
function Methods.GetAnchors(s) return copy(s.anchors) end
function Methods.GetAlignment(s) return copy(s.align) end
-- FAnchorData as the engine's GetLayout/SetLayout carry it: offsets (position, then size), anchors and alignment
function Methods.GetLayout(s)
    return {Offsets = {Left = s.pos.X, Top = s.pos.Y, Right = s.size.X, Bottom = s.size.Y}, Anchors = copy(s.anchors), Alignment = copy(s.align)}
end
function Methods.SetLayout(s, l)
    assert(l.Offsets and l.Anchors and l.Alignment, "a whole layout")
    s.pos, s.size = {X = l.Offsets.Left, Y = l.Offsets.Top}, {X = l.Offsets.Right, Y = l.Offsets.Bottom}
    s.anchors, s.align = copy(l.Anchors), copy(l.Alignment)
end
function Methods.GetAutoSize(s) return s.auto end
function Methods.GetZOrder(s) return s.z end
function Methods.SetPosition(s, v) s.pos = copy(v) end
function Methods.SetAnchors(s, v) s.anchors = copy(v) end
function Methods.SetAlignment(s, v) s.align = copy(v) end
function Methods.SetAutoSize(s, v) s.auto = v end
function Methods.SetZOrder(s, v) s.z = v end
-- slot objects have their own SetSize; widgets (the spacer) keep a Size
Widget.__index = function(t, k)
    if t.kind == "CanvasSlot" or t.kind == "BoxSlot" then
        if k == "SetSize" then return function(s, v) s.size = copy(v); s.Size = copy(v) end end
    end
    return Methods[k]
end
local function adder(name)
    return function(panel, child)
        assert(child.parent == nil, "widget added twice")
        panel.children = panel.children or {}
        panel.children[#panel.children + 1] = child
        child.parent = panel
        return slotOf(panel, child)
    end
end
Methods.AddChildToCanvas = adder(); Methods.AddChildToVerticalBox = adder(); Methods.AddChildToHorizontalBox = adder()
Methods.AddChild = adder()

-- ---------------------------------------------------------------- the game's data
local function item(slot) return slot end
local function makeSlot(index, kind)
    nextAddress = nextAddress + 16
    local s = {Permission = {PermissionTypeA = {}}, index = index, SlotIndex = index, address = nextAddress, alive = true, id = kind .. index, StackCount = 0}
    function s:IsValid() return self.alive end
    function s:GetAddress() return self.address end
    function s:IsEmpty() return not self.item end
    function s:GetItemId() return {StaticId = {ToString = function() return self.item end}} end
    function s:GetSlotId() return {Container = kind, SlotIndex = index} end
    return s
end
local common, essential
local function container(kind, n)
    local c = {slots = {}, alive = true}
    for i = 0, n - 1 do c.slots[i] = makeSlot(i, kind) end
    function c:IsValid() return self.alive end
    function c:Num() return n end
    function c:Get(i) return self.slots[i] end
    return c
end
local utility = {}
utility.reads = 0 -- one per read of the Common container: a refresh or a build makes one
function utility:GetLocalInventoryData(w) assert(w:IsValid()); utility.reads = utility.reads + 1; return {IsValid = function() return true end, MyInventoryInfo = {CommonContainerId = "common"}} end
function utility:GetItemContainerManager() return {GetContainer = function(_, id) return id == "common" and common or nil end} end
function utility:GetLocalPlayerController() return {IsValid = function() return true end} end
local AMMOS = {Arrow = true, PistolBullet = true}
function utility:GetItemIDManager() return {GetStaticItemData = function(_, id)
    local name = id:ToString()
    return {IsValid = function() return true end, TypeA = AMMOS[name] and 7 or 1}
end} end
local lift = {held = nil, swapHands = true} -- what the cursor holds: {item, count}
function utility:GetHUDService() return {IsValid = function() return true end, GetLiftSlotModel = function()
    return {IsValid = function() return true end, IsLift = function() return lift.held ~= nil end}
end} end

local function commonButton(slot) -- a slot button as the list makes them, bound to its slot
    local b = new("Button", "WBP_PalInGameMenuItemSlotButton_C_" .. slot.id, {MyItemSlotWidget = {IsValid = function() return true end, targetSlot = slot}})
    function b:Setup(s) self.setups = (self.setups or 0) + 1; self.MyItemSlotWidget = {IsValid = function() return true end, targetSlot = s} end
    return b
end

-- one equipment screen. o.nocontent: a window without the Modifier button.
local function screen(o)
    o = o or {}
    local w = new("Window", "WBP_InventoryEquipment_C_" .. (o.id or 0), {flags = o.flags or 0})
    w.WidgetTree = new("Tree", "tree")
    w.Canvas_EquipmentSlots = new("Canvas", "Canvas_EquipmentSlots")
    w.Canvas_EquipmentSlots.Slot = setmetatable({kind = "CanvasSlot", alive = true, address = 0}, Widget)
    local function sectionOf(name, titleName, top)
        local box = new("VerticalBox", "VerticalBox_" .. name)
        local s = w.Canvas_EquipmentSlots:AddChildToCanvas(box)
        s.pos, s.size, s.anchors, s.align, s.z = {X = 464, Y = top}, {X = 88, Y = 109}, {Minimum = {X = 0, Y = 0}, Maximum = {X = 0, Y = 0}}, {X = 0, Y = 0}, 3
        local head = new("HorizontalBox", "HorizontalBox_" .. name)
        local hs = box:AddChildToVerticalBox(head); hs.Padding = {Left = 2, Top = 1, Right = 0, Bottom = 4}; hs.HorizontalAlignment = 1; hs.VerticalAlignment = 2
        local img = new("Image", "NameHead_" .. name, {Brush = "brush " .. name, ColorAndOpacity = {R = 1, G = 1, B = 1, A = 1}})
        local is = head:AddChildToHorizontalBox(img); is.Padding = {Left = 0, Top = 0, Right = 6, Bottom = 0}
        local text = new("Text", titleName, {Font = "font 18", ColorAndOpacity = {R = 0.9, G = 0.9, B = 0.9, A = 1}})
        local ts = head:AddChildToHorizontalBox(text); ts.Padding = {Left = 1, Top = 2, Right = 3, Bottom = 4}; ts.VerticalAlignment = 2
        local sp = new("Spacer", "Spacer_" .. name, {Size = {X = 20, Y = 1}})
        local ss = head:AddChildToHorizontalBox(sp); ss.Size = {SizeRule = 1, Value = 1}
        local frame = new("SizeBox", "SizeBox_" .. name, {WidthOverride = 88, HeightOverride = 109})
        local fs = box:AddChildToVerticalBox(frame); fs.Padding = {Left = 5, Top = 0, Right = 0, Bottom = 0}; fs.HorizontalAlignment = 1
        local button = new("Button", "WBP_ItemSlotButton_" .. name, {})
        local bs = frame:AddChild(button); bs.Padding = {Left = 1, Top = 1, Right = 1, Bottom = 1}
        return box, button
    end
    local _, glider = sectionOf("Glider", "Text_Glider", 400)
    w.WBP_ItemSlotButton_Glider = glider
    if not o.nomodifier then
        local _, modifier = sectionOf("Modifier", "Text_Glider_1", 536)
        modifier.IsEnableDragDrop = true -- set in the screen's designer
        w.WBP_ItemSlotButton_Modifier = modifier
        w.modifierButton = modifier
    end
    -- the inventory list: scroll list -> overlay -> block -> content -> wrap box -> buttons, and a second block (Essential)
    local list = new("Block", "WBP_PalPlayerInventoryScrollList")
    -- A walk of the list asks the list itself once whether it is a slot button (MyItemSlotWidget): that is counted.
    w.walks = 0
    setmetatable(list, {__index = function(t, k)
        if k == "MyItemSlotWidget" then w.walks = w.walks + 1 end
        return Widget.__index(t, k)
    end})
    list.WidgetTree = new("Tree", "tree list")
    local overlay = new("Overlay", "Overlay_list"); list.WidgetTree.RootWidget = overlay
    local block = new("Block", "WBP_PalItemListBlock_C_0"); overlay:AddChild(block)
    block.WidgetTree = new("Tree", "tree block")
    local content = new("Block", "WBP_InventoryListContent"); block.WidgetTree.RootWidget = content
    content.WidgetTree = new("Tree", "tree content")
    local wrap = new("Wrap", "WrapBox_92"); content.WidgetTree.RootWidget = wrap
    w.gridButtons = {}
    for i = 0, common:Num() - 1 do
        local b = commonButton(common.slots[i]); wrap:AddChild(b); w.gridButtons[i] = b
    end
    local block2 = new("Block", "WBP_PalItemListBlock_C_1"); overlay:AddChild(block2)
    block2.WidgetTree = new("Tree", "tree block2")
    local wrap2 = new("Wrap", "WrapBox_92"); block2.WidgetTree.RootWidget = wrap2
    w.essentialButton = commonButton(essential.slots[0]); wrap2:AddChild(w.essentialButton)
    function list:GetOuter() return w end
    w.WBP_PalPlayerInventoryScrollList = list
    w.wrap = wrap
    w.selected = {}
    w.Model = new("ScreenModel", nil, {InventoryModel = new("InventoryModel")})
    function w.Model.InventoryModel:SelectItemSlot(id, press)
        w.selected[#w.selected + 1] = {id = id, press = press}
        if not lift.model then return end
        local s = (id.Container == "common" and common or essential).slots[id.SlotIndex]
        if not lift.held then
            if s.item then lift.held = {s.item, s.StackCount}; s.item, s.StackCount = nil, 0 end
        elseif not s.item then s.item, s.StackCount = lift.held[1], lift.held[2]; lift.held = nil
        elseif s.item == lift.held[1] then s.StackCount = s.StackCount + lift.held[2]; lift.held = nil
        else
            local old = {s.item, s.StackCount}
            s.item, s.StackCount = lift.held[1], lift.held[2]
            lift.held = lift.swapHands and old or nil
        end
    end
    return w
end

-- ---------------------------------------------------------------- the loader
local INVENTORY = "/Game/Pal/Blueprint/UI/UserInterface/MainMenu/InventoryEquipment/WBP_InventoryEquipment.WBP_InventoryEquipment_C"
local CLICKED = "/Game/Pal/Blueprint/UI/Thumbnails/Item/Base/WBP_PalItemSlotButtonBase.WBP_PalItemSlotButtonBase_C:OnClicked_Internal"
local CHANGED = "/Script/Pal.PalPlayerInventoryData:OnUpdateInventoryContainer"
local EQUIP = "/Game/Pal/Blueprint/UI/Thumbnails/Item/Base/WBP_PalItemSlotButtonBase.WBP_PalItemSlotButtonBase_C:TryEquipSlot"
local LIST = "/Game/Pal/Blueprint/UI/Inventory/WBP_PalPlayerInventoryScrollList.WBP_PalPlayerInventoryScrollList_C"
local fatal = {}
local notifyList
local notify, hooks, loadMap, windows, texts, missing = nil, {}, nil, {}, nil, {}
local registers = {}
local nativeCalls, tableLooks = 0, 0
local advance
local function load(o)
    o = o or {}
    logs, jobs, now, hooks, windows, registers = {}, {}, 0, {}, o.windows or {}, {}
    nativeCalls, tableLooks = 0, 0
    common, essential = container("common", o.size or 42), container("essential", 10)
    texts = o.texts == nil and {COMMON_ITEMTYPE_A_Ammo = "Munitions"} or o.texts
    missing = o.missing or {}
    function StaticFindObject(path)
        if path == "/Script/Pal.Default__PalUtility" then return utility end
        if path == "/Script/UMG.Default__WidgetBlueprintLibrary" then
            return {Create = function(_, window, class, pc)
                assert(window:IsValid() and pc:IsValid()); local b = commonButton(makeSlot(-1, "blank")); b.kind = class.kind; b.name = "created button"
                b.MyItemSlotWidget = {IsValid = function() return true end}; return b end}
        end
        local kinds = {["/Script/UMG.VerticalBox"] = "VerticalBox", ["/Script/UMG.HorizontalBox"] = "HorizontalBox", ["/Script/UMG.SizeBox"] = "SizeBox",
            ["/Script/UMG.Image"] = "Image", ["/Script/UMG.Spacer"] = "Spacer"}
        if kinds[path] then return {kind = kinds[path], IsValid = function() return true end} end
        if path == "/Script/Pal.Default__PalMasterDataTablesUtility" then
            -- the game's native reader: o.native "absent" / "fails" / "empty", else it answers from the texts
            if o.native == "absent" then return nil end
            return {IsValid = function() return true end, GetLocalizedText = function(_, window, category, name)
                nativeCalls = nativeCalls + 1
                assert(window and window.IsValid and window:IsValid(), "a world context")
                assert(category == 1, "UICommon")
                assert(type(name) == "table" and name.s, "an FName (the native takes one)")
                if o.native == "fails" then error("no such function") end
                local word = o.native ~= "empty" and texts[name.s] or ""
                return {text = word, ToString = function() return word end}
            end}
        end
        if path:find("DT_UI_Common_Text_Common", 1, true) then
            tableLooks = tableLooks + 1
            if missing.table or (o.lateTable and not o.loaded) then return nil end
            return {IsValid = function() return true end, FindRow = function(_, name)
                -- the loader reads a Lua string here; anything else crashed PK's game (no Lua error to catch)
                if type(name) ~= "string" then fatal[#fatal + 1] = "FindRow given a " .. type(name); return nil end
                local word = texts[name]
                if not word then return nil end
                return {TextData = {ToString = function() return word end, word = word}}
            end}
        end
        if hooks.known == nil then hooks.known = {} end
        if path == CLICKED or path == CHANGED or path == EQUIP or path == LIST .. ":Setup" or path == INVENTORY .. ":Setup" then
            error("the hook path is not looked up by the script: RegisterHook does it (17 ms): " .. path, 2)
        end
    end
    function LoadAsset(path)
        assert(not o.inHook, "nothing loaded inside the game's call: " .. path)
        if o.lateTable and path:find("DT_UI_Common_Text_Common", 1, true) then o.loaded = true; return StaticFindObject(path) end
        return nil
    end
    function StaticConstructObject(class, outer, name)
        assert(outer:IsValid() and name.s, "outer and name")
        local o2 = new(class.kind, name.s, {})
        if class.kind == "Image" then o2.Brush = nil end
        return o2
    end
    function FName(s) return {s = s, ToString = function() return s end} end
    function FText(s) return {text = s, ToString = function() return s end} end
    function NotifyOnNewObject(path, fn)
        if path == LIST then notifyList = fn return end
        assert(path == INVENTORY); notify = fn
    end
    function RegisterHook(path, fn)
        registers[path] = (registers[path] or 0) + 1
        -- the loader refuses a function whose package is not loaded (no UFunction with the specified name)
        if missing[path] then error("no UFunction " .. path) end
        hooks[path] = fn
    end
    function RegisterLoadMapPreHook(fn) loadMap = fn end
    function FindAllOf(class) assert(class == "WBP_InventoryEquipment_C"); return #windows > 0 and {table.unpack(windows)} or nil end
    local function later(ms, fn) assert(math.type(ms) == "integer" and type(fn) == "function"); jobs[#jobs + 1] = {at = now + ms, fn = fn, seq = #jobs} end
    advance = function(ms)
        local target = now + ms
        while true do
            table.sort(jobs, function(a, b) return a.at < b.at or (a.at == b.at and a.seq < b.seq) end)
            if not jobs[1] or jobs[1].at > target then break end
            local j = table.remove(jobs, 1); now = j.at; j.fn()
        end
        now = target
    end
    package.loaded.ammo_slot = nil
    local link = {record = o.record == nil and {version = {0, 2, 0}, ammoSlot = 0} or o.record or nil, opened = 0}
    function link.opening(w) assert(w:IsValid()); link.opened = link.opened + 1; return link.record end
    function link.current(w) assert(w:IsValid()); return link.record end
    local M = dofile(root .. "Scripts/ammo_slot.lua")(later, link)
    return M, link
end
local function boxesIn(w)
    local n = 0
    for _, c in ipairs(w.Canvas_EquipmentSlots.children) do if c.name == "VerticalBox_PalishedAmmo" then n = n + 1 end end
    return n
end
local function ammoBox(w) for _, c in ipairs(w.Canvas_EquipmentSlots.children) do if c.name == "VerticalBox_PalishedAmmo" then return c end end end
local function open(M, w) windows[#windows + 1] = w; notify(w); advance(100) end

-- 1. a record with the ammo slot: the section is drawn under the Sphere Module, the button bound to Common slot 0
do
    local M = load()
    check(logged("Loaded: ammo slot") == 1, "load line")
    local w = screen(); common.slots[0].item = "Bullet_Rifle"; common.slots[0].StackCount = 120
    open(M, w)
    check(boxesIn(w) == 1, "one section")
    local box = ammoBox(w)
    local s = box.Slot
    -- one step below the Sphere Module, the step between the Glider's section and the Sphere Module's (136)
    check(s.pos.X == 464 and s.pos.Y == 536 + 136 and s.size.X == 88 and s.size.Y == 109 and s.z == 3, "placed one step under the Sphere Module")
    check(#box.children == 2, "title row and size box")
    local row, holder = box.children[1], box.children[2]
    check(row.name == "HorizontalBox_PalishedAmmo" and #row.children == 3, "the title row's three parts")
    check(row.Slot.Padding.Left == 2 and row.Slot.HorizontalAlignment == 1 and row.Slot.VerticalAlignment == 2, "the row's slot as the Sphere Module's")
    local img, text, spacer = row.children[1], row.children[2], row.children[3]
    check(img.kind == "Image" and img.Brush == "brush Modifier" and img.Slot.Padding.Right == 6, "the picture copied")
    check(text.Font == "font 18" and text.ColorAndOpacity.R == 0.9 and text.Slot.Padding.Top == 2, "the title's style copied")
    check(text.text.text == "Munitions", "the title is the game's own word")
    check(#fatal == 0, "FindRow is given a plain string (an FName crashed the game)")
    check(spacer.Size.X == 20 and spacer.Slot.Size.SizeRule == 1, "the spacer copied")
    check(holder.WidthOverride == 88 and holder.HeightOverride == 109 and holder.Slot.Padding.Left == 5, "the size box as the Sphere Module's")
    local button = holder.children[1]
    check(button.kind == "Button" and button.Slot.Padding.Left == 1, "one slot button of the screen's class, in the size box")
    check(button.MyItemSlotWidget.targetSlot == common.slots[0] and button.setups == 1, "bound to Common slot 0, once")
    check(logged("Ammo slot: title from the game's GetLocalizedText COMMON_ITEMTYPE_A_Ammo = 'Munitions'") == 1, "title source logged")
    check(nativeCalls == 1 and tableLooks == 0, "asked the game once, its /Game text table never looked up")
    check(logged("Ammo slot: section built under the Sphere Module, button bound to Common slot 0 (Bullet_Rifle x120), drag and drop on") == 1, "built line")
    check(M.button(w).IsEnableDragDrop == true, "drag and drop turned on like the Sphere Module's button")
    check(M.button(w) == button and M.build(w) == button, "the layout's handle on the button, from button() and from build()")
    -- the grid's own button of Common slot 0 is collapsed; the others and Essential's slot 0 are not
    check(w.gridButtons[0].vis == 1, "grid slot 0 collapsed")
    local others = 0
    for i = 1, 41 do if w.gridButtons[i].vis == 0 then others = others + 1 end end
    check(others == 41 and w.essentialButton.vis == 0, "the other grid buttons and Essential's slot 0 stay")
    check(logged("Ammo slot: Common slot 0 in the inventory grid: hidden (1 of 43 list buttons)") == 1, "grid line")
    -- never built twice: later passes, a second notice, repeated requests, all find it
    advance(3000)
    notify(w); advance(1000)
    for _ = 1, 3 do M.build(w) end
    check(boxesIn(w) == 1 and button.setups == 1, "built once")
    check(logged("section built") == 1 and logged("in the inventory grid") == 1, "said once")
    check(hooks[CLICKED] and hooks[CHANGED] and hooks[INVENTORY .. ":Setup"], "the three hooks installed")
    check(logged("Ammo slot: hooked " .. CLICKED) == 1, "hook line")
end

-- 2. without a record, or with the feature off in it: nothing drawn, nothing hidden, nothing bound
for _, record in ipairs({false, {version = {0, 2, 0}, ammoSlot = nil}}) do
    local M, link = load({record = record or false})
    link.record = record or nil
    local w = screen(); common.slots[0].item = "Bullet_Rifle"
    local before = #w.Canvas_EquipmentSlots.children
    open(M, w); advance(3000)
    check(#w.Canvas_EquipmentSlots.children == before and boxesIn(w) == 0, "vanilla: nothing added")
    check(w.gridButtons[0].vis == 0 and M.button(w) == nil, "vanilla: nothing hidden")
    check(M.build(w) == nil and logged("section built") == 0, "vanilla: build does nothing")
    check(link.opened >= 2, "the link was asked")
end

-- 3. the record reaches the client later: drawn at the second pass
do
    local M, link = load(); link.record = nil
    local w = screen(); windows[1] = w
    notify(w); advance(100)
    check(boxesIn(w) == 0, "no record yet")
    link.record = {version = {0, 2, 0}, ammoSlot = 0}
    advance(500)
    check(boxesIn(w) == 1 and w.gridButtons[0].vis == 1, "drawn when the record has come")
end

-- 4. the list is made anew (the grid's button is visible again): the Setup hook and a container update hide it again
do
    local M = load(); local w = screen(); open(M, w)
    local function setup() -- the game's order: the screen's own list is set up inside the screen's Setup, then ours runs
        hooks[LIST .. ":Setup"]({get = function() return w.WBP_PalPlayerInventoryScrollList end})
        hooks[INVENTORY .. ":Setup"]({get = function() return w end})
    end
    w.gridButtons[0].vis = 0
    setup(); advance(100)
    check(w.gridButtons[0].vis == 1, "hidden again after the screen's Setup")
    check(logged("in the inventory grid") == 1, "the same state is not said twice")
    w.gridButtons[0].vis = 0
    advance(1000) -- the passes the Setup hook scheduled
    w.gridButtons[0].vis = 0
    local reads = utility.reads
    hooks[CHANGED]({}); hooks[CHANGED]({}); advance(200)
    check(w.gridButtons[0].vis == 1, "hidden again after a container update")
    -- a pass reads the Common container for the screen (refresh) and for its list (hideList)
    check(utility.reads == reads + 2, "one pass for two updates, not two")
    hooks[CHANGED]({}); advance(200)
    check(utility.reads == reads + 4, "and the next update is refreshed again ")
    -- a screen that is not on show is left alone by container updates
    w.gridButtons[0].vis = 0; w.vis = 1; w.WBP_PalPlayerInventoryScrollList.vis = 1 -- its list is not on show either
    hooks[CHANGED]({}); advance(200)
    check(w.gridButtons[0].vis == 0, "a hidden screen is not refreshed")
end

-- 5. the slot object of the container changed: the button is bound again
do
    local M = load(); local w = screen(); open(M, w)
    local button = M.button(w)
    local newer = makeSlot(0, "common"); newer.item = "Bullet_Pistol"; newer.StackCount = 5
    common.slots[0] = newer
    hooks[CHANGED]({}); advance(200)
    check(button.setups == 2 and button.MyItemSlotWidget.targetSlot == newer, "bound again to the new slot object")
    check(logged("Ammo slot: button bound to Common slot 0") == 1, "rebound line")
    hooks[CHANGED]({}); advance(200)
    check(button.setups == 2, "not bound again when nothing changed")
end

-- 6. a click on our button calls the game's SelectItemSlot with the slot's id; any other button is left alone
do
    local M = load(); local w = screen(); open(M, w)
    local button = M.button(w)
    hooks[CLICKED]({get = function() return w.gridButtons[3] end}); advance(10)
    check(#w.selected == 0, "a grid button's click is not ours")
    hooks[CLICKED]({get = function() return button end})
    check(#w.selected == 1, "the click acts at once (a drag from the slot clicks source then target in one go)")
    advance(10)
    check(#w.selected == 1 and w.selected[1].press == 0 and w.selected[1].id.SlotIndex == 0 and w.selected[1].id.Container == "common", "SelectItemSlot(slot id, 0)")
    check(logged("Ammo slot: click on the ammo slot, SelectItemSlot(Common slot 0, 0) called") == 1, "click line")
    -- a dead button or window does nothing
    button.alive = false
    hooks[CLICKED]({get = function() return button end}); advance(10)
    check(#w.selected == 1, "a dead button is ignored")
end

-- 6b. a screen made anew in the same world: a game button at the address of an old ammo button is not ours
do
    local M = load(); local w = screen(); open(M, w)
    local old = M.button(w)
    local w2 = screen({id = 2}); open(M, w2)
    w2.gridButtons[3].address = old:GetAddress() -- the game hands out the address again
    hooks[CLICKED]({get = function() return w2.gridButtons[3] end}); advance(10)
    check(#w.selected == 0 and #w2.selected == 0, "SelectItemSlot calls after a click on an ordinary grid button: 0")
    hooks[CLICKED]({get = function() return M.button(w2) end}); advance(10)
    check(#w2.selected == 1, "the new screen's own ammo button still works")
    -- our section taken out of its screen (the screen's tree was made anew): the old button is not clickable
    local canvas = w.Canvas_EquipmentSlots
    for i, c in ipairs(canvas.children) do if c == ammoBox(w) then table.remove(canvas.children, i); break end end
    hooks[CLICKED]({get = function() return old end}); advance(10)
    check(#w.selected == 0, "a button whose section is gone from its screen is ignored")
end

-- 6c. the record's slot index changes on a screen that already has the section: the button follows
do
    local M, link = load(); local w = screen(); open(M, w)
    local button = M.button(w)
    link.record = {version = {0, 2, 0}, ammoSlot = 5}
    check(M.build(w) == button and button.MyItemSlotWidget.targetSlot == common.slots[5], "bound to the new slot index")
    check(w.gridButtons[5].vis == 1, "the new slot's grid button is hidden")
    hooks[CLICKED]({get = function() return button end}); advance(10)
    check(#w.selected == 1 and w.selected[1].id.SlotIndex == 5, "a click selects the new slot")
    hooks[CHANGED]({}); advance(200)
    check(button.MyItemSlotWidget.targetSlot == common.slots[5], "a container update keeps the new slot")
end

-- 7. a map load forgets the screens: an old button's address is no longer ours; a new world's screen is built afresh
do
    local M = load()
    local old = screen()
    notify(old); loadMap(); advance(600)
    check(boxesIn(old) == 0 and not M.button(old), "no late section on the old screen")
    local nextScreen = screen({id=2}); open(M, nextScreen)
    hooks[CHANGED]({})
    loadMap()
    local fresh = screen({id=3}); windows = {}; open(M, fresh)
    local newer = makeSlot(0, "common")
    common.slots[0] = newer
    hooks[CHANGED]({}); advance(200)
    check(M.button(fresh).MyItemSlotWidget.targetSlot == newer, "a canceled refresh does not block the next world")
end
do
    local M = load(); local w = screen(); open(M, w)
    local old = M.button(w)
    loadMap()
    hooks[CLICKED]({get = function() return old end}); advance(10)
    check(#w.selected == 0, "the old world's button is forgotten")
    local w2 = screen({id = 2}); windows = {}; open(M, w2)
    check(boxesIn(w2) == 1 and logged("section built") == 2, "the new world's screen is drawn")
    hooks[CLICKED]({get = function() return M.button(w2) end}); advance(10)
    check(#w2.selected == 1, "and clickable")
    -- a recycled address: a new screen in the old window's place does not inherit its box
    local w3 = screen({id = 3}); w3.address = w2.address; open(M, w3)
    check(boxesIn(w3) == 1 and M.button(w3) ~= M.button(w2), "a window at a recycled address gets its own section")
    hooks[CLICKED]({get = function() return M.button(w2) end}); advance(10)
    check(#w2.selected == 1, "the replaced entry's button no longer reaches its screen (only the earlier click)")
    hooks[CLICKED]({get = function() return M.button(w3) end}); advance(10)
    check(#w3.selected == 1, "the new entry's button does")
end

-- 8. the Common container has no such slot yet: nothing drawn, said once; drawn when it has
do
    local M = load({size = 0}); local w = screen(); open(M, w); advance(2000)
    check(boxesIn(w) == 0 and logged("the Common container has 0 slots, none at index 0") == 1, "no slot, no section, one line")
end

-- 9. the slot index comes from the record
do
    local M = load({record = {version = {0, 2, 0}, ammoSlot = 5}}); local w = screen(); open(M, w)
    check(M.button(w).MyItemSlotWidget.targetSlot == common.slots[5], "bound to the slot the record names")
    check(w.gridButtons[5].vis == 1 and w.gridButtons[0].vis == 0, "that grid slot is the one hidden")
end

-- 10. the title: the game's own function, in the game's call too; "Ammo" while it gives no word, asked again later
do
    -- the native answer is used in the game's call, with nothing looked up or loaded there (PK, 2026-12-10: the game
    -- froze on a load inside a Setup); the game's text table is never looked up
    local o = {texts = {COMMON_ITEMTYPE_A_Ammo = "Munitions"}}
    local M = load(o); local w = screen(); notify(w)
    o.inHook = true; hooks[INVENTORY .. ":Setup"]({get = function() return w end}); o.inHook = false
    check(ammoBox(w).children[1].children[2].text.text == "Munitions" and nativeCalls == 1, "the game's word in the call")
    check(tableLooks == 0, "the game's text table never looked up")
    check(logged("Ammo slot: title from the game's GetLocalizedText COMMON_ITEMTYPE_A_Ammo = 'Munitions'") == 1, "native source logged")
    local v = screen(); open(M, v)
    check(ammoBox(v).children[1].children[2].text.text == "Munitions" and nativeCalls == 1, "kept: asked once")
    -- no word from the game (empty, failing or absent): "Ammo", said once, nothing else looked up, asked again next time
    for _, how in ipairs({"empty", "fails", "absent"}) do
        o = {native = how}
        M = load(o); w = screen(); open(M, w)
        check(ammoBox(w).children[1].children[2].text.text == "Ammo" and tableLooks == 0, "Ammo when the game is " .. how)
        check(logged("Ammo slot: title 'Ammo', the game gave no word for COMMON_ITEMTYPE_A_Ammo") == 1 and logged("ERROR") == 0, "said once " .. how)
        o.native = nil -- the game answers at a later screen
        v = screen(); open(M, v)
        check(ammoBox(v).children[1].children[2].text.text == "Munitions", "the game's word at a later screen after " .. how)
        check(logged("Ammo slot: title 'Ammo'") == 1, "the fallback line not repeated " .. how)
    end
end

-- 10b. A single build per pass. A reused Setup still retries the link.
do
    local M, link = load({record=false})
    advance(1000)
    local w = screen()
    local context = {get=function() return w end}
    notify(w)
    hooks[INVENTORY .. ":Construct"](context)
    hooks[INVENTORY .. ":Setup"](context)
    advance(600)
    check(link.opened==4 and boxesIn(w)==0,"one check per Construct, Setup, early and late pass")
    hooks[INVENTORY .. ":Setup"](context)
    link.record = {version = {0, 2, 0}, ammoSlot = 0}
    advance(100)
    check(link.opened==6 and boxesIn(w)==1,"a late record can build the section on a reused screen")
    advance(500)
    check(link.opened==7 and boxesIn(w)==1,"one late pass and no second section")
end

-- 11. screens that are not ours to touch: the class default object, a screen without the Sphere Module, a dead one
do
    local M = load()
    local cdo = screen({flags = 0x10}); open(M, cdo)
    check(boxesIn(cdo) == 0, "class default object refused")
    local bare = screen({nomodifier = true}); open(M, bare)
    check(boxesIn(bare) == 0 and logged("ERROR") == 0, "no Sphere Module: nothing, no error")
    local dead = screen(); windows[#windows + 1] = dead; notify(dead); dead.alive = false; advance(2000)
    check(logged("ERROR") == 0, "a dead screen is no error")
end

-- 12. a failure is said once and the module is off until the game restarts; the layout then gets no button
do
    local M = load(); local w = screen()
    w.Canvas_EquipmentSlots.AddChildToCanvas = nil
    local canvas = w.Canvas_EquipmentSlots
    function canvas:AddChildToCanvas() error("the canvas refused") end
    open(M, w); advance(3000)
    check(logged("ERROR ammo slot, off until the game restarts: ") == 1 and logged("the canvas refused") == 1, "one error line")
    check(M.build(w) == nil and M.button(w) == nil, "off after a failure")
    local w2 = screen({id = 9}); open(M, w2)
    check(boxesIn(w2) == 0 and logged("ERROR") == 1, "still off, still one line")
end

-- 13. hooks whose function is not in the game are said and skipped; the rest still works
do
    local M = load({missing = {[CHANGED] = true}}); local w = screen(); open(M, w)
    check(logged("no function " .. CHANGED .. " to hook") == 1 and hooks[CHANGED] == nil and hooks[CLICKED], "a missing hook is said")
    check(boxesIn(w) == 1, "the section is drawn without it")
end

-- 13b. at the load pass no screen exists and the widget classes are not loaded: said as "not yet", the "off" wording
--      only for a miss once a screen is there; the hooks are put in when the classes have come
do
    local M = load({missing = {[CLICKED] = true, [INVENTORY .. ":Setup"] = true}})
    advance(1000)
    check(logged("no function") == 0 and logged("is not loaded yet, will look again") == 1, "load pass: not loaded yet, not off")
    check(hooks[CLICKED] == nil and hooks[INVENTORY .. ":Setup"] == nil and hooks[CHANGED], "only what exists is hooked")
    missing[CLICKED], missing[INVENTORY .. ":Setup"] = nil, nil
    local w = screen(); open(M, w)
    check(logged("no function") == 0 and hooks[CLICKED] and hooks[INVENTORY .. ":Setup"], "hooked when the screen opens")
    check(logged("Ammo slot: hooked " .. CLICKED) == 1, "hook line")
    -- still missing with a screen there: that is off
    local M2 = load({missing = {[CLICKED] = true}}); local w2 = screen(); open(M2, w2)
    check(logged("no function " .. CLICKED .. " to hook; that part is off") == 1 and logged("not loaded yet") == 0, "a miss with a screen is off")
    -- a screen already there at the load pass: the same
    local w3 = screen(); local M3 = load({missing = {[CLICKED] = true}, windows = {w3}}); advance(1000)
    check(logged("no function " .. CLICKED .. " to hook; that part is off") == 1, "load pass with a screen: off")
end

-- 15. right-click on an ammo stack of the grid (the game tried to equip it): it is picked up and put on the ammo slot
do
    local function fresh(o)
        local M = load(); local w = screen(); open(M, w)
        lift.model, lift.held, lift.swapHands = true, nil, o == nil or o.swapHands
        for i = 0, common:Num() - 1 do common.slots[i].item, common.slots[i].StackCount = nil, 0 end
        return M, w
    end
    local function rclick(b) hooks[EQUIP]({get = function() return b end}); advance(10) end
    check(hooks[EQUIP] ~= nil, "the right-click hook is installed")
    -- Travel before pickup, before deposit, and before returning a swapped stack.
    -- All three old objects still answer IsValid, as can happen during travel.
    local function interrupted(completed, change, reason)
        local _, old = fresh()
        common.slots[0].item, common.slots[0].StackCount = "Arrow", 5
        common.slots[4].item, common.slots[4].StackCount = "PistolBullet", 30
        hooks[EQUIP]({get = function() return old.gridButtons[4] end})
        for i = 1, completed do
            table.sort(jobs, function(a,b) return a.at < b.at or (a.at == b.at and a.seq < b.seq) end)
            local nextFrame = table.remove(jobs, 1)
            assert(nextFrame.at == now)
            nextFrame.fn()
            check(#old.selected == i, "reached selection step " .. i)
        end
        local selected = old.selected
        change(old); advance(10)
        check(#selected == completed and logged("ERROR") == 0, "no selection after " .. reason .. " at step " .. completed)
        if old.asked then check(#old.asked == 0, "no widget calls on a recycled window") end
    end
    interrupted(0, function() loadMap() end, "travel")
    for completed = 1, 2 do
        interrupted(completed, function() loadMap() end, "travel")
        interrupted(completed, function(w) w.vis = 1 end, "close")
        interrupted(completed, function(w) reuse(w, {}) end, "window reuse")
        interrupted(completed, function(w) w.Model.alive = false end, "screen model destroyed")
        interrupted(completed, function(w) w.Model.InventoryModel = new("InventoryModel") end, "model replacement")
        interrupted(completed, function() common.slots[0] = makeSlot(0, "common") end, "ammo slot replacement")
        interrupted(completed, function() common.slots[4] = makeSlot(4, "common") end, "source replacement")
    end
    -- into an empty ammo slot
    local M, w = fresh()
    common.slots[7].item, common.slots[7].StackCount = "Arrow", 20
    rclick(w.gridButtons[7])
    check(common.slots[0].item == "Arrow" and common.slots[0].StackCount == 20 and not common.slots[7].item and not lift.held, "moved into the empty slot")
    check(logged("Ammo slot: right-click put Arrow x20 from Common slot 7 into the ammo slot (it held empty)") == 1, "move line")
    -- the same ammo merges
    M, w = fresh()
    common.slots[0].item, common.slots[0].StackCount = "Arrow", 5
    common.slots[3].item, common.slots[3].StackCount = "Arrow", 4
    rclick(w.gridButtons[3])
    check(common.slots[0].StackCount == 9 and not common.slots[3].item and not lift.held, "merged")
    -- other ammo: the game hands the old stack back, it goes where the clicked one was
    M, w = fresh()
    common.slots[0].item, common.slots[0].StackCount = "Arrow", 5
    common.slots[4].item, common.slots[4].StackCount = "PistolBullet", 30
    rclick(w.gridButtons[4])
    check(common.slots[0].item == "PistolBullet" and common.slots[4].item == "Arrow" and common.slots[4].StackCount == 5 and not lift.held, "swapped")
    check(logged("that went to slot 4") == 1, "swap line")
    -- a game that swaps without handing back: no third click
    M, w = fresh({swapHands = false})
    common.slots[0].item, common.slots[0].StackCount = "Arrow", 5
    common.slots[4].item, common.slots[4].StackCount = "PistolBullet", 30
    rclick(w.gridButtons[4])
    check(#w.selected == 2 and common.slots[0].item == "PistolBullet", "two clicks when nothing comes back")
    -- not ammo, the ammo slot itself, a key item, an empty slot, something already held: nothing
    M, w = fresh()
    common.slots[5].item, common.slots[5].StackCount = "Wood", 10
    rclick(w.gridButtons[5]); check(#w.selected == 0 and common.slots[5].item == "Wood", "not ammo: left alone")
    common.slots[0].item = "Arrow"; common.slots[0].StackCount = 1
    rclick(w.gridButtons[0]); rclick(M.button(w)); check(#w.selected == 0, "the ammo slot itself: left alone")
    essential.slots[0].item = "Arrow"
    rclick(w.essentialButton); check(#w.selected == 0, "a key item slot: left alone"); essential.slots[0].item = nil
    rclick(w.gridButtons[9]); check(#w.selected == 0, "an empty slot: left alone")
    common.slots[6].item, common.slots[6].StackCount = "Arrow", 2
    lift.held = {"Stone", 1}
    rclick(w.gridButtons[6]); check(#w.selected == 0 and logged("while an item is held; left alone") == 1, "something held: left alone")
    -- no screen of ours shown: nothing
    lift.held = nil; w.vis = 1
    rclick(w.gridButtons[6]); check(#w.selected == 0, "no visible equipment screen: nothing")
    lift.model = nil
end

-- 16. any other screen's inventory list (a chest's): the ammo slot is hidden there too, when its Setup runs and after
--     a container update; never without a record; forgotten at a map load
do
    local M, link = load(); local chest = screen()  -- a chest screen: its list, no equipment section
    local list = chest.WBP_PalPlayerInventoryScrollList
    advance(1000) -- load pass: hooks
    check(hooks[LIST .. ":Setup"] ~= nil, "the list's Setup is hooked")
    hooks[LIST .. ":Setup"]({get = function() return list end}); advance(1)
    check(chest.gridButtons[0].vis == 1, "slot 0 hidden in the chest's list")
    check(chest.gridButtons[1].vis ~= 1 and chest.essentialButton.vis ~= 1, "only slot 0, not the key item slot 0")
    check(logged("Ammo slot: Common slot 0 in an inventory list of") == 1, "list line said once")
    hooks[LIST .. ":Setup"]({get = function() return list end}); advance(200)
    check(logged("Ammo slot: Common slot 0 in an inventory list of") == 1, "not said again")
    -- the game shows it again (rebuilt): a container update hides it again
    chest.gridButtons[0].vis = 0
    hooks[CHANGED]({}); advance(200)
    check(chest.gridButtons[0].vis == 1, "hidden again after a container update")
    -- a map load forgets the list
    loadMap(); chest.gridButtons[0].vis = 0
    hooks[CHANGED]({}); advance(200)
    check(chest.gridButtons[0].vis == 0, "a list of the old world is not touched")
    -- a chest opened first, before any equipment screen, with the classes loaded only then: the list's own creation
    -- puts the hooks in and hides the slot
    local M3 = load({missing = {[LIST .. ":Setup"] = true}}); local c3 = screen(); advance(1000)
    check(hooks[LIST .. ":Setup"] == nil, "not hooked while the class is not loaded")
    missing[LIST .. ":Setup"] = nil
    notifyList(c3.WBP_PalPlayerInventoryScrollList)
    check(hooks[LIST .. ":Setup"] ~= nil and c3.gridButtons[0].vis == 0, "a chest list made first: hooked at its notice")
    hooks[LIST .. ":Setup"]({get = function() return c3.WBP_PalPlayerInventoryScrollList end}); advance(100)
    check(c3.gridButtons[0].vis == 1 and c3.walks == 2, "and hidden by its own Setup and one late pass, the notice adds no walk: " .. c3.walks)
    -- the hook could not go in at the notice (the class was not loaded): the notice's own pass hides the button
    local M4 = load({missing = {[LIST .. ":Setup"] = true}}); local c5 = screen(); advance(1000)
    notifyList(c5.WBP_PalPlayerInventoryScrollList)
    check(hooks[LIST .. ":Setup"] == nil and c5.gridButtons[0].vis == 0, "no hook at the notice")
    missing[LIST .. ":Setup"] = nil; advance(100)
    check(hooks[LIST .. ":Setup"] ~= nil and c5.gridButtons[0].vis == 1, "a list whose hook came late: hooked and hidden at the notice's pass")
    -- no record: nothing hidden
    local M2, link2 = load({record = false}); local c2 = screen(); advance(1000)
    hooks[LIST .. ":Setup"]({get = function() return c2.WBP_PalPlayerInventoryScrollList end}); advance(200)
    check(c2.gridButtons[0].vis ~= 1, "no record: the chest's list stays as the game made it")
end

-- 17. a kept handle whose object the game destroyed, its memory given to another object (IsValid says yes again):
--     nothing is called on it, and the other lists and screens are served as before.
--     PK's game, 9 Dec 2026: "attempt to call a TrivialObject value (method 'IsVisible')" at a container change, and
--     later "Common slot 0 in an inventory list of PL_MainWorld5_HLOD0_Landscape_...: not in it (0 list buttons)".
do
    local function chests()
        local M = load(); advance(1000)
        local a, b = screen(), screen({id = 2})
        -- each chest is opened and its list settled (the passes 0 and 100 ms after Setup are done) long before it is closed
        for _, c in ipairs({a, b}) do hooks[LIST .. ":Setup"]({get = function() return c.WBP_PalPlayerInventoryScrollList end}); advance(200) end
        check(a.gridButtons[0].vis == 1 and b.gridButtons[0].vis == 1, "two chests' lists: slot 0 hidden in both")
        return a.WBP_PalPlayerInventoryScrollList, b
    end
    local function change()
        local ok, err = pcall(function() hooks[CHANGED]({}); advance(200) end)
        check(ok, "a container change raises nothing: " .. tostring(err))
    end
    -- the first chest's list is now an object with no IsVisible function
    local gone, b = chests()
    reuse(gone, {IsVisible = setmetatable({}, {__name = "TrivialObject"})})
    b.gridButtons[0].vis = 0
    change()
    check(#gone.asked == 0, "nothing is called on an object that is no longer the list: " .. table.concat(gone.asked, ", "))
    check(b.gridButtons[0].vis == 1, "the other chest's list is still hidden again after a container change")
    -- the first chest's list is now a visible piece of the landscape
    gone, b = chests()
    local lines = #logs
    reuse(gone, {IsVisible = function() return true end, HasAnyFlags = function() return false end, IsA = function() return false end,
        GetOuter = function() return new("Block", "PL_MainWorld5_HLOD0_Landscape") end})
    b.gridButtons[0].vis = 0
    change()
    check(#gone.asked == 0, "nothing is called on a visible object that is no longer the list: " .. table.concat(gone.asked, ", "))
    check(#logs == lines, "and nothing is said about it: " .. tostring(logs[#logs]))
    check(b.gridButtons[0].vis == 1, "the other chest's list is still hidden again")
    gone.asked = {}; change(); check(#gone.asked == 0, "the handle is forgotten: not even looked at on the next change")
    -- an equipment screen of ours is now another object: not refreshed, not taken for the visible screen of a right-click
    local M = load(); local w = screen(); open(M, w)
    local w2 = screen({id = 2}); open(M, w2)
    local wlist = w.WBP_PalPlayerInventoryScrollList -- the screen's list goes with it
    reuse(w, {IsVisible = function() return true end})
    reuse(wlist, {IsVisible = function() return true end})
    w.walks = 0 -- the fake list's own counter, not a call on the screen
    change()
    check(#w.asked == 0, "nothing is called on an object that is no longer the equipment screen: " .. table.concat(w.asked, ", "))
    local ok, err = pcall(function() hooks[EQUIP]({get = function() return w2.gridButtons[5] end}); advance(10) end)
    check(ok and #w.asked == 0 and logged("ERROR") == 0, "a right-click looks for the visible screen without calling it: " .. tostring(err) .. " " .. table.concat(w.asked, ", "))
end

-- 19. the walks of the inventory list: one opening of the equipment screen, as the game and the layout make it, walks the
--     list 3 times (the list's own Setup, the section just made, the list's late pass); a chest 2 (its Setup, its late
--     pass); a container update once per list. A refresh of a section that exists walks nothing.
do
    local M = load(); local w = screen(); windows[#windows + 1] = w
    notify(w); notifyList(w.WBP_PalPlayerInventoryScrollList)
    hooks[LIST .. ":Setup"]({get = function() return w.WBP_PalPlayerInventoryScrollList end})
    hooks[INVENTORY .. ":Setup"]({get = function() return w end})
    hooks[INVENTORY .. ":Construct"]({get = function() return w end})
    advance(3600)
    check(w.gridButtons[0].vis == 1 and w.gridButtons[1].vis == 0, "slot 0 hidden, the others not")
    check(w.walks == 3, "walks of the list in one opening of the equipment screen: " .. w.walks)
    w.walks = 0; M.build(w); M.build(w)
    check(w.walks == 0, "build on a section that exists walks nothing: " .. w.walks)
    hooks[CHANGED]({}); advance(200)
    check(w.walks == 1, "a container update walks each list once: " .. w.walks)
    -- a chest
    local chest = screen({id = 2}); local list = chest.WBP_PalPlayerInventoryScrollList
    notifyList(list)
    hooks[LIST .. ":Setup"]({get = function() return list end}); advance(3000)
    check(chest.gridButtons[0].vis == 1 and chest.walks == 2, "walks of the list in one chest opening: " .. chest.walks)
    -- a list set up before the section existed (the record came later): the section's making hides its button
    local M2, link2 = load(); link2.record = nil
    local w2 = screen(); windows[#windows + 1] = w2; notify(w2)
    hooks[LIST .. ":Setup"]({get = function() return w2.WBP_PalPlayerInventoryScrollList end})
    hooks[INVENTORY .. ":Setup"]({get = function() return w2 end}); advance(1000)
    check(w2.gridButtons[0].vis == 0 and boxesIn(w2) == 0, "no record: nothing hidden, nothing drawn")
    link2.record = {version = {0, 2, 0}, ammoSlot = 0}
    M2.build(w2)
    check(boxesIn(w2) == 1 and w2.gridButtons[0].vis == 1, "the section made later hides the button of the list set up before it")
    -- and a container update hides it again when the game shows it (the list never had its own entry)
    w2.gridButtons[0].vis = 0
    hooks[CHANGED]({}); advance(200)
    check(w2.gridButtons[0].vis == 1, "a container update hides again the button of that list")
end

-- 19b. a list met again through another handle to the same object: the same entry, one line (the module compares
--      addresses, as everywhere else), and an address given to an object of another class starts a new entry
do
    local M = load(); local chest = screen(); local list = chest.WBP_PalPlayerInventoryScrollList
    advance(1000)
    local function again() return setmetatable({}, {__index = list}) end -- same object, a new handle
    for _ = 1, 3 do hooks[LIST .. ":Setup"]({get = again}); advance(200) end
    check(logged("Ammo slot: Common slot 0 in an inventory list of") == 1, "three handles to one list: said once, not three times")
    chest.gridButtons[0].vis = 0
    hooks[CHANGED]({}); advance(200)
    check(chest.gridButtons[0].vis == 1 and logged("Ammo slot: Common slot 0 in an inventory list of") == 1, "still one entry after a container update")
end

-- 14. a screen that exists when the mod loads is found by the load pass
do
    local w = screen()
    local M = load({windows = {w}})
    advance(999); check(boxesIn(w) == 0, "nothing before the load pass")
    advance(1); check(boxesIn(w) == 1, "the load pass draws on the existing screen")
end

-- 18. drawn in the frame the game fills the screen (PK, 2026-12-10: "load up" against the vanilla's instant): the hooks
--     go in at the creation notice; the list's Setup hides the ammo button and the screen's Setup draws the section,
--     in the call itself, no timer run
do
    local M = load(); local w = screen(); windows[#windows + 1] = w
    notify(w)
    check(hooks[INVENTORY .. ":Setup"] and hooks[LIST .. ":Setup"] and hooks[CLICKED], "hooks put in at the creation notice")
    hooks[LIST .. ":Setup"]({get = function() return w.WBP_PalPlayerInventoryScrollList end}) -- inside the screen's Setup
    check(w.gridButtons[0].vis == 1, "ammo button hidden in the list's own Setup")
    hooks[INVENTORY .. ":Setup"]({get = function() return w end})
    check(boxesIn(w) == 1 and M.button(w), "section drawn in the screen's own Setup")
    advance(3000)
    check(boxesIn(w) == 1 and logged("section built") == 1, "the later passes find it made")
    -- a chest's list, the first list of the session: hooked at its notice, hidden in its Setup
    load(); local chest = screen()
    notifyList(chest.WBP_PalPlayerInventoryScrollList)
    hooks[LIST .. ":Setup"]({get = function() return chest.WBP_PalPlayerInventoryScrollList end})
    check(chest.gridButtons[0].vis == 1, "hidden in the chest list's own Setup")
    -- a chest before any inventory: the equipment screen's function, not loaded yet, is not looked up at the list's
    -- notice (about 17 ms each in the game), nor said to be off
    load({missing = {[INVENTORY .. ":Setup"] = true}}); local c4 = screen()
    notifyList(c4.WBP_PalPlayerInventoryScrollList)
    check(registers[INVENTORY .. ":Setup"] == nil and hooks[LIST .. ":Setup"] and logged("that part is off") == 0, "only the list's own hooks at its notice")
end

-- 18. a function that never comes: tried 6 times at most over any number of screens, and none once hooked
do
    local M = load({missing = {[CLICKED] = true}})
    for _ = 1, 10 do local w = screen(); open(M, w) end
    check(registers[CLICKED] <= 6 and hooks[CLICKED] == nil, "a missing path is tried a few times only, got " .. tostring(registers[CLICKED]))
    check(registers[CHANGED] == 1, "a hooked path is tried once")
end

-- 20. AMMO_LAST (4094), what Palished's own server sends: "the last slot of this player's Common container". The button,
--     the grid, the other lists, the click and the right-click snap all use the container's last slot; a real index
--     (Palatable's 0) still names its own slot.
do
    local LAST = {version = {0, 2, 0}, ammoSlot = 4094}
    local M, link = load({record = LAST}); local w = screen()
    open(M, w)
    check(boxesIn(w) == 0 and w.gridButtons[41].vis == 0, "42 regular slots while waiting, no ammo button")
    common.slots[41].Permission.PermissionTypeA = {7} -- explicitly reserved by a legacy host
    common.slots[41].item = "Bullet_Rifle"; common.slots[41].StackCount = 60
    open(M, w)
    local button = M.button(w)
    check(boxesIn(w) == 1 and button.MyItemSlotWidget.targetSlot == common.slots[41], "4094: the button is bound to the last slot (41 of 42)")
    check(logged("section built under the Sphere Module, button bound to Common slot last (41) (Bullet_Rifle x60)") == 1, "the built line says last (41), not 4094")
    check(w.gridButtons[41].vis == 1 and w.gridButtons[0].vis == 0, "the last slot is hidden in the grid, slot 0 is not")
    check(logged("Ammo slot: Common slot last (41) in the inventory grid: hidden (1 of 43 list buttons)") == 1, "grid line says last (41)")
    check(logged("4094") == 0, "4094 is never written in a log line")
    -- a click
    hooks[CLICKED]({get = function() return button end}); advance(10)
    check(#w.selected == 1 and w.selected[1].id.SlotIndex == 41 and w.selected[1].id.Container == "common", "a click selects the last slot")
    -- another screen's list
    local chest = screen(); local list = chest.WBP_PalPlayerInventoryScrollList
    hooks[LIST .. ":Setup"]({get = function() return list end}); advance(1)
    check(chest.gridButtons[41].vis == 1 and chest.gridButtons[0].vis ~= 1, "a chest's list hides the last slot, not slot 0")
    check(logged("Ammo slot: Common slot last (41) in an inventory list of") == 1, "list line says last (41)")
    -- the container grew (the extra slot, a pouch): the button follows to the new last slot at the next bind
    common.slots[42] = makeSlot(42, "common"); common.slots[42].Permission.PermissionTypeA = {7}; function common:Num() return 43 end
    check(M.build(w) == button and button.MyItemSlotWidget.targetSlot == common.slots[42], "the container grew: bound to the new last slot")
    check(logged("Ammo slot: button bound to Common slot last (42)") == 1, "said once, last (42)")
    hooks[CHANGED]({}); advance(200)
    check(button.MyItemSlotWidget.targetSlot == common.slots[42], "a container update keeps it")
    hooks[CLICKED]({get = function() return button end}); advance(10)
    check(#w.selected == 2 and w.selected[2].id.SlotIndex == 42, "a click selects the new last slot")
end

do -- right-click snap into the last slot
    local M = load({record = {version = {0, 2, 0}, ammoSlot = 4094}}); common.slots[41].Permission.PermissionTypeA = {7}; local w = screen(); open(M, w)
    lift.model, lift.held, lift.swapHands = true, nil, true
    for i = 0, common:Num() - 1 do common.slots[i].item, common.slots[i].StackCount = nil, 0 end
    local function rclick(b) hooks[EQUIP]({get = function() return b end}); advance(10) end
    common.slots[7].item, common.slots[7].StackCount = "Arrow", 20
    rclick(w.gridButtons[7])
    check(common.slots[41].item == "Arrow" and common.slots[41].StackCount == 20 and not common.slots[7].item and not lift.held, "right-click puts the stack into the last slot")
    check(logged("Ammo slot: right-click put Arrow x20 from Common slot 7 into the ammo slot (it held empty)") == 1, "move line")
    common.slots[3].item, common.slots[3].StackCount = "Arrow", 4
    rclick(w.gridButtons[3])
    check(common.slots[41].StackCount == 24 and not common.slots[3].item, "the same ammo merges in the last slot")
    common.slots[5].item, common.slots[5].StackCount = "Wood", 10
    rclick(w.gridButtons[5]); check(common.slots[5].item == "Wood" and common.slots[41].StackCount == 24, "not ammo: left alone")
    rclick(w.gridButtons[41]); check(common.slots[41].StackCount == 24, "the ammo slot itself: left alone")
    lift.model = nil
end

do -- a record with a real index still names its own slot; no slot at all says "last" in the log
    local M = load({record = {version = {0, 2, 0}, ammoSlot = 0}}); local w = screen(); open(M, w)
    check(M.button(w).MyItemSlotWidget.targetSlot == common.slots[0] and w.gridButtons[0].vis == 1 and w.gridButtons[41].vis == 0, "record 0: slot 0 as before")
    check(logged("button bound to Common slot 0 (") == 1, "and said as 0")
    local M2 = load({size = 0, record = {version = {0, 2, 0}, ammoSlot = 4094}}); local w2 = screen(); open(M2, w2); advance(2000)
    check(boxesIn(w2) == 0 and logged("the Common container has 0 slots, none at index last; nothing drawn") == 1, "an empty container: nothing drawn, said once, as last")
end

print = realprint
print("test_ammo_slot: " .. checks .. " checks passed")
