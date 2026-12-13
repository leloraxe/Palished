-- Research lab in the color of each tree's work, where the game paints every tree gold (PK, 2026-12-12: "they are all
-- yellow, rather then the color of their category"; then "change the icons to a darker color with the levels" (on 2026-12-13 turned round: "slighly brighter on each up to the last one"), the "+"
-- in the background changed "to the icon but transparent like hte + with the theme color", and "parralax when you scroll";
-- then "the top line, the one that is still yellowish, the theme color", no "small gap" to scroll down to under the last
-- band, and something for the last icon: white was "meh", the work's own color was his pick; then "the scroll, put it
-- the color of the theme and the background and the line that separate each level", "and at last, the text, with lets
-- say lighter color"; the icons behind "animate them diagonally moving, and mix them with ICON + ICON + ICON").
-- How the game does it (WBP_Research_Tree, WBP_Research_TreeLv, WBP_ResearchEffectIcon and WBP_ResearchMenu, read in
-- Pal-Windows.pak on 2026-12-12): one tree widget is reused for every work. Its TreeConstruct keeps the work in
-- ResearchType (EPalWorkSuitability) and calls each level band's SetLevelHeight, which tints the band's Image_Base, a
-- plain box, gold (1, 0.86, 0.2) with an alpha that rises with the level (0.12 at Lv.1 to 0.50 at Lv.7), and gives the
-- band's icon (WBP_ResearchEffectIcon) the work's white research icon; the icon is gold by its widget's own color. Behind
-- the tree, the menu's Image_Base_GridTile tiles a 96 px pattern of four small white "+" (T_prt_pattern_Dot), tinted gold
-- at 7 %.
-- After TreeConstruct, in the work's color:
--  * each band of the box that holds the tree's bands (VerticalBox_Lv), with its own alpha, so the gradient stays. A band
--    another mod adds there is colored too (Growing Grounds' Lv.8), and a mod that copies a band's color after this hook
--    gets the same color;
--  * each band's icon, a little brighter at each level up (STEP), with its own alpha, up to the last band's icon in the
--    work's own color (PK, 2026-12-13: "slighly brighter on each up to the last one");
--  * the line under each band (Image_LvLine, no variable of the band: found in its widget tree);
--  * the header row above the tree (Canvas_WorkComp's Image_WorkLevel_TextBase, the game's gold made DARK), the lines
--    above and under the tree (Image_Frame_T, Image_Frame_B), the background behind it (Image_Base_Grd, a gold gradient
--    at 7 %) and its outline (Image_AreaFrame), each with its own alpha;
--  * the texts, the bands' "Lv." and number and the header's work, "Research Level" and count: the work's color LIGHT
--    toward white, each with its own alpha;
--  * the nodes (PK: "The colors of the nodes needs also to be color themed"; read in game on 2026-12-12): a researched
--    node shows a gold picture (T_prt_Research_IconBase_0_On small, _1_On large) under a white tint, so no tint can turn
--    it blue: the picture is drawn once per size on a render target, tinted by the work's color over its gold channel by
--    channel, and the nodes show that. The faint glow over each (Image_Base_S_Grd, _L_Grd, gold at 2 % and 5 %, which
--    together haze the whole tree) and the ring of a large node being researched (light gold) take the color too. A
--    locked or open node is grey: left so;
--  * the scrollbar's thumb, THUMB dark at rest as the game's gold one is, the work's color when hovered or dragged (the
--    game's blue). The loader finds no SetWidgetBarStyle on the scroll box (tried in game on 2026-12-12): the style is
--    written in place, where the scroll box's Slate bar reads it when it paints;
--  * the grid: the work's white research icon drawn small where two of the pattern's four "+" sit, the game's own "+"
--    (copied from its pattern) where the other two do, so that the rows read icon, +, icon and the icons line up on
--    diagonals; into a render target that replaces the pattern, tinted with the work's color at the pattern's own alpha.
--    White under a faint tint, as the "+" are (PK: "makes them white and the transparent background will work the
--    magic").
-- The strip under the last band: the game places each node (110 px) by its center, so the tree's canvas reaches half a
-- node past the last band (1300 against 1260 for Lumbering, measured in game on 2026-12-12), an empty strip the tree
-- scrolls down to. A negative bottom padding on the scroll box's slot takes that strip out of the scroll; the canvas is
-- still drawn whole.
-- While the tree is shown, a 33 ms loop sets that padding once the game has measured the tree, and (parallax, its own
-- setting) moves the grid through its brush's UV region: a slow diagonal drift, and half the tree's scroll, which a
-- wheel or a drag changes without any Blueprint call to hook. The grid trails the scroll and eases into place (PK: the
-- parallax "try to hard to be at the same position of the scroll, add lag and smoothness so it doesnt just snap", then
-- "a bit less lag, so faster to go back in position"). Drift and easing go by the real time between two looks, not by
-- looks: the loop runs once a frame at most, so a slow game looks less often (about every 94 ms in the test copy on
-- 2026-12-12, where 12 % a look trailed for two seconds). The drift writes the grid at each look while the tree is
-- shown (25 us a look in the test copy with the drift); the loop stops when the tree is no longer shown.
-- The same loop repaints when the bands' box gains or loses a band: on the first lab of a session, Growing Grounds' Lv.8
-- came after both paints (seen in game on 2026-12-12: its icon stayed gold).
-- The "Research in progress" bar (PK, 2026-12-13, the bar over his Lv.8 nodes once the strip was out: "make it fade out
-- when reaching the buttom, make it the style of what is being researched and add details such has the icon, the Lv."):
-- the menu's Canvas_Progress, the last child of Canvas_Tree, 50 px over the tree's bottom; the menu shows it
-- (SelfHitTestInvisible) while a research runs and collapses it otherwise, and its 0.5 s timer only writes the research's
-- name and the gauge. While it is shown, the loop
--  * fades it out over the last FADE px of the scroll, gone at the end, so the last band is never under it;
--  * makes it take no clicks and no wheel (HitTestInvisible): the game's boxes in it are hit-testable, and would take a
--    click from a node under the faded bar and the wheel from the scroll box (a sibling, so nothing bubbles to it);
--  * with the colors, in the color of the research's work, not the shown tree's: the base the game's gold made dark
--    (BAR_DARK), the frames, the gauge's line and fill, and the texts lighter, each with its own alpha;
--  * with the colors, a badge on its left in the look of a band's label: the work's research icon in the work's color,
--    then "Lv." and the level, the work level the research needs, which is what its band's label says.
-- The research comes from the menu's model (LabModel: GetCurrentProgressingResearchID, GetResearchInfo), read every PEEK
-- looks; the bar is restyled when it changes.
-- The colors are the game's own work icons, the ones its menus show for each work (WBP_IconPalWork's IconMap maps the
-- work to T_icon_palwork_NN): the main fill of each icon, read from the texture (.local/research-colours-20261212/,
-- fill_colours.py). Widgets are tinted in linear color, so each icon's sRGB is turned linear and the widget shows its hue.
-- A work without a color here keeps the game's gold (the lab lists none in 1.0.5: works 1 2 3 4 5 7 8 10 11).
-- Growing Grounds adds its Lv.8 band in its own TreeConstruct hook, which may run after this one: the bands are painted
-- in the hook and once more right after it, with the grid.
local Palished = require("palished")
local valid, child = Palished.valid, Palished.child
local log, once = Palished.logger()
local PATH = "/Game/Pal/Blueprint/UI/UserInterface/IngameMenu/Research/WBP_Research_Tree.WBP_Research_Tree_C"
local HOOK = PATH .. ":TreeConstruct"
local BAND = "WBP_Research_TreeLv_C" -- the band's class, by name: IsA with a /Game path would look the class up each time
local GRID = "Image_Base_GridTile"   -- no variable of the menu: a child of the tree's own parent, Canvas_Tree
local FRAMES = {"Image_Frame_T", "Image_Frame_B"} -- children of Canvas_Tree too
local HEADER, HEADER_BASE = "Canvas_WorkComp", "Image_WorkLevel_TextBase" -- a child of Canvas_Tree's parent, and its base
local DARK = 0.147                   -- the header's base is the game's gold this dark (0.147, 0.127, 0.028)
local BACKGROUND = {"Image_Base_Grd", "Image_AreaFrame"} -- children of Canvas_Tree
local TEXT = "BP_PalTextBlock_C"     -- the game's text block, by class name
local LIGHT = 0.5                    -- the texts: the work's color this much of the way to white
local THUMBS = {NormalThumbImage = 0.4, HoveredThumbImage = 1, DraggedThumbImage = 1} -- the work's color times this
local RENDERING = "/Script/Engine.Default__KismetRenderingLibrary"
local TARGET = "TextureRenderTarget2D"
local TILE = 96                      -- the game's pattern is 96 px square: the render target that replaces it too
local ICON_MARKS = {{24, 24}, {72, 72}} -- the centers of two of the pattern's four "+": the icons
local PLUS_MARKS = {{72, 24}, {24, 72}} -- the other two: the game's "+" stays
local MARK = 16                      -- px, an icon at one of them
local PLUS = 24                      -- px, the square of the pattern copied around a "+"
local STEP = 0.06                    -- each level's icon is this much brighter than the one above (the last: the icon's color)
local TICK = 33                      -- ms between two looks at the tree's scroll
local DEPTH = 0.5                    -- the grid moves this share of the tree's scroll: farther than the tree
local LAG = 0.2                      -- s: the grid has 1/e of its way left after this, so it settles in about 0.6 s
local SETTLED = 0.001                -- of the grid's height (under a pixel): close enough, the grid stops there
local SPEED = 8                      -- px a second the grid drifts, up and left
local LONGEST = 0.25                 -- s: a longer gap between two looks (a hitch, a hidden tree) counts as this
local STATICS = "/Script/Engine.Default__GameplayStatics" -- GetRealTimeSeconds
local WIDTH, HEIGHT = 700, 606       -- the grid's size when the game gives none (Canvas_Tree's slot; a tree too short to scroll)
local NODES = "CanvasPanel_Nodes"   -- the tree's nodes (WBP_Research_TreeIcon_C): a child of the scroll box's content
-- each node's two looks, small and large: its canvas (a variable of the node), the canvas shown once researched, the gold
-- picture in it and the faint glow over it
local NODE_PARTS = {{"Canvas_Icon_S", "Canvas_S_Unlock", "Image_Base_S", "Image_Base_S_Grd"},
    {"Canvas_Icon_L", "Canvas_L_Unlock", "Image_Base_L", "Image_Base_L_Grd"}}
