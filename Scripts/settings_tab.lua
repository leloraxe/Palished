-- mods_tab owns the shared page, navigation and tab bar. Palished owns these
-- rows and the hooks that apply them. Mark Game Settings changed to use the
-- native confirmation dialog. Restore to Default only handles vanilla pages.
-- Minimap changes apply immediately, collection counts on the next inventory
-- opening and other features at the next start. Preview images are JPEGs
-- because the game importer accepts PNG and JPEG but refuses WebP and GIF.
local Config = require("config_file")
local Picker = require("effigy_picker")
local Buttons = require("settings_buttons")
local Placement = require("placement_picker")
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
    minimapZoomIn = "Zoom in key", minimapZoomOut = "Zoom out key",
    minimapHidePicked = "Hide collected effigies on minimap",
    worldMapEffigies = "World map effigies", worldMapNotes = "World map journal notes",
    compassEffigies = "Compass effigies", compassNotes = "Compass journal notes",
    compassRange = "Compass collectible range", compassLimit = "Maximum compass collectibles",
    hideFoundEffigies = "Hide collected effigies on map and compass",
    responsiveness = "Responsiveness",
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
    minimapTurn = "Top of the minimap",
    minimapZoom = "Map range, centre to edge",
    minimapFlyZoom = "Map range while flying",
    minimapEnlarge = "Hold to enlarge panel",
    minimapMarkers = "Custom map markers",
    minimapOpacity = "Opacity",
    minimapInfo = "Minimap text",
    minimapEffigies = "Effigies",
    minimapNotes = "Journal notes",
    minimapDungeons = "Dungeons",
    minimapBosses = "Bosses",
    minimapPals = "Pals",
    minimapCaptureStyle = "Capture style",
    minimapUnderground = "Underground",
    minimapPlaceIcons = "Place icons",
    minimapEffigyIcons = "Effigy and note icons",
    minimapCollectedGrey = "Grey out collected icons",
    minimapCollectedFade = "Collected icon transparency",
    minimapPalIcons = "Pal icons",
    minimapFrameColor = "Frame and text colour",
    minimapTint = "Map picture",
    minimapBattle = "Combat light around the minimap",
    minimapBattleColor = "Combat light colour",
    minimapSmooth = "Smoothness",
}
-- the words a choice row shows, in the order of config_file.lua's words for it
local effigies = {"Off", "Discovered (grey)", "Full view"}
local notes = {"Off", "Missing only", "Shown with checks"}
local function zoomKeys(default)
    local choices = {table.unpack(require("minimap_keys").labels)}
    choices[1] = default
    return choices
end
local CHOICES = {minimapZoomIn = zoomKeys("+ / Num +"), minimapZoomOut = zoomKeys("- / Num -"),
    worldMapEffigies = effigies, compassEffigies = effigies, worldMapNotes = notes, compassNotes = notes,
    compassRange = {"150 m", "300 m", "50 m", "100 m"}, compassLimit = {"5", "10", "1", "3"},
    responsiveness = {"Disabled", "Snappier", "Instant"}, collectionCount = {"All", "Compact", "Off"}, equipmentLayout = {"Normal", "Compact"},
    towerBosses = {"Leader", "Pal + leader", "Off"},
    minimapTurn = {"North", "Your view"}, minimapZoom = {"150 m", "75 m", "300 m"},
    minimapFlyZoom = {"Off", "150 m", "300 m", "450 m", "600 m"}, minimapEnlarge = {"Off", "H", "Left Alt", "Right Alt", "Mouse 5"},
    minimapMarkers = {"Nearby", "Off", "Nearby and distant at edge"},
    minimapOpacity = {"100%", "80%", "60%"},
    minimapCollectedGrey = {"Light", "Medium", "Strong", "Off"},
    minimapCollectedFade = {"Light", "Medium", "Strong", "Off"},
    minimapNotes = {"Off", "Shown with checks", "Missing only"},
    minimapInfo = {"Region and coordinates", "Coordinates", "Region", "Nothing"}, minimapEffigies = effigies,
    minimapDungeons = {"Off", "All, cleared ones greyed", "Only those not cleared"},
    minimapBosses = {"Off", "All, beaten ones greyed", "Only those not beaten"},
    minimapPals = {"Off", "Wild Pals and raiders", "With capture progress"},
    minimapCaptureStyle = {"Numbers", "Progress ring", "Ring and numbers"},
    minimapUnderground = {"Off", "View from above"}, minimapPlaceIcons = {"Medium", "Large", "Extra large", "Small"},
    minimapEffigyIcons = {"Medium", "Large", "Extra large", "Small"}, minimapPalIcons = {"Medium", "Large", "Extra large", "Small"},
    minimapFrameColor = {"White", "Gold", "Black", "Red", "Blue", "Green", "Purple"},
    minimapTint = {"Normal", "Darker", "Vivid", "Grey"},
    minimapBattleColor = {"Red", "Orange", "Yellow", "Purple", "Blue", "White"},
    minimapSmooth = {"Every frame", "30 a second", "15 a second"}}
