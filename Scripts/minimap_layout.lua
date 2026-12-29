-- Minimap geometry and settings. Pure Lua, no world or widget handles.
local Collections = require("collections")
local M = {ICON = 20, TITLE = 20, ARROW_SIZE = 26}
M.SMOOTH = {frame = 0, ["30"] = 1000 / 30, ["15"] = 1000 / 15} -- ms between two steps at least
M.ICON_SCALES = {small = 0.75, medium = 1, large = 1.25, xlarge = 1.5}
M.COLORS = {white = {1, 1, 1}, gold = {1, 0.78, 0.32}, black = {0.06, 0.06, 0.06}, red = {0.95, 0.16, 0.14},
    blue = {0.26, 0.56, 1}, green = {0.3, 0.86, 0.36}, purple = {0.66, 0.36, 0.96}, orange = {1, 0.55, 0.1},
    yellow = {1, 0.9, 0.2}}
-- the map picture's: its colour's factor (the screen shows 0.35 as about 0.6: the factor is linear; above 1 does nothing),
-- and the game's Saturation through its material, or nil (1 grey, -1 more vivid); seen in the sandbox, 18 Dec 2026
M.TINTS = {normal = {1}, darker = {0.35}, vivid = {1, -1}, grey = {1, 1}}
-- Named sizes remain valid alongside precise widths from the placement editor.
M.SIZES = {xsmall = 160, small = 210, medium = 260, large = 310, xlarge = 360}
M.MIN_SIZE, M.MAX_SIZE = M.SIZES.xsmall, 540
function M.size(v)
    local n = tonumber(v)
    if n and n % 1 == 0 and n >= M.MIN_SIZE and n <= M.MAX_SIZE then return math.floor(n) end
    return M.SIZES[v] or M.SIZES.medium
end
M.ZOOMS = {near = 7500, medium = 15000, far = 30000} -- cm from the centre to the edge, at the start of a game
-- what + and - step through: the game's map picture is sharp down to 150 m and soft at 75 m (four times blurred at 50 m,
-- in the sandbox), so 75 m is the nearest
M.STEPS = {7500, 10000, 15000, 20000, 30000, 45000, 60000}
M.OPACITY = {["100"] = 1, ["80"] = 0.8, ["60"] = 0.6}
-- underground: what + and - step through there, and where it starts, cm from the centre to the edge
M.DEEP_STEPS, M.DEEP = {2500, 3000, 4000, 6000, 7500, 10000}, 3000
-- where the panel goes on the HUD's canvas: anchor, alignment, offset (the game's HUD of 1.1: the party list at the bottom
-- left, the weapon and sphere boxes at the bottom right, the quest and base panels at the top right, the compass at the top
-- centre: "topright" sits over the quest panels, the bottom corners over the party list and the weapon boxes, offered on
-- request, 19 Dec 2026). The bottom corners are the top ones mirrored across the horizontal axis, same margins.
M.PLACES = {
    topleft = {anchor = {X = 0, Y = 0}, align = {X = 0, Y = 0}, at = {X = 32, Y = 40}},
    topright = {anchor = {X = 1, Y = 0}, align = {X = 1, Y = 0}, at = {X = -32, Y = 40}}, -- topleft mirrored across the vertical axis
    bottomleft = {anchor = {X = 0, Y = 1}, align = {X = 0, Y = 1}, at = {X = 32, Y = -40}},
    bottomright = {anchor = {X = 1, Y = 1}, align = {X = 1, Y = 1}, at = {X = -32, Y = -40}},
    left = {anchor = {X = 0, Y = 0.5}, align = {X = 0, Y = 0.5}, at = {X = 32, Y = -60}},
    right = {anchor = {X = 1, Y = 0.5}, align = {X = 1, Y = 0.5}, at = {X = -32, Y = -60}},
}
-- Leave enough horizontal travel for the centre of ultrawide screens.
M.MAX_X, M.MAX_Y = 4096, 1000
function M.pixels(v, limit)
    v = tonumber(v)
    if v and v >= 0 and v <= (limit or M.MAX_Y) and v == math.floor(v) then return math.floor(v) end
    return 0
