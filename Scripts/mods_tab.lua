-- The shared "Mod Settings" menu of the game's Settings window: contract version 3.
-- Written 2026-12-11 for PK's mods. PK's decision (his words): "just make a new here setting, and put the tabs of each mods on
-- top. We will have a second row, because i will have around 8 to 10 mods. And it will cleanly install itself underneath the
-- first row, at 4 tabs only." So: a new entry "Mod Settings" in the LEFT column of the Settings window (WBP_OptionSettings),
-- directly under Controls. Its page has one tab for each installed mod of his, named for the mod, sorted by name; the first 5
-- tabs make row 1, the next 4 row 2, each centred under a gap of row 1. A click on a tab (or Q/E) shows that mod's panel alone:
-- the mod's yellow note line ("<Name> <version>: <note>"), then its titles and rows. At most 9 mods have a tab (a 10th has
-- none and the log says so once). This replaces contract 1 (one "Mod Settings" tab inside Game Settings with every section
-- stacked in it), which never left PK's own game; PK rejected it as disorganised.
--
-- COPY THIS FILE UNCHANGED into each mod. Change it only by bumping the contract version above, with a change every copy
-- out there can live with; other mods can adopt it in their own releases. Self-contained on purpose: loader globals only (StaticFindObject,
-- StaticConstructObject, FName, FText, print), never require, no timer, no RegisterHook of its own: the mod registers the
-- hooks this file lists (M.hooks()) with its own bounded RegisterHook helper and gives the file the timing (below).
--
-- Why it works with several copies: the loader gives each mod its own Lua state, so two copies never call each other and
-- share nothing but the game's objects. Hook callbacks and game-thread timers run on the game thread one after another, never
-- together, so "find it, else make it" inside one callback is atomic between mods. All shared truth lives in the game's
-- widgets, found by name or by the game's own fixed lists; a copy keeps in its own memory only the Settings window it last
-- saw (for the hooks, which give an object of the window or of its parts). No mod owns anything: whichever copy comes first
-- makes the left button, the page, the rows of tabs; the others find them. A widget removed from the tree and added back runs
-- the game's Construct again (a row resets its label), so a page, a panel or a row is NEVER moved; tab buttons have no
-- Construct override and may be moved.
--   * the left button: a clone of the game's Controls button (class WBP_OptionSettings_MenuButton_C), last child of the
--     window's left column (the parent of WBP_OptionSettings_MenuButton_Key), with its slot padding. A Blueprint clone cannot
--     be given a name, so it is found as: of that class, in that column, none of the five the window holds as variables
--     (Graphic, Sound, Game, Other, Key). The game's official "Mod Management" button lives in another box and is not touched.
--   * the page: a plain VerticalBox named "ModSettingsPage", added with the window's WBP_PalCommonScrollList:AddWidget beside
--     the game's five pages (the window has no menu index: it finds the shown page by IsVisible on its five page variables,
--     so this file shows and hides its page itself, with visibility 4 / 1, as the game does).
--   * a mod's panel: a VerticalBox "ModPanel_<Key>" in the page (Key = the mod's name with letters and digits only, "Pak of Two"
--     is "PakofTwo"), added in order of arrival, never moved, collapsed unless its tab is the one shown. Its first child is a
--     collapsed text "ModPanel_<Key>_Name" that holds the mod's name (the tabs read the list of mods from it); then the yellow
--     tips box, copied from Game Settings' Common panel; the mod adds its titles and rows below.
--   * the tabs: ONE row of 5 inside the bar's HorizontalBox_0 (a HorizontalBox "ModSettingsTabRow1" between the game's tabs
--     and the E key icon, collapsed except on our page; so a tab button of a mod of the old kind in that bar can never be taken
--     for ours) and a second one, "ModSettingsTabRow2", in the bar's root canvas under it, shifted half a tab to the right.
--     Buttons are clones of the game's tab class, never moved. The window's SetupTabs knows only its 3 designer tabs, so our
--     page does not use ActiveTabs: the shown tab is the bar's own Current (an int, shared by all copies) and a tab button
--     is lit with SetTabActive. While our page shows, the game's 3 tabs and every tab-class button of an old-style mod in
--     that bar are collapsed (they show themselves again at the next SetupTabs), the Q/E icons stay.
--   * the bar's VerticalBoxSlot grows from 0.08 to 0.14 while row 2 has tabs (else the page covers row 2); 0.08 again when a
--     game page shows (SetupTabs) or our page is left.
--   * Restore to Default does nothing on our page (the game's SetDefaultAction acts only for its own pages): its guide
--     (BP_PalTextBlock_Default, WBP_PalKeyGuideIcon_Default) is hidden here, as the game's Other page does, and given back when
--     a game page shows.
--
-- What a mod calls. Each raises on a failure of the game's objects. Wire them so that an error here does not turn off the mod
-- and an error in the mod does not stop the shared menu: ModsTab.window and ModsTab.hooks() in a guard of their own (Palished:
-- its "shared" guard), section, title, ready and your rows in the mod's build guard (an error in section or ready is then the
-- mod's panel off until the game restarts: wrap them apart if that matters to you). Never call them from a hook callback that
-- loads or hooks (JEU.md: no LoadAsset, no RegisterHook inside a Blueprint hook); a timer is the place.
-- Three rules for a mod's own code in the page:
--   * Shared widgets need stable names beginning with the mod's key. Use ModsTab.make(owner, class, name)
--     for them. It checks collisions in the shared WidgetTree and adds "_g<number>" when necessary.
--     Use ModsTab.makePrivate(owner, class) for widgets held only by reference. Let Unreal choose those names.
--   * Never trust your own record of "I built this window" by the window's address: closed widgets' memory goes to new objects
--     (PALISHED.md). Keep the record only if your panel is valid and ModsTab.section(...) answers the same panel with created
--     false; a section made again (created true) means the window was built anew: build your rows again, drop the old record.
--     Reset your records when NotifyOnNewObject announces a new window, and on a map load.
--   * The ExecuteUbergraph hook of ListContentSwitch / ListContentLR fires on HOVER too, not only on a change (Pak of Two's
--     options.lua notes it): remember each row's shown value and call ModsTab.changed only when it really moved.
--   local ModsTab = require("mods_tab")            -- or dofile; the contract is ModsTab.CONTRACT == 3
--   ModsTab.window(owner)                    -- owner: the Settings window (WBP_OptionSettings_C). In a timer about 100 ms
--       after its creation is announced (NotifyOnNewObject on the class), and again 100 ms after any call of its
--       ResetInnerSettingWidgets if that hook fires (unproven). Finds or makes the left button, the page and the shared widgets;
--       true when they are there, nil when the window is not built yet (try again later; said once in the log).
--   ModsTab.section(owner, name, version, note)  -- the mod's panel. Returns the panel and true when new; the panel and false
--       when it is there already (a build of yours, or of a mod with the same key: leave it alone, do not add rows again); nil
--       when the window is not ready. Keys must differ between PK's mods ("Pak of Two" and "PakOfTwo" are one panel).
--   ModsTab.title(owner, panel, widgetName, text) -- a title in the style of Game Settings' Common titles, added to the panel.
--       widgetName must be unique in the window: begin it with your Key.
--   ModsTab.titlePrivate(owner, panel, text) -- the same title style, named by Unreal; held only by reference.
--   ModsTab.ready(owner, panel)              -- once your rows exist: the mod's tab appears (the list of mods is sorted again).
--       Call section, title, your rows and ready in ONE game-thread callback.
--   ModsTab.changed(owner)                   -- a row of yours changed: marks the window's GameSettings page changed, so the
--       game asks "apply?" when the window closes. Your own apply stays yours: save in your post-hook of
--       WBP_Control_Settings:ApplySettings (the game calls it on its pages when the player confirms), found through the window
--       (owner.GameSettings is that page); nothing is asked when the player declines.
--   ModsTab.shown(owner)                     -- true while our page is the one on screen.
--   ModsTab.hooks()                          -- the list {{path = ..., fn = function(context) end}, ...} the mod registers once
--       each, with its own bounded RegisterHook helper (a hook whose class is not loaded yet throws: try again later, a few
--       times; from a timer). The callbacks are made once, guard themselves and say an error once. They are: the left button's
--       click, hover and Construct (the label), the five game left buttons' clicks (the page is left), the tab bar's
--       SetupTabs, the tab button's click, the window's NextTab and PreTab (Q/E) and BackAction (gamepad B). All are
--       post-hooks (a RegisterHook with one callback is a post-hook on this loader, JEU.md). Q/E: every copy answers, the first
--       one in the frame steps (the game's frame counter is written in a hidden text of the page), the others find that done.
--       NOT in the list: the window's ResetInnerSettingWidgets (the game builds its pages again, after clearing the scroll
--       list): each mod registers it itself, and again 100 ms after a call runs window() and its build (check your panel's
--       parent, see the rules above), or the mod's panel is lost with the old page. Whether that hook fires is unproven.
--   ModsTab.forget()                         -- in your RegisterLoadMapPreHook: the window of the world left is forgotten.
--
-- Living beside others:
--   * Mods of the old kind (a tab of their own in Game Settings, as the published Pak of Two "Pak of Two" tab, or Palished
--     1.4.0-beta's) keep working there as today: this file never touches Game Settings' tabs or panels except to read the
--     Common panel's styles, and it hides their tab buttons only while our page shows (they put themselves back at each
--     SetupTabs). Both UIs exist until every mod has moved.
--   * Contracts 2 and 3 coexist in either load order: shared page, panel, name marker, tab rows and stamp keep
--     their names and collision checks. All named make/title calls keep v2 behavior. v3 only adds explicit
--     private constructors and uses them for tips and mod-local content, which no copy discovers by name.
--     A mod using the private APIs needs its own v3 copy; other mods may keep their unchanged v2 copy.
--   * Contract 1 (never shipped; in PK's own game only): its copies add a "Mod Settings" tab to Game Settings with their own
--     names ("VerticalBox_ModSettings", "ModSettings_<Key>"); this file's names differ ("ModSettingsPage", "ModPanel_<Key>"), so
--     the two do not meet. Replace every copy.
--   * At most 9 tabs: 5 in row 1, 4 in row 2. A 10th mod (sorted by name, case ignored) gets none.
-- Unproven in the game (each step is guarded and says once, with the numbers, what failed): that the clone of the left button
-- keeps its label after its Construct (the Construct hook sets it again); that RegisterHook fires on ResetInnerSettingWidgets;
-- that WBP_PalCommonScrollList:AddWidget takes a plain VerticalBox (else, or when it wraps the page, AddChild on the pages'
-- parent); that the clone is reached by Down from Controls; that 'Set Tab Action' is callable from Lua and Q/E then step once;
-- that GetFrameCount, GetCurrentInputType (CommonInputSubsystem) and IsAnimationPlaying are callable from Lua (each failing
-- one is said once, with what the game answered); whether a Settings window is ever reused (the log says so, once); that a HorizontalBox
-- in the bar's canvas shows and is clickable; the width of the tabs (computed from the viewport, 280 at most) and of the key
-- icon; that a Create'd widget is accepted in a box of the window; gamepad B on our left button (the game's BackAction ignores
-- it: our hook moves the focus to Controls, so a second B closes the window; one more press than the game's own pages; only
-- for a gamepad, and not when the focus reached our button in that very press: B from a row lands on Mod Settings).
local CONTRACT = 3
local ROOT = "/Game/Pal/Blueprint/UI/UserInterface/MainMenu/Option/"
local WINDOW = ROOT .. "WBP_OptionSettings.WBP_OptionSettings_C"
local MENU = ROOT .. "WBP_OptionSettings_MenuButton.WBP_OptionSettings_MenuButton_C"
local TAB = ROOT .. "WBP_OptionSettings_Tab.WBP_OptionSettings_Tab_C"
local TAB_BUTTON = ROOT .. "WBP_OptionSettings_TabButton.WBP_OptionSettings_TabButton_C"
local TEXT = "/Game/Pal/Blueprint/UI/PalTextBlock/BP_PalTextBlock.BP_PalTextBlock_C"
local WIDGETS = "/Script/UMG.Default__WidgetBlueprintLibrary"
local LAYOUT = "/Script/UMG.Default__WidgetLayoutLibrary"
local STATICS = "/Script/Engine.Default__GameplayStatics"
local KISMET = "/Script/Engine.Default__KismetSystemLibrary"
local SUBSYSTEMS = "/Script/Engine.Default__SubsystemBlueprintLibrary"
local COMMON_INPUT = "/Script/CommonInput.CommonInputSubsystem"
local UTILITY = "/Script/Pal.Default__PalUtility"
local VERTICAL, HORIZONTAL = "/Script/UMG.VerticalBox", "/Script/UMG.HorizontalBox"
local IMAGE, OVERLAY, TEXTBLOCK = "/Script/UMG.Image", "/Script/UMG.Overlay", "/Script/UMG.TextBlock"
local PAGE, PANEL, NAMED, STAMP = "ModSettingsPage", "ModPanel_", "_Name", "ModSettingsStamp"
local ROW1, ROW2 = "ModSettingsTabRow1", "ModSettingsTabRow2"
local LABEL = "Mod Settings"
local COLLAPSED, SELF_HIT_TEST_INVISIBLE = 1, 4 -- ESlateVisibility
local AUTOMATIC, FILL = 0, 1 -- ESlateSizeRule
local PER_ROW, ROWS = 5, 2
local MAX = PER_ROW + 4 -- tabs in all: row 2 holds one fewer than row 1, each under a gap
local TAB_H, GAP, ICON_PAD, LEFT, TOP = 36, 1, 20, 24, 16 -- the game's tab height, gap, icon padding, bar offsets
local BAR, BAR_TALL = 0.08, 0.14 -- the bar's VerticalBoxSlot size value, alone and with a second row
local SETTINGS_LEFT, SETTINGS_RIGHT, TAB_W, TAB_MIN = 520, 40, 280, 120
local PAGES = {"GraphicSettings", "AudioSettings", "GameSettings", "OtherSettings", "KeySettings"}
local DESIGNER = {"WBP_OptionSettings_MenuButton_Graphic", "WBP_OptionSettings_MenuButton_Sound", "WBP_OptionSettings_MenuButton_Game",
    "WBP_OptionSettings_MenuButton_Other", "WBP_OptionSettings_MenuButton_Key"}
local GAME_CLICKS = { -- the window's own functions for its five left buttons
    "BndEvt__WBP_OptionSettings_WBP_OptionSettings_MenuButton_Graphic_K2Node_ComponentBoundEvent_0_OnClicked__DelegateSignature",
    "BndEvt__WBP_OptionSettings_WBP_OptionSettings_MenuButton_Sound_K2Node_ComponentBoundEvent_1_OnClicked__DelegateSignature",
    "BndEvt__WBP_OptionSettings_WBP_OptionSettings_MenuButton_Control_K2Node_ComponentBoundEvent_2_OnClicked__DelegateSignature",
    "BndEvt__WBP_OptionSettings_WBP_OptionSettings_MenuButton_Other_K2Node_ComponentBoundEvent_3_OnClicked__DelegateSignature",
    "BndEvt__WBP_OptionSettings_WBP_OptionSettings_MenuButton_Key_K2Node_ComponentBoundEvent_4_OnClicked__DelegateSignature"}
local MENU_HOVER = "BndEvt__WBP_OptionSettings_MenuButton_WBP_PalInvisibleButton_K2Node_ComponentBoundEvent_0_CommonButtonBaseClicked__DelegateSignature" -- OnButtonBaseHovered
local MENU_CLICK = "BndEvt__WBP_OptionSettings_MenuButton_WBP_PalInvisibleButton_K2Node_ComponentBoundEvent_2_CommonButtonBaseClicked__DelegateSignature"
local TAB_CLICK = "BndEvt__WBP_OptionSettings_TabButton_WBP_PalCommonButton_K2Node_ComponentBoundEvent_0_CommonButtonBaseClicked__DelegateSignature"

local M = {CONTRACT = CONTRACT, LABEL = LABEL, MAX = MAX}
local seen -- the Settings window of the last window() this copy ran (the hooks give a part of it, not the window)
local said = {}
local function once(s) if not said[s] then said[s] = true; print("[Mod Settings] " .. s .. "\n") end end

local function valid(o) return o and o:IsValid() or false end
local function same(a, b) return valid(a) and valid(b) and a:GetAddress() == b:GetAddress() end
-- A widget's name without the "_g<number>" that make() adds when an older widget of the name is still in the tree.
local function nameOf(w) return (w:GetFName():ToString():gsub("_g%d+$", "")) end
-- A widget made in the window's tree. A widget of the same name left there by an earlier build of the window (the window
-- reused: unproven) would be destroyed and rebuilt in place by the engine, which asserts when it is mid-GC; so a name that is
-- taken gets a "_g<number>" (nameOf reads it off again). The lookup is by path in the tree; if it fails, the plain name is used.
local function make(owner, class, name)
    local made = name
    for i = 1, 50 do
        local ok, taken = pcall(function()
            local full = owner.WidgetTree:GetFullName()
            return valid(StaticFindObject((full:match("^%S+%s+(.+)$") or full) .. "." .. made))
        end)
        if not (ok and taken) then break end
        made = name .. "_g" .. i
        once("a widget named " .. name .. " is left in the window's tree (the window is reused): made again as " .. made)
    end
    return StaticConstructObject(class, owner.WidgetTree, FName(made))