-- picture: a file of Pictures/; follows: instead, the row whose choice the picture shows (Pictures/<prefix><word>.jpg, the
-- word config.lua writes); video: instead, Pictures/<video>.mp4 over its first frame, <video>.jpg; beside: the picture on the
-- right of the rows (PK: the small ones), else above them, centred (the wide compass)
local SECTIONS = {
    {"General", {"responsiveness"}},
    {"Repair bench", {"repairKeys"}},
    {"HUD", {"durabilityBar", "unarmedTile"}, picture = "settings-hud", beside = true},
    {"Workbenches", {"craftRing", "craftTime"}},
    {"Equipment", {"equipmentLayout", "ammoSlot", "ammoExtraSlot"}, follows = {"equipmentLayout", "settings-layout-"}, beside = true},
    {"Inventory", {"collectionCount"}, follows = {"collectionCount", "settings-effigies-"}, beside = true},
    {"Compass and map", {"compassSupplyDrops", "compassBosses", "towerBosses"}, picture = "settings-compass"},
    {"Pal Spheres", {"missedSpheres"}, video = "settings-spheres"},
    {"Minimap", {"minimapTurn", "minimapZoom", "minimapFlyZoom", "minimapZoomIn", "minimapZoomOut", "minimapEnlarge",
        "minimapUnderground"}, placement = true},
    {"Appearance", {"minimapOpacity", "minimapInfo", "minimapFrameColor", "minimapTint",
        "minimapBattle", "minimapBattleColor", "minimapSmooth"}},
    {"Tracking", {"minimapMarkers", "minimapDungeons", "minimapBosses", "minimapPals", "minimapCaptureStyle", "minimapPlaceIcons", "minimapPalIcons"}},
    {"Collectibles", {"minimapEffigies", "minimapNotes", "minimapEffigyIcons", "minimapCollectedGrey", "minimapCollectedFade", "minimapHidePicked"}},
    {"World map and compass", {"worldMapEffigies", "worldMapNotes", "compassEffigies", "compassNotes",
        "compassRange", "compassLimit", "hideFoundEffigies"}},
}
local CENTER = 2 -- EHorizontalAlignment