end
-- A place's offset on the canvas with the player's: sideways moves it away from its side edge, toward the middle of the
-- screen; vertically away from the top or bottom edge toward the middle, and down for the middle places.
function M.position(place, sideways, vertical)
    return {X = place.at.X + (place.anchor.X == 1 and -1 or 1) * M.pixels(sideways, M.MAX_X),
        Y = place.at.Y + (place.anchor.Y == 1 and -1 or 1) * M.pixels(vertical)}
end
-- The HUD canvas's size in its own units (the 1080p canvas scaled to the window), at least this to be believed: a smaller or
-- missing one is "unknown" and the panel is not kept on screen (19 Dec 2026)
M.CANVAS_MIN = {X = 640, Y = 360}
function M.known(canvas)
    return type(canvas) == "table" and type(canvas.X) == "number" and type(canvas.Y) == "number"
        and canvas.X >= M.CANVAS_MIN.X and canvas.Y >= M.CANVAS_MIN.Y
end
-- Where the panel is drawn: the player's position (M.position) limited so that the whole panel, with `above` units over it
-- for the region's title, lies inside the canvas. Only the drawn position is limited: the numbers are the player's. An
-- unknown canvas limits nothing. A canvas too small for the panel keeps its top left corner in.
function M.fit(place, size, sideways, vertical, above, canvas)
    local at = M.position(place, sideways, vertical)
    if not M.known(canvas) then return at end
    local function limit(pos, anchor, align, extent, over, edge) -- the panel's near edge, kept in [over, edge - extent]
        local near = anchor * edge + pos - align * extent
        return math.max(over, math.min(near, edge - extent)) - anchor * edge + align * extent
    end
    return {X = limit(at.X, place.anchor.X, place.align.X, size, 0, canvas.X),
        Y = limit(at.Y, place.anchor.Y, place.align.Y, size, above or 0, canvas.Y)}
end
-- Map a preview drag (panel centre in HUD units) back to the existing
-- edge-relative placement. A small snap zone restores the side presets.
function M.placeAt(x, y, size, canvas)
    local right, bottom = x >= canvas.X / 2, y >= canvas.Y / 2
    local side = right and "right" or "left"
    local middle = math.abs(y - canvas.Y / 2 - M.PLACES[side].at.Y) <= 16
    local key = middle and side or (bottom and "bottom" or "top") .. side
    local at = M.PLACES[key].at
    local function pixels(n,limit) return math.max(0, math.min(limit, math.floor(n + 0.5))) end
    return key, pixels((right and canvas.X - x or x) - size / 2 - math.abs(at.X), M.MAX_X),
        middle and 0 or pixels((bottom and canvas.Y - y or y) - size / 2 - math.abs(at.Y), M.MAX_Y)
end
-- Inside the full-screen quest canvas, the top-right column starts 28 units
-- from the top and 60 from the right. Leave the other children in place.
M.PANEL_GAP, M.QUEST_TOP, M.QUEST = 12, 28, "WBP_QuestAndBaseCampInfoCanvas_C"
function M.below(top, size) return math.max(0, top + size + M.PANEL_GAP - M.QUEST_TOP) end
-- The native column is 486 wide. The Pal commands occupy the bottom 290
-- units and the compass labels reach about 120 from the top on a 1080 HUD.
M.QUEST_RIGHT, M.QUEST_WIDE, M.CANVAS_HIGH, M.PROMPTS = 60, 486, 1080, 290
-- Measured on the 1080-unit HUD. The quest and base have different
-- visible widths, both aligned to the right of the layout column.
M.BASE_WIDE = 388
local COMPASS_BOTTOM, MIN_BASE_SCALE = 128, 0.75
local function canvasHeight(canvas)
    return M.known(canvas) and canvas.Y or M.CANVAS_HIGH
