-- Each option pairs its saved value with its menu text. Only the layout
-- of sections and the custom pickers belong to the settings window.
local Collections = require("collections")
local Keys = require("minimap_keys")
local M = {NAMES={}, MINIMAP={}, CHOICES={}, labels={}, words={}, live={}}
local defaults = {settingsTab=true}

local function values(...) return {values={...}} end
local function options(...)
    local args, values, words = {...}, {}, {}
    assert(#args % 2 == 0, "missing option label")
    for i = 1, #args, 2 do
        values[#values+1], words[#words+1] = args[i], args[i+1]
    end
    return {values=values, words=words}
end

local function zoomKeys(label)
    local words = {table.unpack(Keys.labels)}
    words[1] = label
    return {values=Keys.keys, words=words}
end

local function register(target)
    return function(name, label, choices, default)
        M.NAMES[#M.NAMES+1] = name
        M.labels[name] = label
        if choices then
            M.CHOICES[name], M.words[name] = choices.values, choices.words
        end
        if default == nil then default = choices and choices.values[1] or true end
        defaults[name] = default
        if target then
            M.MINIMAP[#M.MINIMAP+1] = name
            M.live[name] = target
        end
    end
end

local setting = register()
local hud, shortcut = register("hud"), register("keys")
local overlay, shared = register("overlay"), register("shared")
local effigies = options("off", "Off", "secret", "Discovered (grey)", "shown", "Full view")
local notes = options("off", "Off", "missing", "Missing only", "shown", "Shown with checks")
local sizes = options("medium", "Medium", "large", "Large", "xlarge", "Extra large", "small", "Small")
local strength = options("light", "Light", "medium", "Medium", "strong", "Strong", "off", "Off")

setting("responsiveness", "Responsiveness", options("disabled", "Disabled", "snappier", "Snappier", "instant", "Instant"), "snappier")
setting("repairKeys", "Repair keys: R and Ctrl+R at the repair bench")
setting("durabilityBar", "Durability bar in the weapon tile")
setting("unarmedTile", "Fist icon when you choose bare hands")
setting("equipmentLayout", "Equipment layout", options("normal", "Normal", "compact", "Compact"))
setting("ammoSlot", "Ammo slot under the Sphere Module")
setting("ammoExtraSlot", "Ammo slot is one slot more, not one of yours")
setting("missedSpheres", "A missed Pal Sphere stays on the ground")
setting("craftRing", "Smooth craft ring over workbenches")
setting("craftTime", "Time left at workbenches")
setting("compassSupplyDrops", "Supply drop pictures on the compass and the map")
setting("compassBosses", "Nearby bosses on the compass")
setting("towerBosses", "Tower bosses on the compass, and on the map once beaten", options("leader", "Leader", "duo", "Pal + leader", "off", "Off"))
setting("collectionCount", "Effigies and notes above the money", options("all", "All", "compact", "Compact", "off", "Off"))

hud("minimap", nil, values("off", "round", "square"), "round")
hud("minimapTurn", "Top of the minimap", options("north", "North", "turn", "Your view"))
hud("minimapSize", nil, values("medium", "large", "xlarge", "xsmall", "small"))
hud("minimapZoom", "Map range, centre to edge", options("medium", "150 m", "near", "75 m", "far", "300 m"))
hud("minimapFlyZoom", "Map range while flying", options("off", "Off", "150", "150 m", "300", "300 m", "450", "450 m", "600", "600 m"))
hud("minimapEnlarge", "Hold to enlarge panel", options("off", "Off", "h", "H", "leftalt", "Left Alt", "rightalt", "Right Alt", "mouse5", "Mouse 5"))
hud("minimapMarkers", "Custom map markers", options("nearby", "Nearby", "off", "Off", "edge", "Nearby and distant at edge"))
hud("minimapPlace", nil, values("topleft", "topright", "bottomleft", "bottomright", "left", "right"))
hud("minimapOffsetX", nil, values("0"))
hud("minimapOffsetY", nil, values("0"))
hud("minimapPanels", nil, values("game", "below", "custom"))
hud("minimapOpacity", "Opacity", options("100", "100%", "80", "80%", "60", "60%"))
hud("minimapInfo", "Minimap text", options("both", "Region and coordinates", "coordinates", "Coordinates", "region", "Region", "off", "Nothing"))
hud("minimapEffigies", "Effigies", effigies, "secret")

shared("minimapEffigyKind", nil, {values=Collections.choices})

hud("minimapNotes", "Journal notes", options("off", "Off", "shown", "Shown with checks", "missing", "Missing only"), "shown")
hud("minimapDungeons", "Dungeons", options("off", "Off", "all", "All, cleared ones greyed", "open", "Only those not cleared"))
hud("minimapBosses", "Bosses", options("off", "Off", "all", "All, beaten ones greyed", "unbeaten", "Only those not beaten"))
hud("minimapPals", "Pals", options("off", "Off", "wild", "Wild Pals and raiders", "counts", "With capture progress"))
hud("minimapCaptureStyle", "Capture style", options("numbers", "Numbers", "ring", "Progress ring", "both", "Ring and numbers"))
hud("minimapUnderground", "Underground", options("off", "Off", "view", "View from above"))
hud("minimapPlaceIcons", "Place icons", sizes)

shared("minimapEffigyIcons", "Effigy and note icons", sizes)

hud("minimapCollectedGrey", "Grey out collected icons", strength)
hud("minimapCollectedFade", "Collected icon transparency", strength)
hud("minimapPalIcons", "Pal icons", sizes)
hud("minimapFrameColor", "Frame and text colour", options("white", "White", "gold", "Gold", "black", "Black", "red", "Red", "blue", "Blue", "green", "Green", "purple", "Purple"))
hud("minimapTint", "Map picture", options("normal", "Normal", "darker", "Darker", "vivid", "Vivid", "grey", "Grey"))
hud("minimapBattle", "Combat light around the minimap", nil, false)
hud("minimapBattleColor", "Combat light colour", options("red", "Red", "orange", "Orange", "yellow", "Yellow", "purple", "Purple", "blue", "Blue", "white", "White"))
hud("minimapSmooth", "Smoothness", options("frame", "Every frame", "30", "30 a second", "15", "15 a second"))
hud("minimapPanelsX", nil, values("1000"))
hud("minimapPanelsY", nil, values("0"))

shortcut("minimapZoomIn", "Zoom in key", zoomKeys("+ / Num +"))
shortcut("minimapZoomOut", "Zoom out key", zoomKeys("- / Num -"))

hud("minimapHidePicked", "Hide collected effigies on minimap", nil, false)

overlay("worldMapEffigies", "World map effigies", effigies)
overlay("worldMapNotes", "World map journal notes", notes)
overlay("compassEffigies", "Compass effigies", effigies)
overlay("compassNotes", "Compass journal notes", notes)
overlay("compassRange", "Compass collectible range", options("150", "150 m", "300", "300 m", "50", "50 m", "100", "100 m"))
overlay("compassLimit", "Maximum compass collectibles", options("5", "5", "10", "10", "1", "1", "3", "3"))
overlay("hideFoundEffigies", "Hide collected effigies on map and compass")

for _, name in ipairs(Collections.names) do shared("minimapShow" .. name) end
M.EFFIGY_NAMES = Collections.names
M.DISPLAYS = M.CHOICES.collectionCount
M.ALL = {table.unpack(M.NAMES)}
M.ALL[#M.ALL+1] = "settingsTab"

function M.applyLive(settings, values)
    local changed = {}
    for _, name in ipairs(M.MINIMAP) do
        if settings[name] ~= values[name] then
            settings[name] = values[name]
            changed[M.live[name]] = true
        end
    end
    if changed.shared then changed.hud, changed.overlay = true, true end
    if next(changed) then return changed end
end

function M.default(name) return defaults[name] end
return M
