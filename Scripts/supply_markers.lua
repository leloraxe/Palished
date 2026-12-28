-- Compass and world map: the two supply drops get pictures of what really fell, a bandit crate or a meteorite.
-- The game gives both one marker type (SupplyMarker, texture T_icon_compass_16, DT_LocationUIData), drawn by
-- WBP_IngameCompass_Supply on the compass and WBP_Map_IconSupply on the world map.
-- What lies at the marker tells them apart:
--   crate: BP_MapObject_SupplyDrop, whose model (PalMapObjectSupplyStorageModel) carries the marker's
--          LocationId; or BP_SupplyDropActor_Capsule still falling, aimed at the marker;
--   meteorite: BP_MapObject_MeteorDrop_Damagable at the marker; or BP_SupplyDropActor_Meteor still falling.
-- A marker that matches neither keeps the game's icon. Writes only into the supply markers' own icon.
-- Pictures: Icons/supply-crate.png and Icons/supply-meteorite.png, rendered from the game's own models
-- (SM_supplyBox_A, SM_Meteor), loaded with the engine's ImportFileAsTexture2D. Without them the crate
-- falls back to the game's box (T_icon_compass_02) and the meteorite keeps the game's meteor.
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
-- Where each marker is set up (bytecode of build 25246127): the compass makes the icon (WBP_Ingame_Compass "Setup
-- Created Icon Widget"), gives it its location id, collapses it and calls SetupTexture; its 1 s GetVisibleIcons shows
-- it later. The map makes the icon ("Setup Location Point Icon") and calls the base class's Setup(point, id), then
-- shows it. A hook on a Blueprint function runs after its body.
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
-- A dead entry goes before anything is added: an address freed by the engine can come back as a new object.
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

-- The marker's location id and place. The compass copies the place into "Target Location" on its first
-- GetVisibleIcons, from the location manager's point for that id; before it, the place is read the same way. A map
-- icon asks its location point (the map gives it the id and the point when it makes it).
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
-- What fell at a place of the world, "crate", "meteor" or nil: the minimap asks it for the supply points it shows, so that
-- they get the same pictures as the compass and the map (PK, 2026-12-18: "if the user has the custom icons, so is the
-- minimap"). A dead entry goes first: its address may be another object's now.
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
-- Inside the game's own call (a marker's SetupTexture or Setup) no asset is loaded: PK's game froze on 10 Dec 2026 with
-- a load inside the inventory's Setup (collection_count.lua). The crate's own picture is a file the engine imports,
-- which a SetupTexture did in PK's game that day; the game's box, its stand-in, waits for the marker's next pass.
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

-- Painted in the frame the marker is set up (PK, 2026-12-10: Palished's parts "load up" where the vanilla renders
-- instantly), before the game ever shows it: the game's own icon is not seen first. The passes after the notices stay,
-- for a marker whose crate or rock is known only later.
-- map icons made and not yet set up: address -> class address (the map's hook sees every map icon; an entry left
-- behind matches only a supply icon at the same address)
local fresh = {}
local hooked = {}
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
local function installHook(path, how)
    -- RegisterHook looks the function up itself and refuses one not loaded yet: one lookup of the /Game path (about
    -- 17 ms in this game, JEU.md), none once hooked.
    if not hooked[path] then hooked[path] = pcall(RegisterHook, path, setUp(how)) end
end

return function(later)
    -- An old icon can still pass IsValid during travel. Forget the world before loading the next
    -- one and cancel its pending work before it can put any of those objects back in the lists.
    -- The registered Blueprint hooks belong to the session and stay installed.
    local inWorld, cancel = Palished.scopedTimer(later)
    -- Each frame of new icons gets its own full delay. Setup still paints
    -- immediately, even when several icons share the same retry.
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
        NotifyOnNewObject(m[1], function(icon)
            -- The class exists once its first marker does: the hook goes in before that marker is set up.
            local how = m[3]
            installHook(how == "compass" and COMPASS_SETUP or MAP_SETUP, how)
            local class = liveClass(icon)
            if not class then return end
            if how == "map" then fresh[icon:GetAddress()] = class end
            local batch = queue.collect()
            batch[#batch+1] = {o=icon, how=how, class=class}
        end)
    end
    -- Remembered at once, so that a marker set up in the same frame finds them; a model's LocationId and an actor's
    -- place are set after construction, read only when a marker is judged.
    NotifyOnNewObject(MODEL, function(o)
        if remember(models, o) then queue.collect().models = true end
    end)
    for _, w in ipairs(WATCH) do
        NotifyOnNewObject(w[1], function(o)
            if remember(things, o, w[3], w[4]) then queue.collect().models = true end
        end)
    end
    -- A mod loaded in the middle of a game finds what already exists (one second after load: see main.lua).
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
