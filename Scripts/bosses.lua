-- Native field-boss data shared by compass and minimap. Only plain, world-scoped
-- data is cached here; callers own their row copies and all presentation state.
local valid = require("palished").valid
local LIST = "/Game/Pal/DataTable/UI/DT_BossSpawnerLoactionData.DT_BossSpawnerLoactionData"
local rows, remaps
local M = {}
local function text(v) if type(v) == "string" then return v end return v:ToString() end
local function vector(v) return {X=v.X, Y=v.Y, Z=v.Z} end
local function reset() rows, remaps = nil, {} end
reset()
RegisterLoadMapPreHook(reset)

function M.view(unique)
    if not rows then
        local source = LoadAsset(LIST)
        assert(valid(source), "Unavailable: " .. LIST)
        local fresh = {}
        source:ForEachRow(function(_, row)
            local name = text(row.SpawnerID)
            if not name:lower():find("oilrig", 1, true) then
                fresh[#fresh + 1] = {name=name, character=text(row.CharacterID), level=row.Level, at=vector(row.Location)}
            end
        end)
        rows = fresh -- a failed traversal never publishes a partial list
    end
    local list, byName, seen = {}, {}, {}
    for _, row in ipairs(rows) do
        local key = "boss " .. row.name .. " " .. row.at.X .. " " .. row.at.Y
        if not unique or not seen[key] then
            seen[key] = true
            local b = {key=key, name=row.name, character=row.character, level=row.level, at=vector(row.at)}
            list[#list + 1] = b
            if not unique or not byName[b.name] then byName[b.name] = b end
        end
    end
    return {list=list, byName=byName}
end

-- A compass may precede the map data. Fill only missing names and retry later.
function M.maps(view, data)
    if view.mapsReady or not valid(data) then return end
    for _, b in ipairs(view.list) do
        if not b.map then b.map = text(data:GetMapNameByWorldLocation(b.at)) end
    end
    view.mapsReady = true
end

-- Cache only successful native answers, including an unchanged spawner. A missing
-- manager or a failed call can recover on the next icon, independently of either UI.
function M.remap(name, context, utility, byName, report)
    local ok, answer = pcall(function()
        local to = remaps[name]
        if to == nil then
            local manager = utility:GetRandomizerManager(context)
            if not valid(manager) then return nil end
            to = text(manager:GetBossRemap(FName(name)))
            if to == name or to == "None" then to = false end
            if to and not byName[to] then error("unknown boss " .. to) end
            remaps[name] = to
        end
        if not to then return nil end
        local row = assert(byName[to], "unknown boss " .. to)
        return {character=row.character, spawner=to}
    end)
    if ok then return answer end
    report(tostring(answer))
end
return M
