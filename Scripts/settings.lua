-- Which features are on: config.lua in the mod folder, read once at load.
-- A missing file, a missing line or a value other than true or false keeps the feature on, and says so in the log.
-- collectionCount is a display, not a switch: "all", "compact" or "off" (true means "all", false "off"); anything
-- else keeps "all". The Palished tab of Game Settings changes it while the game runs (see settings_tab.lua).
local NAMES = {"repairKeys", "durabilityBar", "unarmedTile", "equipmentLayout", "craftRing", "craftTime",
    "compassSupplyDrops", "compassBosses", "bedCount", "collectionCount", "settingsTab"}
local function log(s) print("[Palished] " .. tostring(s) .. "\n") end
local settings, known = {}, {}
for _, name in ipairs(NAMES) do settings[name], known[name] = true, true end
local DISPLAYS = {all = true, compact = true, off = true}
settings.collectionCount = "all"

local source = debug.getinfo(1, "S").source:gsub("^@", "")
local root, sep = source:match("^(.*)([/\\])[Ss]cripts[/\\][^/\\]+$")
local file = root and root .. sep .. "config.lua"
local present = file and io.open(file, "rb")
if not present then
    log("Config: config.lua not found next to the scripts; every feature on")
    return settings
end
present:close()
local ok, values = pcall(function() return assert(loadfile(file))() end)
if not ok or type(values) ~= "table" then
    log("Config: config.lua could not be read (" .. tostring(ok and "not a table" or values) .. "); every feature on")
    return settings
end
for name, value in pairs(values) do
    if not known[name] then
        log("Config: unknown setting " .. tostring(name) .. " ignored")
    elseif name == "collectionCount" then
        if value == true or value == false then
            settings[name] = value and "all" or "off"
        elseif DISPLAYS[value] then
            settings[name] = value
        else
            log("Config: collectionCount must be \"all\", \"compact\" or \"off\"; kept \"all\"")
        end
    elseif value == false then
        settings[name] = false
    elseif value ~= true then
        log("Config: " .. name .. " must be true or false; kept on")
    end
end
local off = {}
for _, name in ipairs(NAMES) do if not settings[name] or settings[name] == "off" then off[#off + 1] = name end end
log("Config: " .. (#off == 0 and "every feature on" or "off: " .. table.concat(off, ", "))
    .. "; effigies " .. settings.collectionCount)
return settings
