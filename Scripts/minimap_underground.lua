-- Underground rendering. All actor and texture handles belong to the current panel.
local Palished = require("palished")
local Layout = require("minimap_layout")
local valid, live, log, Visibility = Palished.valid, Palished.live, Palished.log, Palished.Visibility
local M = {}
local SYSTEM = "/Script/Engine.Default__KismetSystemLibrary"
local STATICS = "/Script/Engine.Default__GameplayStatics"
local RENDERING = "/Script/Engine.Default__KismetRenderingLibrary"
local CAPTURE = "/Script/Engine.SceneCapture2D"
local VOLUMES = "PalDungeonAreaVolume"
-- Leave room for the panel's diagonal and for walking between captures.
local DEEP_WIDE = 3.2
-- Start replacing the illustrated surface by 100 m, before its pixels are
-- conspicuous. A player who zoomed out underground still gets room to fade.
local function previewRange(deep) return math.max(10000, 2 * deep) end
local DEEP_AGAIN, DEEP_FLOOR, DEEP_EVERY = 0.25, 300, 200 -- taken again a quarter zoom away or 3 m up or down, 200 ms apart at least
local DEEP_EYE = 200 -- its height over the player's centre (what is above is cut away); 30 cm under a lower roof
local RAY, TILT = 6000, math.rad(35) -- the rays that tell a cave
local s, c = math.sin(TILT) * RAY, math.cos(TILT) * RAY
local RAYS = {{0, 0, RAY}, {s, 0, c}, {0, s, c}, {-s, 0, c}, {0, -s, c}}
local DUNGEONS_BELOW = -10000 -- every dungeon's volume lies below this height (164 of 164, sandbox)
local STATIC = {0} -- ObjectTypeQuery1, WorldStatic: rock and ground, not a base's buildings nor characters
local BLACK, WHITE = {R = 0, G = 0, B = 0, A = 1}, {R = 1, G = 1, B = 1, A = 1}
local DOWN = {X = 0, Y = 0.7071068, Z = 0, W = 0.7071068} -- a pitch of -90 degrees: north up, east right in the picture

-- Whether a point lies in one of the boxes {X, Y, Z (the centre), x, y, z (half sizes)}.
function M.inside(boxes, at)
    for _, b in ipairs(boxes) do
        if math.abs(at.X - b.X) <= b.x and math.abs(at.Y - b.Y) <= b.y and math.abs(at.Z - b.Z) <= b.z then return true end
    end
    return false
end
-- The view from above on the layer, where it was taken, its width at the zoom now.
function M.place(P)
    local d = P.deep
    local u, v = Layout.uv(P.map, d.at.X, d.at.Y)
    local side = d.width * P.scale
    d.slot:SetPosition({X = u * P.side - side / 2, Y = v * P.side - side / 2})
    d.slot:SetSize({X = side, Y = side})
end
-- The view from above, made the first time the player is underground: a scene capture looking down into a render target;
-- that one's alpha is 0, so an image of it shows nothing (sandbox): each capture is added onto black in a second one, which
-- the image shows.
function M.prepare(P, make, put)
    if P.deep then return P.deep end
    local rendering, statics = StaticFindObject(RENDERING), StaticFindObject(STATICS)
    -- Only 2 / DEEP_WIDE of the texture is visible. Large panels used to
    -- stretch the middle 320 pixels. Allocate once, only when going underground.
    local visiblePixels = P.size * DEEP_WIDE / 2
    local px = math.max(512, math.ceil(visiblePixels / 256) * 256)
    local d = {px = px, opacity = 0}
    d.rt = rendering:CreateRenderTarget2D(P.pc, px, px, 2, BLACK, false) -- RTF_RGBA8
    d.shown = rendering:CreateRenderTarget2D(P.pc, px, px, 2, BLACK, false)
    local xf = {Rotation = DOWN, Translation = {X = 0, Y = 0, Z = 0}, Scale3D = {X = 1, Y = 1, Z = 1}}
    local cap = statics:BeginDeferredActorSpawnFromClass(P.pc, StaticFindObject(CAPTURE), xf, 1, nil)
    assert(valid(cap), "Could not make the view from above")
    d.cap = cap
    P.deep = d -- from here on, taken away with the panel
    statics:FinishSpawningActor(cap, xf)
    local c = cap.CaptureComponent2D
    c.ProjectionType = 1 -- orthographic
    c.CaptureSource = 7 -- the base colour (6 is the normals in this engine)
    c.bCaptureEveryFrame = false
    c.bCaptureOnMovement = false
    c.TextureTarget = d.rt
    d.comp = c
    d.img = make(P.hud.WidgetTree, "Image", "Underground")
    d.slot = put(P.layer, d.img, 0, 0, 1, 1, 2)
    d.img:SetBrushResourceObject(d.shown)
    d.img:SetVisibility(Visibility.Collapsed)
    return d