end
M.make = function(owner, class, name) return make(owner, class, name) end
-- No name lookup: Unreal allocates a unique name in this tree. Only for widgets held by reference.
local function makePrivate(owner, class)
    return StaticConstructObject(class, owner.WidgetTree)
end
M.makePrivate = makePrivate
local function child(panel, name)
    for i = 0, panel:GetChildrenCount() - 1 do
        local c = panel:GetChildAt(i)
        if valid(c) and nameOf(c) == name then return c end
    end
end
-- A step that may fail without the rest going down: said once, with its name and what the game answered.
local function step(name, fn)
    local ok, err = pcall(fn)
    if not ok then once("step '" .. name .. "' failed: " .. tostring(err)) end
    return ok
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
local function pc(context) return StaticFindObject(UTILITY):GetLocalPlayerController(context) end

-- The window's parts this file works with, found through the game's own variables (a widget of a Blueprint that is not a
-- variable has no name on the window). nil and the reason when something is not there yet.
local function parts(owner)
    if not valid(owner) then return nil, "no window" end
    local key, game, tab, list, canvas = owner.WBP_OptionSettings_MenuButton_Key, owner.GameSettings, owner.WBP_OptionSettings_Tab,
        owner.WBP_PalCommonScrollList, owner.CanvasPanel_Settings
    if not (valid(key) and valid(game) and valid(tab) and valid(list) and valid(canvas)) then return nil, "the window's variables are not there" end
    local menu, scroll = key:GetParent(), game:GetParent()
    if not (valid(menu) and valid(scroll)) then return nil, "the game's pages are not placed" end
    local first = tab.Tabs[1]
    local row = valid(first) and first:GetParent()
    local root = valid(row) and row:GetParent()
    if not valid(root) then return nil, "the tab bar is not set up" end
    local h = {owner = owner, key = key, game = game, tab = tab, list = list, canvas = canvas, menu = menu, scroll = scroll,
        row = row, root = root, tabClass = first:GetClass()}
    for _, c in ipairs({scroll, scroll:GetParent()}) do
        local p = valid(c) and child(c, PAGE)
        if p then h.page = p; break end
    end
    return h
