-- Palished's section of the shared "Mod Settings" tab in the game's Settings, Game Settings (Scripts/mods_tab.lua, the
-- contract version 1: one tab for all PK's mods, each adding its section; PK, 2026-12-11). The section is laid out as the
-- Common tab: its note in the game's yellow tips box ("Palished <version>: ..."), then a part of the game after another,
-- each with the game's title, a picture where the words are not enough (as the game's Aim section), and one row of the
-- game's own kind (WBP_OptionSettings_ListContent) per feature, ON/OFF, or All/Compact/Off for the effigy display, whose
-- picture follows the choice. Pictures: Pictures/settings-*.png beside the scripts, PK's in-game captures.
-- How the game does it (WBP_OptionSettings, WBP_OptionSettings_Tab, WBP_Control_Settings, read in the game's files on
-- 2026-12-03): the Game Settings page (WBP_Control_Settings) keeps its panels in VerticalBoxs and the row that takes the
-- focus in FirstRows, and SwitchPanel(i) shows VerticalBoxs[i]; the tab bar (WBP_OptionSettings_Tab) keeps its buttons in
-- ActiveTabs, rebuilt by SetupTabs for each menu; a click on a tab and Q/E reach both by index. mods_tab.lua puts the
-- shared panel at the end of VerticalBoxs and FirstRows and the button at the end of ActiveTabs, at the same index; this
-- file builds Palished's section in it, passes on the game's SetupTabs and the click of the button to mods_tab.lua, and
-- keeps what is Palished's alone: its rows' values and its apply, "Restore to Default" and "changed" hooks.
-- Values: config.lua, read when the page is made, written when the game applies its settings (after its own "apply?"
-- question); a change marks the page changed, as the game's rows do. The effigy display changes at the next opening of
-- the inventory; the other features at the next start of Palworld, as the section says.
local Config = require("config_file")
local Palished = require("palished")
local ModsTab = require("mods_tab")
local valid, live, child, Visibility = Palished.valid, Palished.live, Palished.child, Palished.Visibility
local log, once = Palished.logger()
local ROOT = "/Game/Pal/Blueprint/UI/UserInterface/MainMenu/Option/"
local PAGE = ROOT .. "WBP_Control_Settings.WBP_Control_Settings_C"
local TAB = ROOT .. "WBP_OptionSettings_Tab.WBP_OptionSettings_Tab_C"
local BUTTON = ROOT .. "WBP_OptionSettings_TabButton.WBP_OptionSettings_TabButton_C"
local ROW = ROOT .. "WBP_OptionSettings_ListContent.WBP_OptionSettings_ListContent_C"
local CLICK = BUTTON .. ":BndEvt__WBP_OptionSettings_TabButton_WBP_PalCommonButton_K2Node_ComponentBoundEvent_0_CommonButtonBaseClicked__DelegateSignature"
local CHANGES = {ROOT .. "WBP_OptionSettings_ListContentSwitch.WBP_OptionSettings_ListContentSwitch_C:ExecuteUbergraph_WBP_OptionSettings_ListContentSwitch",
    ROOT .. "WBP_OptionSettings_ListContentLR.WBP_OptionSettings_ListContentLR_C:ExecuteUbergraph_WBP_OptionSettings_ListContentLR"}
local WIDGETS = "/Script/UMG.Default__WidgetBlueprintLibrary"
local UTILITY = "/Script/Pal.Default__PalUtility"
local NAME = "Palished"
local VERTICAL, IMAGE = "/Script/UMG.VerticalBox", "/Script/UMG.Image"
local HORIZONTAL = "/Script/UMG.HorizontalBox"
local FILL, TOP = 1, 1 -- ESlateSizeRule Fill, EVerticalAlignment Top
local NOTE = "changes apply the next time Palworld starts; the effigy display changes at once."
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
local CENTER = 2 -- EHorizontalAlignment

