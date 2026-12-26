-- Compass and world map: the tower bosses' own icons (PK, 2026-12-16: "the icons of the tower boss in the compass and
-- once beaten, their actual icons on the map").
-- The game marks a tower with a tower glyph: WBP_IngameCompass_BossTower on the compass (T_icon_compass_tower, shown
-- within 300 m: DT_LocationUIData, PointBossTower) and WBP_Map_IconTower on the map (grey until its boss is beaten,
-- white after: its UpdateIcon reads the record's TowerBossDefeatCount, Normal or Hard). Palished puts the map's boss
-- icon (WBP_Map_IconBoss, the frame of the field bosses) in the glyph's place: on the compass always, with the game's
-- blue check once that boss is beaten; on the map once it is beaten, with the check. Before that the map keeps the
-- game's grey tower.
-- The picture is the game's own character icon (DT_PalCharacterIconDataTable_Common), as the player chooses (PK,
-- 2026-12-16: "offer the player to choose"; towerBosses in config.lua): "leader", the tower leader's portrait (the row
-- named like the boss type: GrassBoss is Zoe); "duo", the Pal with its leader (GYM_<Pal>_Otomo, each Pal read from the
-- tower quests' asset names of game 1.1, e.g. BP_PalTalkableLevelObject_TowerBossAwaken_GrassBoss_ElecPanda); "off".
-- The whale tower has no leader: its Pal both ways. A boss type missing from the table (a later update's) keeps the
-- game's glyph, said once.
-- Which tower: a compass icon carries its location's id (MyLocationID); that location (PalLocationPoint_BossTower) holds
-- the tower actor, whose BossType names the boss (EPalBossType). A map icon holds the tower itself (BossTower).
-- An icon is made when the player comes within 350 m of the tower (the compass shows it within 300 m), or as soon as
-- the map's tower icon exists and its boss is beaten; it stays until the game lets its glyph go.
-- Not handled: the World Tree's bosses, which the map shows with their own key and gate icons (WBP_Map_StandAloneBossIcon).
local Palished = require("palished")
local valid, liveClass, log, Visibility = Palished.valid, Palished.liveClass, Palished.log, Palished.Visibility
local _, once = Palished.logger()
local COMPASS_ICON = "/Game/Pal/Blueprint/UI/UserInterface/InGame/Compass/WBP_IngameCompass_BossTower.WBP_IngameCompass_BossTower_C"
local MAP_ICON = "/Game/Pal/Blueprint/UI/UserInterface/Map/WBP_Map_IconTower.WBP_Map_IconTower_C"
local ICON = "/Game/Pal/Blueprint/UI/UserInterface/Map/WBP_Map_IconBoss.WBP_Map_IconBoss_C"
local WIDGETS = "/Script/UMG.Default__WidgetBlueprintLibrary"
local UTILITY = "/Script/Pal.Default__PalUtility"
local BOSS_TYPE = "/Script/Pal.EPalBossType"
local NEAR = 35000 -- cm: an icon is made inside it, a second before the compass shows the tower at 300 m
local SCALE = 0.75 -- the map icon's 64-unit frame in the compass's 48-unit picture box (as boss_markers.lua)
local EVERY = 1000 -- ms
local SEARCH = 10 -- s between two searches of the towers' locations
local MINE = 0x50616C69 -- boss_markers.lua's own compass holders, same class: their location id starts "Pali"

-- Boss type -> {leader, duo}: rows of the game's character icon table.
local CHARACTERS = {
    GrassBoss = {"GrassBoss", "GYM_ElecPanda_Otomo"},
    ForestBoss = {"ForestBoss", "GYM_LilyQueen_Otomo"},
    ElectricBoss = {"ElectricBoss", "GYM_ThunderDragonMan_Otomo"},
    SnowBoss = {"SnowBoss", "GYM_BlackGriffon_Otomo"},
    DesertBoss = {"DesertBoss", "GYM_Horus_Otomo"},
    SakurajimaBoss = {"SakurajimaBoss", "GYM_MoonQueen_Otomo"},
    VikingBoss = {"VikingBoss", "GYM_SnowTigerBeastman_Otomo"},
    SorajimaBoss = {"SorajimaBoss", "GYM_BlueSkyDragon_Otomo"},
    KingWhaleBoss = {"KingWhale", "KingWhale"},
}

local pick -- 1 leader, 2 duo
-- Game assets by path, kept (a lookup by path costs 17 to 27 ms in this game) and forgotten when a map loads: a handle
-- from another world can pass IsValid (JEU.md). As boss_markers.lua.
local kept = {}
local towers = {} -- location id "A:B:C:D" -> boss type name
local searched = -math.huge
local compass = {} -- holder address -> {holder, icon, name, shown (the check), skip}
local map = {} -- map icon address -> {widget, icon, skip}
local queued = false -- the next-frame pass owns the map until it runs

-- Resolve only when a live glyph needs it. LoadAsset requires the first engine tick.
local function asset(path)
    local o = kept[path]
    if valid(o) then return o end
    if path:sub(1, 8) == "/Script/" then o = StaticFindObject(path) end
    if not valid(o) then o = LoadAsset(path) end
    assert(valid(o), "Unavailable: " .. path)
    kept[path] = o
    return o
end
local function key(g) return string.format("%d:%d:%d:%d", g.A, g.B, g.C, g.D) end

-- The boss type's name ("GrassBoss"): from the enum, whose values may move between game versions.
local function typeName(tower)
    if not valid(tower) then return nil end
    local n = asset(BOSS_TYPE):GetNameByValue(tower.BossType):ToString()
    return n:match("::(.+)$") or n
end

-- The towers' location ids, from the locations themselves. FindAllOf walks every object (about 27 ms on PK's world):
-- only when a compass icon's id is unknown, at most every SEARCH seconds.
local function locate()
    local now = os.clock()
    if now - searched < SEARCH then return end
    searched = now
    local found = {}
    for _, l in ipairs(FindAllOf("PalLocationPoint_BossTower") or {}) do
        if valid(l) then
            local name = typeName(l.BossTower)
            if name then towers[key(l.ID)] = name; found[#found + 1] = name end
        end
    end
    table.sort(found)
    once("Tower bosses: towers found: " .. (#found > 0 and table.concat(found, ", ") or "none"))
end

-- The boss types this player has beaten, Normal or Hard: the record the map's tower icon reads (TowerBossDefeatCount).
-- Its keys are "<boss type>_<difficulty>" (PK's game on his server, 2026-12-16: "GrassBoss_Normal=1", seven of eight).
local function beaten(context)
    local out = {}
    local record = asset(UTILITY):GetLocalRecordData(context)
    if not valid(record) then return out end
    local said = {}
    record.TowerBossDefeatCount.Items:ForEach(function(_, element)
        local e = element:get()
        local k = e.Key:ToString()
        said[#said + 1] = k .. "=" .. tostring(e.Value)
        if e.Value > 0 then
            for name in pairs(CHARACTERS) do if k:find(name, 1, true) then out[name] = true end end
        end
    end)
    table.sort(said)
    once("Tower bosses: defeat record: " .. (#said > 0 and table.concat(said, ", ") or "empty"))
    return out
end

-- The map's boss icon showing this boss, without the "?" of an unfound field boss; the check is set by the caller.
local function boss(context, name, at)
    local icon = asset(WIDGETS):Create(context, asset(ICON), asset(UTILITY):GetLocalPlayerController(context))
    assert(valid(icon), "Could not create a tower boss icon")
    local id = FName(CHARACTERS[name][pick])
    icon:SetBoss(id, 0, FName("None"), id, FName("None"), at, FName("None"))
    icon.Image_HiddenLocation:SetVisibility(Visibility.Collapsed)
    icon:SetVisibility(Visibility.HitTestInvisible)
    return icon
end
local function check(icon, on)
    icon.Image_ClearMark:SetVisibility(on and Visibility.HitTestInvisible or Visibility.Collapsed)
end
local function known(name, entry)
    if CHARACTERS[name] then return true end
    once("Tower bosses: no icon known for " .. name .. "; its tower keeps the game's glyph")
    entry.skip = true
end

-- A compass tower: the boss icon in the glyph's box, scaled as the field bosses' (boss_markers.lua).
local function dressCompass(c)
    local holder = c.holder
    local id = key(holder.MyLocationID)
    if not towers[id] then locate() end
    local name = towers[id]
    if not name or not known(name, c) then return end
    local icon = boss(holder, name, holder["Target Location"])
    local picture = holder.Image_Icon
    local box = picture.Slot
    local inner = picture:GetParent():AddChildToCanvas(icon)
    inner:SetPosition(box:GetPosition())
    inner:SetSize(box:GetSize())
    icon:SetRenderScale({X=SCALE, Y=SCALE})
    picture:SetVisibility(Visibility.Collapsed)
    c.icon, c.name, c.iconClass = icon, name, liveClass(icon)
    log("Tower bosses: compass icon made for " .. name)
end

-- A map tower whose boss is beaten: the boss icon over the glyph, at its place; the game's button stays under it.
local function dressMap(m, batch)
    local widget = m.widget
    -- Closing the map hides its widgets before the engine collects them. A reused widget
    -- can become visible again, so leave it eligible for the next tick.
    if not widget:IsVisible() then return end
    local name = typeName(widget.BossTower)
    if not name then return end
    batch.done = batch.done or beaten(widget)
    if not batch.done[name] or not known(name, m) then return end
    local glyph = widget.Icon
    local icon = boss(widget, name, widget.BossTower:K2_GetActorLocation())
    check(icon, true)
    glyph:GetParent():AddChildToCanvas(icon):SetLayout(glyph.Slot:GetLayout())
    glyph:SetVisibility(Visibility.Collapsed)
    m.icon = icon
end

-- One glyph's error leaves that glyph to the game and the others go on.
local function try(entry, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then
        entry.skip = true
        once("ERROR tower bosses, a glyph left to the game: " .. tostring(err))
    end
end

local function refreshMap(batch)
    for k, m in pairs(map) do
        if liveClass(m.widget) ~= m.class or (m.icon and not valid(m.icon)) then
            map[k] = nil
        elseif not m.icon and not m.skip then
            try(m, dressMap, m, batch)
        end
    end
end

local function tick()
    local batch = {} -- share one defeat record across the compass and map on this tick
    local here
    for k, c in pairs(compass) do
        local holder = c.holder
        if liveClass(holder) ~= c.class or (c.icon and liveClass(c.icon) ~= c.iconClass) then
            compass[k] = nil
        elseif holder.MyLocationID.A == MINE then
            compass[k] = nil -- a field boss of boss_markers.lua
        elseif not c.icon and not c.skip and holder.MyLocationID.A ~= 0 then
            if here == nil then
                local me = asset(UTILITY):GetPalmi(holder)
                here = valid(me) and me:K2_GetActorLocation() or false
            end
            if here then
                local at = holder["Target Location"]
                local dx, dy, dz = at.X - here.X, at.Y - here.Y, at.Z - here.Z
                if dx * dx + dy * dy + dz * dz < NEAR * NEAR then try(c, dressCompass, c) end
            end
        end
        if compass[k] == c and c.icon and c.shown ~= true then
            batch.done = batch.done or beaten(holder)
            local on = batch.done[c.name] == true
            if c.shown ~= on then check(c.icon, on); c.shown = on end -- a beaten boss stays beaten: not asked again
        end
    end
    if not queued then refreshMap(batch) end
end
local function guarded()
    local ok, err = pcall(tick)
    if not ok then once("ERROR tower bosses: " .. tostring(err)) end
end

local function remember(list, o, entry)
    entry.class = liveClass(o)
    if not entry.class then return end
    local address = o:GetAddress()
    list[address] = entry
    return address
end

return function(later, choice)
    pick = choice == "duo" and 2 or 1
    RegisterLoadMapPreHook(function()
        kept, towers, searched, compass, map = {}, {}, -math.huge, {}, {} -- the world being left (JEU.md)
        queued = false
    end)
    -- Each new glyph is remembered; the tick dresses it once its id or tower is set (the game sets them in the same
    -- frame). A map icon is looked at on the next frame too, so a beaten boss shows as the map opens.
    NotifyOnNewObject(COMPASS_ICON, function(o) remember(compass, o, {holder=o}) end)
    NotifyOnNewObject(MAP_ICON, function(o)
        -- The game builds the towers together. Schedule one pass for the whole group and
        -- let a new world schedule its own pass even if the old callback hasn't run yet.
        if not remember(map, o, {widget=o}) or queued then return end
        local current = map
        queued = true
        later(0, function()
            if map ~= current then return end
            queued = false
            refreshMap({})
        end)
    end)
    -- A mod loaded in the middle of a game finds the glyphs that already exist (one second after load: see main.lua).
    local initial = map
    later(1000, function()
        if map ~= initial then return end
        for _, o in ipairs(FindAllOf("WBP_IngameCompass_BossTower_C") or {}) do remember(compass, o, {holder=o}) end
        for _, o in ipairs(FindAllOf("WBP_Map_IconTower_C") or {}) do remember(map, o, {widget=o}) end
    end)
    LoopInGameThreadWithDelay(EVERY, guarded)
    log("Loaded: tower bosses on the compass, and on the map once beaten (" .. (pick == 2 and "duo" or "leader") .. ")")
end