end
-- Our left button: of the Controls button's class, in its column, none of the window's five.
local function buttonOf(h)
    local class = h.key:GetClass()
    for i = 0, h.menu:GetChildrenCount() - 1 do
        local c = h.menu:GetChildAt(i)
        if valid(c) and same(c:GetClass(), class) then
            local theirs = false
            for _, v in ipairs(DESIGNER) do if same(c, h.owner[v]) then theirs = true end end
            if not theirs then return c end
        end
    end
end
local function label(button)
    if valid(button) and valid(button.BP_PalTextBlock_Name) then button.BP_PalTextBlock_Name:SetText(FText(LABEL)) end
end
local function shown(h) return valid(h.page) and h.page:IsVisible() end

-- A title in the style of Game Settings' Common titles (its font, colour and slot padding), or in the game's text class when
-- that panel has none to copy.
local textClass -- the game's text class, loaded once, only when the Common panel has no title to copy
local function title(owner, box, name, s, construct)
    local common = owner.GameSettings.VerticalBox_Common
    assert(valid(common), "No Common panel on the Game Settings page")
    local header = child(common, "BP_PalTextBlock_C_1")
    if not valid(header) and not valid(textClass) then textClass = LoadAsset(TEXT) end
    local class = valid(header) and header:GetClass() or textClass
    local t = construct(owner, class, name)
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

