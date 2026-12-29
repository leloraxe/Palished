-- One append-only list of visited relic GUIDs per character. The game's Common
-- container belongs to that character in that world. Never write to a save.
local P = require("palished")
local EMPTY = string.rep("0", 32)
local function fileFor(pc)
    local data = StaticFindObject("/Script/Pal.Default__PalUtility"):GetLocalInventoryData(pc)
    if not P.valid(data) then return end
    local g = data.MyInventoryInfo.CommonContainerId.ID
    if g.A == 0 and g.B == 0 and g.C == 0 and g.D == 0 then return end
    local file = P.modFile("discovered-" .. P.guidKey(data.MyInventoryInfo.CommonContainerId):gsub(":", "_") .. ".txt")
    return file
end

return function(once)
    local seen, pending, file, unavailable = {}, {}
    local function flush(pc)
        if unavailable then return end
        if not file then
            file = fileFor(pc)
            if not file then return end
            local input = io.open(file, "r")
            if input then
                for id in input:lines() do
                    if #id == 32 and id:match("^%x+$") then seen[id] = true end
                end
                input:close()
            end
        end
        if #pending == 0 then return end
        local output = assert(io.open(file, "a"))
        local ok = output:write(table.concat(pending, "\n"), "\n")
        assert(output:close() and ok)
        pending = {}
    end
    return {
        sync = function(pc)
            if not pcall(flush, pc) then
                unavailable = true
                once("Effigies: discovery history unavailable, keeping visits for this session")
            end
        end,
        visit = function(id)
            if not id or id == EMPTY or seen[id] then return end
            seen[id] = true
            pending[#pending + 1] = id
            return true
        end,
        seen = seen,
    }
end
