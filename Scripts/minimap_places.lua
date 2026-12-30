local Palished = require("palished")
local Layout = require("minimap_layout")
local valid, live = Palished.valid, Palished.live
local M = {}
local MOST, SMALL_PLACE = 48, 0.8
local INGAME = "/Game/Pal/Texture/UI/InGame/"
local function texture(name) return INGAME .. name .. "." .. name end
-- Match DT_LocationUIData so places use the same art as the compass.
M.KINDS = {
    {class = "PalLocationPointFastTravel", texture = texture("T_icon_compass_FTtower")},
    {class = "PalLocationPointBaseCamp", texture = texture("T_icon_compass_camp"), big = true},
    {class = "PalLocationPointDungeonPortal", texture = texture("T_icon_compass_dungeon"), portal = true},
    {class = "PalLocationPoint_BossTower", texture = texture("T_icon_compass_tower"), big = true, tower = true},
    {class = "PalLocationPoint_Supply", texture = texture("T_icon_compass_16"), supply = true},
}
-- Match the IconType order in WBP_IngameCompass_CustomMarker.Textures.
function M.markerTexture(kind)
    if type(kind) ~= "number" or kind < 0 or kind > 15 then kind = 0 end
    return texture(string.format("T_icon_compass_%02d", math.floor(kind)))
end
-- Palworld 1.1 has no portal point for most entrances. Instance models
-- cover ordinary dungeons and sealed realms, including boss state.
local DUNGEON, DUNGEON_MODEL = texture("T_icon_compass_dungeon"), "PalDungeonInstanceModel"
local DUNGEON_MODELS = {DUNGEON_MODEL, "PalDungeonInstanceModelFixedDungeon"}
M.BOSS_DEAD = 1
local STALE = 30000 -- Refresh cached addresses after a long gap (ms).
M.texture = texture

local function readLocation(entry)
    local w
    if entry.model then
        w = entry.model.RepFieldWarpPointLocation
        if w.X == 0 and w.Y == 0 then w = entry.model.FieldWarpPointTransform.Translation end
    else
        if entry.point.bShowInMap == false then return false end
        w = entry.point:GetLocation()
    end
    if w.X ~= 0 or w.Y ~= 0 then return {X = w.X, Y = w.Y} end
end

-- Retry unplaced points. Cache only fixed coordinates or explicit exclusions.
local function location(entry)
    if entry.at == nil then
        local ok, at = pcall(readLocation, entry)
        if ok then entry.at = at end
    end
    return entry.at
end

local function bossState(model) return model.BossState end

function M.track(supply, art, log, once)
    local points, dungeons = {}, {}
    local bossTracker = require("minimap_bosses")(location, texture, STALE, log, once)
    local tracker = {bosses = bossTracker}

    function tracker.reset()
        points, dungeons = {}, {}
        bossTracker.reset()
    end

    local function addPoint(kind, o)
        if live(o) then points[o:GetAddress()] = {point = o, kind = kind} end
    end

    function tracker.scan()
        for _, k in ipairs(M.KINDS) do
            for _, o in ipairs(FindAllOf(k.class) or {}) do addPoint(k, o) end
        end
    end

    local function supplyPicture(at)
        local kind = supply and supply.kindAt(at)
        local file = kind and supply.files[kind]
        if file and pcall(art, file) then return file end
    end

    local function addDungeon(o)
        if live(o) then dungeons[o:GetAddress()] = {model = o} end
    end

    -- Dungeon addresses can be recycled while the layer is hidden. Rescan after a long gap.
    local function dungeonsNear(panel, add, found, mode, now)
        local side = math.floor(panel.layout.placeIcon * SMALL_PLACE + 0.5)
        if not panel.dungeonsAt or now - panel.dungeonsAt > STALE then
            dungeons = {}
            for _, o in ipairs(FindAllOf(DUNGEON_MODEL) or {}) do addDungeon(o) end
        end
        panel.dungeonsAt = now
        for address, d in pairs(dungeons) do
            if not valid(d.model) then dungeons[address] = nil
            else
                local w = location(d)
                local f = w and add(address, w.X, w.Y, DUNGEON, side)
                if f then
                    local ok, state = pcall(bossState, d.model)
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

    -- One stale marker should not block the rest of the list.
    local function customMarkers(panel, at, reach, found)
        local mode = panel.layout.markers
        local function read(value)
            local v = value:get()
            local w = v.IconLocation
            local x, y = w.X, w.Y
            local d = (x - at.X)^2 + (y - at.Y)^2
            local edge = mode == "edge"
            if edge then
                if panel.data:GetMapNameByWorldLocation(w):ToString() ~= panel.mapName then return end
            elseif d > reach * reach then return end
            found[#found + 1] = {key = "marker " .. x .. " " .. y, x = x, y = y, size = panel.layout.placeIcon,
                texture = M.markerTexture(v.IconType), pin = edge, d = d}
        end
        local ok, err = pcall(function()
            local manager = panel.utility:GetLocationManager(panel.pc)
            if not valid(manager) then return end
            manager.CustomMarkers:ForEach(function(_, value)
                local good, why = pcall(read, value)
                if not good then once("Minimap: skipped a custom marker (" .. tostring(why) .. ")") end
            end)
        end)
        if not ok then once("Minimap: custom markers unavailable (" .. tostring(err) .. ")") end
    end

    function tracker.near(panel, at, reach, now)
        local found = {}
        local side = panel.layout.placeIcon
        local function add(key, x, y, tex, size)
            local dx, dy = x - at.X, y - at.Y
            local d = dx * dx + dy * dy
            if d > reach * reach then return end
            local f = {key = key, x = x, y = y, texture = tex, d = d, size = size or side}
            found[#found + 1] = f
            return f
        end
        local mode, bosses = panel.layout.dungeons, panel.layout.bosses
        for address, e in pairs(points) do
            if not valid(e.point) then points[address] = nil
            elseif not (mode and e.kind.portal) then
                local w, kind = location(e), e.kind
                if w then
                    local f = add(address, w.X, w.Y, kind.texture, kind.big and panel.layout.bigPlace or nil)
                    if f and kind.supply then f.texture = supplyPicture(w) or kind.texture end
                    if f and bosses and kind.tower and not bossTracker.tower(e, f, bosses) then found[#found] = nil end
                end
            end
        end
        if mode then dungeonsNear(panel, add, found, mode, now) end
        if bosses then bossTracker.standalone(panel, add, found, bosses, now) end
        -- Keep up to four distant route pins even when the nearby list is full.
        if panel.layout.markers == "off" then return Layout.nearest(found, MOST) end
        local pins, reserved = {}, 0
        customMarkers(panel, at, reach, pins)
        if #pins > 0 then
            Layout.nearest(pins)
            for _, f in ipairs(pins) do
                if not pcall(art, f.texture) then once("Minimap: missing custom marker picture " .. f.texture)
                elseif f.d <= reach * reach then found[#found + 1] = f
                else
                    reserved = reserved + 1
                    pins[reserved] = f
                    if reserved == 4 then break end
                end
            end
        end
        Layout.nearest(found, MOST - reserved)
        for i = 1, reserved do found[#found + 1] = pins[i] end
        return found
    end

    for _, k in ipairs(M.KINDS) do
        NotifyOnNewObject("/Script/Pal." .. k.class, function(o) addPoint(k, o) end)
    end
    for _, class in ipairs(DUNGEON_MODELS) do
        NotifyOnNewObject("/Script/Pal." .. class, addDungeon)
    end
    return tracker
end

return M
