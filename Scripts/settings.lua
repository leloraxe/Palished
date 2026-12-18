-- Which features are on: config.lua in the mod folder, read once at load through config_file.lua.
-- A missing file, a missing line or a value other than true or false keeps the feature on, and says so in the log.
-- collectionCount is a display, not a switch: "all", "compact" or "off" (true means "all", false "off"); anything
-- else keeps "all". The Palished tab of Game Settings changes it while the game runs (see settings_tab.lua).
-- equipmentLayout is "normal" or "compact" (true and false, as 1.5.0-beta wrote it, mean "normal"). The minimap's settings
-- are words (config_file.lua); the minimap starts off, and the log says its shape alone.
local Config = require("config_file")
local log = require("palished").log
local settings = Config.read(function(reason) log("Config: " .. reason) end)
local off = {}
for _, name in ipairs(Config.ALL) do
    if (not settings[name] or settings[name] == "off") and not name:find("^minimap") then off[#off + 1] = name end
end
log("Config: " .. (#off == 0 and "every feature on" or "off: " .. table.concat(off, ", "))
    .. "; effigies " .. settings.collectionCount .. (settings.equipmentLayout == "compact" and "; equipment compact" or "")
    .. "; minimap " .. settings.minimap)
return settings
