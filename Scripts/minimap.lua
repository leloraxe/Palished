-- HUD panel and refresh loop. Layout owns option parsing and projection. Markers owns
-- note and effigy state. Underground owns the optional floor capture and its cleanup.
-- Attach to the live WBP_PlayerUI canvas only. The class template has a canvas too.
-- The game's retainer mask clips a single layer (map, fog and icons). Panning costs
-- one position write, independent of icon count. The fog uses the game's render target.
-- WorldLocationToWidgetOffset maps +X to north and +Y to east. Keep the coordinates
-- in sync with WBP_Map_Base.PrintPosition. Hide the minimap over the full world map.
-- Move every frame or at the selected rate. Check surroundings once a second and
-- refresh collectibles on the next HUD step after a pickup. Actors are discovered
-- once when needed, then tracked through NotifyOnNewObject until world travel.
local Palished = require("palished")
local Layout = require("minimap_layout")
local valid, live, Visibility = Palished.valid, Palished.live, Palished.Visibility
local log, once = Palished.logger()

local M = {}
M.TICK, M.SLOW = 1, 1000 -- ms: the loop's least delay (a step a frame at most), and the slow looks' period
-- the clock, in ms (a test gives its own)
function M.clock() return os.clock() * 1000 end
local INGAME = "/Game/Pal/Texture/UI/InGame/"
local function texture(name) return INGAME .. name .. "." .. name end
-- the places the world map shows, and the compass's picture for each kind (DT_LocationUIData)
M.KINDS = {
    {class = "PalLocationPointFastTravel", texture = texture("T_icon_compass_FTtower")},
    {class = "PalLocationPointBaseCamp", texture = texture("T_icon_compass_camp"), big = true},
    {class = "PalLocationPointDungeonPortal", texture = texture("T_icon_compass_dungeon"), portal = true},
    {class = "PalLocationPoint_BossTower", texture = texture("T_icon_compass_tower"), big = true, tower = true},
    {class = "PalLocationPoint_Supply", texture = texture("T_icon_compass_16"), supply = true},
}
M.ARROW, M.MEMBER = texture("T_icon_map_player"), texture("T_icon_map_member")
local Collections = require("collections")
-- a Pal's portrait by its CharacterID, a prefix such as an alpha's BOSS_ left out
function M.portrait(id)
    id = id:gsub("^%u+_", "")
    local folder = id:find("^Yakushima") and "Normal/Yakushima/" or "Normal/" -- the island's Pals have their own folder
    return "/Game/Pal/Texture/PalIcon/" .. folder .. "T_" .. id .. "_icon_normal.T_" .. id .. "_icon_normal"
