-- Crates and meteorites share a marker. Match the landing site or falling
-- object before replacing its native icon.
local Palished = require("palished")
local valid, liveClass, same, log = Palished.valid, Palished.liveClass, Palished.same, Palished.log
local MARKERS = { -- path, short class name for the load pass, where the marker is shown
    {"/Game/Pal/Blueprint/UI/UserInterface/InGame/Compass/WBP_IngameCompass_Supply.WBP_IngameCompass_Supply_C", "WBP_IngameCompass_Supply_C", "compass"},
    {"/Game/Pal/Blueprint/UI/UserInterface/Map/WBP_Map_IconSupply.WBP_Map_IconSupply_C", "WBP_Map_IconSupply_C", "map"},
}
local WATCH = { -- path, short class name for the load pass, kind, how to read its place
    {"/Game/Pal/Blueprint/MapObject/Supply/BP_MapObject_SupplyDrop.BP_MapObject_SupplyDrop_C", "BP_MapObject_SupplyDrop_C", "crate", "actor"},
    {"/Game/Pal/Blueprint/Supply/BP_SupplyDropActor_Capsule.BP_SupplyDropActor_Capsule_C", "BP_SupplyDropActor_Capsule_C", "crate", "target"},
    {"/Game/Pal/Blueprint/MapObject/Object/BP_MapObject_MeteorDrop_Damagable.BP_MapObject_MeteorDrop_Damagable_C", "BP_MapObject_MeteorDrop_Damagable_C", "meteor", "actor"},
    {"/Game/Pal/Blueprint/Supply/BP_SupplyDropActor_Meteor.BP_SupplyDropActor_Meteor_C", "BP_SupplyDropActor_Meteor_C", "meteor", "target"},
}
local MODEL = "/Script/Pal.PalMapObjectSupplyStorageModel"
local UTILITY = "/Script/Pal.Default__PalUtility"
-- The compass assigns its ID before SetupTexture. The map passes it to Setup.
local COMPASS_SETUP = "/Game/Pal/Blueprint/UI/UserInterface/InGame/Compass/WBP_IngameCompass_Supply.WBP_IngameCompass_Supply_C:SetupTexture"
local MAP_SETUP = "/Game/Pal/Blueprint/UI/WorldMap/IconWidgets/WBP_WorldMap_IconBase_NoDesign.WBP_WorldMap_IconBase_NoDesign_C:Setup"
local BOX = "/Game/Pal/Texture/UI/InGame/T_icon_compass_02.T_icon_compass_02"
local FILES = {crate="supply-crate.png", meteor="supply-meteorite.png"}
local RADIUS = 1500 -- cm, flat distance from the marker to what fell there

local icons, models, things = {}, {}, {} -- entries {o=object, key=its address when found[, kind, how]}
local painted = {} -- marker address -> kind drawn
local pictures = {} -- kind -> {tex=texture, file=path} or {file=false} once absent or refused
local unreadable = false -- a map icon's place could not be read: said once
local unplaced = false -- a compass marker's place could not be read at its setup: said once
local utility
-- Purge dead entries before accepting a reused address.
local function prune(list)
    for i = #list, 1, -1 do
        if liveClass(list[i].o) ~= list[i].class then
            if list == icons then painted[list[i].key] = nil end
            table.remove(list, i)
        end
    end
