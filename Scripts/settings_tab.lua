-- A "Palished" tab in the game's Settings, Game Settings, after Common, Keyboard and Controller Pad: one row of the
-- game's own kind (WBP_OptionSettings_ListContent) per feature, ON/OFF, and the effigy display (All, Compact, Off).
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
local VERTICAL = "/Script/UMG.VerticalBox"
local NAME = "Palished"
local NOTE = "Changes apply the next time Palworld starts; the effigy display changes at once."
local ROWS = {
    {"repairKeys", "Repair keys: R and Ctrl+R at the repair bench"},
    {"durabilityBar", "Durability bar in the weapon tile"},
    {"unarmedTile", "Fist icon when you choose bare hands"},
    {"equipmentLayout", "Aligned equipment columns"},
    {"craftRing", "Smooth craft ring over workbenches"},
    {"craftTime", "Time left at workbenches"},
    {"compassSupplyDrops", "Supply drop pictures on the compass and the map"},
    {"compassBosses", "Nearby bosses on the compass"},
    {"bedCount", "Bed count leaves out Pals that never sleep"},
    {"collectionCount", "Effigies and notes above the money", choices = {"All", "Compact", "Off"}},
}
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
end

-- Our panel on a Game Settings page: a box like the Common one, with a title, the note and our rows.
local function build(page)
    if pages[page:GetAddress()] then return true end
    local common = page.VerticalBox_Common
    assert(valid(common), "No Common panel on the Game Settings page")
    if #page.VerticalBoxs < 2 or #page.FirstRows ~= #page.VerticalBoxs then return false end -- its Construct has not run yet
    local root = common:GetParent()
    local widgets = StaticFindObject(WIDGETS)
    local pc = StaticFindObject(UTILITY):GetLocalPlayerController(page)
    local box = StaticConstructObject(StaticFindObject(VERTICAL), page.WidgetTree, FName("VerticalBox_Palished"))
    assert(valid(box), "Could not make the Palished panel")
    local slot, place = root:AddChildToCanvas(box), common.Slot
    slot:SetAnchors(place:GetAnchors())
    slot:SetOffsets(place:GetOffsets())
    slot:SetAlignment(place:GetAlignment())
    slot:SetAutoSize(place:GetAutoSize())
    slot:SetZOrder(place:GetZOrder())
    box:SetVisibility(COLLAPSED)
    -- the title and the note, in the style of the Common panel's own title
    local header = child(common, "BP_PalTextBlock_C_1")
    local textClass = valid(header) and header:GetClass() or LoadAsset(TEXT)
    local function line(name, s, size)
        local t = StaticConstructObject(textClass, page.WidgetTree, FName(name))
        assert(valid(t), "Could not make a Palished title")
        local s2 = box:AddChildToVerticalBox(t)
        if valid(header) then
            t:SetFont(header.Font)
            if size then t.Font.Size = size; t:SetFont(t.Font) end
            t:SetColorAndOpacity(header.ColorAndOpacity)
            s2:SetPadding(header.Slot.Padding)
        end
        t:SetText(FText(s))
    end
    line("PalishedTitle", NAME)
    line("PalishedNote", NOTE, 14)
    local p = {page = page, box = box, rows = {}}
    local sample = child(common, "WBP_OptionSettings_Common_HideCraftExpLog")
    local rowClass = LoadAsset(ROW)
    for _, def in ipairs(ROWS) do
        local row = widgets:Create(page, rowClass, pc)
        assert(valid(row), "Could not make a Palished row")
        local s3 = box:AddChildToVerticalBox(row)
        if valid(sample) then s3:SetPadding(sample.Slot.Padding) end
        row:SetInteractable(true)
        row.BP_PalTextBlock_Name:SetText(FText(def[2]))
        p.rows[#p.rows + 1] = {key = def[1], row = row, choices = def.choices}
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
        for _, b in pairs(buttons) do if b.tab:GetAddress() == tab:GetAddress() and valid(b.button) then mine = b end end
        local game = p and valid(p.page) and p.page:IsVisible()
        if not game then
            if mine then mine.button:SetVisibility(COLLAPSED) end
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
            mine = {button = button, tab = tab}
            buttons[button:GetAddress()] = mine
        end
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
                    if valid(c) and c:GetAddress() == address then p.page.SomethingChanged = true; return end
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

local function hook(path, fn)
    if hooked[path] then return true end
    if not valid(StaticFindObject(path)) then return false end
    RegisterHook(path, fn)
    hooked[path] = true
    return true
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
