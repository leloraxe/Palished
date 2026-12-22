-- One lifecycle for the equipment window. Subscribers run in registration order;
-- each failure is isolated, including the delayed passes and the initial scan.
local PATH = "/Game/Pal/Blueprint/UI/UserInterface/MainMenu/InventoryEquipment/WBP_InventoryEquipment.WBP_InventoryEquipment_C"
local CLASS = "WBP_InventoryEquipment_C"
local log = require("palished").log
return function(later)
    local M = {inHook = false}
    local subscribers, hooked, tries, callbacks = {}, {}, {}, {}
    local started = false
    local function dispatch(event, ...)
        for _, subscriber in ipairs(subscribers) do
            local fn = subscriber[event]
            if fn then
                local ok, err = pcall(fn, ...)
                if not ok then log("ERROR inventory " .. subscriber.name .. " (" .. event .. "): " .. tostring(err)) end
            end
        end
    end
    for _, event in ipairs({"Construct", "Setup"}) do
        callbacks[event] = function(context)
            local ok, window = pcall(function() return context:get() end)
            if not ok then return end
            local previous = M.inHook
            M.inHook = true
            dispatch(event, window)
            M.inHook = previous
        end
    end
    local function install()
        for _, event in ipairs({"Construct", "Setup"}) do
            if not hooked[event] and (tries[event] or 0) < 6 then
                tries[event] = (tries[event] or 0) + 1
                hooked[event] = pcall(RegisterHook, PATH .. ":" .. event, callbacks[event])
            end
        end
    end
    function M.subscribe(subscriber) subscribers[#subscribers + 1] = subscriber end
    function M.start()
        if started or #subscribers == 0 then return end
        started = true
        NotifyOnNewObject(PATH, function(window)
            install()
            dispatch("notice", window)
            later(100, function() install(); dispatch("pass100", window) end)
            later(600, function() dispatch("pass600", window) end)
        end)
        later(1000, function()
            install()
            local screens = FindAllOf(CLASS) or {}
            dispatch("initial", screens)
            for _, window in ipairs(screens) do dispatch("scan", window) end
        end)
    end
    return M
end
