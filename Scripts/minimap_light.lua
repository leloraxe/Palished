-- One clockwise lap. The stroke centre is 6 px in from either 512 px frame.
-- Each quarter is a straight followed by a circular corner. Round has no straight.
local Palished = require("palished")
local Visibility = Palished.Visibility
local LAP, POLL = 2700, 250
local function point(size, round, phase)
    local half, r = size / 2, size * 250 / 512
    local corner = round and r or size * 24 / 512
    local flat = r - corner
    local q = phase % 1 * 4
    local d = q % 1 * (2 * flat + math.pi * corner / 2)
    local x, y = d - flat, -r
    if d > 2 * flat then
        local a = (d - 2 * flat) / corner
        x, y = flat + corner * math.sin(a), -flat - corner * math.cos(a)
    end
    if q >= 2 then x, y = -x, -y end
    if q % 2 >= 1 then x, y = -y, x end
    return {X = half + x, Y = half + y}
end

return function(p, tree, make, put, picture)
    local size, round, color = p.size, p.layout.round, p.layout.battleColor
    local glow, spark = picture(p.pc, "minimap-glow.png"), picture(p.pc, "minimap-spark.png")
    local layer = make(tree, "CanvasPanel", "Combat")
    put(p.holder, layer, 0, 0, size, size, 2)
    layer:SetRenderTransformPivot({X = 0.5, Y = 0.5})
    layer:SetVisibility(Visibility.Collapsed)
    local lights = {}
    local function add(tex, width, lag, tint)
        local w = make(tree, "Image", "Light")
        put(layer, w, -width / 2, -width / 2, width, width)
        w:SetBrushFromTexture(tex, false)
        if tint then w:SetColorAndOpacity(tint) end
        if round then w:SetRenderTranslation(point(size, true, -lag))
        else lights[#lights + 1] = {img = w, lag = lag} end
    end
    -- A white glint over a coloured halo and a tapering trail. Build once.
    for i = 12, 1, -1 do
        local k = 1 - i / 13
        add(glow, size * (0.045 + 0.035 * k), i * 0.0045, {R = color.R, G = color.G, B = color.B, A = k})
    end
    add(glow, size * 0.15, 0, color)
    add(glow, size * 0.085, 0, color)
    add(spark, size * 0.12, 0)

    local started, nextCheck
    return function(me, now)
        if not nextCheck or now >= nextCheck then
            nextCheck = now + POLL
            local ok, rank = pcall(function()
                local state = me.PlayerBattleSituation
                return Palished.valid(state) and state.CurrentMaxRank
            end)
            local on = ok and type(rank) == "number" and rank > 0
            if on ~= (started ~= nil) then
                started = on and now or nil
                layer:SetVisibility(on and Visibility.HitTestInvisible or Visibility.Collapsed)
            end
        end
        if not started then return end
        local phase = (now - started) / LAP % 1
        if round then
            layer:SetRenderTransformAngle(phase * 360)
        else
            for _, light in ipairs(lights) do
                light.img:SetRenderTranslation(point(size, false, phase - light.lag))
            end
        end
    end
end
