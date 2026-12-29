-- Both zoom controls use the same UE4SS key names in the menu and config.
-- Register only chosen keys. UE4SS keeps the callback until unload, so a
-- rebind changes its direction table instead of stacking new callbacks.
local M = {keys = {"default", "off"}, labels = {"Default", "Off"}}
local function add(key, label)
    M.keys[#M.keys+1], M.labels[#M.labels+1] = key, label or key
end
for _, entry in ipairs({
    {"PAGE_UP","Page Up"},{"PAGE_DOWN","Page Down"},{"UP_ARROW","Up"},{"DOWN_ARROW","Down"},
    {"LEFT_ARROW","Left"},{"RIGHT_ARROW","Right"},{"XBUTTON_ONE","Mouse 4"},{"XBUTTON_TWO","Mouse 5"},
    {"MIDDLE_MOUSE_BUTTON","Middle mouse"},{"OEM_PLUS","+ / ="},{"OEM_MINUS","- / _"},{"ADD","Num +"},{"SUBTRACT","Num -"},
    {"OEM_FOUR","["},{"OEM_SIX","]"},{"OEM_COMMA",","},{"OEM_PERIOD","."},{"OEM_TWO","/"},{"OEM_ONE",";"},
    {"OEM_SEVEN","'"},{"OEM_THREE","`"},{"OEM_FIVE","\\"},{"OEM_102","OEM 102"},{"HOME","Home"},{"END","End"},
    {"INS","Insert"},{"DEL","Delete"},{"BACKSPACE","Backspace"},{"DIVIDE","Num /"},{"MULTIPLY","Num *"},
    {"DECIMAL","Num ."},{"SPACE","Space"},{"TAB","Tab"},{"CAPS_LOCK","Caps Lock"},{"RETURN","Enter"},
}) do add(entry[1],entry[2]) end
for i = 65,90 do add(string.char(i)) end
local digits = {"ZERO","ONE","TWO","THREE","FOUR","FIVE","SIX","SEVEN","EIGHT","NINE"}
for i, word in ipairs(digits) do add(word, tostring(i - 1)); add("NUM_" .. word, "Num " .. (i - 1)) end
for i = 1,24 do add("F"..i) end

function M.bind(press, once)
    local registered, directions = {}, {}
    local function assign(name, dir)
        local code = Key[name]
        if not code then return end
        if directions[code] then
            once("Minimap: conflicting zoom keys, keeping zoom in for " .. name)
            return
        end
        if not registered[code] then
            local ok = pcall(RegisterKeyBind, code, function()
                if directions[code] then press(directions[code]) end
            end)
            if not ok then return once("Minimap: cannot bind " .. name) end
            registered[code] = true
        end
        directions[code] = dir
    end
    local previousIn, previousOut
    return function(s)
        local zoomIn, zoomOut = s.minimapZoomIn or "default", s.minimapZoomOut or "default"
        if previousIn == zoomIn and previousOut == zoomOut then return end
        previousIn, previousOut = zoomIn, zoomOut
        directions = {}
        local function bind(key, dir, main, pad)
            if not key or key == "default" then assign(main, dir); assign(pad, dir)
            elseif key ~= "off" then assign(key, dir) end
        end
        bind(zoomIn, -1, "OEM_PLUS", "ADD")
        bind(zoomOut, 1, "OEM_MINUS", "SUBTRACT")
    end
end
return M