local NODE_GOLD = {255, 239, 123}    -- the gold of the node pictures, the glow's own color
local ROTATE = "Image_Progress_Rotate_L" -- the ring that turns around a large node being researched, light gold
local GRACE = 60                     -- ticks a tree may stay unseen after its TreeConstruct (a menu that opens)
local BAR = "Canvas_Progress"        -- the menu's "Research in progress" bar: Canvas_Tree's last child, over the tree's bottom
local MENU = "WBP_ResearchMenu_C"
local FADE = 100                     -- px: the bar fades out over the last this much of the scroll
local BAR_DARK = 0.072               -- the bar's base is the game's gold this dark (0.072, 0.059, 0.007)
local PEEK = 15                      -- looks between two reads of the research in progress (about the game's own 0.5 s)
local HIDDEN, SHOWN, CLICKLESS = 1, 4, 3 -- ESlateVisibility: Collapsed; SelfHitTestInvisible (the game's, while a research runs); HitTestInvisible
-- the bar's parts (WBP_ResearchMenu, read in Pal-Windows.pak on 2026-12-13): the path from the bar; k, how dark the work's
-- color is there (none: its own)
local BAR_IMAGES = {{path = {"Image_ProgressBase"}, k = BAR_DARK}, {path = {"Image_ProgressFrame"}},
    {path = {"HorizontalBox_0", "Overlay_Progress", "Image_114"}}, {path = {"Canvas_ProgressGauge", "Image_ProgressGauge_Line"}}}
local BAR_TEXTS = {{"HorizontalBox_0", "Overlay_Progress", "Text_Progress"}, {"HorizontalBox_0", "Text_ResearchName"}}
local FILL = {"Canvas_ProgressGauge", "ProgressBar_Progress"}
local BADGE = "HorizontalBox_PalishedResearch_" -- the badge on the bar's left: the research's work icon and its "Lv."
local BADGE_ICON = 28                -- px
local BADGE_X, BADGE_Y = 10, -6      -- from the bar's left middle: on the line of its texts (the game's row sits 6 px up)
local GAP = 6                        -- px between the badge's icon and its "Lv."
local CENTER = 2                     -- EVerticalAlignment::VAlign_Center
local HORIZONTAL, SIZEBOX = "/Script/UMG.HorizontalBox", "/Script/UMG.SizeBox"
local WIDGETS = "/Script/UMG.Default__WidgetBlueprintLibrary"
local TRIES = 10                     -- 100 ms apart: the game loads a research icon after TreeConstruct the first time

-- EPalWorkSuitability -> the sRGB of its icon's fill
local ICONS = {
    [1] = {237, 109, 69},   -- Kindling, T_icon_palwork_00
    [2] = {66, 238, 246},   -- Watering, _01
    [3] = {180, 249, 72},   -- Planting, _02
    [4] = {247, 204, 0},    -- Generating Electricity, _03
    [5] = {254, 222, 157},  -- Handiwork, _04
    [6] = {38, 213, 107},   -- Gathering, _05
    [7] = {194, 120, 42},   -- Lumbering, _06
    [8] = {152, 173, 221},  -- Mining, _07
    [9] = {97, 78, 141},    -- Oil Extraction, _09
    [10] = {183, 205, 85},  -- Medicine Production, _08
    [11] = {119, 241, 248}, -- Cooling, _10
    [12] = {219, 159, 103}, -- Transporting, _11
    [13] = {253, 191, 141}, -- Farming, _12
}
-- EPalWorkSuitability -> the number of its research icon, T_icon_Research_PalWork_NN_0 (WBP_ResearchEffectIcon's
-- MainTypeIcons): the band icon is that work's once the game has loaded it.
local RESEARCH = {[1] = "00", [2] = "01", [3] = "02", [4] = "03", [5] = "04", [6] = "05", [7] = "06", [8] = "07",
    [10] = "08", [11] = "09", [12] = "10", [13] = "11", [14] = "13"}

local function linear(byte)
    local c = byte / 255
    return c <= 0.04045 and c / 12.92 or ((c + 0.055) / 1.055) ^ 2.4
end
-- The work's color, `dark` darker (0 its own), in linear color with alpha a.
local function color(rgb, dark, a)
    local f = 1 - dark
    return {R = linear(rgb[1] * f), G = linear(rgb[2] * f), B = linear(rgb[3] * f), A = a}
end
local function copy(c) return {R = c.R, G = c.G, B = c.B, A = c.A} end
local function scaled(c, k) return {R = c.R * k, G = c.G * k, B = c.B * k, A = c.A} end
local function lighter(rgb)
    return {rgb[1] + (255 - rgb[1]) * LIGHT, rgb[2] + (255 - rgb[2]) * LIGHT, rgb[3] + (255 - rgb[3]) * LIGHT}
end
local function find(panel, name) return valid(panel) and child(panel, name) or nil end

local later -- the module's guarded timer, given at start
local options = {colors = true, parallax = true}
local game = {}  -- the game's own look, read before the first write: band icon, grid pattern and color, header, lines
local shown = 0  -- TreeConstructs seen: a grid drawing waiting for its icon gives up when a newer tree came

-- The bands of one tree: every band in the box that holds the game's own. The tree lists its seven in LvBlocks; their box,
-- VerticalBox_Lv, is no variable of the tree (read in game on 2026-12-12: tree.VerticalBox_Lv gives no widget), so it is
-- the first band's parent. Without that box, the seven of LvBlocks. LvBlocks is the loader's array: ForEach (JEU.md).
local function bands(tree)
    local own = {}
    tree.LvBlocks:ForEach(function(_, element)
        local band = element:get()
        if valid(band) then own[#own + 1] = band end
    end)
    local box = own[1] and own[1]:GetParent()
    if not valid(box) then return own end
    local all = {}
    for i = 0, box:GetChildrenCount() - 1 do
        local band = box:GetChildAt(i)
        if valid(band) and band:GetClass():GetFName():ToString() == BAND then all[#all + 1] = band end
    end
    return all
end

-- The bands and their icons in the work's color, Lv.1 first as the box holds them; how many bands were tinted. A work
-- without a color gets its icons back in the game's color (its bands are gold again by the game's own SetLevelHeight).
-- An image in the work's color (`k` times it, linear) with its own alpha, or back to the game's color read before.
local function dress(image, key, rgb, k)
    if not valid(image) then return end
    local now = image.ColorAndOpacity
    if not game[key] then game[key] = copy(now) end
    if rgb then image:SetColorAndOpacity(scaled(color(rgb, 0, now.A), k or 1)) else image:SetColorAndOpacity(game[key]) end
end

-- A text in the work's lighter color with its own alpha, or back to the game's color.
local function dressText(text, rgb)
    local now = text.ColorAndOpacity.SpecifiedColor
    if not game.text then game.text = copy(now) end
    local c = rgb and color(lighter(rgb), 0, now.A) or {R = game.text.R, G = game.text.G, B = game.text.B, A = now.A}
    text:SetColorAndOpacity({SpecifiedColor = c, ColorUseRule = 0})
end
-- The texts among a panel's children.
local function texts(panel, rgb)
    if not valid(panel) then return end
    for i = 0, panel:GetChildrenCount() - 1 do
        local c = panel:GetChildAt(i)
        if valid(c) and c:GetClass():GetFName():ToString() == TEXT then dressText(c, rgb) end
    end
end
-- The scrollbar's thumbs, in the scroll box's own style.
local function dressBar(box, rgb)
    if not valid(box) then return end
    local style = box.WidgetBarStyle
    if not game.bar then
        game.bar = {}
        for key in pairs(THUMBS) do game.bar[key] = copy(style[key].TintColor.SpecifiedColor) end
    end
    for key, k in pairs(THUMBS) do
        local c = style[key].TintColor.SpecifiedColor
        local want = rgb and scaled(color(rgb, 0, c.A), k) or game.bar[key]
        c.R, c.G, c.B = want.R, want.G, want.B
    end
    box:InvalidateLayoutAndVolatility()
end

local function isTarget(o) return valid(o) and o:GetClass():GetFName():ToString() == TARGET end
local CLEAR, WHITE = {R = 0, G = 0, B = 0, A = 0}, {R = 1, G = 1, B = 1, A = 1}

-- The game's gold node picture of one size on a render target, in the work's color: drawn tinted by the work's color over
-- the picture's gold, channel by channel, so each gold shade of it becomes the same shade of the work's color. On the
-- render target the node already holds when it has one (a render target nothing holds is gone at the next garbage
-- collection: the caller hands it to the nodes in this same call).
local function recolor(tree, held, picture, rgb)
    local rendering = StaticFindObject(RENDERING)
    local w, h = picture:Blueprint_GetSizeX(), picture:Blueprint_GetSizeY()
    local target = held
    if isTarget(target) then
        rendering:ClearRenderTarget2D(tree, target, CLEAR)
    else
        target = rendering:CreateRenderTarget2D(tree, w, h, 2, CLEAR, false) -- RTF_RGBA8
    end
    local c, g = color(rgb, 0, 1), color(NODE_GOLD, 0, 1)
    local canvas, context = {}, {}
    rendering:BeginDrawCanvasToRenderTarget(tree, target, canvas, context, {})
    canvas.Canvas:K2_DrawTexture(picture, {X = 0, Y = 0}, {X = w, Y = h}, {X = 0, Y = 0}, {X = 1, Y = 1},
        {R = c.R / g.R, G = c.G / g.G, B = c.B / g.B, A = 1}, 0, 0, {X = 0.5, Y = 0.5}) -- BLEND_Opaque
    rendering:EndDrawCanvasToRenderTarget(tree, context)
    return target
end

-- The tree's nodes in the work's color: the gold picture of a researched node (one render target per size, shared by
-- the nodes), the glow over it with its own alpha, and the ring of a node being researched in the lighter color; the
-- game's back for a work without a color. A locked or open node is grey in the game: left so. How many nodes.
local function paintNodes(tree, rgb)
    local content = valid(tree.ScrollBox) and tree.ScrollBox:GetChildAt(0)
    local panel = find(content, NODES)
    if not panel then return 0 end
    game.node = game.node or {}
    local targets, n = {}, 0
    for i = 0, panel:GetChildrenCount() - 1 do
        local node = panel:GetChildAt(i)
        for size, parts in ipairs(NODE_PARTS) do
            local holder = valid(node) and node[parts[1]]
            local researched = find(holder, parts[2])
            local image = find(researched, parts[3])
            if image then
                local now = image.Brush.ResourceObject
                if valid(now) and not isTarget(now) then game.node[size] = now end
                local picture = game.node[size]
                if rgb and valid(picture) then
                    targets[size] = targets[size] or recolor(tree, now, picture, rgb)
                    if now ~= targets[size] then image:SetBrushResourceObject(targets[size]) end
                elseif valid(picture) and isTarget(now) then
                    image:SetBrushResourceObject(picture)
                end
                dress(find(researched, parts[4]), parts[4], rgb)
            end
        end
        local ring = valid(node) and node[ROTATE]
        if valid(ring) then
            local c = ring.Brush.TintColor.SpecifiedColor
            if not game.ring then game.ring = copy(c) end
            local want = rgb and color(lighter(rgb), 0, c.A) or game.ring
            c.R, c.G, c.B = want.R, want.G, want.B
            ring:InvalidateLayoutAndVolatility()
        end
        if valid(node) then n = n + 1 end
    end
    return n
end

local function paint(tree, rgb)
    local n = 0
    local all = bands(tree)
    for level, band in ipairs(all) do
        local root = valid(band.WidgetTree) and band.WidgetTree.RootWidget
        if valid(root) then
            dress(find(root, "Image_LvLine"), "Image_LvLine", rgb)
            texts(find(find(root, "Canvas_Icon"), "HorizontalBox_0"), rgb)
        end
        local image, icon = band.Image_Base, band.WBP_ResearchEffectIcon
        if rgb and valid(image) then
            image:SetColorAndOpacity(color(rgb, 0, image.ColorAndOpacity.A))
            n = n + 1
        end
        if valid(icon) then
            local now = icon.ColorAndOpacity
            if not game.icon then game.icon = copy(now) end
            local want = game.icon
            if rgb then want = color(rgb, STEP * (#all - level), now.A) end
            icon:SetColorAndOpacity(want)
        end
    end
    local canvas = tree:GetParent()
    if valid(canvas) then
        for _, name in ipairs(FRAMES) do dress(child(canvas, name), name, rgb) end
        for _, name in ipairs(BACKGROUND) do dress(child(canvas, name), name, rgb) end
        local header = find(canvas:GetParent(), HEADER)
        if header then
            dress(child(header, HEADER_BASE), HEADER_BASE, rgb, DARK)
            for _, name in ipairs({"SizeBox_0", "SizeBox_2", "Horizontal_PalWorkComp"}) do texts(child(header, name), rgb) end
        end
    end
    dressBar(tree.ScrollBox, rgb)
    local nodes = paintNodes(tree, rgb)
    if rgb and nodes > 0 then once("Research colors: work " .. tostring(tree.ResearchType) .. ", " .. nodes .. " nodes") end
    return n
end

-- The work's research icon on the tree's first band, once the game has put it there; nil before.
local function researchIcon(tree, work)
    local number = RESEARCH[work]
    local first
    tree.LvBlocks:ForEach(function(_, element) if not first then first = element:get() end end)
    local holder = valid(first) and first.WBP_ResearchEffectIcon
    local image = valid(holder) and holder.Icon
    local texture = valid(image) and image.Brush.ResourceObject
    if number and valid(texture) and texture:GetFName():ToString() == "T_icon_Research_PalWork_" .. number .. "_0" then
        return texture
    end
end

-- The grid's tile: the icon twice and the pattern's "+" twice on a clear render target, set on the grid in this same call. A render target that
-- nothing holds yet is gone at the next garbage collection (seen in game on 2026-12-12: the brush then pointed at a freed
-- object and the game crashed), so it is made, drawn and handed to the grid at once; the grid's brush holds it after, and
-- the next tree draws on the same one. Drawn opaque: a translucent draw left the target's alpha at 0 (seen the same day).
local function drawTile(tree, grid, icon, pattern)
    local rendering = StaticFindObject(RENDERING)
    local target = grid.Brush.ResourceObject
    local fresh = not isTarget(target)
    if fresh then
        target = rendering:CreateRenderTarget2D(tree, TILE, TILE, 2, CLEAR, false) -- RTF_RGBA8
    else
        rendering:ClearRenderTarget2D(tree, target, CLEAR)
    end
    local canvas, context = {}, {}
    rendering:BeginDrawCanvasToRenderTarget(tree, target, canvas, context, {})
    for _, at in ipairs(ICON_MARKS) do
        canvas.Canvas:K2_DrawTexture(icon, {X = at[1] - MARK / 2, Y = at[2] - MARK / 2}, {X = MARK, Y = MARK},
            {X = 0, Y = 0}, {X = 1, Y = 1}, WHITE, 0, 0, {X = 0.5, Y = 0.5}) -- BLEND_Opaque
    end
    if valid(pattern) then -- the pattern's own "+", the square around it, where it sits in the pattern
        for _, at in ipairs(PLUS_MARKS) do
            local x, y = at[1] - PLUS / 2, at[2] - PLUS / 2
            canvas.Canvas:K2_DrawTexture(pattern, {X = x, Y = y}, {X = PLUS, Y = PLUS}, {X = x / TILE, Y = y / TILE},
                {X = PLUS / TILE, Y = PLUS / TILE}, WHITE, 0, 0, {X = 0.5, Y = 0.5})
        end
    end
    rendering:EndDrawCanvasToRenderTarget(tree, context)
    if fresh then grid:SetBrushResourceObject(target) end
end

-- The grid behind the tree, in the work's icon and color; for a work without either, the game's pattern and color back.
-- Waits for the icon, 100 ms at a time, while no newer tree was shown.
local function paintGrid(tree, work, turn, tries)
    if turn ~= shown or not valid(tree) then return end
    local canvas = tree:GetParent()
    local grid = valid(canvas) and child(canvas, GRID)
    if not grid then return end
    local now = grid.Brush.ResourceObject
    if valid(now) and not isTarget(now) then game.pattern, game.grid = now, copy(grid.ColorAndOpacity) end
    local rgb = ICONS[work]
    if not (rgb and RESEARCH[work]) then
        if game.grid and valid(game.pattern) and isTarget(now) then
            grid:SetBrushResourceObject(game.pattern)
            grid:SetColorAndOpacity(game.grid)
        end
        return
    end
    local icon = researchIcon(tree, work)
    if not icon then
        if tries < TRIES then later(100, function() paintGrid(tree, work, turn, tries + 1) end) end
        return
    end
    drawTile(tree, grid, icon, game.pattern)
    grid:SetColorAndOpacity(color(rgb, 0, grid.ColorAndOpacity.A))
    once("Research colors: grid of work " .. work .. " drawn")
end

-- The loop's tree, its handle; the game's clock.
local followed, handle = nil, nil
local statics
local function clock(tree)
    if not valid(statics) then statics = StaticFindObject(STATICS) end
    return statics:GetRealTimeSeconds(tree)
end
local function stop()
    if handle ~= nil then CancelDelayedAction(handle) end
    followed, handle = nil, nil
end

-- The strip under the last band out of the scroll: the canvas's height less the bands' box's, both as the game measured
-- them (they are stale until its next layout, hence the loop). The bands' box sits at the canvas's top (its slot at 0, 0).
local function trim(f, content)
    local strip = math.max(0, content:GetDesiredSize().Y - f.box:GetDesiredSize().Y)
    if strip == f.strip then return end
    local slot = content.Slot
    local pad = slot.Padding
    slot:SetPadding({Left = pad.Left, Top = pad.Top, Right = pad.Right, Bottom = -strip})
    f.strip, f.offset = strip, nil
end

-- A widget down a path of child names from a panel; nil when one is missing.
local function at(panel, path)
    for _, name in ipairs(path) do panel = find(panel, name) end
    return panel
end

-- The bar in the color of the research's work, the base dark as the game's is, the texts lighter; the game's gold back
-- for a work without a color. Each part keeps its own alpha.
local function styleBar(bar, rgb)
    for _, part in ipairs(BAR_IMAGES) do dress(at(bar, part.path), "bar " .. part.path[#part.path], rgb, part.k) end
    for _, path in ipairs(BAR_TEXTS) do
        local text = at(bar, path)
        if text then dressText(text, rgb) end
    end
    local fill = at(bar, FILL)
    if fill then
        local now = fill.FillColorAndOpacity
        if not game.fill then game.fill = copy(now) end
        fill:SetFillColorAndOpacity(rgb and color(rgb, 0, now.A) or game.fill)
    end
end

-- The badge made on this bar before: the bar is the memory (a menu shown again, the mod reloaded on a kept menu).
local function badgeOf(bar)
    for i = 0, bar:GetChildrenCount() - 1 do
        local c = bar:GetChildAt(i)
        if valid(c) and c:GetFName():ToString():sub(1, #BADGE) == BADGE then return c end
    end
end
local serial, TAG = 0, string.format("%x", os.time() % 0x100000) -- names: a widget tree re-creates a live widget whose name is given again
local badgeFailed = false -- a badge that failed once is not made again
-- The badge, in the look of a band's label: the game's own research icon widget (WBP_ResearchEffectIcon, which loads the
-- work's icon itself in SetupIcon), BADGE_ICON px, then the band's "Lv." and number texts (their class, font, color and
-- the "Lv." word, which the game translates). On the bar's left, on the line of its texts. nil when the tree has no band
-- to copy. Made in the loop, never in a hook.
local function makeBadge(f, bar)
    local band
    f.tree.LvBlocks:ForEach(function(_, element) if not band then band = element:get() end end)
    local root = valid(band) and valid(band.WidgetTree) and band.WidgetTree.RootWidget or nil
    local row = find(find(root, "Canvas_Icon"), "HorizontalBox_0")
    local word, number = find(row, "BP_PalTextBlock_C"), find(row, "BP_PalTextBlock_Level")
    local icon = valid(band) and band.WBP_ResearchEffectIcon
    if not (word and number and valid(icon)) then return nil end
    serial = serial + 1
    local tag, widgets = TAG .. "_" .. serial, f.widgets
    local box = StaticConstructObject(StaticFindObject(HORIZONTAL), widgets, FName(BADGE .. tag))
    local size = StaticConstructObject(StaticFindObject(SIZEBOX), widgets, FName("SizeBox_PalishedResearch_" .. tag))
    local picture = StaticFindObject(WIDGETS):Create(f.menu, icon:GetClass(), f.menu:GetOwningPlayer())
    assert(valid(box) and valid(size) and valid(picture), "could not make the research bar's badge")
    size:SetWidthOverride(BADGE_ICON)
    size:SetHeightOverride(BADGE_ICON)
    size:AddChild(picture)
    box:AddChildToHorizontalBox(size):SetVerticalAlignment(CENTER)
    for i, from in ipairs({word, number}) do
        local text = StaticConstructObject(from:GetClass(), widgets, FName((i == 1 and "Text_PalishedResearchLv_" or "Text_PalishedResearchLevel_") .. tag))
        assert(valid(text), "could not make the research bar's level")
        text:SetFont(from.Font)
        pcall(function() text.FontSizeOverride_VeryLarge = from.FontSizeOverride_VeryLarge end) -- the game's large-text option
        text:SetColorAndOpacity(from.ColorAndOpacity)
        if i == 1 then text:SetText(from:GetText()) end
        local slot, pad = box:AddChildToHorizontalBox(text), from.Slot.Padding
        slot:SetVerticalAlignment(CENTER)
        slot:SetPadding({Left = i == 1 and GAP or pad.Left, Top = pad.Top, Right = pad.Right, Bottom = pad.Bottom})
    end
    local slot = bar:AddChildToCanvas(box)
    slot:SetAnchors({Minimum = {X = 0, Y = 0.5}, Maximum = {X = 0, Y = 0.5}})
    slot:SetAlignment({X = 0, Y = 0.5})
    slot:SetAutoSize(true)
    slot:SetPosition({X = BADGE_X, Y = BADGE_Y})
    box:SetVisibility(CLICKLESS)
    log("Research colors: badge made on the research bar")
    return box
end
-- The badge for one research: its work's icon in the work's color (the game's gold for a work without one), its level.
local function setBadge(box, work, rank, rgb)
    local size, word, number = box:GetChildAt(0), box:GetChildAt(1), box:GetChildAt(2)
    local picture = valid(size) and size:GetChildAt(0)
    if valid(picture) then
        picture:SetupIcon(work, 0)
        local want = rgb and color(rgb, 0, 1) or game.icon
        if want then picture:SetColorAndOpacity(want) end
    end
    if valid(number) then number:SetText(FText(tostring(rank))) end
    for _, text in ipairs({word, number}) do if valid(text) then dressText(text, rgb) end end
    box:SetVisibility(type(rank) == "number" and rank > 0 and CLICKLESS or HIDDEN)
end

-- The research in progress, as the menu's own model gives it (UpdateCurrentResearchProgress reads the same): its id, nil
-- when none; its work, the tree it belongs to; the work level it needs, which its band's label says ("Lv.5": a Pal at work
-- level 5), Growing Grounds' colours too (their rows ask for level 8). The id alone when it is `known`.
local function current(menu, known)
    local model = menu.LabModel
    if not valid(model) then return nil end
    local id = model:GetCurrentProgressingResearchID()
    local key = id:ToString()
    if key == "None" or key == known then return key ~= "None" and key or nil end
    local info = model:GetResearchInfo(id)
    return key, info.MasterData.LabCategoryWorkSuitability, info.RequiredWorkSuitabilityRank
end

-- The bar while a research runs: it fades out over the scroll's last FADE px, so the last band is not under it, and takes
-- no clicks or wheel (the game's own panels in it would take them from the nodes and the scroll box under it). With the
-- colors, the research's work and level, read every PEEK looks, give its style and badge.
local function barLook(f, box, offset)
    local bar = f.bar
    if bar:GetVisibility() == SHOWN then bar:SetVisibility(CLICKLESS) end
    local farthest, alpha = box:GetScrollOffsetOfEnd(), 1
    if farthest > 0 then alpha = math.min(math.max((farthest - offset) / FADE, 0), 1) end
    if alpha ~= f.alpha then
        f.alpha = alpha
        bar:SetRenderOpacity(alpha)
    end
    if not (options.colors and f.menu) then return end
    f.peek = f.peek - 1
    if f.peek > 0 then return end
    f.peek = PEEK
    local ok, key, work, rank = pcall(current, f.menu, f.research)
    if not ok then
        once("Research colors: the research in progress could not be read: " .. tostring(key))
        key = nil
    end
    if key == f.research then return end
    f.research = key
    if not key then return end
    -- the style and the badge each on their own: a failure is one line and leaves the fade, the grid and the other running
    local rgb = ICONS[work]
    local styled, err = pcall(styleBar, bar, rgb)
    if not styled then once("ERROR research colors: research bar: " .. tostring(err)) end
    local badge
    if not badgeFailed then
        local made, result = pcall(function()
            local b = badgeOf(bar) or makeBadge(f, bar)
            if b then setBadge(b, work, rank, rgb) end
            return b
        end)
        if made then badge = result else
            badgeFailed = true -- not tried again this session: a half-made badge each time would pile up
            once("ERROR research colors: research bar badge, left out: " .. tostring(result))
        end
    end
    once("Research colors: research bar of work " .. tostring(work) .. ", Lv." .. tostring(rank) .. (badge and "" or ", no badge"))
end

-- One look at the tree. The grid fills Canvas_Tree as the tree does, so the scroll box's height (its content's height,
-- less the strip, less the farthest scroll) is the grid's: a shift of the UV region by u moves the tiled pattern by u
-- times the grid's height (seen in game on 2026-12-12). The loader reads no geometry (GetCachedGeometry gives 0 x 0).
local function look()
    local f = followed
    if not f then return stop() end
    if not (valid(f.tree) and valid(f.grid) and valid(f.box)) then return stop() end
    if not f.tree:IsVisible() then
        f.unseen = f.unseen + 1
        if f.seen or f.unseen > GRACE then stop() end
        return
    end
    f.seen = true
    if f.painted then -- a band came or went: paint again
        local count = f.box:GetChildrenCount()
        if count ~= f.painted then
            f.painted = count
            once("Research colors: work " .. tostring(f.tree.ResearchType) .. ", " .. paint(f.tree, ICONS[f.tree.ResearchType]) .. " bands after one came")
        end
    end
    local box = f.tree.ScrollBox
    local content = box:GetChildAt(0)
    if not valid(content) then return stop() end
    trim(f, content)
    local offset -- the scroll, read once a look when the bar or the grid needs it
    if valid(f.bar) then
        if f.bar:GetVisibility() == HIDDEN then -- no research: the next one is read at once
            f.research, f.peek = nil, 0
        else
            offset = box:GetScrollOffset()
            barLook(f, box, offset)
        end
    end
    if not options.parallax then return end
    local now = clock(f.tree)
    local dt = f.last and math.min(math.max(now - f.last, 0), LONGEST) or TICK / 1000
    f.last = now
    offset = offset or box:GetScrollOffset()
    if offset ~= f.offset then
        f.offset = offset
        local farthest, target = box:GetScrollOffsetOfEnd(), 0
        f.height = farthest > 0 and content:GetDesiredSize().Y - f.strip - farthest or HEIGHT
        if offset > 0 and f.height > 0 then target = DEPTH * offset / f.height end
        f.target = target
    end
    local u = f.u
    -- a tree just shown: the grid starts in its place; then it eases toward it
    if u == nil or math.abs(f.target - u) < SETTLED then u = f.target else u = u + (f.target - u) * (1 - math.exp(-dt / LAG)) end
    f.u = u
    f.drift = f.drift + SPEED * dt -- never wrapped: a wrap a pixel off would jump; it starts again with the menu
    local x, y = f.drift / f.width, u + f.drift / f.height
    local region = f.grid.Brush.UVRegion
    region.Min.X, region.Min.Y, region.Max.X, region.Max.Y = x, y, 1 + x, 1 + y
    region.bIsValid = 1 -- the loader keeps a number here, not a Lua boolean (seen in game)
    f.grid:InvalidateLayoutAndVolatility()
end

local failure
local function guard(fn)
    return function(...)
        local ok, err = pcall(fn, ...)
        if not ok and failure ~= tostring(err) then
            failure = tostring(err)
            log("ERROR research colors: " .. failure)
        end
    end
end
local tick = guard(function()
    local ok, err = pcall(look)
    if not ok then stop(); error(err, 0) end -- a broken look must not run on every tick
end)

local function follow(tree)
    local canvas = tree:GetParent()
    local grid = valid(canvas) and child(canvas, GRID)
    local first
    tree.LvBlocks:ForEach(function(_, element) if not first then first = element:get() end end)
    local box = valid(first) and first:GetParent()
    if not (grid and valid(box)) then return end
    -- strip unknown: the scroll box's slot may hold the last tree's padding. Another work in the same menu: the grid goes
    -- on drifting from where it is and eases from its last place to the new tree's scroll.
    local ok, size = pcall(function() return canvas.Slot:GetSize().X end)
    local last = followed and followed.grid == grid and followed or nil
    -- the research bar, and the menu that holds it (the outer of its widget tree, the outer of its widgets): its model
    -- names the research, its tree makes the badge
    local bar = child(canvas, BAR)
    local widgets = valid(bar) and canvas:GetOuter() or nil
    local menu = valid(widgets) and widgets:GetOuter() or nil
    if not (valid(menu) and menu:GetClass():GetFName():ToString() == MENU) then
        if valid(bar) and options.colors then
            once("Research colors: the research bar's menu not found (outer " .. (valid(menu) and menu:GetClass():GetFName():ToString()
                or valid(widgets) and widgets:GetClass():GetFName():ToString() or "none") .. "): no style, no badge")
        end
        menu = nil
    end
    followed = {tree = tree, grid = grid, box = box, offset = nil, strip = nil, target = 0, u = last and last.u,
        drift = last and last.drift or 0, last = last and last.last, width = ok and type(size) == "number" and size > 0 and size or WIDTH,
        height = last and last.height or HEIGHT, seen = false, unseen = 0,
        painted = options.colors and box:GetChildrenCount() or nil, -- the bands as the hook's paint found them
        bar = bar, menu = menu, widgets = menu and widgets, alpha = nil, research = nil, peek = 0}
    if handle == nil then
        handle = LoopInGameThreadWithDelay(TICK, tick)
        once("Research colors: following the tree's scroll")
    end
end

local after = guard(function(context)
    local tree = context:get()
    if not valid(tree) then return end
    local work = tree.ResearchType
    if options.colors then
        local n = paint(tree, ICONS[work])
        once("Research colors: work " .. tostring(work) .. ", " .. n .. " bands")
        shown = shown + 1
        local turn = shown
        later(0, guard(function() -- out of the hook: after the other mods' hooks, and the grid may wait for its icon
            if turn ~= shown or not valid(tree) then return end
            once("Research colors: work " .. tostring(work) .. ", " .. paint(tree, ICONS[work]) .. " bands after the hooks")
            local f = followed
            if f and f.tree == tree then f.painted = f.box:GetChildrenCount() end
            paintGrid(tree, work, turn, 0)
        end))
    end
    follow(tree)
end)
paintGrid = guard(paintGrid)

local hooked = false
return function(timer, chosen)
    later = timer
    if chosen then options = {colors = chosen.colors ~= false, parallax = chosen.parallax ~= false} end
    assert(type(CancelDelayedAction) == "function", "the research lab needs a UE4SS loader with CancelDelayedAction")
    RegisterLoadMapPreHook(stop) -- the tree of the world being left
    local tries = 0
    local function hook()
        -- RegisterHook looks the function up itself and throws while the tree's package is not loaded: one lookup of the
        -- /Game path (about 17 ms, JEU.md), not two. A try that fails leaves the loader a reference to the callback, hence
        -- a few tries only.
        if hooked or tries >= 6 then return hooked end
        tries = tries + 1
        hooked = pcall(RegisterHook, HOOK, after)
        return hooked
    end
    Palished.watch(PATH, later, hook)
    local parts = {}
    if options.colors then parts[#parts + 1] = "in each work's color" end
    if options.parallax then parts[#parts + 1] = "its grid drifts and follows the scroll" end
    log("Loaded: research lab " .. table.concat(parts, ", "))
end
