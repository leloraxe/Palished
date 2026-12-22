-- Palished's tab in the shared "Mod Settings" menu of the game's Settings window (Scripts/mods_tab.lua, contract version 2:
-- a left-column entry under Controls, a page with one tab for each of PK's mods; PK, 2026-12-11). This file builds Palished's
-- panel in it, laid out as the game's Common tab: its note in the game's yellow tips box ("Palished <version>: ..."), then a
-- part of the game after another, each with the game's title, a picture where the words are not enough (as the game's Aim
-- section), and one row of the game's own kind (WBP_OptionSettings_ListContent) per feature, ON/OFF, or a choice: All/Compact/Off
-- for the effigy display and Normal/Compact for the equipment screen, each with a picture that follows the choice, and for the
-- Pal Spheres a video (the listing's clip: a sphere thrown, missed, picked up). Pictures: Pictures/settings-*.jpg beside the
-- scripts, PK's in-game captures (JPEG: the engine's importer reads PNG and JPEG and refuses WebP and GIF, tested 2026-12-15). "Restore to Default" does nothing on this page and its guide is hidden there (the game's SetDefaultAction acts only
-- for its own five pages): edit config.lua or turn the rows by hand.
-- How the game does it (WBP_OptionSettings, read in the game's files on 2026-12-11): the window keeps its five pages in one
-- scroll list and shows the one whose variable IsVisible; mods_tab.lua adds a sixth page of its own, the left button, the tabs
-- and the Q/E and click handling, and lists the hooks it needs (ModsTab.hooks()), which this file registers with its bounded
-- RegisterHook tries. What stays Palished's alone: its rows' values and its apply and "changed" hooks.
-- Values: config.lua, read when the panel is made, written when the game applies its settings (after its own "apply?"
-- question; the panel marks the window's Game Settings page changed, as the game's rows do, so the question comes). The
-- effigy display changes at the next opening of the inventory, the minimap at once (main.lua starts it or draws it again);
-- the other features at the next start of Palworld, as the panel says.
local Config = require("config_file")
local Palished = require("palished")
local ModsTab = require("mods_tab")
local Words = require("words") -- the panel's words in the game's language (English, Simplified Chinese)
local valid, live, child, Visibility = Palished.valid, Palished.live, Palished.child, Palished.Visibility
local log, once = Palished.logger()
local ROOT = "/Game/Pal/Blueprint/UI/UserInterface/MainMenu/Option/"
local WINDOW = ROOT .. "WBP_OptionSettings.WBP_OptionSettings_C"
local PAGE = ROOT .. "WBP_Control_Settings.WBP_Control_Settings_C" -- the window's Game Settings page: the game applies it, so we save then
local ROW = ROOT .. "WBP_OptionSettings_ListContent.WBP_OptionSettings_ListContent_C"
local CHANGES = {ROOT .. "WBP_OptionSettings_ListContentSwitch.WBP_OptionSettings_ListContentSwitch_C:ExecuteUbergraph_WBP_OptionSettings_ListContentSwitch",
    ROOT .. "WBP_OptionSettings_ListContentLR.WBP_OptionSettings_ListContentLR_C:ExecuteUbergraph_WBP_OptionSettings_ListContentLR"}
local WIDGETS = "/Script/UMG.Default__WidgetBlueprintLibrary"
local UTILITY = "/Script/Pal.Default__PalUtility"
local NAME = "Palished"
local VERTICAL, IMAGE = "/Script/UMG.VerticalBox", "/Script/UMG.Image"
local HORIZONTAL = "/Script/UMG.HorizontalBox"
local FILL, TOP = 1, 1 -- ESlateSizeRule Fill, EVerticalAlignment Top
local NOTE = "changes apply the next time Palworld starts; the effigy display and the minimap change at once."
local LABELS = {
    repairKeys = "Repair keys: R and Ctrl+R at the repair bench",
    durabilityBar = "Durability bar in the weapon tile",
    unarmedTile = "Fist icon when you choose bare hands",
    equipmentLayout = "Equipment layout",
    ammoSlot = "Ammo slot under the Sphere Module",
    ammoExtraSlot = "Ammo slot is one slot more, not one of yours",
    missedSpheres = "A missed Pal Sphere stays on the ground",
    craftRing = "Smooth craft ring over workbenches",
    craftTime = "Time left at workbenches",
    compassSupplyDrops = "Supply drop pictures on the compass and the map",
    compassBosses = "Nearby bosses on the compass",
    towerBosses = "Tower bosses on the compass, and on the map once beaten",
    collectionCount = "Effigies and notes above the money",
    minimap = "Minimap (+ and - zoom while you play)",
    minimapTurn = "Top of the minimap",
    minimapSize = "Size",
    minimapZoom = "Zoom, centre to edge",
    minimapFlyZoom = "Zoom while flying",
    minimapEnlarge = "Hold to enlarge",
    minimapMarkers = "Custom map markers",
    minimapPlace = "Place on the screen",
    minimapOffsetX = "Sideways offset",
    minimapOffsetY = "Vertical offset",
    minimapPanels = "Quest and base panels",
    minimapOpacity = "Opacity",
    minimapInfo = "Minimap text",
    minimapEffigies = "Effigies",
    minimapNotes = "Journal notes",
    minimapEffigyKind = "Effigy kind",
    minimapDungeons = "Dungeons",
    minimapBosses = "Bosses",
    minimapPals = "Pals",
    minimapUnderground = "Underground",
    minimapPlaceIcons = "Place icons",
    minimapEffigyIcons = "Effigy and note icons",
    minimapCollectedGrey = "Grey out collected icons",
    minimapCollectedFade = "Collected icon transparency",
    minimapPalIcons = "Pal icons",
    minimapFrameColor = "Frame and text colour",
    minimapTint = "Map picture",
    minimapBattle = "Battle lines while the fight music plays",
    minimapBattleColor = "Battle lines colour",
    minimapSmooth = "Smoothness",
}
-- the words a choice row shows, in the order of config_file.lua's words for it
local CHOICES = {collectionCount = {"All", "Compact", "Off"}, equipmentLayout = {"Normal", "Compact"},
    towerBosses = {"Leader", "Pal + leader", "Off"}, minimap = {"Off", "Round", "Square"},
    minimapTurn = {"North", "Your view"}, minimapSize = {"Medium", "Large", "Extra large", "Extra small", "Small"}, minimapZoom = {"150 m", "75 m", "300 m"},
    minimapFlyZoom = {"Off", "150 m", "300 m", "450 m", "600 m"}, minimapEnlarge = {"Off", "H", "Left Alt", "Right Alt", "Mouse 5"},
    minimapMarkers = {"Nearby", "Off", "Nearby and distant at edge"},
    minimapPlace = {"Top left", "Top right", "Bottom left", "Bottom right", "Left", "Right"},
    minimapOffsetX = {"0 px", "50 px", "100 px", "150 px", "200 px", "300 px", "400 px", "500 px"},
    minimapOffsetY = {"0 px", "50 px", "100 px", "150 px", "200 px", "300 px", "400 px", "500 px"},
    minimapPanels = {"Game's place", "Below the minimap"}, minimapOpacity = {"100%", "80%", "60%"},
    minimapCollectedGrey = {"Light", "Medium", "Strong", "Off"},
    minimapCollectedFade = {"Light", "Medium", "Strong", "Off"},
    minimapNotes = {"Off", "Shown with checks", "Missing only"},
    minimapInfo = {"Region and coordinates", "Coordinates", "Region", "Nothing"}, minimapEffigies = {"Off", "Hidden until picked up", "Shown with checks", "Missing only"},
    minimapEffigyKind = {"All", table.unpack(Config.EFFIGY_NAMES)},
    minimapDungeons = {"Off", "All, cleared ones greyed", "Only those not cleared"},
    minimapBosses = {"Off", "All, beaten ones greyed", "Only those not beaten"},
    minimapPals = {"Off", "Wild Pals and raiders", "With capture progress"},
    minimapUnderground = {"Off", "View from above"}, minimapPlaceIcons = {"Medium", "Large", "Extra large", "Small"},
    minimapEffigyIcons = {"Medium", "Large", "Extra large", "Small"}, minimapPalIcons = {"Medium", "Large", "Extra large", "Small"},
    minimapFrameColor = {"White", "Gold", "Black", "Red", "Blue", "Green", "Purple"},
    minimapTint = {"Normal", "Darker", "Vivid", "Grey"},
    minimapBattleColor = {"Red", "Orange", "Yellow", "Purple", "Blue", "White"},
    minimapSmooth = {"Every frame", "30 a second", "15 a second"}}
-- picture: a file of Pictures/; follows: instead, the row whose choice the picture shows (Pictures/<prefix><word>.jpg, the
-- word config.lua writes); video: instead, Pictures/<video>.mp4 over its first frame, <video>.jpg; beside: the picture on the
-- right of the rows (PK: the small ones), else above them, centred (the wide compass)
local species = {}
for _, name in ipairs(Config.EFFIGY_NAMES) do
    local key = "minimapShow" .. name
    LABELS[key] = name
    species[#species + 1] = key
end
local SECTIONS = {
    {"Repair bench", {"repairKeys"}},
    {"HUD", {"durabilityBar", "unarmedTile"}, picture = "settings-hud", beside = true},
    {"Workbenches", {"craftRing", "craftTime"}},
    {"Equipment", {"equipmentLayout", "ammoSlot", "ammoExtraSlot"}, follows = {"equipmentLayout", "settings-layout-"}, beside = true},
    {"Inventory", {"collectionCount"}, follows = {"collectionCount", "settings-effigies-"}, beside = true},
    {"Compass and map", {"compassSupplyDrops", "compassBosses", "towerBosses"}, picture = "settings-compass"},
    {"Pal Spheres", {"missedSpheres"}, video = "settings-spheres", id = 10},
    {"Minimap", {"minimap", "minimapTurn", "minimapSize", "minimapZoom", "minimapFlyZoom", "minimapEnlarge",
        "minimapPlace", "minimapOffsetX", "minimapOffsetY", "minimapPanels", "minimapUnderground"}, id = 7},
    {"Appearance", {"minimapOpacity", "minimapInfo", "minimapFrameColor", "minimapTint",
        "minimapBattle", "minimapBattleColor", "minimapSmooth"}, id = 8},
    {"Tracking", {"minimapMarkers", "minimapDungeons", "minimapBosses", "minimapPals", "minimapPlaceIcons", "minimapPalIcons"}, id = 11},
    {"Collectibles", {"minimapEffigies", "minimapEffigyKind", "minimapNotes", "minimapEffigyIcons", "minimapCollectedGrey", "minimapCollectedFade"}, id = 12},
    {"Effigy species", species, id = 9},
}
local CENTER = 2 -- EHorizontalAlignment

local controls = {} -- active control address -> page and row; cleared with the window
local pages = {} -- window address -> {owner, box = Palished's panel, rows, byKey}
local hooked, failure = {}, nil
local settings, onEffigies, onMinimap, later
local function guard(fn)
    local ok, err = pcall(fn)
    if not ok and failure ~= tostring(err) then
        failure = tostring(err)
        log("ERROR Palished section, off until the game restarts: " .. failure)
    end
end
-- A picture of Pictures/, imported for this page; nil (said once) when absent or refused.
local function import(context, name)
    local file = Palished.modFile("Pictures", name .. ".jpg")
    local tex, why = Palished.importPicture(context, file)
    if tex then return tex end
    once(why == "absent" and "Palished section: picture not found: " .. tostring(file) or "Palished section: the engine refused " .. file)
end

-- The pictures that follow a row: each shows the choice its row holds now; imported again if the engine let the texture
-- go (JEU.md).
local function pictures(p, key)
    for _, e in pairs(key and (p.follows[key] and {p.follows[key]} or {}) or p.follows) do
        local row = p.byKey[e.key]
        if valid(e.image) and row and valid(row.row) then
            local words = Config.CHOICES[e.key]
            local word = words[row.row.WBP_OptionSettings_ListContentLR.Current + 1] or Config.default(e.key)
            if not valid(e.textures[word]) then e.textures[word] = import(p.owner, e.prefix .. word) end
            local tex = e.textures[word]
            if tex then
                e.image:SetBrushFromTexture(tex, true)
                e.image:SetVisibility(Visibility.SelfHitTestInvisible)
            else
                e.image:SetVisibility(Visibility.Collapsed)
            end
        end
    end
end

-- The Pal Spheres picture plays the listing's clip (PK, 2026-12-13: he likes it moving, not a load on the game) as one
-- video, Pictures/settings-spheres.mp4 (H.264, 10 frames a second, 357 KB instead of 3.7 MB of frames), played by the
-- engine's own media player: in the game under Proton it plays MP4 and refuses WebM (tested 2026-12-15). Its first frame,
-- settings-spheres.jpg, shows at once; the video takes its place once it has drawn a frame (its texture has a width), so
-- a game that cannot play it (a Windows without its media codecs, say) keeps the still picture. It plays only while the
-- page is on screen (paused else; looked at every LOOK ms) and is closed, the looks ending, as soon as its window leaves the
-- screen (seen on it once, then not; or a parent it had, lost). At the title the window has no parent and outlives its
-- closing, its page hidden, until the engine frees it (a world loaded, a new window, or a garbage collection): the looks
-- touched it then and crashed the game (PK's game, 2026-12-18, the tab opened at the title then a world loaded; the
-- sandbox the same day, Apply and Yes at the title then a crash 7 s later). A new window or a world left clears pages,
-- and the window's memory can go to another object (its validity and class are asked first): then the looks end and the
-- player is left alone, gone with its window or soon (the engine closes it as it goes). The texture in the picture's brush
-- holds the player, the player its source. An error stops the video alone, never the panel.
local LOOK = 500
local MEDIA = "/Script/MediaAssets."
local function classOf(object)
    local ok, class = pcall(function() return object:GetClass():GetAddress() end)
    return ok and class or nil
end
local function play(p, v)
    local class = classOf(p.owner)
    local f = class and io.open(v.file, "rb")
    if not f then
        if class then once("Palished section: video not found: " .. tostring(v.file) .. "; its picture stays") end
        return
    end
    f:close()
    local player = StaticConstructObject(StaticFindObject(MEDIA .. "MediaPlayer"), p.owner)
    local source = StaticConstructObject(StaticFindObject(MEDIA .. "FileMediaSource"), p.owner)
    local texture = StaticConstructObject(StaticFindObject(MEDIA .. "MediaTexture"), p.owner)
    source.FilePath = v.file
    pcall(function() texture.MediaPlayer = player end) -- held by the texture (SetMediaPlayer's own link is weak)
    texture:SetMediaPlayer(player)
    pcall(function() texture:UpdateResource() end) -- a texture made at run time may need it to get its resource
    player:SetLooping(true)
    if not player:OpenSource(source) then
        once("Palished section: the game cannot play the Pal Spheres video; its picture stays")
        return
    end
    local parented, playing, drawn, seen = valid(p.owner:GetParent()), true, false, false
    local function there() return pages[p.address] == p and valid(p.owner) and classOf(p.owner) == class end
    local function stop() -- closed only while its window is surely there: its page kept, valid, its class the same
        if there() and valid(player) then pcall(function() player:Close() end) end
    end
    local look
    local function tick()
        local ok, err = pcall(look)
        if not ok then stop(); once("Palished section: the Pal Spheres video stopped: " .. tostring(err)) end
    end
    look = function()
        if not there() or not valid(v.image) or not valid(player) then return stop() end
        if p.owner:IsVisible() then seen = true elseif seen then return stop() end -- the window left the screen: closed
        if parented and not valid(p.owner:GetParent()) then return stop() end -- the window lost its parent: closed
        local shown = ModsTab.shown(p.owner) and valid(p.box) and p.box:IsVisible()
        if shown ~= playing then
            playing = shown
            if shown then player:Play() else player:Pause() end
        end
        if not drawn and valid(texture) and texture:GetWidth() > 0 then
            drawn = true
            v.image:SetBrushResourceObject(texture)
            log("Palished section: the Pal Spheres video plays")
        end
        later(LOOK, tick)
    end
    tick()
end

-- A row's value as the control holds it now: the choice's index, or ON/OFF.
local function value(row)
    if row.choices then return row.row.WBP_OptionSettings_ListContentLR.Current end
    return row.row.WBP_OptionSettings_ListContentSwitch.CurrentIsOn == true
end
local function choice(row, values)
    if row.kept and value(row) == row.keptIndex then values[row.key] = row.kept -- a free number of config.lua, its row untouched
    elseif row.choices then values[row.key] = Config.CHOICES[row.key][value(row) + 1] or Config.default(row.key)
    else values[row.key] = value(row) end
end
local function fill(p, values)
    p.filling = true
    for _, row in ipairs(p.rows) do
        local v = values[row.key]
        if row.choices then
            local index = 0
            for i, word in ipairs(Config.CHOICES[row.key]) do if word == v then index = i - 1 end end
            row.kept = nil
            if Config.NUMBERS[row.key] and v ~= Config.CHOICES[row.key][index + 1] then
                -- a number of config.lua that is not a step: the row shows the nearest step (the lower of two) and the number stays
                -- in the file unless the row changes
                local best
                for i, word in ipairs(Config.CHOICES[row.key]) do
                    if not best or math.abs(tonumber(word) - tonumber(v)) < math.abs(tonumber(Config.CHOICES[row.key][best]) - tonumber(v)) then best = i end
                end
                index = best - 1
                row.kept, row.keptIndex = v, index
            end
            row.row:SetSelecter_String(row.choices, index)
        else
            row.row:SetSwitcher(v ~= false)
        end
    end
    p.filling = false
    for _, row in ipairs(p.rows) do row.shown = value(row) end -- what the controls show now: a hover is not a change
    pictures(p)
end

-- Our panel in the Mod Settings page of the Settings window: the note in the Common panel's tips box (mods_tab.lua makes it,
-- with the name and version); then each part of the game: its title in the Common titles' style, its picture, its rows. False
-- while the window or the Game Settings page it copies from is not built yet.
local function build(owner)
    -- Not "the window's address is in pages, so done": a closed window's memory goes to a new one (PALISHED.md), and the game
    -- can build its pages again, clearing the scroll list. The record counts only while its panel is the one the page holds.
    local address = owner:GetAddress()
    local old = pages[address]
    -- where the time goes, for the first opening of Settings (PK, 2026-12-12: "it takes time before I reach option")
    local t0, spent = os.clock(), {pictures = 0, rows = 0}
    local say = Words.say() -- read at each panel: the game's language can change between two openings of Settings
    local box, created = ModsTab.section(owner, NAME, Palished.VERSION, say(NOTE))
    if not box then return false end -- the window's Game Settings page has not run its Construct yet
    if not created then
        if old and valid(old.box) and old.box:GetAddress() == box:GetAddress() then return true end
        pages[address] = nil
        once("Palished section: already on this page, left as it is")
        return true
    end
    controls = {} -- a rebuilt panel replaces every old control handle
    local common = owner.GameSettings.VerticalBox_Common
    local widgets = StaticFindObject(WIDGETS)
    local pc = StaticFindObject(UTILITY):GetLocalPlayerController(owner)
    local p = {owner = owner, address = address, box = box, rows = {}, byKey = {}, follows = {}}
    local sample = child(common, "WBP_OptionSettings_Common_HideCraftExpLog")
    local rowClass = LoadAsset(ROW)
    local t1 = os.clock()
    ModsTab.title(owner, box, "PalishedSectionGeneral", say("General"))
    for index, section in ipairs(SECTIONS) do
        local si = section.id or index
        ModsTab.title(owner, box, "PalishedSection" .. si, say(section[1]))
        local holder = box -- where the section's rows go
        if section.picture or section.follows or section.video then
            local image = ModsTab.make(owner, StaticFindObject(IMAGE), "PalishedPicture" .. si)
            assert(valid(image), "Could not make a Palished picture")
            if section.beside then -- rows on the left, filling the width; the picture on the right, at the top
                local side = ModsTab.make(owner, StaticFindObject(HORIZONTAL), "PalishedSide" .. si)
                local rows = ModsTab.make(owner, StaticFindObject(VERTICAL), "PalishedRows" .. si)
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
            if section.follows then
                p.follows[section.follows[1]] = {key = section.follows[1], prefix = section.follows[2], image = image, textures = {}}
            else
                local tp = os.clock()
                local tex = import(owner, section.picture or section.video)
                if tex then image:SetBrushFromTexture(tex, true) else image:SetVisibility(Visibility.Collapsed) end
                if tex and section.video then p.video = {image = image, file = Palished.modFile("Pictures", section.video .. ".mp4")} end
                spent.pictures = spent.pictures + os.clock() - tp
            end
        end
        local tr = os.clock()
        for _, key in ipairs(section[2]) do
            local row = widgets:Create(owner, rowClass, pc)
            assert(valid(row), "Could not make a Palished row")
            local s3 = holder:AddChildToVerticalBox(row)
            if valid(sample) then s3:SetPadding(sample.Slot.Padding) end
            row:SetInteractable(true)
            row.BP_PalTextBlock_Name:SetText(FText(say(LABELS[key])))
            local shown = nil -- the choice words, in the order of config_file.lua's
            if CHOICES[key] then shown = {}; for i, word in ipairs(CHOICES[key]) do shown[i] = say(word) end end
            local r = {key = key, row = row, choices = shown}
            p.rows[#p.rows + 1] = r
            p.byKey[key] = r
            local control = shown and row.WBP_OptionSettings_ListContentLR or row.WBP_OptionSettings_ListContentSwitch
            if valid(control) then controls[control:GetAddress()] = {page = p, row = r} end
        end
        spent.rows = spent.rows + os.clock() - tr
    end
    local t2 = os.clock()
    fill(p, Config.read())
    local t3 = os.clock()
    -- the mod's tab appears
    assert(ModsTab.ready(owner, box), "could not add the Palished tab to the Mod Settings page")
    pages[owner:GetAddress()] = p
    if p.video then
        local ok, err = pcall(play, p, p.video)
        if not ok then once("Palished section: the Pal Spheres video stopped: " .. tostring(err)) end
    end
    -- once the rows have been built on screen, the values again (as Beryl settles its own rows)
    later(300, function() guard(function()
        if valid(owner) and not owner.GameSettings.SomethingChanged and pages[owner:GetAddress()] == p then fill(p, Config.read()) end
    end) end)
    local function ms(s) return string.format("%.0f", s * 1000) end
    log("Palished section: ready in the Mod Settings menu, " .. #p.rows .. " rows, in " .. ms(os.clock() - t0) .. " ms (panel "
        .. ms(t1 - t0) .. ", titles and boxes " .. ms(t2 - t1 - spent.pictures - spent.rows) .. ", pictures " .. ms(spent.pictures)
        .. ", rows " .. ms(spent.rows) .. ", values and pictures that follow a row " .. ms(t3 - t2) .. ", tab " .. ms(os.clock() - t3) .. ")")
    return true
end

-- The shared menu belongs to every mod that has the file, not to Palished's panel: an error in Palished's own hooks
-- (`failure`) must not stop it, and an error in it must not turn the panel off. So it has a guard of its own, which logs and
-- sets nothing.
local function shared(fn)
    local ok, err = pcall(fn)
    if not ok then once("ERROR Mod Settings menu: " .. tostring(err)) end
end

-- One of our rows changed: the window has something to apply, as the game's own rows say (its Game Settings page, marked).
local function changed(context)
    guard(function()
        local control = context:get()
        if not valid(control) then return end
        local address = control:GetAddress()
        local entry = controls[address]
        if not entry then return end
        local p, row = entry.page, entry.row
        if pages[p.address] ~= p or p.filling or not valid(p.owner) or not valid(p.box) or not valid(row.row) then return end
        local c = row.choices and row.row.WBP_OptionSettings_ListContentLR or row.row.WBP_OptionSettings_ListContentSwitch
        if not valid(c) or c:GetAddress() ~= address then return end
        -- Hover fires the same hook; only an actual movement marks settings changed.
        local now = value(row)
        if now == row.shown then return end
        row.shown = now
        row.kept = nil
        shared(function() ModsTab.changed(p.owner) end)
        if row.choices then pictures(p, row.key) end
    end)
end

-- The game applies its settings (the window calls ApplySettings on each of its pages when the player confirms; the Game
-- Settings page is the window's, found through it): ours go to config.lua; the effigy display follows at once.
local function apply(context)
    guard(function()
        local page = context:get()
        local p
        for _, q in pairs(pages) do if valid(q.owner) and valid(page) and valid(q.owner.GameSettings) and q.owner.GameSettings:GetAddress() == page:GetAddress() then p = q end end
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
        local moved = false
        for _, name in ipairs(Config.MINIMAP) do
            if settings[name] ~= values[name] then settings[name] = values[name]; moved = true end
        end
        if moved and onMinimap then onMinimap() end
        local off = {}
        for _, name in ipairs(Config.NAMES) do
            if (values[name] == false or values[name] == "off") and not name:find("^minimap") then off[#off + 1] = name end
        end
        log("Palished section: config.lua saved; " .. (#off == 0 and "every feature on" or "off: " .. table.concat(off, ", "))
            .. "; effigies " .. values.collectionCount .. "; minimap " .. values.minimap)
    end)
end

-- RegisterHook looks the function up itself and throws when it is missing: one lookup of a /Game path (about 17 ms,
-- JEU.md), not two. A try that fails leaves the loader a reference to the callback, hence a few tries only.
local tries, attempts = {}, 0
local function hook(path, fn)
    if hooked[path] then return true end
    if (tries[path] or 0) >= 6 then return false end
    tries[path] = (tries[path] or 0) + 1
    attempts = attempts + 1
    hooked[path] = pcall(RegisterHook, path, fn) or nil
    return hooked[path] == true
end

local adopt
-- The game builds its pages again (it clears the scroll list first): ours again after it. The hook may never fire (unproven).
local function reset(context)
    local owner = context:get()
    later(100, function() adopt(owner, true) end)
end
-- The window is built (or built again: ResetInnerSettingWidgets): the shared menu's hooks, its left button and page, then our
-- panel. The hooks go in from a timer, never from inside a hook (JEU.md), once the window's classes are loaded.
function adopt(owner, again)
    if not live(owner) then return end
    shared(function() -- the shared menu does not depend on our panel being healthy
        local before, started = attempts, os.clock()
        for _, h in ipairs(ModsTab.hooks()) do hook(h.path, h.fn) end
        hook(WINDOW .. ":ResetInnerSettingWidgets", reset)
        -- the cost of each mod's copy of the shared hooks, measured on PK's first look (JEU.md guesses 17 ms for each lookup)
        if attempts > before then log(string.format("Palished section: %d hook tries in %.0f ms of CPU time", attempts - before, (os.clock() - started) * 1000)) end
        ModsTab.window(owner)
    end)
    if failure then return end
    guard(function()
        hook(PAGE .. ":ApplySettings", apply)
        for _, path in ipairs(CHANGES) do hook(path, changed) end
        if not build(owner) then
            if again then later(500, function() adopt(owner, false) end) else once("Palished section: the Settings window was not ready") end
        end
    end)
end

return function(timer, shared, effigies, minimap)
    later, settings, onEffigies, onMinimap = timer, shared, effigies, minimap
    RegisterLoadMapPreHook(function() pages = {}; controls = {}; ModsTab.forget() end) -- handles of the world being left (JEU.md)
    NotifyOnNewObject(WINDOW, function(owner)
        controls = {}
        pages = {} -- one Settings window at a time: a record is of a window that is gone, its address may be this one's
        later(100, function() adopt(owner, true) end) -- after the window ran its Construct and made its pages
    end)
    log("Loaded: a Palished tab in the Mod Settings menu of Settings (left column, under Controls)")
end
