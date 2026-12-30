-- Use the map's native boss widget for discovery and defeat state. Register
-- it in CustomMarkerMap so the compass handles range and movement. Randomized
-- worlds resolve the actual spawner through bosses.lua. Oil rigs lack portraits.
-- The optional skull badge texture is missing in Palworld 1.1.
local Palished = require("palished")
local valid, live, same, log, Visibility = Palished.valid, Palished.live, Palished.same, Palished.log, Palished.Visibility
local Bosses = require("bosses")
local Compass = require("compass_slot")
local COMPASS, HOLDER = Compass.class, Compass.holder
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
-- Cache expensive asset lookups per world. A handle can survive its original object.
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
    Compass.remove(compass, m.holder, bosses[i].id)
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
    Compass.attach(compass, holder, b.id, b.at, RANGE)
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
    -- The game can collect the texture after the last badge is released. Recheck it before use.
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

-- Defer asset loading until Setup returns to avoid a game-thread freeze.
-- The next tick still precedes the compass's first visibility update.
local SETUP = COMPASS .. ":Setup"
local hooks = Palished.hooks()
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
    hooks.bind(SETUP, opened)
end

return function(later)
    defer = later
    RegisterLoadMapPreHook(function()
        generation = generation + 1
        kept, image, noSkull = {}, nil, false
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
