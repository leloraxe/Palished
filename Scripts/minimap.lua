-- Minimap (PK, 2026-12-17: "a minimap fairly customisable, my vibes is Xaeros Minimap from mincraft"; north up by default,
-- turning with the player as a choice). A small panel on the HUD that shows the game's own world map around the player:
-- the map's picture (DT_WorldMapUIData: T_WorldMap, or T_TreeMap on the World Tree), the map's fog of unexplored land (the
-- world map's MI_UI_Menu_MapCloud over the render target the game keeps for that map), the player's arrow, and the
-- compass's pictures for the places the map shows nearby (fast travel, bases, dungeons, towers, supply drops), your custom
-- markers and the other players. As choices (PK, 17 Dec): the effigies, a "?" until picked up ("it doesnt show what it is
-- until it is collected, it becomes greyed with maybe a checkmark"), then the kind's own picture, greyed, with a check; the
-- wild Pals near you, their portraits on a ring (red for an alpha). Above it, the region name (the game's place-name banner
-- keeps it); on it, the map's own coordinates (WBP_Map_Base "PrintPosition": (Y - 158000) / 459 and (X + 123888) / 459).
-- + and - zoom while you play.
-- How it is drawn (seen in a sandboxed test game, 17 Dec 2026, .local/minimap-20261217/STUDY.md of the repo):
--   * in the live WBP_PlayerUI, the HUD that holds the compass: its WidgetTree's root canvas. A template of it lives in
--     the widget class; Palished.live leaves that one out (a panel under it is never drawn);
--   * a RetainerBox whose effect material is the game's M_UI_RetainerMask_0 (MI_UI_RetainerMask_00): it takes the box's
--     picture as "Target" and cuts it by a "Mask" texture, here Icons/minimap-round.png or minimap-square.png;
--   * the map picture is one image the size of the whole map at the chosen zoom (the game's own world map pans its picture
--     the same way); the fog image and the icons lie on it, in one layer that moves so that the player is at the centre: a
--     step writes one position however many icons there are;
--   * the place of a point on the picture is the game's own (BP_PalUIFunctionLibrary WorldLocationToWidgetOffset):
--     u = (Y - minY) / (maxY - minY), v = 1 - (X - minX) / (maxX - minX): north (+X) up, east (+Y) right.
-- A step every TICK ms moves the layer and turns the arrow, and writes only what changed (0.16 to 0.18 ms a step in the
-- sandbox, no change of frame time). About every SLOW ms it looks again at the map the player is on, the region and the
-- icons near enough to show. The places come from the game as it makes them (NotifyOnNewObject): no search of every
-- object, which costs about 27 ms on PK's world, except once when the minimap starts.
-- It hides while the world map is open (the map opens over the HUD) and where the player is on no map the game knows (a
-- dungeon, say); the HUD's own hiding (menus) takes it along. Never writes anything of the game but its own widgets.
-- The effigies are all made with the world (407 PalLevelObjectRelic, each kind's count in collection_count.lua): one search
-- at the start finds them; one picked up stays in the world with bPickedInClient, and its LevelObjectInstanceId is the key of
-- the player's record (RelicObtainForInstanceFlag_<kind>), read once a panel for those picked up before. The Pals come as the
-- game makes them (PalMonsterCharacter, NotifyOnNewObject); the game's own PalUtility:IsWildNPC tells a wild one from a
-- party or base Pal; an alpha's CharacterID starts with BOSS_ (sandbox, 17 Dec 2026).
-- Not done (later steps, STUDY.md): bosses (the map draws them with its own boss widget), enemies, the notes (their ids are
-- not the record's keys), a view underground, a key that drops a custom marker, a large view on a key.
local Palished = require("palished")
local valid, live, Visibility = Palished.valid, Palished.live, Palished.Visibility
local log, once = Palished.logger()

local M = {}
M.TICK, M.SLOW = 33, 1000 -- ms
-- the panel's side, in the HUD's units: medium a little larger than at first (PK, 17 Dec: "slighly increase the size of the
-- minimap by default. but remember, the minimap must be highly configurable"), five sizes 50 apart
M.SIZES = {xsmall = 160, small = 210, medium = 260, large = 310, xlarge = 360}
M.ZOOMS = {near = 7500, medium = 15000, far = 30000} -- cm from the centre to the edge, at the start of a game
-- what + and - step through: the game's map picture is sharp down to 150 m and soft at 75 m (four times blurred at 50 m,
-- in the sandbox), so 75 m is the nearest
M.STEPS = {7500, 10000, 15000, 20000, 30000, 45000, 60000}
M.OPACITY = {["100"] = 1, ["80"] = 0.8, ["60"] = 0.6}
-- where the panel goes on the HUD's canvas: anchor, alignment, offset (the game's HUD of 1.1: the party list at the bottom
-- left, the quest and base panels at the top right)
M.PLACES = {
    topleft = {anchor = {X = 0, Y = 0}, align = {X = 0, Y = 0}, at = {X = 32, Y = 40}},
    left = {anchor = {X = 0, Y = 0.5}, align = {X = 0, Y = 0.5}, at = {X = 32, Y = -60}},
    right = {anchor = {X = 1, Y = 0.5}, align = {X = 1, Y = 0.5}, at = {X = -32, Y = -60}},
}
-- DT_WorldMapUIData's rows (GetMapUIRowData is not called: a run that did crashed the test game twice, STUDY.md)
M.MAPS = {
    MainMap = {texture = "/Game/Pal/Texture/UI/Map/T_WorldMap.T_WorldMap",
        mask = "/Game/Pal/Texture/UI/Map/T_MainWorld5_DefaultMask.T_MainWorld5_DefaultMask",
        minX = -1099400, minY = -724400, maxX = 349400, maxY = 724400},
    Tree = {texture = "/Game/Pal/Texture/UI/Map/T_TreeMap.T_TreeMap",
        minX = 347351.5, minY = -818197, maxX = 689148.5, maxY = -476400},
}
local INGAME = "/Game/Pal/Texture/UI/InGame/"
local function texture(name) return INGAME .. name .. "." .. name end
-- the places the world map shows, and the compass's picture for each kind (DT_LocationUIData)
M.KINDS = {
    {class = "PalLocationPointFastTravel", texture = texture("T_icon_compass_FTtower")},
    {class = "PalLocationPointBaseCamp", texture = texture("T_icon_compass_camp")},
    {class = "PalLocationPointDungeonPortal", texture = texture("T_icon_compass_dungeon")},
    {class = "PalLocationPoint_BossTower", texture = texture("T_icon_compass_tower")},
    {class = "PalLocationPoint_Supply", texture = texture("T_icon_compass_16")},
}
M.ARROW, M.MEMBER = texture("T_icon_map_player"), texture("T_icon_map_member")
-- the effigies: the item picture of each kind by RelicType, and its list in the player's record (as collection_count.lua;
-- kind 12, Mimog's, has none in the world)
M.RELICS = {[0] = "CapturePower", "HungerReduction", "SwimSpeed", "FoodDecayReduction", "JumpPower", "GliderSpeed",
    "ClimbSpeed", "StatusAilmentResist", "StaminaReduction", "SphereHoming", "ExpBonus", "RainbowPassiveRate"}
function M.relicTexture(kind)
    if type(kind) ~= "number" or kind < 0 or kind > 12 then kind = 0 end
    local name = kind == 0 and "T_itemicon_Relic" or string.format("T_itemicon_Relic_%02d", math.floor(kind))
    return "/Game/Others/InventoryItemIcon/Texture/" .. name .. "." .. name
end
-- a Pal's portrait by its CharacterID, a prefix such as an alpha's BOSS_ left out
function M.portrait(id)
    id = id:gsub("^%u+_", "")
    return "/Game/Pal/Texture/PalIcon/Normal/T_" .. id .. "_icon_normal.T_" .. id .. "_icon_normal"
end
-- the mod's own pictures (Icons/)
local EFFIGY, CHECK, RING, ALPHA_RING = "minimap-effigy.png", "minimap-check.png", "minimap-pal.png", "minimap-alpha.png"
-- a custom marker's picture by its IconType: the compass's own list (WBP_IngameCompass_CustomMarker's Textures)
function M.markerTexture(kind)
    if type(kind) ~= "number" or kind < 0 or kind > 15 then kind = 0 end
    return texture(string.format("T_icon_compass_%02d", math.floor(kind)))
end
local MASK = "/Game/Pal/Material/UI/Common/MI_UI_RetainerMask_00.MI_UI_RetainerMask_00"
local CLOUD = "/Game/Pal/Material/UI/Menu/MI_UI_Menu_MapCloud.MI_UI_Menu_MapCloud"
local HUD = "/Game/Pal/Blueprint/UI/WBP_PlayerUI.WBP_PlayerUI_C"
local MAP = "/Game/Pal/Blueprint/UI/UserInterface/Map/WBP_Map_Base.WBP_Map_Base_C"
local PLAYER = "/Script/Pal.PalPlayerCharacter"
local UTILITY = "/Script/Pal.Default__PalUtility"
local MATERIALS = "/Script/Engine.Default__KismetMaterialLibrary"
local UMG = "/Script/UMG."
local ICON, ARROW, MOST = 20, 26, 48 -- an icon's side, the arrow's, the most icons shown
local EFFIGIES_MOST, PALS_MOST = 32, 24 -- the most effigies, and Pals, shown
local PAL, ALPHA, ROUND = 18, 22, 4 -- a Pal's portrait, an alpha's, and how much wider its ring is
local BADGE, BADGE_AT = 10, 6 -- the check's side; its centre from the icon's, right and down on the screen
local TITLE = 20 -- room over the panel for the region's name

-- A point of the world on a map's picture, 0..1 each way (WorldLocationToWidgetOffset).
function M.uv(map, x, y)
    return (y - map.minY) / (map.maxY - map.minY), 1 - (x - map.minX) / (map.maxX - map.minX)
end
-- The world map's own numbers for a place ("x, y" as its cursor line shows them).
function M.coords(x, y)
    local function round(v) return math.floor(v + 0.5) end
    return round((y - 158000) / 459) .. ", " .. round((x + 123888) / 459)
end
-- A world direction (north dx, east dy) in the panel: east right, north up; when the minimap turns with the player, `turn`
-- (the camera's yaw, degrees) is up.
function M.offset(dx, dy, turn)
    local x, y = dy, -dx
    if not turn or turn == 0 then return x, y end
    local a = math.rad(turn)
    local c, s = math.cos(a), math.sin(a)
    return x * c + y * s, -x * s + y * c
end
-- The range after one press of + (dir -1, nearer) or - (dir 1, farther): the step nearest to the range, then the next.
function M.zoom(range, dir)
    local best, at = math.huge, 1
    for i, r in ipairs(M.STEPS) do
        local d = math.abs(r - range)
        if d < best then best, at = d, i end
    end
    return M.STEPS[math.max(1, math.min(#M.STEPS, at + dir))]
end
-- What the settings mean: nil when the minimap is off.
function M.layout(s)
    if s.minimap ~= "round" and s.minimap ~= "square" then return nil end
    return {round = s.minimap == "round", turn = s.minimapTurn == "turn", size = M.SIZES[s.minimapSize] or M.SIZES.medium,
        range = M.ZOOMS[s.minimapZoom] or M.ZOOMS.medium, place = M.PLACES[s.minimapPlace] or M.PLACES.topleft,
        opacity = M.OPACITY[s.minimapOpacity] or 1, region = s.minimapInfo == "both" or s.minimapInfo == "region",
        coords = s.minimapInfo == "both" or s.minimapInfo == "coordinates", effigies = s.minimapEffigies == "secret",
        pals = s.minimapPals == "wild"}
end
-- The words for the log.
function M.describe(l, range)
    return (l.round and "round" or "square") .. ", " .. (l.turn and "turns with you" or "north up") .. ", " .. l.size
        .. " wide, " .. math.floor((range or l.range) / 100) .. " m" .. (l.effigies and ", effigies" or "")
        .. (l.pals and ", wild Pals" or "")
end

local later, settings
local kept = {} -- game assets and imported pictures of this world, by path (forgotten at a map load: JEU.md)
local P -- the panel drawn now: its widgets and what they show
local huds, maps = {}, {} -- the live HUDs and world map screens the game announced
local points, players = {}, {} -- the places and the player characters the game made, by address
local relics, pals = {}, {} -- the effigies and the Pals the game made, by address
local serial = 0 -- names of our widgets: never one that an earlier panel had (a name reused could replace a live widget)
local failure -- the last error, said once
local zoomBy = 0 -- presses of + and - not applied yet
local range -- the zoom now, cm: the setting's until + or - is pressed, until the game closes or the settings change

local function vec(v) return {X = v.X, Y = v.Y, Z = v.Z} end
local function game(path)
    local o = kept[path]
    if valid(o) then return o end
    o = LoadAsset(path)
    assert(valid(o), "Unavailable: " .. path)
    kept[path] = o
    return o
end
local function picture(context, name)
    local file = Palished.modFile("Icons", name)
    local o = file and kept[file]
    if valid(o) then return o end
    local tex, why = Palished.importPicture(context, file)
    if not tex then error(name .. (why == "absent" and " not found next to the scripts" or " refused by the engine"), 0) end
    kept[file] = tex
    return tex
end
-- A picture: the game's by its path, or the mod's by its file name.
local function art(tex)
    if tex:sub(1, 1) == "/" then return game(tex) end
    return picture(P.pc, tex)
end
-- A Pal's portrait, or nil when the game has none by that name (asked once a world).
local function portraitOf(id)
    local path = M.portrait(id)
    if kept[path] == false then return nil end
    if pcall(game, path) then return path end
    kept[path] = false
    once("Minimap: no portrait for " .. id .. ", its ring alone")
end
local function make(tree, class, part)
    serial = serial + 1
    local o = StaticConstructObject(StaticFindObject(UMG .. class), tree, FName("PalishedMinimap" .. part .. serial))
    assert(valid(o), "Could not make the minimap's " .. part)
    return o
end
local function put(canvas, widget, x, y, w, h, z)
    local slot = canvas:AddChildToCanvas(widget)
    slot:SetAnchors({Minimum = {X = 0, Y = 0}, Maximum = {X = 0, Y = 0}})
    slot:SetPosition({X = x, Y = y})
    slot:SetSize({X = w, Y = h})
    if z then slot:SetZOrder(z) end
    return slot
end

local function drop()
    if P and valid(P.holder) then pcall(function() P.holder:RemoveFromParent() end) end
    P = nil
end

-- The layer's size for the zoom now: the whole map, at P.scale units a cm; its icons are placed again.
local function scaleLayer()
    local side = (P.map.maxX - P.map.minX) * P.scale
    P.side = side
    P.layerSlot:SetSize({X = side, Y = side})
    P.imageSlot:SetSize({X = side, Y = side})
    P.fogSlot:SetSize({X = side, Y = side})
    for _, pool in ipairs({P.icons, P.effigies, P.pals}) do for _, e in ipairs(pool) do e.cx = nil end end
    P.at = nil
end
-- The fog of the map shown: the render target the game keeps for it, which it makes a moment after the HUD (the sandbox,
-- 17 Dec 2026: none 200 ms after the HUD, there a few seconds later). Until then the picture shows alone, and the slow
-- steps ask again (P.fogless).
local function setFog()
    local map = P.map
    local rt = P.data:GetRenderTargetByMapName(FName(P.mapName))
    P.fogless = not valid(rt)
    if P.fogless then P.fog:SetVisibility(Visibility.Collapsed); return end
    local fog = StaticFindObject(MATERIALS):CreateDynamicMaterialInstance(P.pc, game(CLOUD), FName("None"), 0)
    fog:SetTextureParameterValue(FName("TargetTexture"), rt)
    if map.mask then fog:SetTextureParameterValue(FName("DefaultMaskTexture"), game(map.mask)) end
    P.fog:SetBrushFromMaterial(fog)
    P.fog:SetVisibility(Visibility.HitTestInvisible)
    once("Minimap: the fog of " .. P.mapName .. " shown")
end
-- The map the picture shows: its texture, its fog. P.map is nil where the game knows no map.
local function setMap(name)
    local map = M.MAPS[name]
    P.mapName, P.map = name, map
    if not map then return end
    P.image:SetBrushFromTexture(game(map.texture), false)
    setFog()
    scaleLayer()
end

-- The HUD's root canvas.
local function canvasOf(hud)
    local tree = hud.WidgetTree
    local root = valid(tree) and tree.RootWidget
    if valid(root) and root:IsA(UMG .. "CanvasPanel") then return tree, root end
    error("the HUD's canvas is not there", 0)
end

-- The panel on a HUD: holder (place, opacity) > box (the mask) > clip > world (turns) > layer (moves) > picture, fog, icons;
-- the arrow in the clip; the frame, the N and the coordinates over the box, the region above it, in the holder.
local function build(hud)
    drop()
    local l = M.layout(settings)
    if not l then return end
    local started = os.clock()
    local tree, root = canvasOf(hud)
    local utility = StaticFindObject(UTILITY)
    local pc = utility:GetLocalPlayerController(hud)
    assert(valid(pc), "no player controller")
    range = range or l.range
    local S = l.size
    local p = {hud = hud, pc = pc, layout = l, size = S, icons = {}, effigies = {}, pals = {}, mates = {},
        scale = S / (2 * range),
        data = utility:GetLocalWorldMapData(pc)}
    assert(valid(p.data), "no world map data")
    local ok, err = pcall(function()
        p.holder = make(tree, "CanvasPanel", "Holder")
        local hs = root:AddChildToCanvas(p.holder)
        hs:SetAnchors({Minimum = l.place.anchor, Maximum = l.place.anchor})
        hs:SetAlignment(l.place.align)
        hs:SetPosition(l.place.at)
        hs:SetSize({X = S, Y = S})
        p.holder:SetRenderOpacity(l.opacity)
        p.holder:SetVisibility(Visibility.Collapsed) -- shown by the first step that knows the map
        p.box = make(tree, "RetainerBox", "Box")
        put(p.holder, p.box, 0, 0, S, S, 0)
        local mask = StaticFindObject(MATERIALS):CreateDynamicMaterialInstance(pc, game(MASK), FName("None"), 0)
        mask:SetTextureParameterValue(FName("Mask"), picture(pc, l.round and "minimap-round.png" or "minimap-square.png"))
        p.box:SetTextureParameter(FName("Target"))
        p.box:SetEffectMaterial(mask)
        p.clip = make(tree, "CanvasPanel", "Clip")
        p.box:SetContent(p.clip)
        p.world = make(tree, "CanvasPanel", "World")
        put(p.clip, p.world, 0, 0, S, S, 0)
        p.world:SetRenderTransformPivot({X = 0.5, Y = 0.5})
        p.layer = make(tree, "CanvasPanel", "Layer")
        p.layerSlot = put(p.world, p.layer, 0, 0, 1, 1)
        p.image = make(tree, "Image", "Picture")
        p.imageSlot = put(p.layer, p.image, 0, 0, 1, 1, 0)
        p.fog = make(tree, "Image", "Fog")
        p.fogSlot = put(p.layer, p.fog, 0, 0, 1, 1, 1)
        p.arrow = make(tree, "Image", "Arrow")
        put(p.clip, p.arrow, (S - ARROW) / 2, (S - ARROW) / 2, ARROW, ARROW, 10)
        p.arrow:SetBrushFromTexture(game(M.ARROW), false)
        p.arrow:SetRenderTransformPivot({X = 0.5, Y = 0.5})
        local frame = make(tree, "Image", "Frame")
        put(p.holder, frame, 0, 0, S, S, 2)
        frame:SetBrushFromTexture(picture(pc, l.round and "minimap-round-frame.png" or "minimap-square-frame.png"), false)
        -- the texts take the game's font from its place-name banner, in the plainer weights its HUD numbers use (the
        -- banner's Black, thick outline, reads oddly small), with a thin outline to stay readable over the map
        for _, w in ipairs(FindAllOf("WBP_IngamePlaceName_C") or {}) do
            if live(w) and valid(w.Text_RegionName) then p.place = w end
        end
        local function text(part, size, face)
            local t = make(tree, "TextBlock", part)
            if p.place then
                t:SetFont(p.place.Text_RegionName.Font)
                t.Font.Size = size; t.Font.FontMaterial = nil; t.Font.TypefaceFontName = FName(face)
                t.Font.OutlineSettings.OutlineSize = 1
                t:SetFont(t.Font)
            end
            t:SetJustification(1) -- ETextJustify Center (no drop shadow: over the outline, the game drew it off to the left)
            return t
        end
        local least = Palished.minFontSize(hud) -- the game's own smallest-text option
        p.north = text("North", 12, "Bold")
        p.north:SetText(FText("N"))
        p.northSlot = put(p.holder, p.north, S / 2 - 10, -4, 20, 20, 3)
        if l.region then -- in a box that shrinks a long name to its width (PK: "the title text is getting cut off")
            p.title = text("Region", math.min(math.max(12, least), 15), "Bold")
            local fit = make(tree, "ScaleBox", "Title")
            fit:SetStretch(3) -- EStretch ScaleToFitX: the width alone (fitting the height too shrank every name)
            fit:SetStretchDirection(1) -- EStretchDirection DownOnly
            fit:SetContent(p.title)
            put(p.holder, fit, -24, -TITLE - 2, S + 48, TITLE, 3)
        end
        if l.coords then -- on the panel, above the band the N goes round when the panel turns
            p.coords = text("Coords", math.min(math.max(10, least), 14), "Medium")
            put(p.holder, p.coords, 0, S - 38, S, 18, 3)
        end
    end)
    if not ok then
        if valid(p.holder) then pcall(function() p.holder:RemoveFromParent() end) end
        error(err, 0)
    end
    P = p
    log(string.format("Minimap: drawn on the HUD (%s) in %.0f ms", M.describe(l, range), (os.clock() - started) * 1000))
end

-- A place's point on the world, read once (a place does not move); false when the map does not show it, nil while it is
-- not placed yet or cannot be read (asked again).
local function where(e)
    if e.at == nil then
        local ok, at = pcall(function()
            if e.point.bShowInMap == false then return false end
            local w = e.point:GetLocation()
            if w.X == 0 and w.Y == 0 then return nil end
            return {X = w.X, Y = w.Y}
        end)
        if ok then e.at = at end
    end
    return e.at or nil
end
-- The icons near enough to show: {key, x, y, texture}, nearest first, MOST at most.
local function gather(at, reach)
    local found = {}
    local function add(key, x, y, tex)
        local dx, dy = x - at.X, y - at.Y
        local d = dx * dx + dy * dy
        if d <= reach * reach then found[#found + 1] = {key = key, x = x, y = y, texture = tex, d = d} end
    end
    for address, e in pairs(points) do
        if not valid(e.point) then points[address] = nil
        else
            local w = where(e)
            if w then add(address, w.X, w.Y, e.texture) end
        end
    end
    local manager = StaticFindObject(UTILITY):GetLocationManager(P.pc)
    if valid(manager) then
        manager.CustomMarkers:ForEach(function(_, value)
            local v = value:get()
            local w = v.IconLocation
            add("marker " .. w.X .. " " .. w.Y, w.X, w.Y, M.markerTexture(v.IconType))
        end)
    end
    table.sort(found, function(a, b) return a.d < b.d end)
    while #found > MOST do found[#found] = nil end
    return found
end
-- An icon of the layer, made the first time: its picture at its side (ICON unless said), shown.
local function icon(e, tex, size, z)
    size = size or ICON
    if not e.img then
        e.img = make(P.hud.WidgetTree, "Image", "Icon")
        e.slot = put(P.layer, e.img, 0, 0, size, size, z or 5)
        e.size = size
        e.img:SetRenderTransformPivot({X = 0.5, Y = 0.5})
        if P.turn and P.turn ~= 0 then e.img:SetRenderTransformAngle(P.turn) end
    end
    if e.size ~= size then e.slot:SetSize({X = size, Y = size}); e.size = size; e.cx = nil end
    if e.texture ~= tex then e.img:SetBrushFromTexture(art(tex), false); e.texture = tex end
    if not e.shown then e.img:SetVisibility(Visibility.HitTestInvisible); e.shown = true end
end
-- A second picture of an icon, "badge" (an effigy's check) or "ring" (under a Pal), made the first time it is shown.
local function extra(e, field, file, size, z, on)
    local w = e[field]
    if on and not w then
        w = make(P.hud.WidgetTree, "Image", field == "badge" and "Check" or "Ring")
        e[field .. "Slot"] = put(P.layer, w, 0, 0, size, size, z)
        w:SetRenderTransformPivot({X = 0.5, Y = 0.5})
        if P.turn and P.turn ~= 0 then w:SetRenderTransformAngle(P.turn) end
        e[field] = w
    end
    if on then
        if e[field .. "File"] ~= file then w:SetBrushFromTexture(art(file), false); e[field .. "File"] = file end
        if e[field .. "Size"] ~= size then e[field .. "Slot"]:SetSize({X = size, Y = size}); e[field .. "Size"] = size; e.cx = nil end
    end
    if (e[field .. "On"] or false) ~= on then
        if w then w:SetVisibility(on and Visibility.HitTestInvisible or Visibility.Collapsed) end
        e[field .. "On"] = on
        e.cx = nil
    end
end
local function hide(e)
    if e.shown then e.img:SetVisibility(Visibility.Collapsed); e.shown = false end
    if e.badgeOn then extra(e, "badge", nil, nil, nil, false) end
    if e.ringOn then extra(e, "ring", nil, nil, nil, false) end
    e.key, e.x, e.y, e.pawn = nil, nil, nil, nil
end
-- What is near on the layer, in a pool of icons: an icon already there stays as it is (a Pal's moves at each step); the
-- others take free images. `dress` adds what a kind of icon has more (a tint, a check, a ring).
local function showIcons(pool, found, dress)
    local want, free = {}, {}
    for _, f in ipairs(found) do want[f.key] = f end
    for _, e in ipairs(pool) do
        if not e.player then
            local f = e.key and want[e.key]
            if f and (f.pawn or e.x == f.x and e.y == f.y) and e.texture == f.texture and e.state == f.state then
                want[e.key] = nil
            else hide(e); free[#free + 1] = e end
        end
    end
    for _, f in ipairs(found) do
        if want[f.key] then
            local e = table.remove(free)
            if not e then e = {}; pool[#pool + 1] = e end
            icon(e, f.texture, f.size, f.z)
            if dress then dress(e, f) end
            e.key, e.x, e.y, e.cx, e.state, e.pawn = f.key, f.x, f.y, nil, f.state, f.pawn
        end
    end
end
-- An effigy: greyed with a check once picked up.
local function dressEffigy(e, f)
    local tint = f.state and 0.5 or 1
    if e.tint ~= tint then e.img:SetColorAndOpacity({R = tint, G = tint, B = tint, A = f.state and 0.85 or 1}); e.tint = tint end
    extra(e, "badge", CHECK, BADGE, 6, f.state)
end
-- A Pal: its ring, red for an alpha.
local function dressPal(e, f)
    extra(e, "ring", f.state and ALPHA_RING or RING, f.size + ROUND, 2, true)
end
-- The effigies the player picked up before, by id, from their record (as collection_count.lua reads it); read once a panel:
-- one picked up since says so itself (bPickedInClient).
local function guid(g)
    return string.format("%08X%08X%08X%08X", g.A & 0xffffffff, g.B & 0xffffffff, g.C & 0xffffffff, g.D & 0xffffffff)
end
local function record()
    local set = {}
    local rec = StaticFindObject(UTILITY):GetLocalRecordData(P.pc)
    for i = 0, #M.RELICS do -- each kind's list alone: one that cannot be read leaves the others
        local ok, err = pcall(function()
            rec["RelicObtainForInstanceFlag_" .. M.RELICS[i]].Items:ForEach(function(_, element)
                local item = element:get()
                if item.Value == true then set[item.Key:ToString()] = true end
            end)
        end)
        if not ok then once("Minimap: the effigies picked up before could not all be read (" .. tostring(err) .. ")") end
    end
    P.record = set
    return set
end
-- The near effigies: a "?" until picked up, then the kind's picture; nearest first, EFFIGIES_MOST at most.
local function effigiesNear(at, reach)
    local found = {}
    for address, r in pairs(relics) do
        if not valid(r.obj) then relics[address] = nil
        else
            if not r.at then -- an effigy does not move
                local w = r.obj:K2_GetActorLocation()
                if w.X ~= 0 or w.Y ~= 0 then r.at = {X = w.X, Y = w.Y} end
            end
            if r.at then
                local dx, dy = r.at.X - at.X, r.at.Y - at.Y
                local d = dx * dx + dy * dy
                if d <= reach * reach then found[#found + 1] = {key = address, x = r.at.X, y = r.at.Y, d = d, relic = r} end
            end
        end
    end
    table.sort(found, function(a, b) return a.d < b.d end)
    while #found > EFFIGIES_MOST do found[#found] = nil end
    for _, f in ipairs(found) do
        local r = f.relic
        if not r.id then r.kind, r.id = r.obj.RelicType, guid(r.obj.LevelObjectInstanceId) end
        f.state = r.obj.bPickedInClient == true or (P.record or record())[r.id] == true
        f.texture, f.z = f.state and M.relicTexture(r.kind) or EFFIGY, 4
    end
    return found
end
-- The near wild Pals: their portraits, an alpha's larger; nearest first, PALS_MOST at most.
local function palsNear(at, reach)
    local utility = StaticFindObject(UTILITY)
    local found = {}
    for address, p in pairs(pals) do
        if not live(p.pawn) then pals[address] = nil
        else
            local ok, err = pcall(function()
                local w = p.pawn:K2_GetActorLocation()
                local dx, dy = w.X - at.X, w.Y - at.Y
                local d = dx * dx + dy * dy
                if d > reach * reach or not utility:IsWildNPC(p.pawn) then return end
                if not p.id then -- read once it is there (a Pal just made may not have it yet)
                    local id = p.pawn.CharacterParameterComponent.IndividualParameter.SaveParameter.CharacterID:ToString()
                    if id == "" or id == "None" then return end
                    p.id, p.alpha = id, id:find("^BOSS_") ~= nil
                    p.texture = portraitOf(id) or RING
                end
                found[#found + 1] = {key = address, x = w.X, y = w.Y, d = d, pawn = p.pawn, state = p.alpha,
                    texture = p.texture, size = p.alpha and ALPHA or PAL, z = 3}
            end)
            if not ok then -- a Pal just made may not have its parameters yet: asked again, left out after ten tries
                p.fails = (p.fails or 0) + 1
                if p.fails >= 10 then pals[address] = nil; once("Minimap: a Pal left out (" .. tostring(err) .. ")") end
            end
        end
    end
    table.sort(found, function(a, b) return a.d < b.d end)
    while #found > PALS_MOST do found[#found] = nil end
    return found
end
-- An icon's place on the layer, written when it changed (the check's also when the view turned).
local function place(e, turn)
    local u, v = M.uv(P.map, e.x, e.y)
    local cx = math.floor(u * P.side * 10 + 0.5) / 10
    local cy = math.floor(v * P.side * 10 + 0.5) / 10
    local t = e.badgeOn and turn or 0
    if e.cx == cx and e.cy == cy and e.t == t then return end
    e.slot:SetPosition({X = cx - e.size / 2, Y = cy - e.size / 2})
    if e.ringOn then e.ringSlot:SetPosition({X = cx - e.ringSize / 2, Y = cy - e.ringSize / 2}) end
    if e.badgeOn then -- the check stays at the icon's bottom right on the screen: turned back on the layer
        local a = math.rad(t)
        local c, s = math.cos(a), math.sin(a)
        e.badgeSlot:SetPosition({X = cx + BADGE_AT * (c - s) - BADGE / 2, Y = cy + BADGE_AT * (s + c) - BADGE / 2})
    end
    e.cx, e.cy, e.t = cx, cy, t
end
-- The other players: their icons follow them at every step.
local function showPlayers()
    local me = P.pc.Pawn
    local n = 0
    for address, pawn in pairs(players) do
        if not live(pawn) then players[address] = nil
        elseif not Palished.same(pawn, me) then
            n = n + 1
            local e = P.mates[n]
            if not e then e = {player = true}; P.mates[n] = e; P.icons[#P.icons + 1] = e end
            icon(e, M.MEMBER)
            local w = pawn:K2_GetActorLocation()
            e.key, e.x, e.y = address, w.X, w.Y
        end
    end
    for i = n + 1, #P.mates do hide(P.mates[i]) end
end

-- Whether the world map is open.
local function mapOpen()
    for k, m in pairs(maps) do
        if not live(m) then maps[k] = nil elseif m:IsVisible() then return true end
    end
    return false
end
local function show(on)
    if P.shown == on then return end
    P.shown = on
    P.holder:SetVisibility(on and Visibility.HitTestInvisible or Visibility.Collapsed)
end

local count = 0
local function step()
    if not P then return end
    if not live(P.hud) or not valid(P.pc) then drop(); return end
    local me = P.pc.Pawn
    if not valid(me) then return end
    count = count + 1
    local at = vec(me:K2_GetActorLocation())
    local slow = P.mapName == nil or count % math.max(1, math.floor(M.SLOW / M.TICK)) == 0
    if slow then
        local name = P.data:GetMapNameByWorldLocation(at):ToString()
        if name ~= P.mapName then setMap(name) elseif P.fogless and P.map then setFog() end
    end
    if mapOpen() or not P.map then
        if not P.map then once("Minimap: hidden where the game knows no map (" .. tostring(P.mapName) .. ")") end
        show(false)
        return
    end
    show(true)
    local l, S = P.layout, P.size
    if zoomBy ~= 0 then
        local before = range
        while zoomBy ~= 0 do
            local dir = zoomBy > 0 and 1 or -1
            range = M.zoom(range, dir)
            zoomBy = zoomBy - dir
        end
        if range ~= before then
            P.scale = S / (2 * range)
            scaleLayer()
            slow = true
        end
    end
    if slow then
        showIcons(P.icons, gather(at, range * 1.5))
        if l.effigies then showIcons(P.effigies, effigiesNear(at, range * 1.5), dressEffigy) end
        if l.pals then showIcons(P.pals, palsNear(at, range * 1.5), dressPal) end
    end
    if next(players) then showPlayers() end
    for _, e in ipairs(P.pals) do -- a Pal's icon follows it
        if e.pawn then
            if live(e.pawn) then local w = e.pawn:K2_GetActorLocation(); e.x, e.y = w.X, w.Y else hide(e) end
        end
    end
    -- icons placed on the layer once, and again after a zoom; a player's and a Pal's as they move
    local turn = l.turn and P.pc.ControlRotation.Yaw or 0
    for _, pool in ipairs({P.icons, P.effigies, P.pals}) do
        for _, e in ipairs(pool) do if e.key then place(e, turn) end end
    end
    -- the layer: placed again once the player moved a tenth of a unit
    local map = P.map
    if not P.at or math.abs(at.X - P.at.X) * P.scale > 0.1 or math.abs(at.Y - P.at.Y) * P.scale > 0.1 then
        local u, v = M.uv(map, at.X, at.Y)
        P.layerSlot:SetPosition({X = S / 2 - u * P.side, Y = S / 2 - v * P.side})
        P.at = at
    end
    if P.turn ~= turn then
        P.world:SetRenderTransformAngle(-turn)
        for _, pool in ipairs({P.icons, P.effigies, P.pals}) do -- icons stay upright
            for _, e in ipairs(pool) do
                if e.img then e.img:SetRenderTransformAngle(turn) end
                if e.badge then e.badge:SetRenderTransformAngle(turn) end
            end
        end
        local nx, ny = M.offset(1, 0, turn) -- north, on the rim
        P.northSlot:SetPosition({X = S / 2 + nx * (S / 2 - 10) - 10, Y = S / 2 + ny * (S / 2 - 10) - 10})
        P.turn = turn
    end
    local arrow = me:K2_GetActorRotation().Yaw - turn
    if P.arrowAngle ~= arrow then P.arrow:SetRenderTransformAngle(arrow); P.arrowAngle = arrow end
    if P.title and slow and P.place and live(P.place) then
        local r = P.place.Text_RegionName:GetText():ToString()
        if r ~= "" and r ~= "TEXT" and r ~= P.region then P.title:SetText(FText(r)); P.region = r end
    end
    if P.coords then
        local c = M.coords(at.X, at.Y)
        if P.text ~= c then P.coords:SetText(FText(c)); P.text = c end
    end
end
-- An error, said once while it stays the same.
local function fail(what, err)
    if failure ~= tostring(err) then
        failure = tostring(err)
        log("ERROR Minimap" .. what .. failure)
    end
end
local function tick()
    local ok, err = pcall(step)
    if not ok then
        fail(", off until the next world or settings change: ", err)
        drop()
    end
end

local function draw(hud)
    local ok, err = pcall(build, hud)
    if not ok then fail(": ", err) end
end
-- The settings changed (the Palished tab): drawn again, or taken away when turned off.
local function apply()
    range = nil
    local hud = P and P.hud
    if not live(hud) then
        hud = nil
        for k, h in pairs(huds) do if live(h) then hud = h else huds[k] = nil end end
    end
    drop()
    if hud and M.layout(settings) then draw(hud) end
end

-- What is there already, when the minimap starts: the places, the players, the HUD and the map screen.
local function scan()
    for _, k in ipairs(M.KINDS) do
        for _, o in ipairs(FindAllOf(k.class) or {}) do
            if live(o) then points[o:GetAddress()] = {point = o, texture = k.texture} end
        end
    end
    for _, o in ipairs(FindAllOf("PalPlayerCharacter") or {}) do if live(o) then players[o:GetAddress()] = o end end
    for _, o in ipairs(FindAllOf("PalLevelObjectRelic") or {}) do if live(o) then relics[o:GetAddress()] = {obj = o} end end
    for _, o in ipairs(FindAllOf("PalMonsterCharacter") or {}) do if live(o) then pals[o:GetAddress()] = {pawn = o} end end
    for _, m in ipairs(FindAllOf("WBP_Map_Base_C") or {}) do if live(m) then maps[m:GetAddress()] = m end end
    for _, h in ipairs(FindAllOf("WBP_PlayerUI_C") or {}) do if live(h) then huds[h:GetAddress()] = h end end
end

local function zoomKeys()
    local function press(dir) return function() if P and P.shown then zoomBy = zoomBy + dir end end end
    for _, k in ipairs({{"OEM_PLUS", -1}, {"ADD", -1}, {"OEM_MINUS", 1}, {"SUBTRACT", 1}}) do
        if Key[k[1]] then RegisterKeyBind(Key[k[1]], press(k[2])) end
    end
end

return setmetatable(M, {__call = function(_, timer, shared)
    later, settings = timer, shared
    RegisterLoadMapPreHook(function() -- handles of the world being left (JEU.md)
        P, kept, huds, maps, points, players, relics, pals = nil, {}, {}, {}, {}, {}, {}, {}
    end)
    -- the HUD is made at each world: the panel goes in once it has run its Construct, from a timer
    NotifyOnNewObject(HUD, function(hud)
        if not live(hud) then return end
        huds[hud:GetAddress()] = hud
        later(200, function()
            if live(hud) and M.layout(settings) and not (P and Palished.same(P.hud, hud)) then draw(hud) end
        end)
    end)
    NotifyOnNewObject(MAP, function(map) if live(map) then maps[map:GetAddress()] = map end end)
    for _, k in ipairs(M.KINDS) do
        NotifyOnNewObject("/Script/Pal." .. k.class, function(o)
            if live(o) then points[o:GetAddress()] = {point = o, texture = k.texture} end
        end)
    end
    NotifyOnNewObject(PLAYER, function(o) if live(o) then players[o:GetAddress()] = o end end)
    NotifyOnNewObject("/Script/Pal.PalLevelObjectRelic", function(o) if live(o) then relics[o:GetAddress()] = {obj = o} end end)
    NotifyOnNewObject("/Script/Pal.PalMonsterCharacter", function(o) if live(o) then pals[o:GetAddress()] = {pawn = o} end end)
    later(1000, function()
        scan()
        if not P then apply() end
    end)
    zoomKeys()
    LoopInGameThreadWithDelay(M.TICK, tick)
    local l = M.layout(settings)
    log("Loaded: minimap" .. (l and " (" .. M.describe(l) .. "; + and - zoom)" or ", off"))
    return {apply = apply}
end})
