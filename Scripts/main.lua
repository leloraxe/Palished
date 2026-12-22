-- Palished: quality-of-life details for Palworld. The interface part calls the game's own button handlers and never writes
-- inventory, durability, costs or saves; the server part (server.lua) acts where the world is hosted, through the game's own calls.
assert(type(ExecuteInGameThreadWithDelay) == "function" and type(LoopInGameThreadWithDelay) == "function",
    "Palished needs a UE4SS loader with ExecuteInGameThreadWithDelay and LoopInGameThreadWithDelay")
local settings = require("settings")
local Palished = require("palished")
local valid, live, log, Visibility = Palished.valid, Palished.live, Palished.log, Palished.Visibility
local safe, later = Palished.safe, Palished.later
-- The server part runs where the world is hosted (server.lua). On a dedicated server nothing else of Palished runs:
-- the rest is the player's screen.
local Server = require("server")
local root = Palished.modFile()
local dedicated = Server.dedicated(root)
do
    local ok, on, why = pcall(Server.start, settings, root)
    if not ok then log("Server part load failed: " .. tostring(on))
    elseif not on then log("Server part off: " .. tostring(why)) end
end
if dedicated then
    log("Dedicated server: only the server part runs here")
    return
end
-- Only the player's part needs the loader's shared helpers: a server's loader often has no shared folder.
local UEHelpers = require("UEHelpers")
local CLASS = "WBP_RepairEquipment_C"
local PATH = "/Game/Pal/Blueprint/UI/Repair/WBP_RepairEquipment.WBP_RepairEquipment_C"
local SINGLE = "BndEvt__WBP_RepairEquipment_WBP_IngameMenu_Repair_K2Node_ComponentBoundEvent_2_OnClickedRepairButton__DelegateSignature"
local ALL = "BndEvt__WBP_RepairEquipment_WBP_IngameMenu_Repair_K2Node_ComponentBoundEvent_3_OnClickedRepairAllButton__DelegateSignature"
local hooked = {}
local pending, cooldown = nil, false
local seen = false -- a repair window was announced, and no search since has found them all gone

-- The repair-all label is not a reflected variable in this game build.
-- Walk only that button's small widget tree, never all text objects in the game.
local function findLabel(node, target)
    if not valid(node) then return nil end
    if node:GetFName():ToString() == target then return node end
    if node:IsA("/Script/UMG.PanelWidget") then
        for i = 0, node:GetChildrenCount() - 1 do
            local result = findLabel(node:GetChildAt(i), target)
            if result then return result end
        end
    end
