-- A "Palished" tab in the game's Settings, Game Settings, after Common, Keyboard and Controller Pad, laid out as the
-- Common tab: the note in the game's yellow tips box, then a section per part of the game, each with the game's title,
-- a picture where the words are not enough (as the game's Aim section), and one row of the game's own kind
-- (WBP_OptionSettings_ListContent) per feature, ON/OFF, or All/Compact/Off for the effigy display, whose picture
-- follows the choice. Pictures: Pictures/settings-*.png beside the scripts, PK's in-game captures.
-- How the game does it (WBP_OptionSettings, WBP_OptionSettings_Tab, WBP_Control_Settings, read in the game's files on
-- 2026-12-03): the Game Settings page (WBP_Control_Settings) keeps its panels in VerticalBoxs and the row that takes the
-- focus in FirstRows, and SwitchPanel(i) shows VerticalBoxs[i]; the tab bar (WBP_OptionSettings_Tab) keeps its buttons in
-- ActiveTabs, rebuilt by SetupTabs for each menu; a click on a tab and Q/E reach both by index. So our panel goes at the
-- end of VerticalBoxs and FirstRows, and our button at the end of ActiveTabs, at the same index: the game switches to
-- it, away from it and back on its own. Only our button's click is ours to pass on (the game binds its three).
-- Values: config.lua, read when the page is made, written when the game applies its settings (after its own "apply?"
-- question); a change marks the page changed, as the game's rows do. The effigy display changes at the next opening of
-- the inventory; the other features at the next start of Palworld, as the panel says.
local Config = require("config_file")
local ROOT = "/Game/Pal/Blueprint/UI/UserInterface/MainMenu/Option/"
local PAGE = ROOT .. "WBP_Control_Settings.WBP_Control_Settings_C"
local TAB = ROOT .. "WBP_OptionSettings_Tab.WBP_OptionSettings_Tab_C"
local BUTTON = ROOT .. "WBP_OptionSettings_TabButton.WBP_OptionSettings_TabButton_C"
local ROW = ROOT .. "WBP_OptionSettings_ListContent.WBP_OptionSettings_ListContent_C"
local TEXT = "/Game/Pal/Blueprint/UI/PalTextBlock/BP_PalTextBlock.BP_PalTextBlock_C"
local CLICK = BUTTON .. ":BndEvt__WBP_OptionSettings_TabButton_WBP_PalCommonButton_K2Node_ComponentBoundEvent_0_CommonButtonBaseClicked__DelegateSignature"
local CHANGES = {ROOT .. "WBP_OptionSettings_ListContentSwitch.WBP_OptionSettings_ListContentSwitch_C:ExecuteUbergraph_WBP_OptionSettings_ListContentSwitch",
    ROOT .. "WBP_OptionSettings_ListContentLR.WBP_OptionSettings_ListContentLR_C:ExecuteUbergraph_WBP_OptionSettings_ListContentLR"}
local WIDGETS = "/Script/UMG.Default__WidgetBlueprintLibrary"
local UTILITY = "/Script/Pal.Default__PalUtility"
local NAME = "Palished"
local VERTICAL, IMAGE, OVERLAY = "/Script/UMG.VerticalBox", "/Script/UMG.Image", "/Script/UMG.Overlay"
local HORIZONTAL = "/Script/UMG.HorizontalBox"
local FILL, TOP = 1, 1 -- ESlateSizeRule Fill, EVerticalAlignment Top
local NOTE = "Palished: changes apply the next time Palworld starts; the effigy display changes at once."
local LABELS = {
    repairKeys = "Repair keys: R and Ctrl+R at the repair bench",
    holdRepair = "Hold the repair key to keep repairing a structure",
    durabilityBar = "Durability bar in the weapon tile",
    unarmedTile = "Fist icon when you choose bare hands",
    equipmentLayout = "Aligned equipment columns",
    ammoSlot = "Ammo slot under the Sphere Module (server with Palatable)",
    hardwoodForWood = "Hardwood stands in for missing wood when building and crafting (server with Palatable)",
    craftRing = "Smooth craft ring over workbenches",
    craftTime = "Time left at workbenches",
    compassSupplyDrops = "Supply drop pictures on the compass and the map",
    compassBosses = "Nearby bosses on the compass",
    bedCount = "Bed count leaves out Pals that never sleep",
    collectionCount = "Effigies and notes above the money",
}
local CHOICES = {collectionCount = {"All", "Compact", "Off"}}
-- picture: a file of Pictures/, or "effigies" for the one that follows the effigy display; beside: the picture on the
-- right of the rows (PK: the small ones), else above them, centred (the wide compass)
local SECTIONS = {
    {"Repair bench", {"repairKeys"}},
    {"HUD", {"durabilityBar", "unarmedTile"}, picture = "settings-hud", beside = true},
    {"Workbenches", {"craftRing", "craftTime"}},
    {"Inventory", {"equipmentLayout", "ammoSlot", "collectionCount"}, picture = "effigies", beside = true},
    {"Compass and map", {"compassSupplyDrops", "compassBosses"}, picture = "settings-compass"},
    {"Base", {"holdRepair", "bedCount"}}, -- no picture: the label says enough (PK)
    {"Building", {"hardwoodForWood"}}, -- no picture either
}
local RENDERING = "/Script/Engine.Default__KismetRenderingLibrary"
local CENTER = 2 -- EHorizontalAlignment
local COLLAPSED, SELF = 1, 4 -- ESlateVisibility

local pages = {} -- page address -> {page, box, rows = {name -> row}, index}
local buttons = {} -- our button's address -> {button, tab}
local hooked, failure, said = {}, nil, {}
local settings, onEffigies, later
local function valid(o) return o and o:IsValid() end
local function log(s) print("[Palished] " .. tostring(s) .. "\n") end
local function once(s) if not said[s] then said[s] = true; log(s) end end
local function guard(fn)
    local ok, err = pcall(fn)
    if not ok and failure ~= tostring(err) then
        failure = tostring(err)
        log("ERROR Palished tab, off until the game restarts: " .. failure)
    end
end
local function child(panel, name)
    for i = 0, panel:GetChildrenCount() - 1 do
        local c = panel:GetChildAt(i)
        if valid(c) and c:GetFName():ToString() == name then return c end
    end
end
local function indexOf(panel, widget)
    local address = widget:GetAddress()
    for i = 0, panel:GetChildrenCount() - 1 do
        local c = panel:GetChildAt(i)
        if valid(c) and c:GetAddress() == address then return i end
    end
end
-- Adds to one of the game's arrays (TArray, 1-based here); checks that the element is really there.
local function append(array, value)
    local n = #array
    local grew = pcall(function() array[n + 1] = value end)
    assert(grew and #array == n + 1 and valid(array[n + 1]) and array[n + 1]:GetAddress() == value:GetAddress(),
        "could not add to the game's list")
    return n -- the 0-based index the game uses
end
-- The game's minimum font size (Settings, Common, "Minimum font size": 0, 12, 16 or 18); 0 when it cannot be read.
local function minimum(context)
    local ok, size = pcall(function()
        return StaticFindObject(UTILITY):GetOptionSubsystem(context):GetUISettings().MinFontSize
    end)
    return ok and type(size) == "number" and size or 0
end

-- A picture of Pictures/, imported for this page; nil (said once) when absent or refused.
local function import(context, name)
    local source = debug.getinfo(1, "S").source:gsub("^@", "")
    local root, sep = source:match("^(.*)([/\\])[Ss]cripts[/\\][^/\\]+$")
    local file = root and root .. sep .. "Pictures" .. sep .. name .. ".png"
    local f = file and io.open(file, "rb")
    if not f then once("Palished tab: picture not found: " .. tostring(file)); return end
    f:close()
    local lib = StaticFindObject(RENDERING)
    local tex = valid(lib) and lib:ImportFileAsTexture2D(context, file)
    if valid(tex) then return tex end
    once("Palished tab: the engine refused " .. file)
end

-- The effigy picture for the display chosen in its row; imported again if the engine let the texture go (JEU.md).
local function effigies(p)
    local e = p.effigies
    if not e or not valid(e.image) then return end
    local word = Config.DISPLAYS[p.byKey.collectionCount.row.WBP_OptionSettings_ListContentLR.Current + 1] or "all"
    if not valid(e.textures[word]) then e.textures[word] = import(p.page, "settings-effigies-" .. word) end
    local tex = e.textures[word]
    if not tex then e.image:SetVisibility(COLLAPSED); return end
    e.image:SetBrushFromTexture(tex, true)
    e.image:SetVisibility(SELF)
end

local function choice(row, values)
    local key, r = row.key, row.row
    if row.choices then
        local i = r.WBP_OptionSettings_ListContentLR.Current
        values[key] = Config.DISPLAYS[i + 1] or "all"
    else
        values[key] = r.WBP_OptionSettings_ListContentSwitch.CurrentIsOn == true
    end
end
local function fill(p, values)
    p.filling = true
    for _, row in ipairs(p.rows) do
        local v = values[row.key]
        if row.choices then
            local index = 0
            for i, word in ipairs(Config.DISPLAYS) do if word == v then index = i - 1 end end
            row.row:SetSelecter_String(row.choices, index)
        else
            row.row:SetSwitcher(v ~= false)
        end
    end
    p.filling = false
    effigies(p)
end

-- Our panel on a Game Settings page: a box like the Common one; the note in the Common panel's tips box; then each
-- section: its title in the Common titles' style, its picture, its rows.
local function build(page)
    if pages[page:GetAddress()] then return true end
    local common = page.VerticalBox_Common
    assert(valid(common), "No Common panel on the Game Settings page")
    if #page.VerticalBoxs < 2 or #page.FirstRows ~= #page.VerticalBoxs then return false end -- its Construct has not run yet
    local root = common:GetParent()
    local tree = page.WidgetTree
    local widgets = StaticFindObject(WIDGETS)
    local pc = StaticFindObject(UTILITY):GetLocalPlayerController(page)
    local box = StaticConstructObject(StaticFindObject(VERTICAL), tree, FName("VerticalBox_Palished"))
    assert(valid(box), "Could not make the Palished panel")
    local slot, place = root:AddChildToCanvas(box), common.Slot
    slot:SetAnchors(place:GetAnchors())
    slot:SetOffsets(place:GetOffsets())
    slot:SetAlignment(place:GetAlignment())
    slot:SetAutoSize(place:GetAutoSize())
    slot:SetZOrder(place:GetZOrder())
    box:SetVisibility(COLLAPSED)
    local least = minimum(page)
    local header = child(common, "BP_PalTextBlock_C_1")
    local textClass = valid(header) and header:GetClass() or LoadAsset(TEXT)
    local function line(name, s)
        local t = StaticConstructObject(textClass, tree, FName(name))
        assert(valid(t), "Could not make a Palished title")
        local s2 = box:AddChildToVerticalBox(t)
        if valid(header) then
            t:SetFont(header.Font)
            t:SetColorAndOpacity(header.ColorAndOpacity)
            s2:SetPadding(header.Slot.Padding)
        end
        t:SetText(FText(s))
        return t
    end
    -- the note, in a copy of the Common panel's yellow tips box (its background, icon and text); else a plain line
    local tips = child(common, "Overlay_Language_Tips")
    local made = valid(tips) and pcall(function()
        local overlay = StaticConstructObject(StaticFindObject(OVERLAY), tree, FName("PalishedTips"))
        local s4 = box:AddChildToVerticalBox(overlay)
        s4:SetPadding(tips.Slot.Padding)
        for i = 0, tips:GetChildrenCount() - 1 do
            local c = tips:GetChildAt(i)
            local copy
            if c:IsA(IMAGE) then
                copy = StaticConstructObject(StaticFindObject(IMAGE), tree, FName("PalishedTipsImage" .. i))
                copy:SetBrush(c.Brush)
                copy:SetColorAndOpacity(c.ColorAndOpacity)
            else
                copy = StaticConstructObject(c:GetClass(), tree, FName("PalishedTipsText"))
                copy:SetFont(c.Font)
                if copy.Font.Size < least then copy.Font.Size = least; copy:SetFont(copy.Font) end
                copy:SetColorAndOpacity(c.ColorAndOpacity)
                copy:SetText(FText(NOTE))
            end
            local s5 = overlay:AddChildToOverlay(copy)
            s5:SetPadding(c.Slot.Padding)
            s5:SetHorizontalAlignment(c.Slot.HorizontalAlignment)
            s5:SetVerticalAlignment(c.Slot.VerticalAlignment)
            copy:SetVisibility(c:GetVisibility())
        end
    end)
    if not made then line("PalishedNote", NOTE) end
    local p = {page = page, box = box, rows = {}, byKey = {}}
    local sample = child(common, "WBP_OptionSettings_Common_HideCraftExpLog")
    local rowClass = LoadAsset(ROW)
    for si, section in ipairs(SECTIONS) do
        line("PalishedSection" .. si, section[1])
        local holder = box -- where the section's rows go
        if section.picture then
            local image = StaticConstructObject(StaticFindObject(IMAGE), tree, FName("PalishedPicture" .. si))
            assert(valid(image), "Could not make a Palished picture")
            if section.beside then -- rows on the left, filling the width; the picture on the right, at the top
                local side = StaticConstructObject(StaticFindObject(HORIZONTAL), tree, FName("PalishedSide" .. si))
                local rows = StaticConstructObject(StaticFindObject(VERTICAL), tree, FName("PalishedRows" .. si))
                assert(valid(side) and valid(rows), "Could not make a Palished section")
                box:AddChildToVerticalBox(side)
                side:AddChildToHorizontalBox(rows):SetSize({SizeRule = FILL, Value = 1})
                local s7 = side:AddChildToHorizontalBox(image)
                s7:SetPadding({Left = 16, Top = 0, Right = 0, Bottom = 8})
                s7:SetVerticalAlignment(TOP)
                holder = rows
            else
                local s6 = box:AddChildToVerticalBox(image)
                s6:SetHorizontalAlignment(CENTER)
                s6:SetPadding({Left = 0, Top = 2, Right = 0, Bottom = 8})
            end
            if section.picture == "effigies" then
                p.effigies = {image = image, textures = {}}
            else
                local tex = import(page, section.picture)
                if tex then image:SetBrushFromTexture(tex, true) else image:SetVisibility(COLLAPSED) end
            end
        end
        for _, key in ipairs(section[2]) do
            local row = widgets:Create(page, rowClass, pc)
            assert(valid(row), "Could not make a Palished row")
            local s3 = holder:AddChildToVerticalBox(row)
            if valid(sample) then s3:SetPadding(sample.Slot.Padding) end
            row:SetInteractable(true)
            row.BP_PalTextBlock_Name:SetText(FText(LABELS[key]))
            local r = {key = key, row = row, choices = CHOICES[key]}
            p.rows[#p.rows + 1] = r
            p.byKey[key] = r
        end
    end
    fill(p, Config.read())
    -- at the end of the page's panels and first rows: the index our tab button will carry
    p.index = append(page.VerticalBoxs, box)
    append(page.FirstRows, p.rows[1].row.Button)
    pages[page:GetAddress()] = p
    -- once the rows have been built on screen, the values again (as Beryl settles its own rows)
    later(300, function() guard(function()
        if valid(page) and not page.SomethingChanged and pages[page:GetAddress()] == p then fill(p, Config.read()) end
    end) end)
    log("Palished tab: panel ready on Game Settings, " .. #p.rows .. " rows")
    return true
end

local function pageOf(tab)
    -- the tab bar's owner is the Settings window, whose Game Settings page is GameSettings
    local owner = tab:GetOuter()
    owner = valid(owner) and owner:GetOuter()
    local page = valid(owner) and owner.GameSettings
    return owner, valid(page) and pages[page:GetAddress()]
end

-- After the game set up the tabs of a menu: in Game Settings, our button after its own.
local function tabs(context)
    guard(function()
        if failure then return end
        local tab = context:get()
        if not valid(tab) then return end
        local owner, p = pageOf(tab)
        local mine
        for _, b in pairs(buttons) do
            if valid(b.tab) and valid(b.button) and b.tab:GetAddress() == tab:GetAddress() then mine = b end
        end
        local game = p and valid(p.page) and p.page:IsVisible()
        if not game then
            if mine then
                mine.button:SetVisibility(COLLAPSED)
                if valid(mine.last) then mine.last.Slot:SetPadding(mine.alone) end -- the game's last tab as the game has it
            end
            return
        end
        if #tab.ActiveTabs ~= p.index then
            once("Palished tab: the game has " .. #tab.ActiveTabs .. " tabs and " .. p.index .. " panels here; tab not shown")
            return
        end
        if not mine then
            local last = tab.ActiveTabs[#tab.ActiveTabs]
            local row = last:GetParent()
            local button = StaticFindObject(WIDGETS):Create(tab, last:GetClass(), StaticFindObject(UTILITY):GetLocalPlayerController(tab))
            assert(valid(button), "Could not make the Palished tab")
            -- after the game's last tab, before what follows it (the E key icon)
            local after, moved = indexOf(row, last), {}
            local function look(w) -- a HorizontalBox slot's settings, as plain values
                local s = w.Slot
                local p, z = s.Padding, s.Size
                return {w = w, padding = {Left = p.Left, Top = p.Top, Right = p.Right, Bottom = p.Bottom},
                    size = {Value = z.Value, SizeRule = z.SizeRule}, h = s.HorizontalAlignment, v = s.VerticalAlignment}
            end
            for i = row:GetChildrenCount() - 1, after + 1, -1 do
                table.insert(moved, 1, look(row:GetChildAt(i)))
                assert(row:RemoveChildAt(i), "Could not make room for the Palished tab")
            end
            local function put(w, from)
                local s = row:AddChildToHorizontalBox(w)
                s:SetPadding(from.padding); s:SetSize(from.size)
                s:SetHorizontalAlignment(from.h); s:SetVerticalAlignment(from.v)
            end
            local mould = look(last)
            put(button, mould)
            for _, m in ipairs(moved) do put(m.w, m) end
            -- the game's tabs keep a gap between them (their slots' padding); its last one has none, before the E icon:
            -- while ours follows it, it takes the gap of the first
            mine = {button = button, tab = tab, last = last, alone = mould.padding,
                between = look(tab.ActiveTabs[1]).padding}
            buttons[button:GetAddress()] = mine
        end
        if valid(mine.last) then mine.last.Slot:SetPadding(mine.between) end
        mine.owner = owner
        mine.button:SetName(FText(NAME), p.index)
        mine.button:SetVisibility(SELF)
        mine.button:SetTabActive(false)
        append(tab.ActiveTabs, mine.button)
    end)
end

-- A click on our tab: what the game does for its own (the Settings window's SwitchTabTo).
local function click(context)
    guard(function()
        local b = context:get()
        local mine = valid(b) and buttons[b:GetAddress()]
        if not mine or not valid(mine.owner) then return end
        mine.owner:SwitchTabTo(b.Index)
    end)
end

-- One of our rows changed: the page has something to apply, as the game's own rows say.
local function changed(context)
    guard(function()
        local control = context:get()
        if not valid(control) then return end
        local address = control:GetAddress()
        for _, p in pairs(pages) do
            if not p.filling and valid(p.page) then
                for _, row in ipairs(p.rows) do
                    local c = valid(row.row) and (row.choices and row.row.WBP_OptionSettings_ListContentLR or row.row.WBP_OptionSettings_ListContentSwitch)
                    if valid(c) and c:GetAddress() == address then
                        p.page.SomethingChanged = true
                        if row.choices then effigies(p) end
                        return
                    end
                end
            end
        end
    end)
end

-- The game applies its settings: ours go to config.lua; the effigy display follows at once.
local function apply(context)
    guard(function()
        local page = context:get()
        local p = valid(page) and pages[page:GetAddress()]
        if not p then return end
        local values = {}
        for _, row in ipairs(p.rows) do choice(row, values) end
        local saved, same = Config.read(), true
        for _, name in ipairs(Config.NAMES) do if saved[name] ~= values[name] then same = false end end
        if same then return end -- the game applied something else
        local ok, err = Config.save(values)
        if not ok then log("Palished tab: config.lua not saved (" .. tostring(err) .. ")"); return end
        local before = settings.collectionCount
        settings.collectionCount = values.collectionCount
        if before ~= values.collectionCount and onEffigies then onEffigies(values.collectionCount) end
        local off = {}
        for _, name in ipairs(Config.NAMES) do
            if values[name] == false or values[name] == "off" then off[#off + 1] = name end
        end
        log("Palished tab: config.lua saved; " .. (#off == 0 and "every feature on" or "off: " .. table.concat(off, ", "))
            .. "; effigies " .. values.collectionCount)
    end)
end

-- "Restore to Default" while our panel shows: our rows back to on and All (the game resets only the panel shown).
local function default(context)
    guard(function()
        local page = context:get()
        local p = valid(page) and pages[page:GetAddress()]
        if not p or not valid(p.box) or not p.box:IsVisible() then return end
        local values = {}
        for _, name in ipairs(Config.NAMES) do values[name] = Config.default(name) end
        fill(p, values)
    end)
end

-- RegisterHook looks the function up itself and throws when it is missing: one lookup of a /Game path (about 17 ms,
-- JEU.md), not two. A try that fails leaves the loader a reference to the callback, hence a few tries only.
local tries = {}
local function hook(path, fn)
    if hooked[path] then return true end
    if (tries[path] or 0) >= 6 then return false end
    tries[path] = (tries[path] or 0) + 1
    hooked[path] = pcall(RegisterHook, path, fn) or nil
    return hooked[path] == true
end

-- Built when the page exists; the hooks once their classes are loaded (the Settings window opens first).
local function adopt(page, again)
    if failure or not valid(page) or page:HasAnyFlags(0x30) then return end
    guard(function()
        hook(TAB .. ":SetupTabs", tabs)
        hook(CLICK, click)
        hook(PAGE .. ":ApplySettings", apply)
        hook(PAGE .. ":SetDefault", default)
        for _, path in ipairs(CHANGES) do hook(path, changed) end
        if not build(page) then
            if again then later(500, function() adopt(page, false) end) else once("Palished tab: the Game Settings page was not ready") end
        end
    end)
end

return function(timer, shared, effigies)
    later, settings, onEffigies = timer, shared, effigies
    RegisterLoadMapPreHook(function() pages, buttons = {}, {} end) -- handles of the world being left (JEU.md)
    NotifyOnNewObject(PAGE, function(page)
        later(100, function() adopt(page, true) end) -- after its Construct filled VerticalBoxs and FirstRows
    end)
    log("Loaded: a Palished tab in Settings, Game Settings")
end