end
-- Fractions of the space left after measuring the native stack. Keep the
-- same edge as the list grows or the viewport changes. Its pivot is top right.
function M.panelRoom(canvas, width, height)
    return math.max(0, canvas.X - (width or M.QUEST_WIDE)), math.max(0, canvas.Y - (height or 0))
end
function M.panelShift(canvas, x, y, width, height)
    if not M.known(canvas) then return 0, 0 end
    local dx, dy = M.panelRoom(canvas, width, height)
    return M.QUEST_RIGHT - dx * (1 - x / 1000), dy * y / 1000 - M.QUEST_TOP
end
-- A minimap dragged clear of the column needs no widget lookup or measurement.
function M.inColumn(drawn, canvas)
    return -drawn.X < M.QUEST_RIGHT + M.QUEST_WIDE and drawn.Y < canvasHeight(canvas) - M.PROMPTS
end
-- The quest still occupies its slot after moving. Subtract that height from
-- the column so the base begins just below the map. Only the base and its
-- decorations shrink, and only when the Pal commands need the space.
function M.panels(drawn, size, canvas, block, width, quest, header)
    local below = M.below(drawn.Y, size)
    local height = canvasHeight(canvas)
    local upper = M.QUEST_TOP + below <= height / 2
    if type(block) ~= "number" or block <= 0 then return upper and below or 0, 0, 0, 1 end
    if not upper and drawn.Y >= M.QUEST_TOP + block then return 0, 0, 0, 1 end
    local room = height - M.PROMPTS - M.QUEST_TOP
    local right = drawn.X - size - M.PANEL_GAP -- relative to the right screen edge
    if not (quest and quest >= 0 and quest <= block and M.known(canvas)
            and (quest == 0 or canvas.X + right >= math.max(M.QUEST_WIDE, width or 0))) then
        -- No safe place beside the map. Keep the original vertical limit.
        return upper and math.min(below, math.max(0, math.floor(room - block))) or 0, 0, 0, 1
    end
    local base = block - quest
    local top = math.max(0, math.min(room - quest, math.max(COMPASS_BOTTOM, drawn.Y) - M.QUEST_TOP))
    if base > 0 and room - below < base * MIN_BASE_SCALE and
            canvas.X + right >= math.max(M.QUEST_WIDE, width or 0) then
        -- Only split when the full list would otherwise move left. Keep
        -- Base Info under the map if its header fits there. The header
        -- still occupies a slot above work mode in the native column.
        if header and header > 0 and base > header and below + header + M.PANEL_GAP <= room then
            local edge = math.min(right, -M.QUEST_RIGHT - M.BASE_WIDE - M.PANEL_GAP)
            local questTop = COMPASS_BOTTOM - M.QUEST_TOP
            local y = questTop + M.PANEL_GAP - header
            if canvas.X + edge >= math.max(M.QUEST_WIDE, width or 0) and y + block <= room then
                return y, 0, questTop - y, 1, edge + M.QUEST_RIGHT, below - y - quest
            end
        end
        -- A larger map leaves too little vertical room for the workers.
        -- Move their parent once, including any decorations added by other
        -- mods. Keep the quest at native size, aligned above the worker list.
        top = math.min(top, math.max(0, room - quest - base * MIN_BASE_SCALE))
        local scale = math.max(MIN_BASE_SCALE, math.min(1, (room - top - quest) / base))
        local y = top + quest * (1 - scale)
        return y, 0, (top - y) / scale, scale, right + M.QUEST_RIGHT
    end
    local scale = base > 0 and math.max(MIN_BASE_SCALE, math.min(1, (room - below) / base)) or 1
    local y = math.max(0, math.min(below - quest * scale, room - block * scale))
    if quest == 0 then return y, 0, 0, scale end
    -- Quest translation is in the column's local space. Undo its scale and offset.
    return y, (right + M.QUEST_RIGHT) / scale, (top - y) / scale, scale