end
local function remember(list, o, kind, how, expected)
    local class = liveClass(o)
    if not class or (expected and expected ~= class) then return end
    prune(list)
    local key = o:GetAddress()
    for _, x in ipairs(list) do if x.key == key then return x end end
    local entry = {o=o, key=key, class=class, kind=kind, how=how}
    list[#list + 1] = entry
    return entry
end
local function blank(g) return g.A == 0 and g.B == 0 and g.C == 0 and g.D == 0 end
local function sameId(a, b) return a.A == b.A and a.B == b.B and a.C == b.C and a.D == b.D end
local function near(a, b)
    local dx, dy = a.X - b.X, a.Y - b.Y
    return dx * dx + dy * dy <= RADIUS * RADIUS
end

-- Until GetVisibleIcons fills Target Location, resolve the compass ID manually.
local function placed(icon, id)
    local ok, at = pcall(function()
        utility = valid(utility) and utility or StaticFindObject(UTILITY)
        local point = utility:GetLocationManager(icon):GetLocationPoint({A=id.A, B=id.B, C=id.C, D=id.D})
        if not valid(point) then return nil end
        return point:GetLocation()
    end)
    if not ok and not unplaced then
        unplaced = true
        log("Compass: a supply marker's place could not be read at its setup (" .. tostring(at) .. "); read on the compass's tick")
    end
    return ok and at or nil
end
local function whereIs(entry)
    local icon = entry.o
    if entry.how == "compass" then
        local id, at = icon.MyLocationID, icon["Target Location"]
        if at and (at.X ~= 0 or at.Y ~= 0) then return id, at end
        if id and not blank(id) then at = placed(icon, id) or at end
        return id, at
    end
    local ok, at = pcall(function()
        local point = icon:GetLocationPoint()
        if not valid(point) then return nil end
        return point:GetLocation()
    end)
    if not ok and not unreadable then
        unreadable = true
        log("Map: a supply icon's place could not be read (" .. tostring(at) .. "); its location id still counts")
    end
    return icon.LocationID, ok and at or nil
end
-- The minimap uses the same classification as the map and compass.
local function nearby(at)
    if not at or (at.X == 0 and at.Y == 0) then return nil end
    for _, t in ipairs(things) do
        local place = t.how == "actor" and t.o:K2_GetActorLocation() or t.o.TargetLocation
        if near(place, at) then return t.kind end
    end
end
local function kindAt(at)
    prune(things)
    return nearby(at)
end
local function kindOf(entry)
    local id, at = whereIs(entry)
    if id and not blank(id) then
        for _, model in ipairs(models) do
            if sameId(model.o.LocationId, id) then return "crate" end
        end
    end
    return nearby(at)
end

local function picture(kind, context)
    local p = pictures[kind]
    if p and valid(p.tex) then return p.tex end
    if p and p.file == false then return nil end -- absent or refused once in this world
    local file = p and p.file or Palished.modFile("Icons", FILES[kind])
    local tex, why = Palished.importPicture(context, file)
    if not tex then
        pictures[kind] = {file=false}
        log("Compass: " .. (why == "absent" and FILES[kind] .. " not found next to the scripts (" .. tostring(file) .. ")"
            or "the engine refused " .. file))
        return nil
    end
    if not p then log("Compass: picture loaded " .. file) end
    pictures[kind] = {tex=tex, file=file} -- imported again from the same file if the engine collects it
    return tex
end
local box
-- Defer fallback assets until Setup returns.
local inHook = false
local function texture(kind, context)
    local tex = picture(kind, context)
    if tex or kind ~= "crate" then return tex end
    if not valid(box) then
        box = StaticFindObject(BOX)
        if not valid(box) and not inHook then box = LoadAsset(BOX) end
    end
    if inHook and not valid(box) then return nil end
    assert(valid(box), "Box texture unavailable: " .. BOX)
    return box
end

local LINES = {
    compass = {crate="Compass: supply crate marker drawn", meteor="Compass: meteorite marker drawn"},
    map = {crate="Map: supply crate icon drawn", meteor="Map: meteorite icon drawn"},
}
local function paint(entry, kind)
    local icon, key = entry.o, entry.key
    local image = entry.how == "map" and icon.Icon or icon.Image_Icon
    if not valid(image) then return end
    local tex = texture(kind, icon)
    if not tex then return end
    local current = image.Brush.ResourceObject
    if painted[key] == kind and same(current, tex) then return end
    image:SetBrushFromTexture(tex, false) -- keep the native icon size and tint
    if painted[key] ~= kind then log(LINES[entry.how][kind]) end
    painted[key] = kind
end

local function refresh()
    prune(icons); prune(models); prune(things)
    for _, entry in ipairs(icons) do
        local kind = kindOf(entry)
        if kind then paint(entry, kind) end
    end
end

-- Paint during setup to avoid flashing the default icon. Retry after the drop lands.
local fresh = {}
local hooks = Palished.hooks()
local function setUp(how)
    return function(context)
        inHook = true
        local ok, err = pcall(function()
            local icon = context:get()
            local expected
            if how == "map" then
                local key = icon:GetAddress()
                expected = fresh[key]
                if not expected then return end -- another kind of map icon: one table look, nothing more
                fresh[key] = nil
            end
            local entry = remember(icons, icon, nil, how, expected)
            if not entry then return end
            prune(models); prune(things)
            local kind = kindOf(entry)
            if kind then paint(entry, kind) end
        end)
        inHook = false
        if not ok then log("ERROR supply marker: " .. tostring(err)) end
    end
end
return function(later)
    -- Cancel callbacks before stale icons can reenter the new world. Hooks persist.
    local inWorld, cancel = Palished.scopedTimer(later)
    -- Give each new batch its full delay after Setup.
    local queue = Palished.batch(inWorld, function(batch)
        if #batch > 0 then
            inWorld(200, function()
                for _, e in ipairs(batch) do remember(icons, e.o, nil, e.how, e.class) end
                refresh()
            end)
            inWorld(1500, refresh)
        end
        if batch.models then inWorld(500, refresh) end
    end)
    RegisterLoadMapPreHook(function()
        cancel()
        queue.pending = nil
        icons, models, things = {}, {}, {}
        fresh, painted, pictures = {}, {}, {}
        box, utility = nil, nil
    end)
    for _, m in ipairs(MARKERS) do
        local how = m[3]
        local path, setup = how == "compass" and COMPASS_SETUP or MAP_SETUP, setUp(how)
        NotifyOnNewObject(m[1], function(icon)
            -- Bind before the first Setup.
            hooks.bind(path, setup)
            local class = liveClass(icon)
            if not class then return end
            if how == "map" then fresh[icon:GetAddress()] = class end
            local batch = queue.collect()
            batch[#batch+1] = {o=icon, how=how, class=class}
        end)
    end
    -- Register the drop before markers in the same frame need it.
    NotifyOnNewObject(MODEL, function(o)
        if remember(models, o) then queue.collect().models = true end
    end)
    for _, w in ipairs(WATCH) do
        NotifyOnNewObject(w[1], function(o)
            if remember(things, o, w[3], w[4]) then queue.collect().models = true end
        end)
    end
    -- Scan once for objects created before this mod loaded.
    inWorld(1000, function()
        for _, m in ipairs(MARKERS) do
            for _, o in ipairs(FindAllOf(m[2]) or {}) do remember(icons, o, nil, m[3]) end
        end
        for _, o in ipairs(FindAllOf("PalMapObjectSupplyStorageModel") or {}) do remember(models, o) end
        for _, w in ipairs(WATCH) do
            for _, o in ipairs(FindAllOf(w[2]) or {}) do remember(things, o, w[3], w[4]) end
        end
        refresh()
    end)
    log("Loaded: supply drop pictures on the compass and the map (bandit crate, meteorite)")
    return {kindAt = kindAt, files = FILES}
end