end
local function suffix(label, hint)
    assert(valid(label), "Repair label unavailable")
    local text = label:GetText():ToString()
    -- Preserve the currently selected language and avoid appending twice.
    if text == "" or text == "TEXT" then return end
    if text:sub(-#hint) ~= hint then
        text = text .. hint
        label:SetText(UEHelpers.GetKismetTextLibrary():Conv_StringToText(text))
        log("Label: " .. text)
    end
end
local function labelWindow(window)
    if not live(window) then return end
    local panel = window.WBP_IngameMenu_Repair
    if not valid(panel) then return end
    local single, all = panel.WBP_IngameMenu_RepairButton, panel.WBP_IngameMenu_RepairAllButton
    if not valid(single) or not valid(all) or not valid(all.WidgetTree) then return end
    suffix(single.Text_Main, " [R]")
    -- BP_PalTextBlock_C_44: the label inside the Repair All button's own widget tree.
    suffix(findLabel(all.WidgetTree.RootWidget, "BP_PalTextBlock_C_44"), " [Ctrl+R]")
end
-- The labels are written in the frame the game fills the window (PK, 2026-12-10: Palished's parts "load up" where the
-- vanilla renders instantly). A hook on a Blueprint function runs after its body. OnSetup runs Setup, which sets up
-- the panel and its buttons, at each opening; Construct runs once the window's widgets are built, after the buttons'
-- texts are synced. Whichever comes last writes the label before the first frame; both write only a missing suffix.
-- The passes 100 and 600 ms later stay, to put back a label the game wrote again after them.
-- Looked for by path only until hooked: RegisterHook looks the function up itself (and throws when its package is not
-- loaded yet), so one lookup of a /Game path, which costs about 17 ms in this game (JEU.md), and this now runs in the
-- window's opening frame. A try that fails leaves the loader a reference to the callback, so the callback is made once
-- and a path is tried a few times only. The loader keeps a Blueprint function's hooks by its name, so a hook outlives a
-- reload of the class.
local function labelled(context)
    local window = context:get()
    seen = true
    safe(function() labelWindow(window) end)
    later(100, function() labelWindow(window) end)
end
local tries = {}
local function installHooks()
    for _, name in ipairs({"OnSetup", "Setup", "Construct"}) do
        local path = PATH .. ":" .. name
        if not hooked[path] and (tries[path] or 0) < 6 then
            tries[path] = (tries[path] or 0) + 1
            hooked[path] = pcall(RegisterHook, path, labelled) or nil
        end
    end
end
if settings.repairKeys then
    NotifyOnNewObject(PATH, function(window)
        seen = true
        -- The class exists once its first window does: the hooks go in now, before that window's first call.
        safe(installHooks)
        later(100, function() installHooks(); labelWindow(window) end)
        later(600, function() labelWindow(window) end)
    end)
    -- A mod loaded in the middle of a game finds the windows that already exist.
    -- One second after load, so that nothing of ours runs on the game thread while the scripts are still loading.
    later(1000, function()
        installHooks()
        for _, window in ipairs(FindAllOf(CLASS) or {}) do seen = true labelWindow(window) end
    end)
end

local function activeWindow()
    seen = false
    for _, window in ipairs(FindAllOf(CLASS) or {}) do
        if live(window) then
            seen = true
            if window:IsActivated() and window:IsVisible() and window:GetIsEnabled()
                and window:GetVisibility() ~= Visibility.HitTestInvisible then
                -- Repairing overlay blocks a second request while the server responds.
                if not window.Overlay_Repairing:IsVisible() then return window end
            end
        end
    end
end
local function dispatch(mode)
    local window = activeWindow()
    if not window then return end
    local panel = window.WBP_IngameMenu_Repair
    if not valid(panel) or not panel:IsVisible() then return end
    local button = mode == "all" and panel.WBP_IngameMenu_RepairAllButton or panel.WBP_IngameMenu_RepairButton
    if not valid(button) or not button:IsVisible() then return end
    local hit = button.WBP_PalInvisibleButton
    -- Enabled: Visible, or SelfHitTestInvisible for Repair All; HitTestInvisible means disabled.
    if not valid(hit) or not hit:GetIsEnabled() then return end
    local visibility = hit:GetVisibility()
    if visibility ~= Visibility.Visible
        and not (mode == "all" and visibility == Visibility.SelfHitTestInvisible) then return end
    if mode == "all" and not window.CanAllRepair then return end
    safe(function() labelWindow(window) end)
    if mode == "all" then window[ALL](window) else window[SINGLE](window) end
    log(mode == "all" and "Ctrl+R: vanilla Repair All confirmation opened" or "R: vanilla selected-item repair requested")
end
local function queue(mode)
    if not seen then return end -- no repair window known: no search, no timer
    if cooldown then return end
    -- Some input handlers deliver both R and Ctrl+R. Merge them, with Ctrl priority.
    if pending then
        if mode == "all" then pending = "all" end
        return
    end
    pending = mode
    later(30, function()
        local selected = pending
        pending = nil
        cooldown = true
        later(300, function() cooldown = false end)
        dispatch(selected)
    end)
end
if settings.repairKeys then
    RegisterKeyBind(Key.R, function() queue("single") end)
    RegisterKeyBind(Key.R, {ModifierKey.CONTROL}, function() queue("all") end)
    log("Loaded: R = selected item; Ctrl+R = Repair All. Repair bench only; vanilla costs and confirmation.")
end
local function start(on, label, fn)
    if not on then return end
    local ok, err = pcall(fn)
    if not ok then log(label .. " load failed: " .. tostring(err)) end
end
start(settings.durabilityBar or settings.unarmedTile, "HUD", function() require("durability") end)
-- The ammo slot first: the layout asks it to draw its section, and spreads the right column over six boxes when it did.
local inventory = require("inventory")(later)
local ammo -- ammo_slot's module, or nil: the screen is then the game's own
start(settings.ammoSlot, "Ammo slot", function() ammo = require("ammo_slot")(later, require("palatable_link").start(), inventory) end)
-- Hardwood for wood (hardwood.lua) is hidden since 1.5.1: not started, not packaged, no row, no config line (PK, 2026-12-12:
-- not ready, more tests wanted). Its files left the repo on 2026-12-15; the last version is in git (git show aa27ccd:Scripts/hardwood.lua,
-- hardwood_craft.lua, hardwood_rows.lua and their tests). To bring it back: those files, its name in config_file.lua's NAMES,
-- its row, its line, its start here.
-- The equipment screen: "normal" or "compact", always one of them (PK, 2026-12-12: "Normal et Compact").
start(true, "Equipment layout",
    function() require("equipment_layout")(later, ammo, settings.equipmentLayout, inventory) end)
start(settings.craftRing, "Craft ring", function() require("craft_ring")(later) end)
start(settings.craftTime, "Craft time", function() require("craft_time")(later) end)
local supply -- the supply pictures' module, when on: the minimap asks it what fell at a supply point
start(settings.compassSupplyDrops, "Supply drop pictures", function() supply = require("supply_markers")(later) end)
start(settings.compassBosses, "Compass boss icons", function() require("boss_markers")(later) end)
start(settings.towerBosses ~= "off", "Tower boss icons", function() require("tower_markers")(later, settings.towerBosses) end)
-- The bed count (bed_count.lua) moved to Growing Grounds 0.2.9-beta with the rest of the base care (PK, 2026-12-16): Growing
-- Grounds runs it once this file starts it no more. Its last version: git show ca63bc2:Scripts/bed_count.lua.
-- Hold repair (hold_repair.lua) is retired since Palworld 1.1, which repairs a held structure by itself (PK, 2026-12-15:
-- "Retire it"): not started, not packaged, no row, no config line; its file left the repo on 2026-12-15 (git show
-- aa27ccd:Scripts/hold_repair.lua). To bring it back: as for the hardwood help above.
local effigies = false -- the effigy display's module, started once: at load, or when the Palished tab of the Mod Settings menu turns it on
local function startEffigies(mode)
    if effigies or mode == "off" then return end
    effigies = true
    start(true, "Collection count", function() require("collection_count")(later, settings, inventory) end)
end
startEffigies(settings.collectionCount)
start(true, "Inventory lifecycle", inventory.start)
local minimap -- the minimap's module, started once: at load, or when the Palished tab turns it on; later changes apply at once
local function startMinimap()
    if minimap then minimap.apply(); return end
    if settings.minimap == "off" then return end
    start(true, "Minimap", function() minimap = require("minimap")(later, settings, supply) end)
end
startMinimap()
start(settings.settingsTab, "Mod Settings menu", function() require("settings_tab")(later, settings, startEffigies, startMinimap) end)