end
-- The same parent translation and child correction drive the preview and HUD.
function M.panelTransforms(drawn, size, canvas, block, width, quest, custom, header)
    if custom then
        local x, y = M.panelShift(canvas, custom.x, custom.y, width, block)
        return x, y, 0, 0, 1
    end
    local y, qx, qy, k, x, baseY = M.panels(drawn, size, canvas, block, width, quest, header)
    return x or 0, y, qx, qy, k, baseY
end
-- DT_WorldMapUIData's rows (GetMapUIRowData is not called: a run that did crashed the test game twice, STUDY.md)
M.MAPS = {
    MainMap = {texture = "/Game/Pal/Texture/UI/Map/T_WorldMap.T_WorldMap",
        mask = "/Game/Pal/Texture/UI/Map/T_MainWorld5_DefaultMask.T_MainWorld5_DefaultMask",
        minX = -1099400, minY = -724400, maxX = 349400, maxY = 724400},
    Tree = {texture = "/Game/Pal/Texture/UI/Map/T_TreeMap.T_TreeMap",
        minX = 347351.5, minY = -818197, maxX = 689148.5, maxY = -476400},
}
M.EFFIGY_KINDS = Collections.kinds
local PLACE_ICON = 30 -- a place's side: its picture as large as a Pal's portrait on its ring (PK, 2026-12-18)
local BIG_PLACE = 1.25 -- a base's and a boss tower's, of that (PK, 2026-12-18: "a bit bigger the bases icons and the boss one")
local PAL, ALPHA, ROUND = 18, 22, 4 -- a Pal's portrait, an alpha's, and how much wider its ring is
-- Collected notes and effigies fade together. The separate check stays opaque.
-- The inventory tints the white page with the coin colour (#00C9FF in sRGB).
M.NOTE_BLUE = {R = 0, G = 0.584, B = 1, A = 1}
local PICKED_GREY = {off = 0, light = 0.45, medium = 0.7, strong = 1}
local PICKED_ALPHA = {off = 1, light = 0.78, medium = 0.6, strong = 0.4}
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
-- `steps`: M.STEPS unless said (M.DEEP_STEPS underground).
function M.zoom(range, dir, steps)
    steps = steps or M.STEPS
    local best, at = math.huge, 1
    for i, r in ipairs(steps) do
        local d = math.abs(r - range)
        if d < best then best, at = d, i end
    end
    return steps[math.max(1, math.min(#steps, at + dir))]
end
-- What the settings mean: nil when the minimap is off.
function M.color(word, default)
    local c = M.COLORS[word] or M.COLORS[default]
    return {R = c[1], G = c[2], B = c[3], A = 1}
end
local function sized(side, word) return math.floor(side * (M.ICON_SCALES[word] or 1) + 0.5) end
local HOLD = {h = "H", leftalt = "LeftAlt", rightalt = "RightAlt", mouse5 = "ThumbMouseButton2"}
local FLIGHT = {["150"] = 15000, ["300"] = 30000, ["450"] = 45000, ["600"] = 60000}
function M.collectibles(s, mode, notes)
    local l = {effigies = (mode == "secret" or mode == "shown" or mode == "missing") and mode or nil,
        notes = (notes == "shown" or notes == "missing") and notes or nil,
        effigyIcon = sized(M.ICON, s.minimapEffigyIcons), effigyKind = M.EFFIGY_KINDS[s.minimapEffigyKind],
        hidePicked = s.hideFoundEffigies}
    for i, name in ipairs(Collections.names) do
        if s["minimapShow" .. name] == false then
            l.excluded = l.excluded or {}
            l.excluded[i - 1] = true
        end
    end
    return l
end
function M.layout(s)
    if s.minimap ~= "round" and s.minimap ~= "square" then return nil end
    local tint = M.TINTS[s.minimapTint] or M.TINTS.normal
    local grey = PICKED_GREY[s.minimapCollectedGrey] or PICKED_GREY.light
    local shade = grey == 0 and 1 or 0.88
    -- Mix toward the page's linear luminance before tinting the white mask.
    local blue, neutral = M.NOTE_BLUE, grey * 0.49
    local function channel(c) return (c * (1 - grey) + neutral) * shade end
    local alpha = PICKED_ALPHA[s.minimapCollectedFade] or PICKED_ALPHA.light
    local capture = s.minimapPals == "counts" and (s.minimapCaptureStyle or "numbers")
    local l = {round = s.minimap == "round", turn = s.minimapTurn == "turn", size = M.size(s.minimapSize),
        range = M.ZOOMS[s.minimapZoom] or M.ZOOMS.medium, place = M.PLACES[s.minimapPlace] or M.PLACES.topleft,
        opacity = M.OPACITY[s.minimapOpacity] or 1, region = s.minimapInfo == "both" or s.minimapInfo == "region",
        coords = s.minimapInfo == "both" or s.minimapInfo == "coordinates",
        pickedGrey = grey > 0 and grey or nil,
        pickedTint = {R = shade, G = shade, B = shade, A = alpha},
        noteTint = {R = channel(blue.R), G = channel(blue.G), B = channel(blue.B), A = alpha},
        dungeons = (s.minimapDungeons == "all" or s.minimapDungeons == "open") and s.minimapDungeons or nil,
        bosses = (s.minimapBosses == "all" or s.minimapBosses == "unbeaten") and s.minimapBosses or nil,
        fly = FLIGHT[s.minimapFlyZoom], hold = HOLD[s.minimapEnlarge], markers = s.minimapMarkers,
        counts = capture, numbers = capture and capture ~= "ring", progress = capture and capture ~= "numbers",
        pals = s.minimapPals == "wild" or s.minimapPals == "counts", deep = s.minimapUnderground == "view",
        placeIcon = sized(PLACE_ICON, s.minimapPlaceIcons),
        bigPlace = sized(PLACE_ICON * BIG_PLACE, s.minimapPlaceIcons),
        pal = sized(PAL, s.minimapPalIcons), alpha = sized(ALPHA, s.minimapPalIcons), ring = sized(ROUND, s.minimapPalIcons),
        frame = M.color(s.minimapFrameColor, "white"), tint = {R = tint[1], G = tint[1], B = tint[1], A = 1},
        saturation = tint[2], battle = s.minimapBattle == true, battleColor = s.minimapBattleColor and s.minimapBattleColor ~= "red"
            and M.color(s.minimapBattleColor, "red") or {R = 1, G = 0.012, B = 0.025, A = 1},
        every = M.SMOOTH[s.minimapSmooth] or 0}
    for key, value in pairs(M.collectibles(s, s.minimapEffigies, s.minimapNotes)) do l[key] = value end
    l.hidePicked = s.minimapHidePicked
    l.at = M.position(l.place, s.minimapOffsetX, s.minimapOffsetY)
    l.panels = s.minimapPanels == "below"
    if s.minimapPanels == "custom" then
        l.stack = {x = M.pixels(s.minimapPanelsX), y = M.pixels(s.minimapPanelsY)}
    end
    l.sideways, l.vertical, l.above = M.pixels(s.minimapOffsetX, M.MAX_X), M.pixels(s.minimapOffsetY), l.region and M.TITLE + 2 or 0
    return l
end
-- The words for the log.
function M.describe(l, range)
    return (l.round and "round" or "square") .. ", " .. (l.turn and "turns with you" or "north up") .. ", " .. l.size
        .. " wide, " .. math.floor((range or l.range) / 100) .. " m" .. (l.effigies and ", effigies " .. l.effigies or "")
        .. (l.effigies and l.effigyKind and " (kind " .. l.effigyKind .. ")" or "")
        .. (l.pals and ", wild Pals" or "") .. (l.deep and ", underground view" or "")
end

return M
