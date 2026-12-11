-- The shared "Mod Settings" tab of the game's Settings, Game Settings: contract version 1.
-- Written 2026-12-11 for PK's mods. The tab bar of Game Settings holds only a few tabs (Common, Keyboard, Controller Pad), so
-- a tab for each mod does not fit. PK (2026-12-11): one tab, "Mod Settings", where each installed mod of his adds a section;
-- no separate mod to install (a dependency): every mod carries this same file and works alone, and together they share the
-- tab. The sections, each opening with the mod's name and version, are the list of installed mods.
--
-- COPY THIS FILE UNCHANGED into each mod. Change it only by bumping the contract version above with a change that every
-- copy already out there can live with; then copy it to all the mods. Self-contained on purpose: it uses the loader's
-- globals only (StaticFindObject, StaticConstructObject, FName, FText, LoadAsset, print), never require.
--
-- Why it works with several copies: the loader gives each mod its own Lua state, so two copies never call each other and
-- share nothing but the game's objects. Every hook callback and game-thread timer runs on the game thread one after
-- another, never together, so "find it, else make it" inside one callback is atomic between mods. So all shared truth
-- lives in the game's widgets and arrays, found by name or by index; a copy keeps in its own memory only what it made.
--   * the panel: a VerticalBox named "VerticalBox_ModSettings", a child of the Common panel's parent canvas, with the
--     Common panel's layout, collapsed until the game shows it. Made by whichever copy comes first.
--   * a section: a VerticalBox named "ModSettings_<Key>" in the panel (Key = the mod's name with letters and digits only,
--     "Pak of Two" is "PakofTwo"), in the order of the keys, case ignored (the key is what the widget carries, so every
--     copy sorts the same way). It opens with a copy of the Common panel's yellow tips box reading
--     "<Name> <version>: <note>"; the mod adds its titles and rows below it.
--   * the tab button, labelled "Mod Settings": a clone of the game's last tab, placed after it, before the E key icon.
--     Made by the first copy that finds it missing; that copy (the maker) keeps it for the life of the Settings window.
--
-- What a mod calls (all inside its own guard: they raise on a failure of the game's objects):
--   local ModsTab = require("mods_tab")            -- or dofile; the contract is ModsTab.CONTRACT
--   ModsTab.section(page, name, version, note)     -- page: the Game Settings page (WBP_Control_Settings), once its Construct
--       has run (at least 100 ms after its creation is announced). Returns the section, true when new; the section and false
--       when the page has it already (a mod then builds nothing again); nil when the page is not ready (try again later).
--   ModsTab.title(page, section, widgetName, text)  -- a title in the style of the Common panel's, added to the section.
--       widgetName must be unique on the page: begin it with your Key.
--   ModsTab.ready(page, section, firstButton)      -- once your rows exist: firstButton is your first row's Button. Puts the
--       panel into the page's VerticalBoxs (and the button into FirstRows) when it is not there yet; when it is and your
--       section is now the first of the panel, the focus row becomes yours (the focus row is the first row of the first
--       section). Returns false when the page is not ready.
--   ModsTab.shown(page)                            -- true while the panel is the one on screen (for "Restore to Default":
--       each mod's own hook resets its own rows only when this is true).
--   ModsTab.tabs(tab)                              -- in your post-hook of WBP_OptionSettings_Tab:SetupTabs, tab = the
--       hooked object. Shows or hides the button, makes it when no copy has.
--   ModsTab.click(button)                          -- in your hook of the tab button's click (the game's
--       WBP_OptionSettings_TabButton ... CommonButtonBaseClicked); button = the hooked object. Only the maker answers, so a
--       click switches once.
--   ModsTab.forget()                               -- in your RegisterLoadMapPreHook: the handles of the world left.
-- Your own apply, "Restore to Default" and "changed" hooks stay yours, for your own rows only.
--
-- Living beside a tab of the old kind (a mod that makes a tab of its own at the end of the bar, as Pak of Two did): the
-- panel and the button go at the end where they are found. An old-style mod adds its panel after the tab count equals
-- the panel count and its button when the bar holds as many buttons as its panel's index, so it comes after "Mod
-- Settings" and keeps working. If an old-style panel stands before ours without a button, our button is not shown (said once).
local CONTRACT = 1
local ROOT = "/Game/Pal/Blueprint/UI/UserInterface/MainMenu/Option/"
local TEXT = "/Game/Pal/Blueprint/UI/PalTextBlock/BP_PalTextBlock.BP_PalTextBlock_C"
local WIDGETS = "/Script/UMG.Default__WidgetBlueprintLibrary"
local UTILITY = "/Script/Pal.Default__PalUtility"
local VERTICAL, IMAGE, OVERLAY = "/Script/UMG.VerticalBox", "/Script/UMG.Image", "/Script/UMG.Overlay"
local PANEL, SECTION, LABEL = "VerticalBox_ModSettings", "ModSettings_", "Mod Settings"
local COLLAPSED, SELF_HIT_TEST_INVISIBLE = 1, 4 -- ESlateVisibility

local M = {CONTRACT = CONTRACT, LABEL = LABEL}
local made = {} -- the button's address -> {button, tab, last, alone, between, owner}: only the buttons this copy made
local said = {}
local function once(s) if not said[s] then said[s] = true; print("[Mod Settings] " .. s .. "\n") end end

local function valid(o) return o ~= nil and o:IsValid() end
local function same(a, b) return valid(a) and valid(b) and a:GetAddress() == b:GetAddress() end
local function child(panel, name)
    for i = 0, panel:GetChildrenCount() - 1 do
        local c = panel:GetChildAt(i)
        if valid(c) and c:GetFName():ToString() == name then return c end
    end
end
local function indexOf(panel, widget)
    for i = 0, panel:GetChildrenCount() - 1 do
        if same(panel:GetChildAt(i), widget) then return i end
    end
end
-- The 0-based index of a widget in one of the game's arrays (TArray, 1-based here).
local function find(array, widget)
    for i = 1, #array do
        if same(array[i], widget) then return i - 1 end
    end
end
-- Adds to one of the game's arrays; checks that the element is really there. Returns the 0-based index the game uses.
local function append(array, value)
    local n = #array
    local grew = pcall(function() array[n + 1] = value end)
    assert(grew and #array == n + 1 and same(array[n + 1], value), "could not add to the game's list")
    return n
end
-- A box slot's look as plain values: the widget's slot is gone once it is removed from its box.
local function look(w)
    local s = w.Slot
    local p, z = s.Padding, s.Size
    return {w = w, Padding = {Left = p.Left, Top = p.Top, Right = p.Right, Bottom = p.Bottom},
        Size = {Value = z.Value, SizeRule = z.SizeRule},
        HorizontalAlignment = s.HorizontalAlignment, VerticalAlignment = s.VerticalAlignment}
end
local function dress(slot, from, withSize)
    slot:SetPadding(from.Padding)
    slot:SetHorizontalAlignment(from.HorizontalAlignment)
    slot:SetVerticalAlignment(from.VerticalAlignment)
    if withSize then slot:SetSize(from.Size) end
end
-- The game's minimum font size (Settings, Common: 0, 12, 16 or 18); 0 when it cannot be read.
local function minFontSize(context)
    local ok, size = pcall(function()
        return StaticFindObject(UTILITY):GetOptionSubsystem(context):GetUISettings().MinFontSize
    end)
    return ok and type(size) == "number" and size or 0
end
-- The page's Construct has run: its panels and first rows are filled, one first row for each panel.
local function pageReady(page) return #page.VerticalBoxs >= 2 and #page.FirstRows == #page.VerticalBoxs end
local function commonOf(page)
    local common = page.VerticalBox_Common
    assert(valid(common), "No Common panel on the Game Settings page")
    return common
end
local function panelOf(page)
    local root = commonOf(page):GetParent()
    return valid(root) and child(root, PANEL) or nil, root
end

-- A title in the style of the Common panel's (its font, colour and slot padding), or in the game's text class when the
-- panel has none to copy.
local textClass -- the game's text class, loaded once, only when the Common panel has no title to copy
function M.title(page, box, name, s)
    local header = child(commonOf(page), "BP_PalTextBlock_C_1")
    if not valid(header) and not valid(textClass) then textClass = LoadAsset(TEXT) end
    local class = valid(header) and header:GetClass() or textClass
    local t = StaticConstructObject(class, page.WidgetTree, FName(name))
    assert(valid(t), "Could not make a title")
    local slot = box:AddChildToVerticalBox(t)
    if valid(header) then
        t:SetFont(header.Font)
        t:SetColorAndOpacity(header.ColorAndOpacity)
        slot:SetPadding(header.Slot.Padding)
    end
    t:SetText(FText(s))
    return t
end

-- The yellow tips box of the Common panel, copied into the section with the heading as its text: its background, icon and
-- text, with their slots; the font is raised to the game's minimum font size. Returns false when it cannot be copied.
local function tipsBox(page, box, key, heading)
    local tips = child(commonOf(page), "Overlay_Language_Tips")
    if not valid(tips) then return false end
    local tree = page.WidgetTree
    local least = minFontSize(page)
    return pcall(function()
        local overlay = StaticConstructObject(StaticFindObject(OVERLAY), tree, FName(SECTION .. key .. "_Tips"))
        local slot = box:AddChildToVerticalBox(overlay)
        slot:SetPadding(tips.Slot.Padding)
        for i = 0, tips:GetChildrenCount() - 1 do
            local c = tips:GetChildAt(i)
            local copy
            if c:IsA(IMAGE) then
                copy = StaticConstructObject(StaticFindObject(IMAGE), tree, FName(SECTION .. key .. "_TipsImage" .. i))
                copy:SetBrush(c.Brush)
                copy:SetColorAndOpacity(c.ColorAndOpacity)
            else
                copy = StaticConstructObject(c:GetClass(), tree, FName(SECTION .. key .. "_TipsText" .. i))
                copy:SetFont(c.Font)
                if copy.Font.Size < least then copy.Font.Size = least; copy:SetFont(copy.Font) end
                copy:SetColorAndOpacity(c.ColorAndOpacity)
                copy:SetText(FText(heading))
            end
            local s = overlay:AddChildToOverlay(copy)
            dress(s, c.Slot) -- an overlay slot has no Size
            copy:SetVisibility(c:GetVisibility())
        end
    end)
end

-- A mod's section of the panel: made when missing (and the panel with it). See the head of the file.
function M.section(page, name, version, note)
    local key = name:gsub("[^%w]", "")
    assert(key ~= "", "A mod's name needs a letter or a digit")
    if not pageReady(page) then return nil end -- its Construct has not run yet: not touched
    local common = commonOf(page)
    local panel, root = panelOf(page)
    if not panel then
        local tree = page.WidgetTree
        panel = StaticConstructObject(StaticFindObject(VERTICAL), tree, FName(PANEL))
        assert(valid(panel), "Could not make the Mod Settings panel")
        local slot, place = root:AddChildToCanvas(panel), common.Slot
        slot:SetLayout(place:GetLayout()) -- anchors, offsets and alignment, as the Common panel's
        slot:SetAutoSize(place:GetAutoSize())
        slot:SetZOrder(place:GetZOrder())
        panel:SetVisibility(COLLAPSED)
    end
    local name_ = SECTION .. key
    local have = child(panel, name_)
    if have then return have, false end
    local box = StaticConstructObject(StaticFindObject(VERTICAL), page.WidgetTree, FName(name_))
    assert(valid(box), "Could not make a Mod Settings section")
    -- among the sections there, in the order of the keys: the later ones come out and go back after ours, with their look
    local at, lower = panel:GetChildrenCount(), key:lower()
    for i = 0, at - 1 do
        local c = panel:GetChildAt(i)
        local k = valid(c) and c:GetFName():ToString()
        if k and k:sub(1, #SECTION) == SECTION and k:sub(#SECTION + 1):lower() > lower then at = i; break end
    end
    local moved = {}
    for i = panel:GetChildrenCount() - 1, at, -1 do
        table.insert(moved, 1, look(panel:GetChildAt(i)))
        assert(panel:RemoveChildAt(i), "Could not make room for a Mod Settings section")
    end
    panel:AddChildToVerticalBox(box)
    for _, m in ipairs(moved) do dress(panel:AddChildToVerticalBox(m.w), m, true) end
    local heading = name
    if version and version ~= "" then heading = heading .. " " .. version end
    if note and note ~= "" then heading = heading .. ": " .. note end
    if not tipsBox(page, box, key, heading) then M.title(page, box, SECTION .. key .. "_Title", heading) end
    return box, true
end

-- The mod's rows exist: the panel goes into the page's lists, or the focus row changes hands.
function M.ready(page, section, first)
    local panel = panelOf(page)
    assert(valid(panel) and valid(section) and same(section:GetParent(), panel), "The section is not in the Mod Settings panel")
    local i = find(page.VerticalBoxs, panel)
    if not i then
        if not pageReady(page) then return false end
        append(page.VerticalBoxs, panel)
        append(page.FirstRows, first)
        return true
    end
    if same(panel:GetChildAt(0), section) then -- the focus row is the first row of the first section
        page.FirstRows[i + 1] = first
        assert(same(page.FirstRows[i + 1], first), "could not change the game's first row")
    end
    return true
end

-- The panel is the one on screen.
function M.shown(page)
    local panel = panelOf(page)
    return valid(panel) and panel:IsVisible() or false
end

local function pageOf(tab)
    -- the tab bar's owner is the Settings window, whose Game Settings page is GameSettings
    local owner = tab:GetOuter()
    owner = valid(owner) and owner:GetOuter()
    local page = valid(owner) and owner.GameSettings
    return owner, valid(page) and page or nil
end
local function madeOn(tab)
    for _, b in pairs(made) do
        if valid(b.tab) and valid(b.button) and same(b.tab, tab) then return b end
    end
end
local function hide(mine)
    mine.button:SetVisibility(COLLAPSED)
    if valid(mine.last) then mine.last.Slot:SetPadding(mine.alone) end -- the game's last tab as the game has it
end
local function listed(array, widget) return find(array, widget) ~= nil end
-- A button of ours that a copy made earlier: in the tab row, of the game's tab class, with the panel's index, in neither
-- of the game's lists (the tabs of this menu, all its tabs). The game's tab button keeps its label where this file
-- cannot read it with certainty, so the index and the lists say which it is.
local function existing(tab, last, index)
    local row = last:GetParent()
    local class = last:GetClass()
    local ok, all = pcall(function() return tab.Tabs end) -- every tab of the game's bar, shown or not
    if not ok then all = nil end
    for i = 0, row:GetChildrenCount() - 1 do
        local c = row:GetChildAt(i)
        if valid(c) and same(c:GetClass(), class) and c.Index == index and not listed(tab.ActiveTabs, c)
            and not (all and listed(all, c)) then
            return c
        end
    end
end
-- The button, made as the game's: a clone of its last tab, after it, before what follows it (the E key icon).
local function make(tab, last)
    local row = last:GetParent()
    local button = StaticFindObject(WIDGETS):Create(tab, last:GetClass(), StaticFindObject(UTILITY):GetLocalPlayerController(tab))
    assert(valid(button), "Could not make the Mod Settings tab")
    local after, moved = indexOf(row, last), {}
    for i = row:GetChildrenCount() - 1, after + 1, -1 do -- a HorizontalBox has no insert
        table.insert(moved, 1, look(row:GetChildAt(i)))
        assert(row:RemoveChildAt(i), "Could not make room for the Mod Settings tab")
    end
    local mould = look(last)
    dress(row:AddChildToHorizontalBox(button), mould, true)
    for _, m in ipairs(moved) do dress(row:AddChildToHorizontalBox(m.w), m, true) end
    -- the game's tabs keep a gap between them (their slots' padding); its last one has none, before the E icon:
    -- while ours follows it, it takes the gap of the first
    local mine = {button = button, tab = tab, last = last, alone = mould.Padding, between = look(tab.ActiveTabs[1]).Padding}
    made[button:GetAddress()] = mine
    return mine
end

-- After the game set up the tabs of a menu (the hook runs in every copy, one after another).
function M.tabs(tab)
    if not valid(tab) then return end
    local owner, page = pageOf(tab)
    local panel = page and panelOf(page)
    local index = valid(panel) and find(page.VerticalBoxs, panel)
    local mine = madeOn(tab)
    if not (index and page:IsVisible()) then -- not the Game Settings menu: the maker takes its button out of the bar
        if mine then hide(mine) end
        return
    end
    local count = #tab.ActiveTabs
    if count > index then return end -- the place is taken: our button, put there by the copy whose hook came first
    if count < index then
        once("Mod Settings tab: the game has " .. count .. " tabs and the panel is number " .. index .. "; tab not shown")
        return
    end
    local last = tab.ActiveTabs[count]
    if not mine then
        if existing(tab, last, index) then return end -- another copy made it: it manages it
        mine = make(tab, last)
    end
    if valid(mine.last) then mine.last.Slot:SetPadding(mine.between) end
    mine.owner = owner
    mine.button:SetName(FText(LABEL), index)
    mine.button:SetVisibility(SELF_HIT_TEST_INVISIBLE)
    mine.button:SetTabActive(false)
    append(tab.ActiveTabs, mine.button)
end

-- A click on the tab: what the game does for its own (the Settings window's SwitchTabTo), from the maker only.
function M.click(button)
    local mine = valid(button) and made[button:GetAddress()]
    if not mine or not valid(mine.button) or not valid(mine.owner) then return end
    mine.owner:SwitchTabTo(button.Index)
end

-- A map loads: the handles of the world left (JEU.md) are forgotten.
function M.forget() made = {} end

return M