local controls = {} -- active control address -> page and row; cleared with the window
local pages = {} -- window address -> {owner, box = Palished's panel, rows, byKey}
local hooks, failure = Palished.hooks(), nil
local settings, onEffigies, onMinimap, later, cancel, panelMetrics
local windowAddress, closingAddress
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
    local mediaPlayer = StaticFindObject(MEDIA .. "MediaPlayer")
    local player = StaticConstructObject(mediaPlayer, p.owner)
    local playerClass = mediaPlayer:GetAddress()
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
    local function ours() return valid(player) and classOf(player) == playerClass end
    local function stop() -- closed only while its window is surely there: its page kept, valid, its class the same
        if p.stopVideo ~= stop then return end
        p.stopVideo = nil
        if there() and ours() then pcall(function() player:Close() end) end
    end
    p.stopVideo = stop
    local look
    local function tick()
        if p.stopVideo ~= stop then return end
        local ok, err = pcall(look)
        if not ok then stop(); once("Palished section: the Pal Spheres video stopped: " .. tostring(err)) end
    end
    look = function()
        if not there() or not valid(v.image) or not ours() then return stop() end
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

local function startVideo(p)
    if not p.video or p.stopVideo then return end
    local ok, err = pcall(play, p, p.video)
    if not ok then once("Palished section: the Pal Spheres video stopped: " .. tostring(err)) end
end

-- A row's value as the control holds it now: the choice's index, or ON/OFF.
local function value(row)
    if row.choices then return row.row.WBP_OptionSettings_ListContentLR.Current end
    return row.row.WBP_OptionSettings_ListContentSwitch.CurrentIsOn == true
end
local function choice(row)
    if row.choices then return Config.CHOICES[row.key][value(row) + 1] or Config.default(row.key) end
    return value(row)
end
local function fill(p, values, reopened)
    p.original = values
    p.filling = true
    for _, row in ipairs(p.rows) do
        -- Construct can reset the label when the game reuses a closed window.
        if reopened then row.row.BP_PalTextBlock_Name:SetText(FText(row.label)) end
        local v = values[row.key]
        if row.choices then
            local index = 0
            for i, word in ipairs(Config.CHOICES[row.key]) do if word == v then index = i - 1 end end
            row.row:SetSelecter_String(row.choices, index)
        else
            row.row:SetSwitcher(v ~= false)
        end
    end
    p.filling = false
    for _, row in ipairs(p.rows) do row.shown = value(row) end
    p.picker.fill(values)
    p.placement.fill(values, reopened)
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
        if old and Palished.same(old.box, box) then
            if old.closed then
                old.closed = nil
                fill(old, Config.read(), true)
                startVideo(old)
            end
            return true
        end
        pages[address] = nil
        once("Palished section: already on this page, left as it is")
        return true
    end
    controls = {} -- a rebuilt panel replaces every old control handle
    local common = owner.GameSettings.VerticalBox_Common
    local widgets = StaticFindObject(WIDGETS)
    local pc = StaticFindObject(UTILITY):GetLocalPlayerController(owner)
    local p = {owner = owner, address = address, box = box, rows = {}, byKey = {}, follows = {}}
    p.ui = Buttons(owner, widgets, pc, ModsTab.makePrivate,
        function() return pages[address] == p and not p.closed and valid(owner) and owner:IsVisible() and valid(box) end)
    local sample = child(common, "WBP_OptionSettings_Common_HideCraftExpLog")
    local rowClass = LoadAsset(ROW)
    local t1 = os.clock()
    for _, section in ipairs(SECTIONS) do
        ModsTab.titlePrivate(owner, box, say(section[1]))
        local holder = box -- where the section's rows go
        if section.picture or section.follows or section.video then
            local image = ModsTab.makePrivate(owner, StaticFindObject(IMAGE))
            assert(valid(image), "Could not make a Palished picture")
            if section.beside then -- rows on the left, filling the width; the picture on the right, at the top
                local side = ModsTab.makePrivate(owner, StaticFindObject(HORIZONTAL))
                local rows = ModsTab.makePrivate(owner, StaticFindObject(VERTICAL))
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
        if section.placement then
            p.placement = Placement(owner, holder, p.ui, say, later, panelMetrics, ModsTab.changed,
                function() return ModsTab.shown(owner) and box:IsVisible() end)
        end
        for _, key in ipairs(section[2]) do
            local row = widgets:Create(owner, rowClass, pc)
            assert(valid(row), "Could not make a Palished row")
            local s3 = holder:AddChildToVerticalBox(row)
            if valid(sample) then s3:SetPadding(sample.Slot.Padding) end
            row:SetInteractable(true)
            local label = say(LABELS[key])
            row.BP_PalTextBlock_Name:SetText(FText(label))
            local shown = nil -- the choice words, in the order of config_file.lua's
            if CHOICES[key] then shown = {}; for i, word in ipairs(CHOICES[key]) do shown[i] = say(word) end end
            local r = {key = key, row = row, label = label, choices = shown}
            p.rows[#p.rows + 1] = r
            p.byKey[key] = r
            if key == "minimapEffigies" then
                p.picker = Picker.create(owner, holder, p.ui, say, later, ModsTab.changed)
            end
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
    startVideo(p)
    -- once the rows have been built on screen, the values again (as Beryl settles its own rows)
    later(300, function() guard(function()
        if pages[p.address] ~= p or closingAddress == p.address or not live(owner) or not owner:IsVisible() then return end
        local game = owner.GameSettings
        if valid(game) and not game.SomethingChanged then fill(p, Config.read()) end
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
        if p.filling or not p.ui.current() or not valid(row.row) then return end
        local c = row.choices and row.row.WBP_OptionSettings_ListContentLR or row.row.WBP_OptionSettings_ListContentSwitch
        if not valid(c) or c:GetAddress() ~= address then return end
        -- Hover fires the same hook; only an actual movement marks settings changed.
        local now = value(row)
        if now == row.shown then return end
        row.shown = now
        if row.key == "minimapEffigies" or row.key == "worldMapEffigies" or row.key == "compassEffigies" then
            p.picker.show(value(p.byKey.minimapEffigies) + value(p.byKey.worldMapEffigies) + value(p.byKey.compassEffigies) > 0)
        end
        shared(function() ModsTab.changed(p.owner) end)
        if row.choices then pictures(p, row.key) end
    end)
end

-- Only read the file once a control differs from the last confirmed draft.
-- Manual edits to untouched fields survive, including both pickers.
local function saveDraft(p)
    local draft = {}
    for _, row in ipairs(p.rows) do draft[row.key] = choice(row) end
    p.picker.write(draft)
    p.placement.write(draft)
    local saved, changed
    for name, v in pairs(draft) do
        if v ~= p.original[name] then
            saved = saved or Config.read()
            if v ~= saved[name] then saved[name], changed = v, true end
        end
    end
    if not saved then return end
    if changed then
        local ok, err = Config.save(saved)
        if not ok then log("Palished section: config.lua not saved (" .. tostring(err) .. ")"); return end
    end
    -- Refill all controls only when a file edit needs to appear on screen.
    for name, v in pairs(draft) do
        if saved[name] ~= v then fill(p, saved); return saved, changed end
    end
    p.original = saved
    p.picker.fill(saved)
    return saved, changed
end

-- The game applies every page when the player confirms.
local function apply(context)
    guard(function()
        local page = context:get()
        local p
        for _, q in pairs(pages) do if valid(q.owner) and valid(page) and valid(q.owner.GameSettings) and q.owner.GameSettings:GetAddress() == page:GetAddress() then p = q end end
        if not p or p.closed then return end
        local values, changed = saveDraft(p)
        if not values then return end
        local before = settings.collectionCount
        settings.collectionCount = values.collectionCount
        if before ~= values.collectionCount and onEffigies then onEffigies(values.collectionCount) end
        local moved = false
        for _, name in ipairs(Config.MINIMAP) do
            if settings[name] ~= values[name] then settings[name] = values[name]; moved = true end
        end
        if moved and onMinimap then onMinimap() end
        if not changed then return end
        local off = {}
        for _, name in ipairs(Config.NAMES) do
            if (values[name] == false or values[name] == "off" or values[name] == "disabled") and not Config.live[name] then off[#off + 1] = name end
        end
        log("Palished section: config.lua saved; " .. (#off == 0 and "every feature on" or "off: " .. table.concat(off, ", "))
            .. "; effigies " .. values.collectionCount .. "; minimap " .. values.minimap)
    end)
end

local hook = hooks.bind

-- The shared menu already listens to this Blueprint class. A picker button
-- lives outside its tab bar, so dispatch it locally from the same hook.
local function menuHook(h)
    if not h.path:find("WBP_OptionSettings_TabButton_C:", 1, true) then return h.fn end
    return function(context)
        local b = context:get()
        if valid(b) then
            for _, p in pairs(pages) do
                shared(function() p.ui.click(b) end)
            end
        end
        h.fn(context)
    end
end

local adopt
-- IsVisible stays true during the fade. Cancel builds, picker work and video
-- ticks now, even if Reset runs before the next frame. Only close the player
-- outside the hook, while its page still belongs to this window.
local function closing(context)
    local owner = context:get()
    if not live(owner) then return end
    local address = owner:GetAddress()
    if windowAddress and windowAddress ~= address then return end
    closingAddress = address
    cancel()
    local p = pages[address]
    if p then
        p.closed = true
        if p.stopVideo then later(0, p.stopVideo) end
    end
end
-- The game can reuse the same window and rebuild its pages after reopening.
local function reset(context)
    if not windowAddress and not closingAddress then return end
    local owner = context:get()
    if not live(owner) or owner:GetAddress() ~= (windowAddress or closingAddress) then return end
    closingAddress = nil
    later(100, function() adopt(owner, true) end)
end
local function windowHooks()
    hook(WINDOW .. ":ClosePanel", closing)
    hook(WINDOW .. ":ResetInnerSettingWidgets", reset)
end
-- The window is built (or built again: ResetInnerSettingWidgets): the shared menu's hooks, its left button and page, then our
-- panel. The hooks go in from a timer, never from inside a hook (JEU.md), once the window's classes are loaded.
function adopt(owner, again)
    if not live(owner) then return end
    local address = owner:GetAddress()
    if windowAddress and windowAddress ~= address then return end
    windowAddress = address
    windowHooks() -- bounded retry if the functions were unavailable at creation
    if closingAddress == address then return end
    if not owner:IsVisible() then
        if again then later(500, function() adopt(owner, false) end) end
        return
    end
    shared(function() -- the shared menu does not depend on our panel being healthy
        local before, started = hooks.attempts, os.clock()
        for _, h in ipairs(ModsTab.hooks()) do
            if not hooks[h.path] then hook(h.path, menuHook(h)) end
        end
        -- the cost of each mod's copy of the shared hooks, measured on PK's first look (JEU.md guesses 17 ms for each lookup)
        if hooks.attempts > before then log(string.format("Palished section: %d hook tries in %.0f ms of CPU time", hooks.attempts - before, (os.clock() - started) * 1000)) end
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

return function(timer, shared, effigies, minimap, measure)
    panelMetrics = measure
    settings, onEffigies, onMinimap = shared, effigies, minimap
    later, cancel = Palished.scopedTimer(timer)
    local function forget()
        cancel()
        windowAddress, closingAddress, pages, controls = nil, nil, {}, {}
        ModsTab.forget()
    end
    RegisterLoadMapPreHook(forget)
    NotifyOnNewObject(WINDOW, function(owner)
        forget() -- a new window can reuse the previous one's address
        windowHooks() -- a close and reopen may both precede our first timer
        -- Wait until Construct before inspecting the object, even for its address.
        later(100, function() adopt(owner, true) end) -- after the window ran its Construct and made its pages
    end)
    log("Loaded: a Palished tab in the Mod Settings menu of Settings (left column, under Controls)")
end
