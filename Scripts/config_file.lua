-- config.lua as a file: where it is, what it holds, and writing new values into it. The one reader of config.lua:
-- settings.lua reads the switches at load through it, the Palished tab of the Mod Settings menu reads and writes them.
-- Reading gives each feature's value: true or false, or for a choice one of its words (M.CHOICES): collectionCount "all",
-- "compact" or "off"; equipmentLayout "normal" or "compact" (choices that were switches read true and false as M.SWITCHED
-- says); a missing file, line or a wrong value gives the feature's default (on, or the choice's first word), and is said
-- through `say` when one is given. A foodLayout line (a test build's, 2026-12-12, never released) is read quietly:
-- "compact" there, with equipmentLayout on, is the compact layout.
-- Writing changes only the values of the lines it knows, keeping every comment where it was; a line missing from the
-- file is added before the closing brace; a missing file is written whole. The new text goes to config.lua.new first,
-- then takes config.lua's place.
local Palished = require("palished")
local M = {}
-- the rows of the Palished tab of the Mod Settings menu
M.NAMES = {"repairKeys", "durabilityBar", "unarmedTile", "equipmentLayout", "ammoSlot", "ammoExtraSlot", "missedSpheres",
    "craftRing", "craftTime", "compassSupplyDrops", "compassBosses", "towerBosses", "collectionCount"}
-- These rows apply as soon as the player saves the tab.
M.MINIMAP = {"minimap", "minimapTurn", "minimapSize", "minimapZoom", "minimapFlyZoom", "minimapEnlarge",
    "minimapMarkers", "minimapPlace", "minimapOffsetX", "minimapOffsetY", "minimapPanels", "minimapOpacity", "minimapInfo",
    "minimapEffigies", "minimapEffigyKind", "minimapNotes", "minimapDungeons", "minimapBosses", "minimapPals", "minimapUnderground",
    "minimapPlaceIcons", "minimapEffigyIcons", "minimapCollectedGrey", "minimapCollectedFade", "minimapPalIcons", "minimapFrameColor", "minimapTint",
    "minimapBattle", "minimapBattleColor", "minimapSmooth"}
-- RelicType order, starting with Lifmunk (0).
M.EFFIGY_NAMES = {"Lifmunk", "Lamball", "Pengullet", "Munchill", "Rooby", "Herbil", "Tanzee", "Depresso", "Cattiva",
    "Lunaris", "Relaxaurus", "Yakumo"}
for _, name in ipairs(M.EFFIGY_NAMES) do
    M.MINIMAP[#M.MINIMAP + 1] = "minimapShow" .. name
end
for _, key in ipairs(M.MINIMAP) do M.NAMES[#M.NAMES + 1] = key end
-- Every row plus settingsTab, which the menu does not show (it would turn itself off).
M.ALL = {table.unpack(M.NAMES)}
M.ALL[#M.ALL + 1] = "settingsTab"
-- the settings that take a word, first word the default: the effigy display, and the equipment screen's layout (PK,
-- 2026-12-12: "two modes, normal and compact": "normal", his aligned columns; "compact", the Nexus player's packed screen;
-- a third, the game's own places, was dropped the same day: with the ammo slot it looked like Normal, PK: "Normal et
-- Compact")
-- the tower bosses' picture on the compass and the map (PK, 2026-12-16: "offer the player to choose"): "leader", the tower
-- leader's portrait, PK's pick; "duo", the Pal with its leader; "off"
-- the minimap (PK, 2026-12-17: "fairly customisable", north up by default, "configurable with user direction"): off as the
-- game has none; its shape, direction, size, zoom (m from the centre to the edge), place, opacity (%) and its text; the
-- effigies, "secret" (a dark grey shape until picked up, then its picture with a check) or "shown" (each its kind's picture;
-- PK, 20 Dec 2026, for a player who could not tell them apart), and which kind, all or one (the Pals of the 12 kinds the
-- world holds, in EPalRelicType's order: Mimog's has none in it), the wild Pals, and underground the floor seen from
-- above, "view": off as the game shows none of them. Its look (PK, 2026-12-18): each kind of icon's size, places as large
-- as a Pal's portrait at "medium"; the frame and text's colour, the map picture's tint; the battle lines, two lines that
-- sweep it while the fight music plays, on as PK asked ("if the player wants to disable"), and their colour; how often it
-- moves, every frame by default ("by default I'd raise it to have a smooth map")
M.CHOICES = {collectionCount = {"all", "compact", "off"}, equipmentLayout = {"normal", "compact"},
    towerBosses = {"leader", "duo", "off"}, minimap = {"off", "round", "square"}, minimapTurn = {"north", "turn"},
    minimapSize = {"medium", "large", "xlarge", "xsmall", "small"}, minimapZoom = {"medium", "near", "far"},
    minimapFlyZoom = {"off", "150", "300", "450", "600"}, minimapEnlarge = {"off", "h", "leftalt", "rightalt", "mouse5"},
    minimapMarkers = {"nearby", "off", "edge"},
    minimapPlace = {"topleft", "topright", "bottomleft", "bottomright", "left", "right"},
    minimapOffsetX = {"0", "50", "100", "150", "200", "300", "400", "500"}, minimapOffsetY = {"0", "50", "100", "150", "200", "300", "400", "500"}, minimapPanels = {"game", "below"}, minimapOpacity = {"100", "80", "60"},
    minimapCollectedGrey = {"light", "medium", "strong", "off"},
    minimapCollectedFade = {"light", "medium", "strong", "off"},
    minimapNotes = {"off", "shown", "missing"},
    minimapInfo = {"both", "coordinates", "region", "off"}, minimapEffigies = {"off", "secret", "shown", "missing"},
    minimapEffigyKind = {"all", "lifmunk", "lamball", "pengullet", "munchill", "rooby", "herbil", "tanzee", "depresso", "cattiva", "lunaris", "relaxaurus", "yakumo"}, minimapDungeons = {"off", "all", "open"}, minimapBosses = {"off", "all", "unbeaten"},
    minimapPals = {"off", "wild", "counts"},
    minimapUnderground = {"off", "view"}, minimapPlaceIcons = {"medium", "large", "xlarge", "small"},
    minimapEffigyIcons = {"medium", "large", "xlarge", "small"}, minimapPalIcons = {"medium", "large", "xlarge", "small"},
    minimapFrameColor = {"white", "gold", "black", "red", "blue", "green", "purple"},
    minimapTint = {"normal", "darker", "vivid", "grey"},
    minimapBattleColor = {"red", "orange", "yellow", "purple", "blue", "white"}, minimapSmooth = {"frame", "30", "15"}}
M.DISPLAYS = M.CHOICES.collectionCount
-- the choices that also take a free number (PK, 19 Dec 2026: "what offsets"): the minimap's offsets, in pixels of the HUD's
-- 1080p canvas, a whole number from 0 to 1000 as a number or a string, read as the string of its digits ("75"); the tab
-- shows the nearest of its steps and leaves the number in the file unless its row is changed
M.NUMBERS = {minimapOffsetX = true, minimapOffsetY = true}
M.MOST = 1000
-- A free number's digits, or nil when v is not a whole number from 0 to M.MOST (a number or a string of digits).
function M.whole(v)
    if type(v) == "string" then
        if not v:match("^%d+$") or #v > 6 then return nil end
        v = tonumber(v)
    end
    if type(v) == "number" and v >= 0 and v <= M.MOST and v == math.floor(v) then return string.format("%d", v) end
    return nil
end
-- the choices that were ON/OFF switches in 1.5.0-beta, and the word each value reads as: the aligned columns turned off
-- have no layout of their own any more, so they read as Normal
M.SWITCHED = {collectionCount = {[true] = "all", [false] = "off"}, equipmentLayout = {[true] = "normal", [false] = "normal"}}
-- lines read quietly and left alone: foodLayout (a test build's); hardwoodForWood, hidden in 1.5.1 (PK, 2026-12-12: the
-- hardwood help was not ready, more tests wanted; its code stays in Scripts/, not started and not packaged); researchColors and
-- researchParallax, the research lab's colours, in no release, moved to Growing Grounds (PK, 2026-12-15); holdRepair,
-- retired since Palworld 1.1 repairs a held structure by itself (PK, 2026-12-15: "Retire it"); bedCount, bedSnap and
-- stuckPals, the base care, moved to Growing Grounds 0.2.9-beta (PK, 2026-12-16), which reads these lines itself
local RETIRED = {foodLayout = true, hardwoodForWood = true, researchColors = true, researchParallax = true, holdRepair = true,
    bedCount = true, bedSnap = true, stuckPals = true}

-- The mod's folder, from this script's own path (.../Palished/Scripts/config_file.lua).
function M.path()
    local file = Palished.modFile("config.lua") -- a tail call would hide this script from the folder's search
    return file
end

function M.default(name) return M.CHOICES[name] and M.CHOICES[name][1] or true end
local function among(words, v) for _, w in ipairs(words) do if w == v then return true end end end

-- A missing primary can be an interrupted Windows replacement. Read the backup
-- without modifying it; saving restores it first. Never overwrite a leftover backup.
local function exists(file)
    local f, err, code = io.open(file, "rb")
    if f then f:close(); return true end
    if code == 2 then return false end
    return nil, err
end
local function operation(fn, ...)
    local called, ok, err = pcall(fn, ...)
    if not called then return nil, tostring(ok) end
    return ok, err
end

-- say: a function given each reason a value was not taken; nothing is said without it.
function M.read(say)
    say = say or function() end
    local values = {}
    for _, name in ipairs(M.ALL) do values[name] = M.default(name) end
    local file = M.path()
    if file and exists(file) == false and exists(file .. ".bak") then
        say("config.lua missing; reading previous settings from config.lua.bak")
        file = file .. ".bak"
    end
    local present = file and io.open(file, "rb")
    if not present then
        say("config.lua not found next to the scripts; using defaults")
        return values
    end
    present:close()
    local ok, found = pcall(function() return assert(loadfile(file))() end)
    if not ok or type(found) ~= "table" then
        say("config.lua could not be read (" .. tostring(ok and "not a table" or found) .. "); using defaults")
        return values
    end
    for name, v in pairs(found) do
        if RETIRED[name] then -- read below
        elseif values[name] == nil then
            say("unknown setting " .. tostring(name) .. " ignored")
        elseif M.NUMBERS[name] then
            local whole = M.whole(v)
            if whole then values[name] = whole
            else say(name .. " must be a whole number from 0 to " .. M.MOST .. '; kept "' .. M.CHOICES[name][1] .. '"') end
        elseif M.CHOICES[name] then
            local words = M.CHOICES[name]
            if M.SWITCHED[name] and (v == true or v == false) then values[name] = M.SWITCHED[name][v]
            elseif among(words, v) then values[name] = v
            else
                local said = '"' .. table.concat(words, '", "', 1, #words - 1) .. '" or "' .. words[#words] .. '"'
                say(name .. " must be " .. said .. '; kept "' .. words[1] .. '"')
            end
        elseif v == false then
            values[name] = false
        elseif v ~= true then
            say(name .. " must be true or false; kept on")
        end
    end
    if found.foodLayout == "compact" and (found.equipmentLayout == nil or found.equipmentLayout == true) then
        values.equipmentLayout = "compact"
    end
    return values
end

local function literal(v)
    if type(v) == "string" then return string.format("%q", v) end
    return tostring(v)
end

-- A line's code and its comment ("" when none). No value of config.lua holds "--".
local function split(line)
    local at = line:find("--", 1, true)
    if not at then return line, "" end
    return line:sub(1, at - 1), line:sub(at)
end

local TEMPLATE = {
    "-- Palished settings. Use Settings > Mod Settings menu > Palished, or edit this file and restart Palworld.",
    "-- Missing settings use their defaults. The minimap starts off. Keep this file when you update Palished.",
    "return {",
    "}",
}

-- values: name -> true, false or a display word. Returns true, or nil and the reason.
function M.save(values)
    local file = M.path()
    if not file then return nil, "the mod's folder is unknown" end
    local backup = file .. ".bak"
    local present, why = exists(file)
    if present == nil then return nil, why end
    local backed, backupError = exists(backup)
    if backed == nil then return nil, backupError end
    if backed then
        if present then return nil, "previous settings retained in " .. backup .. "; resolve this backup before saving" end
        local restored, err = operation(os.rename, backup, file)
        if not restored then return nil, "previous settings retained in " .. backup .. ": " .. tostring(err) end
        present = true
    end
    local lines = {}
    local f = io.open(file, "r")
    if present and not f then return nil, "cannot read " .. file end
    if f then
        for line in f:lines() do lines[#lines + 1] = line end
        f:close()
    end
    local close
    for i = #lines, 1, -1 do if lines[i]:match("^%s*}%s*$") then close = i; break end end
    if not close then lines = {table.unpack(TEMPLATE)}; close = #lines end
    local done = {}
    for i, line in ipairs(lines) do
        -- the comma is optional: a hand-edited last line may have none
        local code, comment = split(line)
        local indent, name = code:match("^(%s*)([%a_][%w_]*)%s*=%s*[^,]-%s*,?%s*$")
        if name and values[name] ~= nil and not done[name] then
            local head = indent .. name .. " = " .. literal(values[name]) .. ","
            -- the comment keeps its column when there is room
            lines[i] = comment == "" and head or head .. string.rep(" ", math.max(1, #code - #head)) .. comment
            done[name] = true
        end
    end
    local missing = {}
    for _, name in ipairs(M.NAMES) do
        if values[name] ~= nil and not done[name] then missing[#missing + 1] = "    " .. name .. " = " .. literal(values[name]) .. "," end
    end
    if #missing > 0 then -- the last entry before the brace needs its comma, or the added lines break the table
        for i = close - 1, 1, -1 do
            local code, comment = split(lines[i])
            if code:match("%S") then
                if not code:match("[,;{]%s*$") then
                    local body, space = code:match("^(.-)(%s*)$")
                    lines[i] = body .. "," .. space .. comment
                end
                break
            end
        end
    end
    for k, line in ipairs(missing) do table.insert(lines, close + k - 1, line) end
    local new = file .. ".new"
    local out = io.open(new, "w")
    if not out then return nil, "cannot write " .. new end
    local wrote, writeError = operation(out.write, out, table.concat(lines, "\n"), "\n")
    local closed, closeError = operation(out.close, out)
    if not wrote or not closed then
        os.remove(new)
        return nil, tostring(writeError or closeError or "cannot finish settings file")
    end
    -- POSIX replaces atomically; Windows may reject an existing destination.
    local ok, err = operation(os.rename, new, file)
    if ok then return true end
    if not present then return nil, tostring(err) end
    local moved, moveError = operation(os.rename, file, backup)
    if not moved then return nil, tostring(moveError) end
    local installed, installError = operation(os.rename, new, file)
    if not installed then
        local restored, restoreError = operation(os.rename, backup, file)
        return nil, tostring(installError) .. (restored and "; previous settings restored" or
            "; previous settings retained in " .. backup .. ": " .. tostring(restoreError))
    end
    -- The new primary is complete before the backup is removed. If cleanup fails,
    -- keep both; the next save will report the leftover backup instead of losing it.
    os.remove(backup)
    return true
end

return M
