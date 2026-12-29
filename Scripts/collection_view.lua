-- Coordinate math only. Attach icons to the game's scrolling canvas. Cull by
-- the inverse transform of the window, never by distance to the player.
local Layout = require("minimap_layout")
local M = {}
local MAP_LIMIT = 96
local function nearer(a,b)
    if a.d == b.d then return a.key < b.key end
    return a.d < b.d
end
function M.select(tracker, panel, at, inside, limit)
    local out = tracker.query(panel, at, false, inside)
    for _, f in ipairs(tracker.query(panel, at, true, inside)) do out[#out+1] = f end
    table.sort(out, nearer)
    if limit then for i = #out,limit+1,-1 do out[i] = nil end end
    return out
end
-- Native compass positions clamp to both edges. Reserve space in distance order.
function M.reserve(used, x)
    for _, other in ipairs(used) do
        if math.abs(x - other) < 48 then return false end
    end
    used[#used+1] = x
    return true
end
function M.visible(tracker, panel, at, view)
    local width, height, scale = view.width, view.height, view.scale
    local function project(r)
        local u,v = Layout.uv(view.map, r.x, r.y)
        return u * width, v * height
    end
    local function inside(r)
        local x,y = project(r)
        return x >= 0 and x <= width and y >= 0 and y <= height
            and math.abs((x - width/2)*scale + view.x) <= view.halfX
            and math.abs((y - height/2)*scale + view.y) <= view.halfY
    end
    local candidates = M.select(tracker, panel, at, inside)
    local side = panel.layout.effigyIcon / scale
    for _, f in ipairs(candidates) do
        local x, y = project(f.source)
        f.left, f.top, f.side = x - side/2, y - side/2, side
    end
    -- Widen the grid at low zoom so distant regions keep their markers.
    -- The first result per cell is the closest to the player.
    local step = side
    while true do
        local cells, chosen = {}, {}
        local columns = 1 + math.floor(width / step)
        for _, f in ipairs(candidates) do
            local cell = math.floor((f.left+side/2) / step) + math.floor((f.top+side/2) / step) * columns
            if not cells[cell] then
                cells[cell] = true
                chosen[#chosen+1] = f
                if #chosen > MAP_LIMIT then break end
            end
        end
        if #chosen <= MAP_LIMIT then return chosen end
        step = step * 1.25
    end
end
return M
