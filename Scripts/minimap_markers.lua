-- One actor registry, pickup record and discovery history per local world.
-- Only the displays decide how many widgets to draw and which textures to load.
local P = require("palished")
local Collections = require("collections")
local Discovery = require("effigy_discovery")
local UTILITY = "/Script/Pal.Default__PalUtility"
local LEVEL = "/Game/Pal/Blueprint/MapObject/Object/LevelObject/BP_LevelObject_"
local VISIT = 15000 -- cm. Independent of minimap zoom and compass range.
local function guid(g)
    return string.format("%08X%08X%08X%08X", g.A & 0xffffffff, g.B & 0xffffffff, g.C & 0xffffffff, g.D & 0xffffffff)
end

local function kind(r)
    if r.kind == nil then r.kind = r.obj.RelicType or false end
    return r.kind
end
local function matches(r, layout)
    if not layout.effigyKind and not layout.excluded then return true end
    kind(r)
    return (not layout.effigyKind or layout.effigyKind == r.kind) and not (layout.excluded and layout.excluded[r.kind])
end

return function(once)
    local M = {revision = 0}
    local history, lastVisit, record = Discovery(once), nil, {}
    local function changed()
        M.revision, M.dirty = M.revision + 1, true
    end
    local function tracker(kind)
        local class = "PalLevelObject" .. kind
        local group = {}
        local function add(o)
            if group.actors and P.live(o) then group.actors[o:GetAddress()] = {obj=o} end
        end
        function group.list()
            if not group.actors then
                if not group.watched then
                    NotifyOnNewObject("/Script/Pal." .. class, add)
                    group.watched = true
                end
                group.actors = {}
                for _, o in ipairs(FindAllOf(class) or {}) do add(o) end
            end
            if not group.tried and next(group.actors) then
                group.tried = true
                local path = LEVEL .. kind .. ".BP_LevelObject_" .. kind .. "_C:OnUpdatePickupStatus"
                if not pcall(RegisterHook, path, changed) then
                    once("Minimap: " .. kind .. " pickup event unavailable, using periodic updates")
                end
            end
            return group.actors
        end
        -- Journal notes use row keys. Relics use instance GUIDs. Confirmed
        -- pickups survive partial reads while the player record replicates.
        function group.read(pc, now)
            if group.readAt and now - group.readAt < 5000 then return end
            group.readAt = now
            local ok, rec = pcall(function() return StaticFindObject(UTILITY):GetLocalRecordData(pc) end)
            if not ok or not rec then return once("Minimap: waiting for the collection record") end
            local function remember(_, element)
                local item = element:get()
                if item.Value == true then record[item.Key:ToString()] = true end
            end
            local function flags(key) rec[key].Items:ForEach(remember) end
            local function collect(key)
                if not pcall(flags, key) then once("Minimap: could not read " .. key) end
            end
            if kind == "Note" then collect("NoteObtainForInstanceFlag")
            else for _, relic in ipairs(Collections.relics) do collect(relic.flag) end end
        end
        return group
    end
    local notes, relics = tracker("Note"), tracker("Relic")
    function M.travel()
        notes.actors, relics.actors, notes.readAt, relics.readAt = nil, nil, nil, nil
        history, lastVisit, record = Discovery(once), nil, {}
        changed()
    end
    function M.reset(layout)
        if not (layout and layout.notes or M.otherNotes) then notes.actors = nil end
        if not (layout and layout.effigies or M.otherEffigies) then relics.actors = nil end
        M.dirty = false
    end

    local function visitDue(now) return not lastVisit or now - lastVisit >= 500 end
    local function hidden() return false end
    -- The map may be the only display tracking discoveries, even when closed.
    function M.visit(pc, now, at)
        if M.discover and visitDue(now) then
            M.query({layout={effigies="secret"}, now=now, pc=pc}, at, false, hidden)
        end
    end

    -- No engine calls for cached positions outside the requested area.
    function M.query(panel, at, note, inside)
        local layout, found = panel.layout, {}
        local mode = layout[note and "notes" or "effigies"]
        if not mode or mode == "off" then return found end
        local group = note and notes or relics
        local actors = group.list()
        local visit = not note and (mode == "secret" or M.discover) and visitDue(panel.now)
        if visit then
            lastVisit = panel.now
            history.sync(panel.pc)
        end
        for address, r in pairs(actors) do
            if not r.x then
                if not P.valid(r.obj) then actors[address] = nil
                else
                    local w = r.obj:K2_GetActorLocation()
                    if w.X ~= 0 or w.Y ~= 0 then r.x, r.y, r.z = w.X, w.Y, w.Z or 0 end
                end
            end
            if r.x then
                local dx, dy = r.x - at.X, r.y - at.Y
                local d = dx * dx + dy * dy
                local nearby = visit and d <= VISIT * VISIT
                local visible = inside(r, d)
                if nearby or visible then
                    if not P.valid(r.obj) then actors[address] = nil
                    else
                        if not r.id then r.id = note and r.obj.NoteRowName.Key:ToString() or guid(r.obj.LevelObjectInstanceId) end
                        if nearby and history.visit(r.id) then changed() end
                        if visible and (note or matches(r, layout)) then
                            local livePickup = r.obj.bPickedInClient == true
                            if not livePickup and not record[r.id] then group.read(panel.pc, panel.now) end
                            local picked = livePickup or record[r.id] == true
                            local hide = mode == "missing" or (not note and layout.hidePicked)
                            if not (hide and picked) and (mode ~= "secret" or picked or history.seen[r.id]) then
                                found[#found + 1] = {key=address, x=r.x, y=r.y, z=4, d=d, size=layout.effigyIcon,
                                    source=r, note=note, state=picked, secret=not picked and mode=="secret"}
                            end
                        end
                    end
                end
            end
        end
        if visit then history.sync(panel.pc) end
        return found
    end
    M.kind = kind
    function M.near(panel, at, reach, note, picture)
        local found = M.query(panel, at, note, function(_, d) return d <= reach * reach end)
        if not note and #found > 32 then
            table.sort(found, function(a, b) return a.d < b.d end)
            while #found > 32 do found[#found] = nil end
        end
        for _, f in ipairs(found) do
            if note then f.texture = Collections.noteIcon
            else f.texture, f.secret = picture(kind(f.source), f.secret) end
        end
        return found
    end
    return M
end