local pages = {} -- page address -> {page, box = Palished's section, rows = {name -> row}, byKey}
local hooked, failure = {}, nil
local settings, onEffigies, later
local function guard(fn)
    local ok, err = pcall(fn)
    if not ok and failure ~= tostring(err) then
        failure = tostring(err)
        log("ERROR Palished section, off until the game restarts: " .. failure)
    end
end
-- A picture of Pictures/, imported for this page; nil (said once) when absent or refused.
local function import(context, name)
    local file = Palished.modFile("Pictures", name .. ".png")
    local tex, why = Palished.importPng(context, file)
    if tex then return tex end
    once(why == "absent" and "Palished section: picture not found: " .. tostring(file) or "Palished section: the engine refused " .. file)
end

-- The effigy picture for the display chosen in its row; imported again if the engine let the texture go (JEU.md).
local function effigies(p)
    local e = p.effigies
    if not e or not valid(e.image) then return end
    local word = Config.DISPLAYS[p.byKey.collectionCount.row.WBP_OptionSettings_ListContentLR.Current + 1] or "all"
    if not valid(e.textures[word]) then e.textures[word] = import(p.page, "settings-effigies-" .. word) end
    local tex = e.textures[word]
    if not tex then e.image:SetVisibility(Visibility.Collapsed); return end
    e.image:SetBrushFromTexture(tex, true)
    e.image:SetVisibility(Visibility.SelfHitTestInvisible)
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

-- Our section in the Mod Settings panel of a Game Settings page: the note in the Common panel's tips box (mods_tab.lua
-- makes it, with the name and version); then each part of the game: its title in the Common titles' style, its picture,
-- its rows. False while the page's Construct has not run.
local function build(page)
    if pages[page:GetAddress()] then return true end
    local common = page.VerticalBox_Common
    assert(valid(common), "No Common panel on the Game Settings page")
    local box, created = ModsTab.section(page, NAME, Palished.VERSION, NOTE)
    if not box then return false end -- its Construct has not run yet
    if not created then once("Palished section: already on this page, left as it is"); return true end
    local tree = page.WidgetTree
    local widgets = StaticFindObject(WIDGETS)
    local pc = StaticFindObject(UTILITY):GetLocalPlayerController(page)
    local p = {page = page, box = box, rows = {}, byKey = {}}
    local sample = child(common, "WBP_OptionSettings_Common_HideCraftExpLog")
    local rowClass = LoadAsset(ROW)
    for si, section in ipairs(SECTIONS) do
        ModsTab.title(page, box, "PalishedSection" .. si, section[1])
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
                if tex then image:SetBrushFromTexture(tex, true) else image:SetVisibility(Visibility.Collapsed) end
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
    -- the panel into the page's lists (or the focus row to our first row, when ours is the first section)
    assert(ModsTab.ready(page, box, p.rows[1].row.Button), "could not add the Mod Settings panel to the page")
    pages[page:GetAddress()] = p
    -- once the rows have been built on screen, the values again (as Beryl settles its own rows)
    later(300, function() guard(function()
        if valid(page) and not page.SomethingChanged and pages[page:GetAddress()] == p then fill(p, Config.read()) end
    end) end)
    log("Palished section: ready in the Mod Settings tab, " .. #p.rows .. " rows")
    return true
end

-- The shared tab's button belongs to every mod that has the file, not to Palished's section: an error in Palished's own
-- hooks (`failure`) must not stop it, and an error in it must not turn the section off. So it has a guard of its own,
-- which logs and sets nothing.
local function shared(fn)
    local ok, err = pcall(fn)
    if not ok then once("ERROR Mod Settings tab: " .. tostring(err)) end
end

-- After the game set up the tabs of a menu: the shared tab's button, made or kept by mods_tab.lua. When a panel before
-- ours has not got its button yet, one more try 100 ms later (the contract).
local function tabs(context)
    shared(function()
        local tab = context:get()
        if ModsTab.tabs(tab) == "later" then
            later(100, function() shared(function() ModsTab.tabs(tab, true) end) end)
        end
    end)
end

-- A click on the shared tab: mods_tab.lua answers for its button, once whatever the number of mods.
local function click(context)
    shared(function() ModsTab.click(context:get()) end)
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
        if not ok then log("Palished section: config.lua not saved (" .. tostring(err) .. ")"); return end
        local before = settings.collectionCount
        settings.collectionCount = values.collectionCount
        if before ~= values.collectionCount and onEffigies then onEffigies(values.collectionCount) end
        local off = {}
        for _, name in ipairs(Config.NAMES) do
            if values[name] == false or values[name] == "off" then off[#off + 1] = name end
        end
        log("Palished section: config.lua saved; " .. (#off == 0 and "every feature on" or "off: " .. table.concat(off, ", "))
            .. "; effigies " .. values.collectionCount)
    end)
end

-- "Restore to Default" while the Mod Settings panel shows: our rows back to on and All (the game resets only the panel
-- shown; each mod resets its own rows).
local function default(context)
    guard(function()
        local page = context:get()
        local p = valid(page) and pages[page:GetAddress()]
        if not p or not ModsTab.shown(page) then return end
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
    if not live(page) then return end
    shared(function() -- the shared tab does not depend on our section being healthy
        hook(TAB .. ":SetupTabs", tabs)
        hook(CLICK, click)
    end)
    if failure then return end
    guard(function()
        hook(PAGE .. ":ApplySettings", apply)
        hook(PAGE .. ":SetDefault", default)
        for _, path in ipairs(CHANGES) do hook(path, changed) end
        if not build(page) then
            if again then later(500, function() adopt(page, false) end) else once("Palished section: the Game Settings page was not ready") end
        end
    end)
end

return function(timer, shared, effigies)
    later, settings, onEffigies = timer, shared, effigies
    RegisterLoadMapPreHook(function() pages = {}; ModsTab.forget() end) -- handles of the world being left (JEU.md)
    NotifyOnNewObject(PAGE, function(page)
        later(100, function() adopt(page, true) end) -- after its Construct filled VerticalBoxs and FirstRows
    end)
    log("Loaded: a Palished section in the Mod Settings tab of Settings, Game Settings")
end
