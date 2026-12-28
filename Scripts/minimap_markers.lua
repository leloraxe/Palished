-- Journal notes use row keys. Relics use instance GUIDs. Both stay in the
-- world after pickup, and the client's record can arrive later than the HUD.
local Palished = require("palished")
local Collections = require("collections")
local UTILITY = "/Script/Pal.Default__PalUtility"
local LEVEL = "/Game/Pal/Blueprint/MapObject/Object/LevelObject/BP_LevelObject_"
local function guid(g)
    return string.format("%08X%08X%08X%08X", g.A & 0xffffffff, g.B & 0xffffffff, g.C & 0xffffffff, g.D & 0xffffffff)
end

-- Read only enabled categories. Keep confirmed pickups through partial reads.
local function read(panel, once)
    panel.recordAt = panel.now
    local ok, rec = pcall(function() return StaticFindObject(UTILITY):GetLocalRecordData(panel.pc) end)
    if not ok or not rec then return once("Minimap: waiting for the collection record") end
    local function remember(_, element)
        local item = element:get()
        if item.Value == true then panel.record[item.Key:ToString()] = true end
    end
    local function flags(key) rec[key].Items:ForEach(remember) end
    local function collect(key)
        if not pcall(flags, key) then once("Minimap: could not read " .. key) end
    end
    if panel.layout.notes then collect("NoteObtainForInstanceFlag") end
    if panel.layout.effigies then
        for _, relic in ipairs(Collections.relics) do collect(relic.flag) end
    end
end

local function picked(panel, r, note, once)
    if r.obj.bPickedInClient == true then return true end
    if not r.id then r.id = note and r.obj.NoteRowName.Key:ToString() or guid(r.obj.LevelObjectInstanceId) end
    panel.record = panel.record or {}
    if not panel.record[r.id] and (not panel.recordAt or panel.now - panel.recordAt >= 5000) then read(panel, once) end
    return panel.record[r.id] == true
end

local function matches(r, layout)
    if not layout.effigyKind and not layout.excluded then return true end
    if r.kind == nil then r.kind = r.obj.RelicType or false end
    return (not layout.effigyKind or layout.effigyKind == r.kind) and not (layout.excluded and layout.excluded[r.kind])
end

return function(picture, once)
    local M = {}
    local function tracker(kind)
        local class = "PalLevelObject" .. kind
        local group = {}
        local function add(o)
            if group.actors and Palished.live(o) then group.actors[o:GetAddress()] = {obj = o} end
        end
        -- Only signal the next HUD step. Never import a texture or touch a widget in a Blueprint hook.
        local function changed() if group.actors then M.dirty = true end end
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
        return group
    end
    local notes, relics = tracker("Note"), tracker("Relic")
    function M.reset(layout)
        if not layout or not layout.notes then notes.actors = nil end
        if not layout or not layout.effigies then relics.actors = nil end
        M.dirty = false
    end
    function M.near(panel, at, reach, note)
        local layout, found = panel.layout, {}
        local mode = note and layout.notes or layout.effigies
        local actors = (note and notes or relics).list()
        for address, r in pairs(actors) do
            if not Palished.valid(r.obj) then
                actors[address] = nil
            else
                if not r.x then
                    local w = r.obj:K2_GetActorLocation()
                    if w.X ~= 0 or w.Y ~= 0 then r.x, r.y = w.X, w.Y end
                end
                if r.x then
                    local dx, dy = r.x - at.X, r.y - at.Y
                    local d = dx * dx + dy * dy
                    if d <= reach * reach and (note or matches(r, layout))
                        and (mode ~= "missing" or not picked(panel, r, note, once)) then
                        found[#found + 1] = {key=address, x=r.x, y=r.y, z=4, d=d, size=layout.effigyIcon, source=r}
                    end
                end
            end
        end
        -- Apply collection and species filters before selecting the nearest 32 relics.
        if not note and #found > 32 then
            table.sort(found, function(a, b) return a.d < b.d end)
            while #found > 32 do found[#found] = nil end
        end
        for _, f in ipairs(found) do
            local r = f.source
            f.state = mode ~= "missing" and picked(panel, r, note, once)
            if note then f.texture = Collections.noteIcon
            else
                if r.kind == nil then r.kind = r.obj.RelicType or false end
                f.texture, f.secret = picture(r.kind, not f.state and mode == "secret")
            end
        end
        return found
    end
    return M
end