end
-- the mod's own pictures (Icons/)
local EFFIGY, CHECK, RING, ALPHA_RING = "minimap-effigy.png", "minimap-check.png", "minimap-pal.png", "minimap-alpha.png"
local SWEEP = "minimap-sweep.png" -- a battle line: a soft white band, tinted
-- the game's own: the compass's "cleared" check (a defeated boss's), and the strong-enemy mark
local CLEAR, STRONG = texture("T_icon_compass_ClearCheck"), texture("T_icon_enemy_strong")
local HUMAN = texture("T_character_common_human_00") -- a person's picture, for a raider who is not a Pal
-- the game's UI material that takes the colour out of a picture: its "Texture", and "Saturation", how much colour it takes
-- out (0 none, 1 all: grey; below 0 it adds some); names read in the pak, the direction seen in the sandbox (18 Dec 2026)
local SATURATION = "/Game/Pal/Material/UI/Ingame/M_UI_ColorSaturation.M_UI_ColorSaturation"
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
local ARROW, MOST = Layout.ARROW_SIZE, 48 -- an icon's side (an effigy's, a player's), the arrow's, the most icons shown
local SMALL_PLACE = 0.8 -- a dungeon's, of that (PK, 2026-12-20, on the first picture at a place's size: "slighly smaller id argue")
local PALS_MOST = 24
local BADGE, BADGE_AT = 0.5, 0.3 -- a badge's side, and its centre from the icon's, right and down on the screen, in icon sides
local SILHOUETTE = {R = 0.25, G = 0.25, B = 0.25, A = 1} -- an effigy not picked up: its shape all grey, darkened
local WHITE, CLEARED = {R = 1, G = 1, B = 1, A = 1}, {R = 0.5, G = 0.5, B = 0.5, A = 0.92} -- a cleared dungeon: grey
-- the dungeons (PK, 2026-12-20, after Nexus mod 6278 that marks them on the world map: "id like that on the minimap, the
-- dungeon that are done are grey out like the effigies, customisable so the player can disabled it or remote the already done
-- dungeons"). On 1.1 the game makes no place for a dungeon, even 8 m from its entrance (0 PalLocationPointDungeonPortal, seen
-- in the game 20 Dec 2026), so the minimap draws them from the game's own dungeons: an instance model each (141 in the
-- sandbox, the 18 sealed realms among them: a search by the base class returns those too), with where its entrance is on the
-- land and its boss's state (EPalDungeonInstanceBossState: 0 Spawned, 1 Dead)
local DUNGEON, DUNGEON_MODEL = texture("T_icon_compass_dungeon"), "PalDungeonInstanceModel"
local DUNGEON_MODELS = {DUNGEON_MODEL, "PalDungeonInstanceModelFixedDungeon"} -- both are announced when the game makes one
M.BOSS_DEAD = 1
local STALE = 30000 -- ms without a look at the dungeons, or at the lone bosses, after which they are looked for afresh
-- the bosses (PK, 2026-12-20: "field bosses and towers on the minimap, like the dungeons ... a beaten one greyed with the
-- game's check; a third word leaves the beaten ones out. Use the game's own boss and tower pictures, at the size other places
-- have"). Read in the game, 20 Dec 2026 (.local/sort-probe-20261219/probe-b1.log):
--   * the field bosses, the Pal alphas and the people with a bounty, are the world map's list (DT_BossSpawnerLoactionData: 159
--     rows, 33 of them a second copy of another, 7 on the World Tree's map). The map draws each with its boss icon
--     (WBP_Map_IconBoss): the Pal's portrait in the boss frame, a "?" while its place is not found (86 of 159 in the test
--     world), a person's bounty poster; it reads its check from the player's record (NormalBossDefeatFlag, by spawner);
--   * the towers' places (PalLocationPoint_BossTower, 8) and those of the bosses that stand alone (PalLocationPoint_
--     StandaloneBoss, 5: the World Tree's three middle bosses, its last boss and the whale) are all made with the world, 13 km
--     away too. Each holds its boss tower, which says whether this player beat its boss (IsLocalBossDefeated, the record's).
local BOSS_ICON = "/Game/Pal/Blueprint/UI/UserInterface/Map/WBP_Map_IconBoss.WBP_Map_IconBoss_C"
local WIDGETS = "/Script/UMG.Default__WidgetBlueprintLibrary"
local LONE = "PalLocationPoint_StandaloneBoss"
-- a lone boss's picture: the compass's, as the map's (WBP_Map_StandAloneBossIcon): the gate for the World Tree's last boss
-- (EPalBossType WorldTreeBoss, 13), the key for the others
local KEY_BOSS, GATE_BOSS, LAST_BOSS = texture("T_icon_compass_KeyBoss"), texture("T_icon_compass_BossGate"), 13
-- the map's boss icon, in its units: its box, and the boss frame in it, which is drawn as large as a place; a person's poster
-- fills the box, its picture about half of it (drawn at a place's size it was 16 px beside a 28 px frame, shots/b4-bounty.png)
local BOSS_BOX, BOSS_FRAME = 64, 42
local BOSSES_MOST = 16 -- the most field bosses shown
local SWEEP_HIGH, SWEEP_PERIOD = 0.07, 1600 -- a battle line's height (of the panel's side), ms to cross the panel
local BATTLE_EVERY = 250 -- ms between two looks at the fight music
local MAP_EVERY = 100 -- ms between two looks at the world map (open: the minimap hides): not each frame
local TITLE = Layout.TITLE
local CANVAS_EVERY = 3000 -- ms between two looks at the canvas's size (a window resized): not each frame
local BLOCK_EVERY = 100 -- ms between two readings of the quest and base panels' height: not each frame
local LAYOUTS = "/Script/UMG.Default__WidgetLayoutLibrary"
local settings, supply
local kept = {} -- game assets and imported pictures of this world, by path (forgotten at a map load: JEU.md)
local pushed -- current HUD, quest stack, original offset, applied shift and next size check
local P -- the panel drawn now: its widgets and what they show
local huds, maps = {}, {} -- the live HUDs and world map screens the game announced
local points, players = {}, {} -- the places and the player characters the game made, by address
local pals -- nil until the first look with tracking enabled
local dungeons = {} -- the dungeons the game made (their instance models), by address: {model, at}
local lone = {} -- the places of the bosses that stand alone, by address: {point, at, texture, beaten}
local loneHooked -- their announcement, asked for at the first look that wants them (never while the bosses are off)
local fieldBosses -- the map's field bosses, read once a world the first time they are drawn: {list, byName}
local incidents = {} -- the raids on a base the game started this world, by address (the host's game only)
local serial = 0 -- names of our widgets: never one that an earlier panel had (a name reused could replace a live widget)
local failure -- the last error, said once
local zoomBy = 0 -- presses of + and - not applied yet
-- Session zooms outlive the panel. Changing a preset resets just that view.
local range, air, deep
local groundSetting, airSetting
local Underground -- loaded only on demand
local last -- when the last step ran, ms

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
    if P and P.deep and valid(P.deep.cap) then pcall(function() P.deep.cap:K2_DestroyActor() end) end
    if P and valid(P.holder) then pcall(function() P.holder:RemoveFromParent() end) end
    P = nil
    if settings.minimap == "off" or settings.minimapPals == "off" then pals, incidents = nil, {} end
end

-- Each view keeps its own destination, even while the layer is between two zooms.
local function targetRange() return P.under and deep or P.flying and air or range end
-- The layer's size for the zoom now: the whole map, at P.scale units a cm; its icons are placed again.
local function scaleLayer()
    local side = (P.map.maxX - P.map.minX) * P.scale
    P.side = side
    P.layerSlot:SetSize({X = side, Y = side})
    P.imageSlot:SetSize({X = side, Y = side})
    P.fogSlot:SetSize({X = side, Y = side})
    for _, pool in ipairs({P.icons, P.effigies, P.notes, P.pals, P.bosses}) do for _, e in ipairs(pool) do e.cx = nil end end
    if P.deep and P.deep.at then Underground.place(P) end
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
    P.fog:SetVisibility(P.deep and P.deep.opacity == 1 and Visibility.Collapsed or Visibility.HitTestInvisible)
    once("Minimap: the fog of " .. P.mapName .. " shown")
end
-- A game picture through the game's saturation material, kept by picture and amount (0 its colours, 1 grey).
local function saturated(path, amount)
    local key = "saturated " .. path .. " " .. amount
    if valid(kept[key]) then return kept[key] end
    local m = StaticFindObject(MATERIALS):CreateDynamicMaterialInstance(P.pc, game(SATURATION), FName("None"), 0)
    m:SetTextureParameterValue(FName("Texture"), art(path))
    m:SetScalarParameterValue(FName("Saturation"), amount)
    kept[key] = m
    return m
end
-- The map the picture shows: its texture, its fog. P.map is nil where the game knows no map.
local function setMap(name)
    local map = M.MAPS[name]
    P.mapName, P.map = name, map
    if not map then return end
    local amount = P.layout.saturation
    local through = amount and pcall(function() -- the picture grey or vivid, as chosen; else in its colours (said once)
        P.image:SetBrushFromMaterial(saturated(map.texture, amount))
    end)
    if amount and not through then once("Minimap: the game has no grey picture material; the map in its colours") end
    if not through then P.image:SetBrushFromTexture(game(map.texture), false) end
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

-- The HUD canvas's size, in canvas units: the viewport over its scale. Read outside any Blueprint hook, on its own, with a
-- failure or a size under M.CANVAS_MIN meaning "unknown" (nil: the panel is then not limited, said once).
local function readCanvas(hud)
    local ok, size = pcall(function()
        local lib = StaticFindObject(LAYOUTS)
        local view, scale = lib:GetViewportSize(hud), lib:GetViewportScale(hud)
        return {X = view.X / scale, Y = view.Y / scale}
    end)
    if ok and M.known(size) then return size end
    once("Minimap: the HUD canvas's size is not known, so the panel is not kept on screen")
end
-- Where the panel is drawn for a canvas size.
local function drawnAt(l, canvas, factor)
    factor = factor or 1
    return M.fit(l.place, l.size * factor, l.sideways, l.vertical, l.above * factor, canvas)
end
-- Grow inward from the chosen anchor. Keep the same layer, mask and world range.
local function resize(held)
    local l, canvas = P.layout, P.canvas
    local factor = held and 1.75 or 1
    if held and M.known(canvas) then
        factor = math.max(1, math.min(factor, canvas.X / l.size, canvas.Y / (l.size + l.above)))
    end
    if factor ~= (P.factor or 1) then
        P.holder:SetRenderTransformPivot(l.place.align)
        P.holder:SetRenderScale({X = factor, Y = factor})
        P.factor = factor
    end
    P.held = held
    local pos = drawnAt(l, canvas, factor)
    if pos.X ~= P.drawn.X or pos.Y ~= P.drawn.Y then P.drawn = pos; P.holderSlot:SetPosition(pos) end
end
local function hold(now)
    if not P.layout.hold or now < (P.nextKey or 0) then return end
    P.nextKey = now + 32
    local ok, held = pcall(function() return P.pc:IsInputKeyDown({KeyName = FName(P.layout.hold)}) end)
    if not ok then
        once("Minimap: hold to enlarge unavailable (" .. tostring(held) .. ")")
        P.layout.hold, held = nil, false
    end
    if held ~= P.held then resize(held) end
end
-- Only a mounted Pal in MOVE_Flying counts. Keep the two manual zooms independent.
local function inFlight()
    -- The controller possesses the mount during a ride. GetRidePal needs the rider.
    local utility = StaticFindObject(UTILITY)
    local rider = utility:GetPlayerCharacter(P.pc)
    if not valid(rider) then return false end
    local mount = utility:GetRidePal(rider)
    if not valid(mount) then return false end
    local movement = mount.CharacterMovement
    return valid(movement) and movement.MovementMode == 5
end
local function flight(now)
    if air and now >= (P.nextRide or 0) then
        P.nextRide = now + 150
        local ok, flying = pcall(inFlight)
        if not ok then
            once("Minimap: flight zoom unavailable (" .. tostring(flying) .. ")")
            P.nextRide, flying = math.huge, false
        end
        P.flying = flying
    end
end

-- Retarget from the last displayed frame. A cave can interrupt a takeoff,
-- and a second key press can arrive before the first zoom has finished.
local function zoom(now)
    local manual = zoomBy ~= 0
    if not manual and not P.zoom and not air and not P.layout.deep then return false end
    while zoomBy ~= 0 do
        local dir = zoomBy > 0 and 1 or -1
        if P.under then deep = M.zoom(deep, dir, M.DEEP_STEPS)
        elseif P.flying then air = M.zoom(air, dir)
        else range = M.zoom(range, dir) end
        zoomBy = zoomBy - dir
    end
    local target, mix = targetRange(), P.under and 1 or 0
    local z = P.zoom
    local changed = target ~= (z and z.to or P.visibleRange) or mix ~= (z and z.mix or P.floorMix)
    if changed then
        local crossing = mix ~= P.floorMix
        local duration = 400 -- flight
        if crossing then duration = 500
        elseif manual then duration = P.under and 200 or 0 end
        z = {from=P.visibleRange, to=target, start=now, duration=duration, fade=P.floorMix, mix=mix}
        P.zoom = z
    elseif not z then return false end

    local t = z.duration == 0 and 1 or math.min(1, (now - z.start) / z.duration)
    local r = target
    if t < 1 then
        t = t * t * (3 - 2 * t)
        if t == 0 then r = z.from
        elseif z.fade > 0 or mix > 0 then
            -- Ease magnification, so the last metres of a 150 m to 30 m zoom don't rush past.
            r = 1 / ((1 - t) / z.from + t / target)
        else
            r = z.from + (target - z.from) * t
        end
    else P.zoom = nil end
    if r ~= P.visibleRange then
        P.visibleRange, P.scale = r, P.size / (2 * r)
        scaleLayer()
    end
    if z.fade ~= mix then
        P.floorMix = z.fade + (mix - z.fade) * t
        Underground.blend(P, deep)
    end
    return changed or t == 1
end

-- Keep the bottom-anchored worker card outside both transforms. Each target
-- keeps its own native values so a resize or a settings change cannot compound.
local function part(widget, parent)
    local t, pivot = widget.RenderTransform, widget.RenderTransformPivot
    return {widget = widget, parent = parent, x = t.Translation.X, y = t.Translation.Y,
        sx = t.Scale.X, sy = t.Scale.Y, px = pivot.X, py = pivot.Y, dx = 0, dy = 0, scale = 1}
end
local function findPanels(hud)
    local _, root = canvasOf(hud)
    for i = 0, root:GetChildrenCount() - 1 do
        local c = root:GetChildAt(i)
        if valid(c) and c:GetClass():GetFName():ToString() == M.QUEST then
            local main = c.WidgetTree.RootWidget
            local stack = Palished.child(main, "VerticalBox")
            if valid(stack) and stack:IsA(UMG .. "VerticalBox") then
                local quest = Palished.child(stack, "Overlay_QuestInfo")
                if valid(quest) then
                    return {hud = hud, stack = part(stack, main), quest = part(quest, stack)}
                end
            end
        end
    end
end

local function attached(t)
    return valid(t.widget) and Palished.same(t.parent, t.widget:GetParent())
end
local function placePart(t, dx, dy, scale)
    local w = t.widget
    if scale ~= t.scale then
        if scale == 1 then w:SetRenderTransformPivot({X = t.px, Y = t.py})
        elseif t.scale == 1 then w:SetRenderTransformPivot({X = 1, Y = 0}) end
        w:SetRenderScale({X = t.sx * scale, Y = t.sy * scale})
        t.scale = scale
    end
    if dx ~= t.dx or dy ~= t.dy then
        w:SetRenderTranslation({X = t.x + dx, Y = t.y + dy})
        t.dx, t.dy = dx, dy
    end
end
-- Keep only the native containers. A card may replace its rows in place.
local function baseParts(stack)
    local child = Palished.child
    local panel = child(stack, "WBP_IngameMenu_Task_Simple")
    if not valid(panel) then return end
    local tree = panel.WidgetTree
    if not valid(tree) or not valid(tree.RootWidget) then return end
    local outer = child(tree.RootWidget, "VerticalBox_0")
    local info = outer and child(outer, "CanvasPanel_BaseInfo")
    local all = info and child(info, "VerticalBox_All")
    local header = all and child(all, "CampName")
    local work = all and child(all, "VerticalBox_SimpleInfoToggle_01")
    local blur = info and child(info, "BackgroundBlur_54")
    local line = child(stack, "HorizontalBox_Border_Top")
    if not (header and work and blur and line) then return end
    return {panel = panel, header = part(header, all), line = part(line, stack), blur = part(blur, info),
        work = work}
end

-- A replacement card can opt in by naming one collapsed VerticalBox
-- OPK_BaseSplit_v1_<hex>. Only a direct child on this live card counts.
-- The provider owns every row. We only offset the native CampName and line.
local function canSplit(work)
    local order, workers, marker
    for i = 0, work:GetChildrenCount() - 1 do
        local w = work:GetChildAt(i)
        if not valid(w) then return false end
        local name = w:GetFName():ToString()
        if name == "CanvasPanel_Order" then order = w
        elseif name == "CanvasPanel_WorkerInfo" then workers = w
        elseif name:match("^OPK_BaseSplit_") then
            if marker or not name:match("^OPK_BaseSplit_v1_%x+$") then return false end
            marker = w
        end
    end
    if marker then
        return not order and not workers and marker:IsA(UMG .. "VerticalBox")
            and marker:GetVisibility() == Visibility.Collapsed and Palished.same(marker:GetParent(), work)
    end
    return order and workers and order:IsVisible() and workers:IsVisible()
        and Palished.same(order:GetParent(), work) and Palished.same(workers:GetParent(), work)
end

local function placeBase(b, dx, dy)
    local r = b.base
    if not r or not dy and not r.split then return end
    r.split = dy ~= nil
    local factor = dy and 1 - b.header / r.cardHeight or 1
    local blur = r.blur
    if attached(blur) and blur.scale ~= factor then
        -- Anchor the shared blur at the bottom so the vacated header
        -- doesn't leave a translucent strip in front of the quest.
        if factor == 1 then blur.widget:SetRenderTransformPivot({X=blur.px, Y=blur.py})
        elseif blur.scale == 1 then blur.widget:SetRenderTransformPivot({X=1, Y=1}) end
        blur.widget:SetRenderScale({X=blur.sx, Y=blur.sy * factor})
        blur.scale = factor
    end
    if attached(r.header) then placePart(r.header, dx or 0, dy or 0, 1) end
    if attached(r.line) then placePart(r.line, dx or 0, dy or 0, 1) end
end

local function measureBase(b)
    if not b.base then b.base = baseParts(b.stack.widget) end
    local r = b.base
    if not r then return end
    if not valid(r.panel) or not Palished.same(b.stack.widget, r.panel:GetParent()) or
            not attached(r.header) or not attached(r.line) or not attached(r.blur) or
            not valid(r.work) or not Palished.same(r.work:GetParent(), r.header.parent) then
        placeBase(b)
        b.base = nil
        return
    end
    if not r.panel:IsVisible() or not r.work:IsVisible() or not r.header.widget:IsVisible()
            or not canSplit(r.work) or r.work:GetDesiredSize().Y <= 0 then return end
    -- The card can include missions between the header and the work rows.
    local h, total = r.header.widget:GetDesiredSize().Y, r.header.parent:GetDesiredSize().Y
    if h > 0 and total > h then r.cardHeight = total; return h end
end

local function resetParts(b)
    placeBase(b)
    if not attached(b.stack) then return end
    placePart(b.stack, 0, 0, 1)
    if attached(b.quest) then placePart(b.quest, 0, 0, 1) end
end
local function restorePanels()
    local b = pushed
    pushed = nil
    if b and b.stack then
        local ok, err = pcall(resetParts, b)
        if not ok then once("Minimap: could not put the quest and base panels back (" .. tostring(err) .. ")") end
    end
end

local function measurePanels(b)
    local desired = b.stack.widget:GetDesiredSize()
    local q = b.quest.widget
    local quest = q:IsVisible() and q:GetDesiredSize().Y or 0
    if desired.Y > 0 and desired.X > 0 and quest >= 0 and quest <= desired.Y then
        b.wide, b.high, b.qh = desired.X, desired.Y, quest
        b.header = nil
        if desired.Y > quest + 12 then b.header = measureBase(b) end
    end
end

-- The editor gets dimensions, never HUD objects. When the automatic
-- split is active, reuse its last measurement even if Settings hides the HUD.
local function panelMetrics()
    if not P or not live(P.hud) then return end
    local b = pushed
    if not b or b.hud ~= P.hud or not b.stack or not attached(b.stack) or not attached(b.quest) then
        b = findPanels(P.hud)
    end
    if not b then return end
    if not b.high then measurePanels(b) end
    return b.wide, b.high, b.qh, b.header
end

local function positionPanels(b)
    pcall(measurePanels, b) -- retain the last dimensions during a rebuild
    local x, y, qx, qy, scale, baseY = M.panelTransforms(b.drawn, b.size, b.canvas, b.high, b.wide, b.qh, b.custom, b.header)
    placeBase(b, baseY and -x, baseY)
    placePart(b.stack, x, y, scale)
    placePart(b.quest, qx, qy, 1 / scale)
end

-- The list grows in steps. Recheck its size at most every 100 ms while
-- stationary, and immediately when the minimap moves or changes size.
local function settle(now)
    local l = P.layout
    if not l.stack and (not l.panels or l.place ~= M.PLACES.topright or not M.inColumn(P.drawn, P.canvas)) then
        return restorePanels()
    end
    local size = P.size * (P.factor or 1)
    if pushed and pushed.hud ~= P.hud then restorePanels() end
    local b = pushed
    if b and now < b.nextCheck and (not b.stack or b.drawn == P.drawn and b.size == size and b.canvas == P.canvas) then return end
    if not b or not b.stack or not attached(b.stack) or not attached(b.quest) then
        restorePanels()
        local ok, found = pcall(findPanels, P.hud)
        if not ok or not found then
            pushed = {hud = P.hud, nextCheck = now + CANVAS_EVERY}
            once("Minimap: the game's quest and base panels were not found, left where they are")
            return
        end
        b, pushed = found, found
    end
    b.custom = l.stack
    b.drawn, b.size, b.canvas, b.nextCheck = P.drawn, size, P.canvas, now + BLOCK_EVERY
    local moved, err = pcall(positionPanels, b)
    if not moved then once("Minimap: could not move the quest and base panels (" .. tostring(err) .. ")") end
end

-- The panel on a HUD: holder (place, opacity) > box (the mask) > clip > world (turns) > layer (moves) > picture, fog, icons;
-- the arrow in the clip; the frame, the N and the coordinates over the box, the region above it, in the holder.
local function build(hud, wasFlying)
    drop()
    local l = M.layout(settings)
    if not l then return end
    local started = os.clock()
    local tree, root = canvasOf(hud)
    local utility = StaticFindObject(UTILITY)
    local pc = utility:GetLocalPlayerController(hud)
    assert(valid(pc), "no player controller")
    if groundSetting ~= l.range then groundSetting, range = l.range, l.range end
    if airSetting ~= l.fly then airSetting, air = l.fly, l.fly end
    local flying = wasFlying == true and air ~= nil
    local S = l.size
    local p = {hud = hud, pc = pc, layout = l, size = S, icons = {}, effigies = {}, notes = {}, pals = {}, bosses = {}, mates = {},
        scale = S / (2 * (flying and air or range)), flying = flying, visibleRange = flying and air or range, floorMix = 0,
        data = utility:GetLocalWorldMapData(pc)}
    assert(valid(p.data), "no world map data")
    local ok, err = pcall(function()
        p.holder = make(tree, "CanvasPanel", "Holder")
        local hs = root:AddChildToCanvas(p.holder)
        hs:SetAnchors({Minimum = l.place.anchor, Maximum = l.place.anchor})
        hs:SetAlignment(l.place.align)
        p.holderSlot, p.canvas, p.canvasAt = hs, readCanvas(hud), M.clock()
        p.drawn = drawnAt(l, p.canvas)
        hs:SetPosition(p.drawn)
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
        p.image:SetColorAndOpacity(l.tint)
        p.fog = make(tree, "Image", "Fog")
        p.fogSlot = put(p.layer, p.fog, 0, 0, 1, 1, 1)
        p.arrow = make(tree, "Image", "Arrow")
        put(p.clip, p.arrow, (S - ARROW) / 2, (S - ARROW) / 2, ARROW, ARROW, 10)
        p.arrow:SetBrushFromTexture(game(M.ARROW), false)
        p.arrow:SetRenderTransformPivot({X = 0.5, Y = 0.5})
        local frame = make(tree, "Image", "Frame")
        put(p.holder, frame, 0, 0, S, S, 2)
        frame:SetBrushFromTexture(picture(pc, l.round and "minimap-round-frame.png" or "minimap-square-frame.png"), false)
        frame:SetColorAndOpacity(l.frame)
        if l.battle then -- two lines that sweep the panel while the fight music plays, under the arrow; without their
            -- picture, none (said once)
            local ok, line = pcall(picture, pc, SWEEP)
            if ok then
                local h = math.max(6, math.floor(S * SWEEP_HIGH + 0.5))
                p.sweeps, p.sweepHigh = {}, h
                for i = 1, 2 do
                    local w = make(tree, "Image", "Battle")
                    local slot = put(p.clip, w, 0, -h, S, h, 8)
                    w:SetBrushFromTexture(line, false)
                    w:SetColorAndOpacity(l.battleColor)
                    w:SetVisibility(Visibility.Collapsed)
                    p.sweeps[i] = {img = w, slot = slot}
                end
            else once("Minimap: no battle lines (" .. tostring(line) .. ")") end
        end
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
            t:SetColorAndOpacity({SpecifiedColor = l.frame, ColorUseRule = 0})
            return t
        end
        local least = Palished.minFontSize(hud) -- the game's own smallest-text option
        p.makeText = text
        p.north = text("North", 12, "Bold")
        p.north:SetText(FText("N"))
        p.northSlot = put(p.holder, p.north, S / 2 - 10, -4, 20, 20, 3)
        -- The square frame scales with the panel. Centre the visible glyph
        -- (7 units below the slot centre in the HUD font) on its inner rim.
        local border = l.turn and not l.round and S * 0.02 or 0
        p.northRadius = S / 2 - 10 - border
        if border > 0 then p.north:SetRenderTranslation({X = 0, Y = -7}) end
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
            p.coordsLift = border > 0 and border + 7 or 0
            put(p.holder, p.coords, 0, S - 38 - p.coordsLift, S, 18, 3)
        end
    end)
    if not ok then
        if valid(p.holder) then pcall(function() p.holder:RemoveFromParent() end) end
        error(err, 0)
    end
    P = p
    log(string.format("Minimap: drawn on the HUD (%s) in %.0f ms", M.describe(l, P.visibleRange), (os.clock() - started) * 1000))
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
-- A supply point's picture when the supply pictures are on: the crate's or the meteorite's, by what fell there; nil keeps
-- the game's (nothing known there yet, or the picture missing).
local function supplyPicture(at)
    local kind = supply and supply.kindAt(at)
    local file = kind and supply.files[kind]
    if file and pcall(art, file) then return file end
end
-- Where a dungeon's entrance is on the land, read once it is known.
local function entrance(d)
    if not d.at then
        pcall(function()
            local w = d.model.RepFieldWarpPointLocation
            if w.X == 0 and w.Y == 0 then w = d.model.FieldWarpPointTransform.Translation end
            if w.X ~= 0 or w.Y ~= 0 then d.at = {X = w.X, Y = w.Y} end
        end)
    end
    return d.at
end
-- The dungeons near enough, added to the icons found: one whose boss is beaten is marked cleared, or left out where only
-- the open ones are wanted. Each one is checked at every look, as the places are: an address the game gave to another
-- object can pass as valid (JEU.md), so a handle is not kept unseen. For the same reason the dungeons are looked for
-- afresh when a panel first draws them and after STALE without a look (the big map open, a stay in a dungeon,
-- the setting off); an object whose state is not a number is no dungeon and is forgotten.
local function dungeonsNear(add, found, mode, now)
    local side = math.floor(P.layout.placeIcon * SMALL_PLACE + 0.5)
    if not P.dungeonsAt or now - P.dungeonsAt > STALE then
        dungeons = {}
        for _, o in ipairs(FindAllOf(DUNGEON_MODEL) or {}) do if live(o) then dungeons[o:GetAddress()] = {model = o} end end
    end
    P.dungeonsAt = now
    for address, d in pairs(dungeons) do
        if not valid(d.model) then dungeons[address] = nil
        else
            local w = d.at or entrance(d) -- no entrance yet: asked again
            local f = w and add(address, w.X, w.Y, DUNGEON, side)
            if f then
                local ok, state = pcall(function() return d.model.BossState end)
                if not ok or type(state) ~= "number" then
                    found[#found] = nil
                    dungeons[address] = nil
                elseif state == M.BOSS_DEAD then
                    if mode == "open" then found[#found] = nil else f.state = "cleared" end
                end
            end
        end
    end
end
-- Whether this player beat the boss of a tower's place (or a lone boss's): true or false as the game says, nil when it
-- cannot be asked; and the boss's type.
local function towerBeaten(point)
    local ok, done, kind = pcall(function()
        local t = point.BossTower
        return t:IsLocalBossDefeated(), t.BossType
    end)
    if ok and type(done) == "boolean" then return done, kind end
end
-- The icon just found, f, is a boss this player beat: cleared, or taken out where only the others are wanted.
local function beaten(f, found, bosses)
    if bosses == "unbeaten" then found[#found] = nil else f.state = "cleared" end
end
-- The lone bosses near enough (the World Tree's and the whale), added to the icons found, as the dungeons are: each place is
-- checked at every look, looked for afresh when a panel first draws them and after STALE without a look. One whose boss
-- does not answer is drawn plain and asked again, as a tower is, while it is a lone boss's place; another object at its
-- address is forgotten. Its picture is read once, and a boss once beaten is not asked again.
local function loneNear(add, found, bosses, now)
    if not loneHooked then
        loneHooked = true
        NotifyOnNewObject("/Script/Pal." .. LONE, function(o) if live(o) then lone[o:GetAddress()] = {point = o} end end)
    end
    if not P.loneAt or now - P.loneAt > STALE then
        lone = {}
        for _, o in ipairs(FindAllOf(LONE) or {}) do if live(o) then lone[o:GetAddress()] = {point = o} end end
    end
    P.loneAt = now
    for address, b in pairs(lone) do
        if not valid(b.point) then lone[address] = nil
        else
            local w = where(b)
            local f = w and add(address, w.X, w.Y, b.texture or KEY_BOSS)
            if f then
                local done, kind = b.beaten, nil
                if not done then done, kind = towerBeaten(b.point) end
                if done == nil then
                    if not pcall(function() assert(b.point:IsA("/Script/Pal." .. LONE)) end) then
                        found[#found] = nil
                        lone[address] = nil
                    end
                else
                    b.texture = b.texture or (kind == LAST_BOSS and GATE_BOSS or KEY_BOSS)
                    f.texture = b.texture
                    if done then b.beaten = true; beaten(f, found, bosses) end
                end
            end
        end
    end
end
-- A marker can disappear while the game updates the list. Skip only the bad
-- entry and try it again on the next slow look. No marker reads in Off mode.
local function customMarkers(at, reach, found)
    local mode = P.layout.markers
    if mode == "off" then return end
    local function read(value)
        local v = value:get()
        local w = v.IconLocation
        local x, y = w.X, w.Y
        local d = (x - at.X)^2 + (y - at.Y)^2
        local edge = mode == "edge"
        if edge then
            if P.data:GetMapNameByWorldLocation(w):ToString() ~= P.mapName then return end
        elseif d > reach * reach then return end
        found[#found + 1] = {key = "marker " .. x .. " " .. y, x = x, y = y, size = P.layout.placeIcon,
            texture = M.markerTexture(v.IconType), pin = edge, d = d}
    end
    local ok, err = pcall(function()
        local manager = StaticFindObject(UTILITY):GetLocationManager(P.pc)
        if not valid(manager) then return end
        manager.CustomMarkers:ForEach(function(_, value)
            local good, why = pcall(read, value)
            if not good then once("Minimap: skipped a custom marker (" .. tostring(why) .. ")") end
        end)
    end)
    if not ok then once("Minimap: custom markers unavailable (" .. tostring(err) .. ")") end
end
-- The icons near enough to show: {key, x, y, texture, size, state}, nearest first, MOST at most.
local function gather(at, reach, now)
    local found = {}
    local side = P.layout.placeIcon
    local function add(key, x, y, tex, size)
        local dx, dy = x - at.X, y - at.Y
        local d = dx * dx + dy * dy
        if d > reach * reach then return end
        local f = {key = key, x = x, y = y, texture = tex, d = d, size = size or side}
        found[#found + 1] = f
        return f
    end
    local mode, bosses = P.layout.dungeons, P.layout.bosses
    for address, e in pairs(points) do
        if not valid(e.point) then points[address] = nil
        else
            local w = where(e)
            -- a dungeon's place, if the game makes one: left to the dungeons drawn below, not to show it twice
            if w and not (mode and e.portal) then
                local f = add(address, w.X, w.Y, e.texture, e.big and P.layout.bigPlace or nil)
                if f and e.supply then f.texture = supplyPicture(w) or e.texture end
                -- a tower whose boss this player beat, when the bosses are drawn (one that cannot be asked: as before); a
                -- boss beaten stays beaten: not asked again
                if f and bosses and e.tower and (e.beaten or towerBeaten(e.point)) then e.beaten = true; beaten(f, found, bosses) end
            end
        end
    end
    if mode then dungeonsNear(add, found, mode, now) end
    if bosses then loneNear(add, found, bosses, now) end
    -- Reserve up to four of the existing place slots for the nearest distant
    -- edge pins. A full set of ordinary places must not evict the player's route.
    local pins, reserved = {}, 0
    customMarkers(at, reach, pins)
    if #pins > 0 then
        table.sort(pins, function(a, b) return a.d < b.d end)
        for _, f in ipairs(pins) do
            if not pcall(game, f.texture) then once("Minimap: missing custom marker picture " .. f.texture)
            elseif f.d <= reach * reach then found[#found + 1] = f
            else
                reserved = reserved + 1
                pins[reserved] = f
                if reserved == 4 then break end
            end
        end
    end
    table.sort(found, function(a, b) return a.d < b.d end)
    while #found > MOST - reserved do found[#found] = nil end
    for i = 1, reserved do found[#found + 1] = pins[i] end
    return found
end
-- An icon of the layer, made the first time: its picture at its side (ICON unless said), shown.
local function icon(e, tex, size, z)
    size = size or Layout.ICON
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
    if e.px then e.px, P.labelsDirty = nil, true end
    if e.labelOn then e.label:SetVisibility(Visibility.Collapsed); e.labelOn = false end
    e.count = nil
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
            if f and (f.pawn or e.x == f.x and e.y == f.y) and e.texture == f.texture and e.state == f.state and e.count == f.count then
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
            e.pin, e.count = f.pin, f.count
            e.key, e.x, e.y, e.cx, e.state, e.pawn = f.key, f.x, f.y, nil, f.state, f.pawn
        end
    end
end
-- The game's own pictures for a badge, asked once a world: the compass's "cleared" check (ours when the game has none),
-- the strong-enemy mark (none when the game has none).
local function clearMark()
    if kept.clear == nil then kept.clear = pcall(game, CLEAR) and CLEAR or CHECK end
    return kept.clear
end
local function alphaMark()
    if kept.strong == nil then
        kept.strong = pcall(game, STRONG) and STRONG or false
        if not kept.strong then once("Minimap: the game has no strong-enemy mark; alphas keep their red ring alone") end
    end
    return kept.strong or nil
end
-- An effigy (PK, 2026-12-18): not picked up, the effigy's shape alone, all grey and dark, the same for every kind ("a more
-- custom icon" than a "?"; then "shape alone", "no colors", not on a medallion); picked up, its kind's picture a little
-- grey with the game's check ("use the one from the game when a boss is completed").
local function dressEffigy(e, f)
    local note = f.texture == Collections.noteIcon
    local amount = f.state and not note and P.layout.pickedGrey or f.secret and 1 or nil
    local grey = amount and pcall(function() e.img:SetBrushFromMaterial(saturated(f.texture, amount)) end)
    if e.grey and not grey then e.img:SetBrushFromTexture(art(f.texture), false) end -- this image showed a grey one
    e.grey = grey
    local tint
    if note then tint = f.state and P.layout.noteTint or Layout.NOTE_BLUE
    else tint = f.state and P.layout.pickedTint or f.secret and SILHOUETTE or WHITE end
    e.img:SetColorAndOpacity(tint)
    extra(e, "badge", f.state and clearMark() or nil, math.floor(e.size * BADGE + 0.5), 6, f.state)
end
-- A place, where the dungeons are drawn: a cleared one greyed with the game's check, as a picked effigy; any other in its
-- colours (the image may have shown a cleared one before). The dungeon's picture is white, so taking its colour out shows
-- nothing: it is dimmed to a plain grey instead (seen in the game, 20 Dec 2026).
local function dressPlace(e, f)
    local done = f.state == "cleared"
    if done or e.dim then e.img:SetColorAndOpacity(done and CLEARED or WHITE); e.dim = done end
    if done or e.badgeOn then extra(e, "badge", done and clearMark() or nil, math.floor(e.size * BADGE + 0.5), 6, done) end
end
-- A Pal: its ring, red for an alpha, which has the game's strong-enemy mark at its bottom right (PK, 2026-12-18: "add the
-- boss icon on their bottom right").
local function dressPal(e, f)
    if f.count then
        if not e.label then
            e.label = P.makeText("Count", 10, "Bold")
            e.labelSlot = put(P.clip, e.label, 0, 0, 46, 18, 6)
            e.label:SetVisibility(Visibility.Collapsed)
        end
        e.label:SetText(FText(f.count))
        e.label:SetColorAndOpacity({SpecifiedColor = Layout.color(f.complete and "green" or "white", "white"), ColorUseRule = 0})
    end
    extra(e, "ring", f.state and ALPHA_RING or RING, f.size + P.layout.ring, 2, true)
    local mark = f.state and f.state:find("alpha") and alphaMark() or nil
    extra(e, "badge", mark, math.floor(f.size * 0.55 + 0.5), 4, mark ~= nil)
end
-- The native table and randomizer are shared; these deduplicated rows and their
-- defeat state belong only to this minimap.
local Bosses = require("bosses")
local function bossList()
    if not fieldBosses then
        fieldBosses = Bosses.view(true)
        log("Minimap: " .. #fieldBosses.list .. " field bosses read from the map's list")
    end
    Bosses.maps(fieldBosses, P.data)
    return fieldBosses
end
local function remap(b)
    return Bosses.remap(b.name, P.pc, StaticFindObject(UTILITY), fieldBosses.byName, function(err)
        once("Minimap: the randomizer cannot be read, the usual bosses are shown (" .. err .. ")")
    end)
end
-- The field bosses near, on the map the player is on: {key, x, y, d, boss}, nearest first, BOSSES_MOST at most; where only
-- the others are wanted, without those known beaten (they would take the place of farther ones).
local function bossesNear(at, reach, unbeaten)
    local found = {}
    for _, b in ipairs(bossList().list) do
        if b.map == P.mapName and not (unbeaten and b.done) then
            local dx, dy = b.at.X - at.X, b.at.Y - at.Y
            local d = dx * dx + dy * dy
            if d <= reach * reach then found[#found + 1] = {key = b.key, x = b.at.X, y = b.at.Y, d = d, boss = b} end
        end
    end
    table.sort(found, function(a, b) return a.d < b.d end)
    while #found > BOSSES_MOST do found[#found] = nil end
    return found
end
-- A field boss's icon: the map's own boss icon, made the first time, set to the boss (again when it showed another). Its
-- frame is drawn as large as a place; a person's poster keeps the size the map gives it beside the frame.
local function setBoss(e, b)
    if not e.img then
        local w = StaticFindObject(WIDGETS):Create(P.hud, game(BOSS_ICON), P.pc)
        assert(valid(w), "Could not make a boss icon")
        e.img, e.box, e.shown = w, BOSS_BOX, true
        e.slot = put(P.layer, w, 0, 0, BOSS_BOX, BOSS_BOX, 5)
        w:SetRenderTransformPivot({X = 0.5, Y = 0.5})
        w:SetVisibility(Visibility.HitTestInvisible)
        if P.turn and P.turn ~= 0 then w:SetRenderTransformAngle(P.turn) end
    end
    local w, r = e.img, remap(b) or {}
    w:SetBoss(FName(r.character or b.character), b.level, FName(r.spawner or b.name), FName(b.character), FName(b.name), b.at,
        FName(b.map))
    e.done, e.row = nil, b -- its state not asked yet
    local side = P.layout.placeIcon
    local scale = side / BOSS_FRAME
    if e.scale ~= scale then w:SetRenderScale({X = scale, Y = scale}); e.scale = scale end
    e.size, e.cx = side, nil
end
-- A field boss at a look: its state, when asked of its icon (the game's: found or "?", beaten from the player's record;
-- once beaten, not asked again); one this player beat greyed with the game's check, as a cleared dungeon (its own check
-- taken out: it would be greyed too), or hidden where only the others are wanted.
local function dressBoss(e, bosses, ask)
    local w = e.img
    if e.done == nil or ask and not e.done then
        w:UpdateBossIconState()
        e.done = w["Is Defeated"] == true
        if e.done then w.Image_ClearMark:SetVisibility(Visibility.Collapsed); e.row.done = true end
    end
    local done = e.done
    local on = not (done and bosses == "unbeaten")
    if e.shown ~= on then w:SetVisibility(on and Visibility.HitTestInvisible or Visibility.Collapsed); e.shown = on end
    local grey = done and on
    if (e.dim or false) ~= grey then w:SetColorAndOpacity(grey and CLEARED or WHITE); e.dim = grey end
    extra(e, "badge", clearMark(), math.floor(e.size * BADGE + 0.5), 6, grey)
end
-- The field bosses near, in their pool: an icon keeps its boss while it stays near; the others take free icons. A look asks
-- the state of a new one, of the nearest (the one fought) and of one more in turn among the others not known beaten: one
-- beaten farther off greys within as many looks as there are such bosses near.
local function showBosses(found, bosses)
    local want, free = {}, {}
    for _, f in ipairs(found) do want[f.key] = f end
    for _, e in ipairs(P.bosses) do
        local f = e.key and want[e.key]
        if f then f.e = e else hide(e); free[#free + 1] = e end
    end
    for _, f in ipairs(found) do
        local e = f.e
        if not e then
            e = table.remove(free)
            if not e then e = {}; P.bosses[#P.bosses + 1] = e end
            setBoss(e, f.boss)
            e.key, e.x, e.y, f.e = f.key, f.x, f.y, e
        end
    end
    local open = {}
    for i, f in ipairs(found) do if i > 1 and f.e.done == false then open[#open + 1] = f end end -- a new one is asked anyway
    P.bossTurn = #open > 0 and (P.bossTurn or 0) % #open + 1 or nil
    for i, f in ipairs(found) do dressBoss(f.e, bosses, i == 1 or f == open[P.bossTurn]) end
end
local function relicPicture(kind, secret)
    local relic = Collections.relics[secret and 1 or (kind or 0) + 1] or Collections.relics[1]
    local path = relic.texture
    if kept[path] ~= false and pcall(game, path) then return path, secret end
    kept[path] = false
    once(secret and "Minimap: the game has no effigy picture; a ? for hidden effigies"
        or "Minimap: no picture for the effigies of kind " .. tostring(kind) .. "; a ? for them")
    return EFFIGY
end
local markers = require("minimap_markers")(relicPicture, once)

-- The raiders and the player's foes, by address (PK, 2026-12-18: "during a raid ... the raiders, the goons ... didn't
-- have an icon"): the people of each raid on a base and their Pals (the raid's incident keeps their AI controllers: the
-- host's game only), and whoever fights the player (the player's battle list, which the fight music follows).
local function foesNow(me)
    local now = {}
    local function add(pawn) if live(pawn) then now[pawn:GetAddress()] = pawn end end
    for address, raid in pairs(incidents) do
        if not valid(raid) then incidents[address] = nil
        else
            pcall(function()
                for _, list in ipairs({raid.MemberController, raid.OtomoController}) do
                    list:ForEach(function(_, c) local ai = c:get(); if valid(ai) then add(ai.Pawn) end end)
                end
            end)
        end
    end
    pcall(function()
        local s = me.PlayerBattleSituation
        if not valid(s) then return end
        s.BattleEnemyList:ForEach(function(_, v)
            local actor = v:get().WeakActor
            if actor and actor.Get then actor = actor:Get() end
            add(actor)
        end)
    end)
    return now
end
-- Palworld 1.0 lowered the target from 12 to 5. Older records can still exceed the live target.
-- A failed read leaves the portraits alone. Zero is meaningful only after a successful read.
local function captures(utility)
    if P.nextCounts and P.now < P.nextCounts then return P.counts end
    P.nextCounts = P.now + 2000
    local counts = {}
    local ok, err = pcall(function()
        local target = utility:GetGameSetting(P.pc).CaptureExpBonusMaxCount
        assert(type(target) == "number" and target > 0, "no capture bonus target")
        P.target = target
        utility:GetLocalRecordData(P.pc).PalCaptureBonusCount.Items:ForEach(function(_, entry)
            local item = entry:get()
            counts[item.Key:ToString()] = item.Value
        end)
    end)
    if not ok then once("Minimap: capture progress unavailable (" .. tostring(err) .. ")") end
    P.counts = ok and counts or nil
    return P.counts
end
-- The wild Pals near, and the raiders and other foes (not wild: a party or a base Pal is neither): a Pal with its
-- portrait, a person with the game's picture of one, on a red ring; an alpha larger, ringed red, with the strong-enemy
-- mark. A wild Pal that fights the player keeps its look.
local function palsNear(at, reach)
    if not pals then
        pals = {}
        for _, o in ipairs(FindAllOf("PalMonsterCharacter") or {}) do
            if live(o) then pals[o:GetAddress()] = {pawn = o} end
        end
    end
    local utility = StaticFindObject(UTILITY)
    local found = {}
    local counts = P.layout.counts and captures(utility)
    local foes = foesNow(P.pc.Pawn)
    for address, pawn in pairs(foes) do if not pals[address] then pals[address] = {pawn = pawn, person = true} end end
    for address, p in pairs(pals) do
        if not live(p.pawn) or p.person and not foes[address] then pals[address] = nil
        else
            local ok, err = pcall(function()
                local w = p.pawn:K2_GetActorLocation()
                local dx, dy = w.X - at.X, w.Y - at.Y
                local d = dx * dx + dy * dy
                if d > reach * reach then return end
                local wild = not p.person and utility:IsWildNPC(p.pawn)
                local foe = not wild and foes[address] ~= nil -- a wild Pal that fights you keeps its look
                if not wild and not foe then return end
                if p.person then
                    if not p.texture then p.texture = pcall(game, HUMAN) and HUMAN or RING end
                elseif not p.id then -- read once it is there (a Pal just made may not have it yet)
                    local id = p.pawn.CharacterParameterComponent.IndividualParameter.SaveParameter.CharacterID:ToString()
                    if id == "" or id == "None" then return end
                    p.id, p.alpha = id, id:find("^BOSS_") ~= nil
                    p.texture = portraitOf(id) or RING
                end
                local state = p.alpha and (foe and "alpha foe" or "alpha") or (foe and "foe" or false)
                local count, complete
                if wild and counts then
                    local n = counts[p.id] or counts[p.id:gsub("^%u+_", "")] or 0
                    count, complete = math.min(n, P.target) .. "/" .. P.target, n >= P.target
                end
                found[#found + 1] = {key = address, x = w.X, y = w.Y, d = d, pawn = p.pawn, state = state, count = count, complete = complete,
                    texture = p.texture, size = p.alpha and P.layout.alpha or P.layout.pal, z = 3}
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
local function place(e, turn, at)
    -- Fixed markers travel with their layer. Zoom, icon reuse and badge changes invalidate cx.
    if e.cx and not e.pin and not e.player and not e.pawn and (not e.badgeOn or e.t == turn) then return end
    local x, y = e.x, e.y
    if e.pin then
        local dx, dy = x - at.X, y - at.Y
        local px, py = M.offset(dx, dy, turn)
        local distance = P.layout.round and math.sqrt(px * px + py * py) or math.max(math.abs(px), math.abs(py))
        local limit = ((P.size - e.size) / 2 - 5) / P.scale
        if distance > limit then x, y = at.X + dx * limit / distance, at.Y + dy * limit / distance end
    end
    local u, v = M.uv(P.map, x, y)
    local cx = math.floor(u * P.side * 10 + 0.5) / 10
    local cy = math.floor(v * P.side * 10 + 0.5) / 10
    local t = e.badgeOn and turn or 0
    if e.cx == cx and e.cy == cy and e.t == t then return end
    local half = (e.box or e.size) / 2 -- a boss icon's box is larger than what it draws
    e.slot:SetPosition({X = cx - half, Y = cy - half})
    if e.ringOn then e.ringSlot:SetPosition({X = cx - e.ringSize / 2, Y = cy - e.ringSize / 2}) end
    if e.badgeOn then -- the badge stays at the icon's bottom right on the screen: turned back on the layer
        local a = math.rad(t)
        local c, s = math.cos(a), math.sin(a)
        local off, half = e.size * BADGE_AT, e.badgeSize / 2
        e.badgeSlot:SetPosition({X = cx + off * (c - s) - half, Y = cy + off * (s + c) - half})
    end
    e.cx, e.cy, e.t = cx, cy, t
end
-- Keep the numbers upright on the fixed clip. Try below, above, then either side.
-- In a crowd omit a label before covering a portrait, the player or another count.
local function room(e, x, y, radius)
    local ax, ay = math.abs(x), math.abs(y)
    if ax + 14 > radius or ay + 9 > radius then return false end
    if P.layout.round and (ax + 14)^2 + (ay + 9)^2 > radius^2 then return false end
    if ax < 25 and ay < 20 then return false end
    if P.coords and ax < 57 and math.abs(y - radius + 27 + P.coordsLift) < 17 then return false end
    for _, other in ipairs(P.pals) do
        if other.key and other ~= e then
            local r = other.ringSize / 2
            if math.abs(x - other.px) < r + 13 and math.abs(y - other.py) < r + 8 then return false end
            if other.lx and math.abs(x - other.lx) < 28 and math.abs(y - other.ly) < 17 then return false end
        end
    end
    return true
end
local function labels(at, turn)
    -- One rotation for the whole group. Keep the last layout until a portrait
    -- moves half a HUD unit, appears or disappears (including pooled widgets).
    local c, s = M.offset(0, 1, turn)
    c, s = c * P.scale, s * P.scale
    local changed = P.labelsDirty
    for _, e in ipairs(P.pals) do
        if e.key then
            local dx, dy = e.x - at.X, e.y - at.Y
            local x, y = dy * c + dx * s, dy * s - dx * c
            if not e.px or math.abs(x - e.px) >= 0.5 or math.abs(y - e.py) >= 0.5 then
                e.px, e.py, changed = x, y, true
            end
            e.lx = nil
        end
    end
    if not changed then return end
    P.labelsDirty = false
    local half = P.size / 2
    for _, e in ipairs(P.pals) do
        if e.count then
            local x, y, r = e.px, e.py, e.ringSize / 2
            local vertical = math.max(20, r + 8)
            local radius = half - 3
            if math.max(math.abs(x), math.abs(y)) <= radius and (not P.layout.round or x*x + y*y <= radius^2) then
                if room(e, x, y + vertical, radius) then e.lx, e.ly = x, y + vertical
                elseif room(e, x, y - vertical, radius) then e.lx, e.ly = x, y - vertical
                elseif room(e, x + r + 14, y, radius) then e.lx, e.ly = x + r + 14, y
                elseif room(e, x - r - 14, y, radius) then e.lx, e.ly = x - r - 14, y end
            end
            if e.lx and (e.lx ~= e.lastX or e.ly ~= e.lastY) then
                e.labelSlot:SetPosition({X = half + e.lx - 23, Y = half + e.ly - 9})
                e.lastX, e.lastY = e.lx, e.ly
            end
            if (e.lx ~= nil) ~= e.labelOn then
                e.labelOn = e.lx ~= nil
                e.label:SetVisibility(e.labelOn and Visibility.HitTestInvisible or Visibility.Collapsed)
            end
        end
    end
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

-- Underground or back: the view from above in place of the map's picture and its fog, at its own zoom; in a dungeon, no
-- coordinates, places nor effigies (theirs are of the land far above).
local function setUnder(on, dungeon)
    P.under, P.dungeon = on, on and dungeon
    deep = deep or M.DEEP
    if on then
        local d = Underground.prepare(P, make, put)
        d.at = nil -- never reuse the previous cave's floor
    end
    if P.coords then P.coords:SetVisibility(P.dungeon and Visibility.Collapsed or Visibility.HitTestInvisible) end
    log(on and "Minimap: underground (" .. (dungeon and "a dungeon" or "a cave") .. "), the view from above"
        or "Minimap: above ground, the map")
end

-- The battle lines: shown while the fight music plays (asked every BATTLE_EVERY ms), sweeping down the panel one after the
-- other, half a crossing apart.
local function battle(me, now)
    if not P.battleAt or now - P.battleAt >= BATTLE_EVERY then
        P.battleAt = now
        local ok, rank = pcall(function()
            local s = me.PlayerBattleSituation
            return valid(s) and s.CurrentMaxRank or 0
        end)
        local on = ok and type(rank) == "number" and rank > 0
        if on ~= (P.battle or false) then
            P.battle = on
            for _, w in ipairs(P.sweeps) do w.img:SetVisibility(on and Visibility.HitTestInvisible or Visibility.Collapsed) end
            if on then once("Minimap: the fight music plays, the battle lines sweep it") end
        end
    end
    if not P.battle then return end
    local S, h = P.size, P.sweepHigh
    for i, w in ipairs(P.sweeps) do
        local f = (now / SWEEP_PERIOD + (i - 1) / 2) % 1
        w.slot:SetPosition({X = 0, Y = math.floor((f * (S + h) - h) * 10 + 0.5) / 10})
    end
end

-- An error, said once while it stays the same.
local function fail(what, err)
    if failure ~= tostring(err) then
        failure = tostring(err)
        log("ERROR Minimap" .. what .. failure)
    end
end
local function step(now)
    if not P then return end
    if not live(P.hud) or not valid(P.pc) then restorePanels(); drop(); return end
    local me = P.pc.Pawn
    if not valid(me) then return end
    P.now = now
    local at = vec(me:K2_GetActorLocation())
    local second = math.floor(now / M.SLOW) -- the slow looks: once each clock second
    local slow = P.mapName == nil or second ~= P.second
    P.second = second
    if slow then
        local name = P.data:GetMapNameByWorldLocation(at):ToString()
        if name ~= P.mapName then setMap(name) elseif P.fogless and P.map then setFog() end
    end
    if now - P.canvasAt >= CANVAS_EVERY then -- the window may have been resized: the panel is kept on screen again
        P.canvasAt = now
        P.canvas = readCanvas(P.hud)
        resize(P.held)
    end
    if not P.mapAt or now - P.mapAt >= MAP_EVERY then P.mapAt, P.mapShown = now, mapOpen() end
    if P.mapShown or not P.map then
        if not P.map then once("Minimap: hidden where the game knows no map (" .. tostring(P.mapName) .. ")") end
        if not P.mapShown then restorePanels() end -- the big map open: the panels stay where they are
        show(false)
        return
    end
    hold(now)
    show(true)
    settle(now)
    local l, S = P.layout, P.size
    if P.sweeps then battle(me, now) end
    if slow and l.deep then -- switched once two looks in a row agree (the first, as a world loads, once said a cave: sandbox)
        Underground = Underground or require("minimap_underground")
        local under, dungeon = Underground.detect(P, at)
        if not (under ~= (P.under or false) or under and dungeon ~= P.dungeon) then P.change = nil
        elseif P.change then P.change = nil; setUnder(under, dungeon)
        else P.change = true end
    end
    flight(now)
    if zoom(now) then slow = true end
    if slow or markers.dirty then
        markers.dirty = false
        local reach = math.max(P.visibleRange, P.zoom and P.zoom.to or 0) * 1.5
        if slow then
            local greyed = l.dungeons == "all" or l.bosses == "all" -- a place may be cleared
            showIcons(P.icons, P.dungeon and {} or gather(at, reach, now), greyed and dressPlace or nil)
            if l.bosses and not P.noBosses then -- in a dungeon, none (theirs are of the land far above)
                -- an error of theirs (the map's list or icon missing from a later game) leaves the rest of the minimap
                local ok, err = pcall(function() showBosses(P.dungeon and {} or bossesNear(at, reach, l.bosses == "unbeaten"), l.bosses) end)
                if not ok then
                    P.noBosses = true
                    for _, e in ipairs(P.bosses) do pcall(hide, e) end
                    fail(", the field bosses off until the next world or settings change: ", err)
                end
            end
            if l.pals then showIcons(P.pals, palsNear(at, reach), dressPal) end
        end
        if l.effigies then showIcons(P.effigies, P.dungeon and {} or markers.near(P, at, reach, false), dressEffigy) end
        if l.notes and not P.noNotes then
            local ok, err = pcall(function() showIcons(P.notes, P.dungeon and {} or markers.near(P, at, reach, true), dressEffigy) end)
            if not ok then
                P.noNotes = true
                for _, e in ipairs(P.notes) do pcall(hide, e) end
                fail(", journal notes off until the next world or settings change: ", err)
            end
        end
    end
    if P.deep and P.deep.opacity > 0 then Underground.refresh(P, at, deep) end
    if next(players) then showPlayers() end
    for _, e in ipairs(P.pals) do -- a Pal's icon follows it
        if e.pawn then
            if live(e.pawn) then local w = e.pawn:K2_GetActorLocation(); e.x, e.y = w.X, w.Y else hide(e) end
        end
    end
    -- icons placed on the layer once, and again after a zoom; a player's and a Pal's as they move
    local turn = l.turn and P.pc.ControlRotation.Yaw or 0
    for _, pool in ipairs({P.icons, P.effigies, P.notes, P.pals, P.bosses}) do
        for _, e in ipairs(pool) do if e.key then place(e, turn, at) end end
    end
    if l.counts then labels(at, turn) end
    -- the layer: placed again once the player moved a tenth of a unit
    local map = P.map
    if not P.at or math.abs(at.X - P.at.X) * P.scale > 0.1 or math.abs(at.Y - P.at.Y) * P.scale > 0.1 then
        local u, v = M.uv(map, at.X, at.Y)
        P.layerSlot:SetPosition({X = S / 2 - u * P.side, Y = S / 2 - v * P.side})
        P.at = at
    end
    if P.turn ~= turn then
        P.world:SetRenderTransformAngle(-turn)
        for _, pool in ipairs({P.icons, P.effigies, P.notes, P.pals, P.bosses}) do -- icons stay upright
            for _, e in ipairs(pool) do
                if e.img then e.img:SetRenderTransformAngle(turn) end
                if e.badge then e.badge:SetRenderTransformAngle(turn) end
            end
        end
        local nx, ny = M.offset(1, 0, turn)
        -- On a square, extend the north ray until its larger component reaches a side.
        local half, distance = S / 2 - 10, P.northRadius
        if not l.round then distance = distance / math.max(math.abs(nx), math.abs(ny)) end
        P.northSlot:SetPosition({X = half + nx * distance, Y = half + ny * distance})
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
-- Called every frame (the loop's least delay): a step when its time came, by the Smoothness setting.
local function tick()
    if not P then return end
    local now = M.clock()
    local every = P.layout.every
    if every > 0 and last and now - last < every * 0.9 then return end -- a frame early is near enough
    last = now
    local ok, err = pcall(step, now)
    if not ok then
        fail(", off until the next world or settings change: ", err)
        restorePanels()
        drop()
        pals, incidents = nil, {}
    end
end

local function draw(hud, wasFlying)
    local ok, err = pcall(build, hud, wasFlying)
    if not ok then restorePanels(); pals, incidents = nil, {}; fail(": ", err) end
end
-- The settings changed (the Palished tab): drawn again, or taken away when turned off.
local function apply()
    local wasFlying = P and P.flying
    local hud = P and P.hud
    if not live(hud) then
        hud = nil
        for k, h in pairs(huds) do if live(h) then hud = h else huds[k] = nil end end
    end
    drop()
    if hud and M.layout(settings) then draw(hud, wasFlying) end
    -- the panels are at the game's place at once unless the new panel keeps them below it (its first step moves them)
    if not (P and (P.layout.stack or P.layout.panels and P.layout.place == M.PLACES.topright)) then restorePanels() end
end

-- What is there already, when the minimap starts: the places, the players, the HUD and the map screen.
local function scan()
    for _, k in ipairs(M.KINDS) do
        for _, o in ipairs(FindAllOf(k.class) or {}) do
            if live(o) then points[o:GetAddress()] = {point = o, texture = k.texture, supply = k.supply, big = k.big, portal = k.portal, tower = k.tower} end
        end
    end
    for _, o in ipairs(FindAllOf("PalPlayerCharacter") or {}) do if live(o) then players[o:GetAddress()] = o end end
    for _, m in ipairs(FindAllOf("WBP_Map_Base_C") or {}) do if live(m) then maps[m:GetAddress()] = m end end
    for _, h in ipairs(FindAllOf("WBP_PlayerUI_C") or {}) do if live(h) then huds[h:GetAddress()] = h end end
end

local function zoomKeys()
    local function press(dir) return function() if P and P.shown then zoomBy = zoomBy + dir end end end
    for _, k in ipairs({{"OEM_PLUS", -1}, {"ADD", -1}, {"OEM_MINUS", 1}, {"SUBTRACT", 1}}) do
        if Key[k[1]] then RegisterKeyBind(Key[k[1]], press(k[2])) end
    end
end

return setmetatable(M, {__index = Layout, __call = function(_, timer, shared, supplies)
    settings, supply = shared, supplies
    local afterHud, cancelHud = Palished.scopedTimer(timer)
    RegisterLoadMapPreHook(function() -- handles of the world being left (JEU.md)
        cancelHud()
        P, kept, huds, maps, points, players, pals, pushed = nil, {}, {}, {}, {}, {}, nil, nil
        markers.reset()
        dungeons, lone, fieldBosses = {}, {}, nil
        incidents = {}
    end)
    -- the HUD is made at each world: the panel goes in once it has run its Construct, from a timer
    NotifyOnNewObject(HUD, function(hud)
        if not live(hud) then return end
        huds[hud:GetAddress()] = hud
        afterHud(200, function()
            if live(hud) and M.layout(settings) and not (P and Palished.same(P.hud, hud)) then draw(hud) end
        end)
    end)
    NotifyOnNewObject(MAP, function(map) if live(map) then maps[map:GetAddress()] = map end end)
    for _, k in ipairs(M.KINDS) do
        NotifyOnNewObject("/Script/Pal." .. k.class, function(o)
            if live(o) then points[o:GetAddress()] = {point = o, texture = k.texture, supply = k.supply, big = k.big, portal = k.portal, tower = k.tower} end
        end)
    end
    for _, class in ipairs(DUNGEON_MODELS) do
        NotifyOnNewObject("/Script/Pal." .. class, function(o) if live(o) then dungeons[o:GetAddress()] = {model = o} end end)
    end
    NotifyOnNewObject(PLAYER, function(o) if live(o) then players[o:GetAddress()] = o end end)
    NotifyOnNewObject("/Script/Pal.PalMonsterCharacter", function(o) if pals and live(o) then pals[o:GetAddress()] = {pawn = o} end end)
    -- a raid on a base: its incident, whose members are read at each slow look (one started before the minimap is not
    -- seen; its raiders still show once they fight the player)
    NotifyOnNewObject("/Script/Pal.PalInvaderIncidentBase", function(o)
        if settings.minimap ~= "off" and settings.minimapPals ~= "off" and valid(o) then incidents[o:GetAddress()] = o end
    end)
    timer(1000, function()
        scan()
        if not P then apply() end
    end)
    zoomKeys()
    LoopInGameThreadWithDelay(M.TICK, tick)
    local l = M.layout(settings)
    log("Loaded: minimap" .. (l and " (" .. M.describe(l) .. "; + and - zoom)" or ", off"))
    return {apply = apply, panelMetrics = panelMetrics}
end})
