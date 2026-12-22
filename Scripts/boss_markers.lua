-- Compass: field bosses and bounties near the player, drawn with the world map's own boss icon.
-- The list is the map's own (DT_BossSpawnerLoactionData, read as WBP_Map_Base "Setup Boss Icon" does); each boss
-- in range gets the map's WBP_Map_IconBoss, so it shows exactly what the map shows: "?" while its place is hidden,
-- the boss's picture once found, the game's blue check once defeated. A horned-skull badge (the game's
-- T_icon_compass_boss) sits at the check's corner while the boss is found and not defeated. Palworld 1.1 removed that
-- picture from the game (in the 1.0.5 paks, not in 1.1's: read 2026-12-15; the game's own boss widgets never used it):
-- without it the icons show with no badge, the rest unchanged, said once per world.
-- The compass places it: the icon goes into its CustomMarkerMap, whose entries the compass shows within their own
-- distance (GetVisibleIcons, every second) and slides along the bar (Update Icon). The distance is the
-- fast-travel statue's: DT_LocationUIData gives PointFastTravel a displayLength of 300 m.
-- Holder: WBP_IngameCompass_BossTower (the compass arrow and the distance text; its tower picture is hidden).
-- In a randomizer world the icon shows the boss the world really has: PalRandomizerManager's GetBossRemap names the
-- spawner whose boss was moved to this spot (a player's report on Nexus, 2026-11-30: the compass showed the usual
-- Alpha in a random world).
-- Not handled: oil rigs (no boss picture on the map).
local Palished = require("palished")
local valid, live, same, log, Visibility = Palished.valid, Palished.live, Palished.same, Palished.log, Palished.Visibility
local Bosses = require("bosses")
local COMPASS = "/Game/Pal/Blueprint/UI/UserInterface/InGame/Compass/WBP_Ingame_Compass.WBP_Ingame_Compass_C"
local HOLDER = "/Game/Pal/Blueprint/UI/UserInterface/InGame/Compass/WBP_IngameCompass_BossTower.WBP_IngameCompass_BossTower_C"
local ICON = "/Game/Pal/Blueprint/UI/UserInterface/Map/WBP_Map_IconBoss.WBP_Map_IconBoss_C"
local SKULL = "/Game/Pal/Texture/UI/InGame/T_icon_compass_boss.T_icon_compass_boss"
local WIDGETS = "/Script/UMG.Default__WidgetBlueprintLibrary"
local UTILITY = "/Script/Pal.Default__PalUtility"
local IMAGE = "/Script/UMG.Image"
local RANGE = 300 -- m: the statue's compass distance; the compass hides the icon beyond it
local NEAR, FAR = 35000, 45000 -- cm: an icon is made inside NEAR and given back beyond FAR
local SCALE = 0.75 -- the map icon's 64-unit frame in the compass's 48-unit icon box
local EVERY = 1000 -- ms