function M.title(owner, box, name, s) return title(owner, box, name, s, make) end
function M.titlePrivate(owner, box, s) return title(owner, box, nil, s, makePrivate) end

-- The yellow tips box of the Common panel, copied into the panel with the heading as its text: its background, icon and text,
-- with their slots; the font is raised to the game's minimum font size. Returns false when it cannot be copied.
local function tipsBox(owner, box, heading)
    local tips = child(owner.GameSettings.VerticalBox_Common, "Overlay_Language_Tips")
    if not valid(tips) then return false end
    local least = 0
    local ok, size = pcall(function() return StaticFindObject(UTILITY):GetOptionSubsystem(owner):GetUISettings().MinFontSize end)
    if ok and type(size) == "number" then least = size end
    return pcall(function()
        local overlay = makePrivate(owner, StaticFindObject(OVERLAY))
        local slot = box:AddChildToVerticalBox(overlay)
        slot:SetPadding(tips.Slot.Padding)
        for i = 0, tips:GetChildrenCount() - 1 do
            local c = tips:GetChildAt(i)
            local copy
            if c:IsA(IMAGE) then
                copy = makePrivate(owner, StaticFindObject(IMAGE))
                copy:SetBrush(c.Brush)
                copy:SetColorAndOpacity(c.ColorAndOpacity)
            else
                copy = makePrivate(owner, c:GetClass())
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

-- The mods with a panel in the page: {panel, key, name}, sorted by name (case ignored), the key breaking a tie.
local function mods(h)
    local list = {}
    for i = 0, h.page:GetChildrenCount() - 1 do
        local c = h.page:GetChildAt(i)
        local key = valid(c) and nameOf(c):match("^" .. PANEL .. "(%w+)$")
        if key then
            local n = child(c, PANEL .. key .. NAMED)
            list[#list + 1] = {panel = c, key = key, name = valid(n) and n:GetText():ToString() or key}
        end
    end
    table.sort(list, function(a, b)
        local x, y = a.name:lower(), b.name:lower()
        if x ~= y then return x < y end
        return a.key < b.key
    end)
    return list
end

-- The two rows of tab buttons, made when missing. Row 1 sits in the bar's HorizontalBox_0 before the E key icon (the icon
-- is the last child there: it is taken out and put back, as contract 1 did for its button; a key icon's Construct runs
-- again); row 2 in the bar's root canvas.
local function rowOne(h)
    local have = child(h.row, ROW1)
    if have then return have end
    local box = make(h.owner, StaticFindObject(HORIZONTAL), ROW1)
    assert(valid(box), "Could not make the first row of tabs")
    local n = h.row:GetChildrenCount()
    local last = n > 0 and h.row:GetChildAt(n - 1)
    local moved
    if valid(last) and not same(last:GetClass(), h.tabClass) then
        moved = look(last)
        assert(h.row:RemoveChildAt(n - 1), "Could not make room for the tabs")
    end
    h.row:AddChildToHorizontalBox(box):SetSize({Value = 1, SizeRule = AUTOMATIC})
    box:SetVisibility(COLLAPSED)
    if moved then dress(h.row:AddChildToHorizontalBox(moved.w), moved, true) end
    return box
end
local function rowTwo(h)
    local have = child(h.root, ROW2)
    if have then return have end
    local box = make(h.owner, StaticFindObject(HORIZONTAL), ROW2)
    assert(valid(box), "Could not make the second row of tabs")
    h.root:AddChildToCanvas(box):SetAutoSize(true)
    box:SetVisibility(COLLAPSED)
    return box
end
-- Our tab buttons in tab order (row 1, then row 2), made up to n.
local function buttons(h, n)
    local out, rows = {}, {child(h.row, ROW1), child(h.root, ROW2)}
    for r = 1, ROWS do
        local box = rows[r]
        for i = 0, valid(box) and box:GetChildrenCount() - 1 or -1 do out[#out + 1] = box:GetChildAt(i) end
    end
    for i = #out + 1, n do
        local box = i <= PER_ROW and rowOne(h) or rowTwo(h)
        local b = StaticFindObject(WIDGETS):Create(h.owner, h.tabClass, pc(h.owner))
        assert(valid(b), "Could not make a tab")
        box:AddChildToHorizontalBox(b)
        b:SetVisibility(SELF_HIT_TEST_INVISIBLE)
        b:SetTabActive(false)
        out[#out + 1] = b
    end
    return out
end

-- The width of one tab: what fits 5 in the width of the settings area, 280 at most (the game's own). The numbers behind it
-- go to the log once, so a first look in the game settles the guesses.
local function icon(h)
    local ok, w = pcall(function() return h.row:GetChildAt(0):GetDesiredSize().X end)
    return ok and type(w) == "number" and w > 0 and w or 36
end
local function fit(h, list)
    local ok, x, scale = pcall(function()
        local lib = StaticFindObject(LAYOUT)
        return lib:GetViewportSize(h.owner).X, lib:GetViewportScale(h.owner)
    end)
    local avail = 1920 - SETTINGS_LEFT - SETTINGS_RIGHT -- the game's reference width, when the viewport cannot be read
    if ok and type(x) == "number" and type(scale) == "number" and scale > 0 then avail = x / scale - SETTINGS_LEFT - SETTINGS_RIGHT end
    local ic = icon(h)
    local w = math.floor((avail - LEFT - 2 * (ic + ICON_PAD) - (PER_ROW - 1) * GAP) / PER_ROW)
    w = math.max(TAB_MIN, math.min(TAB_W, w))
    local failed
    for _, b in ipairs(list) do
        if not pcall(function() b.WidgetTree.RootWidget:GetChildAt(0).Slot:SetSize({X = w, Y = TAB_H}) end) then failed = true end
    end
    for r = 1, ROWS do
        local box = r == 1 and child(h.row, ROW1) or child(h.root, ROW2)
        if valid(box) then
            for i = 0, box:GetChildrenCount() - 1 do
                box:GetChildAt(i).Slot:SetPadding({Left = 0, Top = 0, Right = i < box:GetChildrenCount() - 1 and GAP or 0, Bottom = 0})
            end
        end
    end
    local two = child(h.root, ROW2)
    if valid(two) then
        two.Slot:SetPosition({X = LEFT + ic + ICON_PAD + (w + GAP) / 2, Y = TOP + TAB_H + 8})
    end
    -- area and key icon are rarely whole numbers on a real screen: %d would raise on them in Lua 5.4
    once(string.format("tabs: viewport %s, scale %s, area %.1f, key icon %.1f, tab width %d, %d tabs%s", ok and tostring(x) or "?",
        ok and tostring(scale) or "?", avail, ic, w, #list, failed and "; the width of a button could not be set" or ""))
end

-- The bar's slot grows while row 2 has tabs.
local function barSize(h, tall)
    h.tab.Slot:SetSize({Value = tall and BAR_TALL or BAR, SizeRule = FILL})
end

-- The tabs and the panels in step with the list of mods; a tab shown is lit, its panel the only one visible.
local function choose(h, list, at)
    h.tab.Current = at
    local buttons_ = buttons(h, 0)
    for i, b in ipairs(buttons_) do b:SetTabActive(i - 1 == at) end
    for i, m in ipairs(list) do m.panel:SetVisibility(i - 1 == at and SELF_HIT_TEST_INVISIBLE or COLLAPSED) end
end
-- The first row of a panel (one of the mod's own, found by its Button), for the focus.
local function firstButton(w)
    local ok, b = pcall(function() return w.Button end)
    if ok and valid(b) then return b end
    local n = 0
    if pcall(function() n = w:GetChildrenCount() end) then
        for i = 0, n - 1 do
            local found = firstButton(w:GetChildAt(i))
            if found then return found end
        end
    end
end
local function focus(list, at)
    local m = list[at + 1]
    local b = m and firstButton(m.panel)
    if b then pcall(function() b:SetFocus() end) end
end

-- Brings the tabs up to date with the mods: made, named, sized; and when the page is on screen, shown.
local function sync(h)
    local list = mods(h)
    local n = math.min(#list, MAX)
    if #list > MAX then
        local names = {}
        for i = MAX + 1, #list do names[#names + 1] = list[i].name end
        once("more than " .. MAX .. " mods: no tab for " .. table.concat(names, ", "))
    end
    local tabs = buttons(h, n)
    for i = 1, n do tabs[i]:SetName(FText(list[i].name), i - 1); tabs[i]:SetVisibility(SELF_HIT_TEST_INVISIBLE) end
    -- a tab left from a page that is gone (the window built again) has no panel: it goes
    for i = n + 1, #tabs do tabs[i]:SetVisibility(COLLAPSED) end
    step("tab size", function() fit(h, tabs) end)
    if shown(h) then
        local at = math.max(0, math.min(h.tab.Current, n - 1))
        for _, c in ipairs({child(h.row, ROW1), n > PER_ROW and child(h.root, ROW2) or nil}) do
            if valid(c) then c:SetVisibility(SELF_HIT_TEST_INVISIBLE) end
        end
        step("bar size", function() barSize(h, n > PER_ROW) end)
        choose(h, list, at)
    end
    return list, n
end

-- The page, the left button and the shared widgets; each found, else made.
function M.window(owner)
    local h, why = parts(owner)
    if not h then once("the Settings window is not built yet (" .. tostring(why) .. ")"); return nil end
    seen = owner
    local had = buttonOf(h)
    if not had then
        local b = StaticFindObject(WIDGETS):Create(owner, h.key:GetClass(), pc(owner))
        assert(valid(b), "Could not make the Mod Settings button")
        h.menu:AddChildToVerticalBox(b):SetPadding(look(h.key).Padding)
        label(b)
    end
    if not h.page then
        local page = make(owner, StaticFindObject(VERTICAL), PAGE)
        assert(valid(page), "Could not make the Mod Settings page")
        if had then once("the Settings window is reused: our left button was there, the page was not; the page is made again") end
        pcall(function() h.list:AddWidget(page) end)
        -- parts() looks for the page in the game's pages' parent or its parent: if AddWidget put the page elsewhere (a wrapper
        -- of its own), take it out again (it is still empty: no Construct runs for rows) and add it where the others will look
        local where = valid(page) and page:GetParent()
        if valid(where) and not (same(where, h.scroll) or same(where, h.scroll:GetParent())) then
            if pcall(function() page:RemoveFromParent() end) and not valid(page:GetParent()) then where = nil end
        end
        if not valid(where) then pcall(function() h.scroll:AddChild(page) end) end
        assert(valid(page:GetParent()), "Could not add the Mod Settings page to the window")
        page:SetVisibility(COLLAPSED)
        local stamp = make(owner, StaticFindObject(TEXTBLOCK), STAMP)
        page:AddChildToVerticalBox(stamp)
        stamp:SetVisibility(COLLAPSED)
        once("page added to " .. nameOf(page:GetParent()) .. ", beside the game's pages in " .. nameOf(h.scroll))
    end
    return true
end

-- A mod's panel of the page: made when missing, with its name, then its yellow note line. See the head of the file.
function M.section(owner, name, version, note)
    local key = name:gsub("[^%w]", "")
    assert(key ~= "", "A mod's name needs a letter or a digit")
    if not M.window(owner) then return nil end
    local h = parts(owner)
    local model = h.game
    if not (#model.VerticalBoxs >= 2 and valid(model.VerticalBox_Common)) then return nil end -- its Construct has not run yet
    local have = child(h.page, PANEL .. key)
    if have then return have, false end
    local box = make(owner, StaticFindObject(VERTICAL), PANEL .. key)
    assert(valid(box), "Could not make a Mod Settings panel")
    h.page:AddChildToVerticalBox(box) -- after the others, never moved (a widget added back runs the game's Construct again)
    box:SetVisibility(COLLAPSED)
    local n = make(owner, StaticFindObject(TEXTBLOCK), PANEL .. key .. NAMED)
    assert(valid(n), "Could not make the mod's name")
    box:AddChildToVerticalBox(n)
    n:SetText(FText(name))
    n:SetVisibility(COLLAPSED)
    local heading = name
    if version and version ~= "" then heading = heading .. " " .. version end
    if note and note ~= "" then heading = heading .. ": " .. note end
    if not tipsBox(owner, box, heading) then M.titlePrivate(owner, box, heading) end
    return box, true
end

-- The mod's rows exist: its tab appears.
function M.ready(owner, panel)
    local h = parts(owner)
    assert(h and h.page and valid(panel) and same(panel:GetParent(), h.page), "The panel is not in the Mod Settings page")
    sync(h)
    return true
end

function M.changed(owner)
    if valid(owner) and valid(owner.GameSettings) then owner.GameSettings.SomethingChanged = true end
end
function M.shown(owner)
    local h = parts(owner)
    return h ~= nil and shown(h)
end

local function tabAction(owner, on)
    step("Set Tab Action", function() owner["Set Tab Action"](owner, on) end)
end

-- Our left button was clicked: what the game does for its own, done by hand (the window knows no menu index).
local function show(h)
    local owner = h.owner
    step("ResetScroll", function() owner:ResetScroll() end)
    step("label", function() label(buttonOf(h)) end)
    for _, name in ipairs(PAGES) do
        local p = owner[name]
        if valid(p) then p:SetVisibility(COLLAPSED) end
    end
    h.canvas:SetVisibility(SELF_HIT_TEST_INVISIBLE)
    h.page:SetVisibility(SELF_HIT_TEST_INVISIBLE)
    h.tab:SetVisibility(SELF_HIT_TEST_INVISIBLE)
    step("restore guide", function()
        owner.BP_PalTextBlock_Default:SetVisibility(COLLAPSED)
        owner.WBP_PalKeyGuideIcon_Default:SetVisibility(COLLAPSED)
    end)
    -- the game's tabs and the old-style mods' tabs go; the key icons stay
    step("other tabs", function()
        for i = 0, h.row:GetChildrenCount() - 1 do
            local c = h.row:GetChildAt(i)
            if valid(c) and same(c:GetClass(), h.tabClass) then c:SetVisibility(COLLAPSED) end
        end
    end)
    h.tab.Current = 0
    local list = sync(h)
    -- sync lights the tab and shows the panel only when the page is shown, which it is now
    step("focus", function()
        local b = buttonOf(h)
        owner.LastFocus = b.WBP_PalInvisibleButton
        focus(list, 0)
    end)
    tabAction(owner, false) -- the game's own Finished events call true twice in places too; false first keeps one registration
    tabAction(owner, true)
end

-- A game left button was clicked (or the game set up its tabs for a page of its own): our page goes, and what it changed.
local function leave(h)
    if valid(h.page) then h.page:SetVisibility(COLLAPSED) end
    -- the bar's Current goes back inside the game's tabs: on Controls without SetupTabs (Steam Deck) the game's SwitchTabTo(0)
    -- reads ActiveTabs[Current] with no bounds check, and ours can be 8
    step("tab index", function()
        h.tab.Current = 0
        for _, b in ipairs(buttons(h, 0)) do b:SetTabActive(false) end
    end)
    for _, name in ipairs({ROW1, ROW2}) do
        local box = child(name == ROW1 and h.row or h.root, name)
        if valid(box) then box:SetVisibility(COLLAPSED) end
    end
    step("bar size", function() barSize(h, false) end)
    step("restore guide", function()
        h.owner.BP_PalTextBlock_Default:SetVisibility(SELF_HIT_TEST_INVISIBLE)
        h.owner.WBP_PalKeyGuideIcon_Default:SetVisibility(SELF_HIT_TEST_INVISIBLE)
    end)
end

-- A stamp of the frame: the same for every copy's hook inside one frame, different from one key press to the next. The game's
-- frame counter first (it needs no world), then the real time; both failing, nil (said once) and the copies cannot tell a
-- press already taken. Never the CPU clock: it differs between two copies of one frame.
local function frame(owner)
    local ok, t = pcall(function() return StaticFindObject(KISMET):GetFrameCount() end)
    if ok and type(t) == "number" then return "f" .. tostring(t) end
    once("GetFrameCount is not usable (" .. tostring(t) .. "): the real time of the frame stamps a key press instead")
    ok, t = pcall(function() return StaticFindObject(STATICS):GetRealTimeSeconds(owner) end)
    if ok and type(t) == "number" then return string.format("t%.5f", t) end
    once("GetRealTimeSeconds is not usable either (" .. tostring(t) .. "): with several mods, one press of Q or E may step more than once")
end

local function current()
    local h = seen and parts(seen)
    return h
end

-- Hook callbacks, one for each place the game calls. Each copy answers, the first one in does the work, the others find it
-- done (visibility, Current and the stamp are the shared truth).
-- The window plays a 0.33 s fade when it shows its first page, with Switching still false: no click of ours inside it.
local function fading(owner)
    local ok, playing = pcall(function() return owner:IsAnimationPlaying(owner.Anm_List_OutToIn) end)
    return ok and playing == true
end
local function onMenuClick(button)
    local h = current()
    if not (h and h.page and valid(button)) then return end
    if not same(buttonOf(h), button) then return end
    if shown(h) then -- the game's pages give their first row the focus again on a click of their button: so do we
        step("focus", function() focus(mods(h), h.tab.Current) end)
        return
    end
    if h.owner.Switching == true or fading(h.owner) then return end
    show(h)
end
local hoverAt -- the frame in which our left button was last hovered or focused (this copy's memory only)
local function onHover(button)
    local h = current()
    if h and same(buttonOf(h), button) then hoverAt = frame(h.owner) end
end
local function onConstruct(button)
    local h = current()
    if h and same(buttonOf(h), button) then label(button) end
end
local function onLeave(owner)
    local h = parts(owner)
    if h and shown(h) then
        tabAction(owner, false) -- the game's own page registers Q/E again if it wants them
        leave(h)
    end
end
local function onSetup(tab)
    local h = current()
    if not (h and same(h.tab, tab)) then return end
    if shown(h) then h.page:SetVisibility(COLLAPSED) end
    leave(h)
end
local function onTabClick(button)
    local h = current()
    if not (h and h.page and shown(h) and valid(button)) then return end
    local parent = button:GetParent()
    local pn = valid(parent) and nameOf(parent)
    if pn ~= ROW1 and pn ~= ROW2 then return end -- the game's, or an old-style mod's
    local list = mods(h)
    local at = button.Index
    if type(at) ~= "number" or at < 0 or at >= math.min(#list, MAX) then return end
    local panel = list[at + 1].panel
    if h.tab.Current == at and panel:IsVisible() then return end -- another copy switched
    choose(h, list, at)
end
local function onKey(owner, forward)
    local h = parts(owner)
    if not (h and h.page and shown(h)) then return end
    local stamp = child(h.page, STAMP)
    local now = frame(owner)
    if valid(stamp) and now ~= nil then
        if stamp:GetText():ToString() == now then return end -- another copy took this press
        stamp:SetText(FText(now))
    end
    local list = mods(h)
    local n = math.min(#list, MAX)
    local at = math.max(0, math.min(n - 1, h.tab.Current + (forward and 1 or -1)))
    if at ~= h.tab.Current then choose(h, list, at); focus(list, at) end
end
-- Gamepad B: the game's BackAction names only its five buttons for "focus is on the left column: close"; with focus on ours
-- it does nothing. So after it, if our button had the focus before this press, Controls takes it (a second B closes the
-- window: one more press than on the game's own pages). Not when the focus came to our button in this very press (the game
-- runs LastFocus.SetFocus() from a row: it must stay on Mod Settings), and only for a gamepad, as the game tests it.
local function gamepad(owner)
    local ok, kind = pcall(function()
        local subsystem = StaticFindObject(SUBSYSTEMS):GetLocalPlayerSubsystem(owner, StaticFindObject(COMMON_INPUT))
        return subsystem:GetCurrentInputType()
    end)
    if not ok then once("the input type is not readable (" .. tostring(kind) .. "): B on our button is treated as a gamepad's") end
    return not ok or kind == 1
end
local function onBack(owner)
    local h = parts(owner)
    if not (h and h.page and shown(h)) then return end
    local b = buttonOf(h)
    if not (valid(b) and b.IsFocusing == true) then return end
    local now = frame(owner)
    if now ~= nil and hoverAt == now then return end
    if not gamepad(owner) then return end
    step("back", function() h.key.WBP_PalInvisibleButton:SetFocus() end)
end

-- The hooks to register, once each (the list and its callbacks are made once: a RegisterHook that fails leaves the loader a
-- reference to its callback).
local list
local function guarded(name, fn)
    return function(context)
        local ok, err = pcall(function() fn(context:get()) end)
        if not ok then once("ERROR " .. name .. ": " .. tostring(err)) end
    end
end
function M.hooks()
    if list then return list end
    list = {
        {path = MENU .. ":" .. MENU_CLICK, fn = guarded("menu click", onMenuClick)},
        {path = MENU .. ":Construct", fn = guarded("menu button", onConstruct)},
        {path = MENU .. ":" .. MENU_HOVER, fn = guarded("menu hover", onHover)},
        {path = TAB .. ":SetupTabs", fn = guarded("tabs", onSetup)},
        {path = TAB_BUTTON .. ":" .. TAB_CLICK, fn = guarded("tab click", onTabClick)},
        {path = WINDOW .. ":NextTab", fn = guarded("next tab", function(o) onKey(o, true) end)},
        {path = WINDOW .. ":PreTab", fn = guarded("previous tab", function(o) onKey(o, false) end)},
        {path = WINDOW .. ":BackAction", fn = guarded("back", onBack)},
    }
    for _, fn in ipairs(GAME_CLICKS) do list[#list + 1] = {path = WINDOW .. ":" .. fn, fn = guarded("left button", onLeave)} end
    return list
end

-- A map loads: the handles of the world left (JEU.md) are forgotten.
function M.forget() seen = nil; hoverAt = nil end

return M