end
-- Fade the floor over the still-moving map. At very wide surface ranges
-- the map alone fills the mask until a local capture can cover every corner.
function M.blend(P, deep)
    local d = P.deep
    local coverage = 1 - P.visibleRange / previewRange(deep)
    local alpha = math.max(0, math.min(1, 2 * P.floorMix, 2 * coverage))
    alpha = alpha * alpha * (3 - 2 * alpha)
    if alpha == d.opacity then return end
    if (alpha == 1) ~= (d.opacity == 1) then
        local v = alpha == 1 and Visibility.Collapsed or Visibility.HitTestInvisible
        P.image:SetVisibility(v)
        if not P.fogless then P.fog:SetVisibility(v) end
    end
    if (alpha == 0) ~= (d.opacity == 0) then
        d.img:SetVisibility(alpha == 0 and Visibility.Collapsed or Visibility.HitTestInvisible)
    end
    d.img:SetRenderOpacity(alpha)
    d.opacity = alpha
end
-- A view from above at the player, DEEP_EYE over them, or 30 cm under a lower roof.
local function capture(P, at, deep)
    local d = P.deep
    local eye, hit = at.Z + DEEP_EYE, {}
    if StaticFindObject(SYSTEM):LineTraceSingleForObjects(P.pc.Pawn, {X = at.X, Y = at.Y, Z = at.Z + 50},
        {X = at.X, Y = at.Y, Z = eye + 30}, STATIC, false, {}, 0, hit, true, BLACK, WHITE, 0) then
        eye = math.max(at.Z + 60, hit.Location.Z - 30)
    end
    local width = DEEP_WIDE * deep
    d.cap:K2_SetActorLocation({X = at.X, Y = at.Y, Z = eye}, false, {}, false)
    d.comp.OrthoWidth = width
    d.comp:CaptureScene()
    local rendering = StaticFindObject(RENDERING)
    rendering:ClearRenderTarget2D(P.pc, d.shown, BLACK)
    local canvas, size, context = {}, {}, {}
    rendering:BeginDrawCanvasToRenderTarget(P.pc, d.shown, canvas, size, context)
    local ok, err = pcall(function()
        canvas.Canvas:K2_DrawTexture(d.rt, {X = 0, Y = 0}, {X = d.px, Y = d.px}, {X = 0, Y = 0}, {X = 1, Y = 1}, WHITE,
            3, 0, {X = 0.5, Y = 0.5}) -- EBlendMode Additive: the colours onto the black, its alpha kept
    end)
    rendering:EndDrawCanvasToRenderTarget(P.pc, context)
    if not ok then error(err, 0) end
    d.at, d.width, d.last = {X=at.X, Y=at.Y, Z=at.Z}, width, P.now
    M.place(P)
end
-- Whether the player is underground, and whether in a dungeon.
function M.detect(P, at)
    local boxes = P.volumes
    if at.Z < DUNGEONS_BELOW then
        if not boxes then
            boxes = {}
            for _, v in ipairs(FindAllOf(VOLUMES) or {}) do
                if live(v) then
                    local o, e = {}, {}
                    v:GetActorBounds(false, o, e, false)
                    boxes[#boxes + 1] = {X = o.X, Y = o.Y, Z = o.Z, x = e.X, y = e.Y, z = e.Z}
                end
            end
            P.volumes = boxes
            log("Minimap: " .. #boxes .. " dungeons known")
        end
        if M.inside(boxes, at) then return true, true end
    end
    local system, me = StaticFindObject(SYSTEM), P.pc.Pawn
    local from = {X = at.X, Y = at.Y, Z = at.Z + 100}
    -- Enter on five hits, stay on four. Stop as soon as no remaining ray
    -- can change the answer, including the first miss under open sky.
    local needed = P.under and 4 or 5
    for i, d in ipairs(RAYS) do
        if system:LineTraceSingleForObjects(me, from, {X = from.X + d[1], Y = from.Y + d[2], Z = from.Z + d[3]}, STATIC, false,
            {}, 0, {}, true, BLACK, WHITE, 0) then needed = needed - 1 end
        if needed == 0 then return true, false end
        if needed > #RAYS - i then return false, false end
    end
end
-- Resize the cached image on each frame. Only capture at the wider
-- endpoint and at the final zoom, never at every intermediate distance.
function M.refresh(P, at, deep)
    local d, z = P.deep, P.zoom
    local radius = deep
    if z then
        radius = math.max(z.from, z.to)
        if z.fade ~= z.mix then radius = math.min(radius, previewRange(deep)) end
        if P.visibleRange <= deep then radius = deep end
    end
    local far = DEEP_AGAIN * radius
    if not d.at or d.width ~= DEEP_WIDE * radius or P.now - d.last >= DEEP_EVERY and (math.abs(at.X - d.at.X) > far
        or math.abs(at.Y - d.at.Y) > far or math.abs(at.Z - d.at.Z) > DEEP_FLOOR) then
        capture(P, at, radius)
    end
end
return M