local view -- independent compass rows and name index
local bosses -- {name, character, level, at={X,Y,Z}, map, id} for each row, read once
local compass, made, failure = nil, {}, nil -- made: boss index -> {holder, icon, badge, done, mark}
local doubt -- the randomizer's last error, said once
local utility, widgets, image
-- Game assets (/Game/...) by path, kept: finding one by its path with StaticFindObject costs 17 to 27 ms in this game,
-- and each boss icon took 16 to 51 ms with its two class lookups (PK's logs, 2026-11-28 to 12-02; JEU.md). LoadAsset
-- gives the one in memory in about 0.2 ms, or reads it again once the engine let it go. Forgotten when a map loads:
-- a handle from another world can pass IsValid (JEU.md).
local kept = {}
local clock = os.clock -- wall time in seconds in the game's runtime, for the "made" line
local function text(v) if type(v) == "string" then return v end return v:ToString() end
local function game(path)
    local o = kept[path]
    if valid(o) then return o end
    o = LoadAsset(path)
    assert(valid(o), "Unavailable: " .. path)
    kept[path] = o
    return o
end
-- The badge's picture, or nil when this game version has none (Palworld 1.1): an icon is then made without a badge.
local noSkull = false
local function skull()
    if noSkull then return nil end
    local o = kept[SKULL]
    if valid(o) then return o end
    o = LoadAsset(SKULL)
    if valid(o) then kept[SKULL] = o; return o end
    noSkull = true
    log("Compass: the boss badge's picture (T_icon_compass_boss) is not in this game version; boss icons show without it")
end
local function asset(path) -- /Script objects: found by path without that cost
    local o = StaticFindObject(path)
    if not valid(o) then o = LoadAsset(path) end
    assert(valid(o), "Unavailable: " .. path)
    return o
end

-- The compass keeps every native row and its own stable marker IDs.
local function read(context)
    view = Bosses.view(false)
    local ok, data = pcall(function() return utility:GetLocalWorldMapData(context) end)
    if ok then Bosses.maps(view, data) end
    for i, b in ipairs(view.list) do b.id = {A=0x50616C69, B=0x73686564, C=0x426F7373, D=i} end
    log("Compass: " .. #view.list .. " bosses read from the map's list")
    return view.list
end
local function randomized(name)
    return Bosses.remap(name, compass, utility, view.byName, function(err)
        if doubt ~= err then
            doubt = err
            log("Compass: randomizer not readable, the usual boss is shown (" .. err .. ")")
        end
    end)
end

local function drop(i)
    local m = made[i]
    made[i] = nil
    if valid(compass) then compass.CustomMarkerMap:Remove(bosses[i].id) end
    if valid(m.holder) then m.holder:RemoveFromParent() end
end

-- Asks the map icon its state, then shows the badge on a found boss not yet defeated. Writes only on a change.
local function refresh(m)
    if m.done then return end
    m.icon:UpdateBossIconState()
    local done = m.icon["Is Defeated"] == true
    local hidden = m.icon.Image_HiddenLocation:GetVisibility() ~= Visibility.Collapsed
    local mark = not done and not hidden
    if m.mark ~= mark then
        if m.badge then m.badge:SetVisibility(mark and Visibility.HitTestInvisible or Visibility.Collapsed) end
        m.mark = mark
    end
    m.done = done -- the defeat record is kept for good: the icon is not asked again
end

local function make(i)
    local started = clock()
    local b = bosses[i]
    local pc = utility:GetLocalPlayerController(compass)
    local holder = widgets:Create(compass, game(HOLDER), pc)
    local icon = widgets:Create(compass, game(ICON), pc)
    assert(valid(holder) and valid(icon), "Could not create the boss icon")
    local m = {holder=holder, icon=icon, map=b.map}
    made[i] = m
    -- the holder, set up as the compass sets up a custom marker ("Add Custom Marker")
    holder:SetTargetLocation(b.at, false)
    holder:SetLocationID(b.id)
    holder:SetVisibility(Visibility.Collapsed)
    holder:SetDisplayDistance(RANGE)
    compass.CustomMarkerMap:Add(b.id, holder)
    local slot = compass.IconCanvas:AddChildToCanvas(holder)
    slot:SetAnchors({Minimum={X=0.5, Y=0}, Maximum={X=0.5, Y=0}})
    slot:SetPosition({X=0, Y=0})
    -- the map icon, in the holder's picture box
    local picture = holder.Image_Icon
    local box = picture.Slot
    local inner = picture:GetParent():AddChildToCanvas(icon)
    inner:SetPosition(box:GetPosition())
    inner:SetSize(box:GetSize())
    picture:SetVisibility(Visibility.Collapsed)
    local random = randomized(b.name) or {}
    icon:SetBoss(FName(random.character or b.character), b.level, FName(random.spawner or b.name),
        FName(b.character), FName(b.name), b.at, FName(b.map or "None"))
    icon:SetRenderScale({X=SCALE, Y=SCALE})
    icon:SetVisibility(Visibility.HitTestInvisible)
    -- the badge, at the place and size of the map icon's own check, when the game has its picture
    -- The texture is held only by our badges: the game collects it at the title screen and once every badge is given
    -- back. A dead handle here would write into freed memory (client crashes of 2026-11-28), so it is taken again.
    local texture = skull()
    if texture then
        local check = icon.Image_ClearMark
        image = valid(image) and image or StaticFindObject(IMAGE)
        local badge = StaticConstructObject(image, icon.WidgetTree, FName("PalishedBossBadge"))
        assert(valid(badge), "Could not create the boss badge")
        m.badge = badge
        badge:SetBrushFromTexture(texture, false)
        badge:SetVisibility(Visibility.Collapsed)
        local corner, place = check:GetParent():AddChildToCanvas(badge), check.Slot
        corner:SetLayout(place:GetLayout())
    end
    refresh(m)
    log("Compass: boss icon made for " .. b.name .. (random.character and " (randomizer: " .. random.character .. ")" or "")
        .. (m.done and " (defeated)" or m.mark and "" or " (hidden)") .. " in "
        .. math.floor((clock() - started) * 1000 + 0.5) .. " ms")
end

local function tick()
    if failure then return end -- stopped after an error, until the next compass
    if not valid(compass) then
        compass, made = nil, {}
        return
    end
    local me = utility:GetPalmi(compass)
    if not valid(me) then return end
    local here = me:K2_GetActorLocation()
    bosses = bosses or read(compass)
    local data = utility:GetLocalWorldMapData(compass)
    Bosses.maps(view, data)
    local map = valid(data) and text(data:GetCurrentPlayMapName()) or false
    for i, b in ipairs(bosses) do
        local dx, dy, dz = b.at.X - here.X, b.at.Y - here.Y, b.at.Z - here.Z
        local d = dx * dx + dy * dy + dz * dz
        local m = made[i]
        if m and (not valid(m.holder) or not valid(m.icon) or d > FAR * FAR
            or m.map ~= b.map or (map and b.map and b.map ~= map)) then
            drop(i)
        elseif m then
            refresh(m)
        elseif d < NEAR * NEAR then
            if not map or not b.map or b.map == map then make(i) end
        end
    end
end
local function guarded()
    local ok, err = pcall(tick)
    if ok then return end
    for i in pairs(made) do pcall(drop, i) end
    made = {}
    failure = tostring(err)
    log("ERROR compass bosses, off until the next world load: " .. failure)
end

local function adopt(o)
    if not live(o) or same(compass, o) then return end
    for i in pairs(made) do pcall(drop, i) end
    compass, made, failure = o, {}, nil
    utility = utility or asset(UTILITY)
    widgets = widgets or asset(WIDGETS)
    skull() -- loaded here, out of the game's call; nil on Palworld 1.1
    bosses = bosses or read(o)
    guarded()
end

-- The icons are put as the compass sets itself up (PK, 2026-12-10: Palished's parts "load up" where the vanilla
-- renders instantly). The compass's Setup binds its own markers and starts the 1 s timer whose GetVisibleIcons shows
-- them (WBP_Ingame_Compass bytecode). Ours are made on the tick after that Setup, not inside it: making them loads
-- pictures (LoadAsset), and PK's game froze on 10 Dec 2026 with a load inside the inventory's Setup (collection_count.lua).
-- A tick later they are still in its CustomMarkerMap a second before that first showing, and come up with the game's own.
local SETUP = COMPASS .. ":Setup"
local hooked = false
local defer -- main.lua's game-thread timer
local generation = 0
local function opened(context)
    local o, world = context:get(), generation
    defer(0, function()
        if world ~= generation then return end
        local ok, err = pcall(adopt, o)
        if not ok then log("ERROR compass bosses: " .. tostring(err)) end
    end)
end
local function installHook()
    -- RegisterHook looks the function up itself and refuses one whose package is not loaded yet: one lookup of the
    -- /Game path (about 17 ms in this game, JEU.md), not two, and none once hooked.
    if not hooked then hooked = pcall(RegisterHook, SETUP, opened) end
end

return function(later)
    defer = later
    RegisterLoadMapPreHook(function()
        generation = generation + 1
        kept, image, noSkull = {}, nil, false -- handles of the world being left (JEU.md)
        compass, made, failure, bosses, view, doubt = nil, {}, nil, nil, nil, nil
    end)
    NotifyOnNewObject(COMPASS, function(o)
        installHook() -- the class exists once its first compass does: before that compass's Setup
        local world = generation
        later(1000, function() if world == generation then installHook(); adopt(o) end end) -- after its Setup has bound its own markers
    end)
    -- A mod loaded in the middle of a game finds the compass that already exists (one second after load: see main.lua).
    later(1000, function()
        installHook()
        for _, o in ipairs(FindAllOf("WBP_Ingame_Compass_C") or {}) do adopt(o) end
    end)
    LoopInGameThreadWithDelay(EVERY, guarded)
    log("Loaded: compass boss icons within " .. RANGE .. " m (the map's own icon; skull until defeated)")
end
