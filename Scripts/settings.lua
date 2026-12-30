-- Load defaults and legacy values through config_file. An explicit Off must survive reloads.
local Config = require("config_file")
local log = require("palished").log
local settings = Config.read(function(reason) log("Config: " .. reason) end)
local off = {}
for _, name in ipairs(Config.ALL) do
    if (not settings[name] or settings[name] == "off" or settings[name] == "disabled") and not Config.live[name] then off[#off + 1] = name end
end
log("Config: " .. (#off == 0 and "all other features on" or "off: " .. table.concat(off, ", "))
    .. "; effigies " .. settings.collectionCount .. (settings.equipmentLayout == "compact" and "; equipment compact" or "")
    .. "; minimap " .. settings.minimap)
return settings
