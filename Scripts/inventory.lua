-- One lifecycle for the equipment window. Subscribers run in registration order;
-- each failure is isolated, including the delayed passes and the initial scan.
local PATH = "/Game/Pal/Blueprint/UI/UserInterface/MainMenu/InventoryEquipment/WBP_InventoryEquipment.WBP_InventoryEquipment_C"
local CLASS = "WBP_InventoryEquipment_C"
local Palished = require("palished")
local log = Palished.log
return function(later)
    local M = {inHook = false}
    -- The screen and all its subscribers leave the world together, including
    -- next-frame work scheduled from inside a subscriber.
    local cancel
    M.later, cancel = Palished.scopedTimer(later)
    local subscribers, hooked, tries, callbacks = {}, {}, {}, {}
    local started = false
    local function dispatch(event, window)
        local pass = {} -- earlier subscribers can provide widgets for this pass only
        for _, subscriber in ipairs(subscribers) do
            local fn = subscriber[event]
            if fn then
                local ok, err = pcall(fn, window, pass)
                if not ok then log("ERROR inventory " .. subscriber.name .. " (" .. event .. "): " .. tostring(err)) end
            end
        end
    end
    local install
    local pending = {}
    local function settle(window)
        -- Notice and Setup usually arrive together. Setup alone can reopen
        -- the same screen, including after the early pass has already run.
        local key = window.GetAddress and window:GetAddress() or window
        if pending[key] and not pending[key].early then return end
        local opening = {}
        pending[key] = opening
        M.later(100, function()
            if pending[key] ~= opening then return end
            opening.early = true
            install()
            dispatch("pass100", window)
        end)
        M.later(600, function()
            if pending[key] ~= opening then return end
            pending[key] = nil
            dispatch("pass600", window)
        end)
    end
    for _, event in ipairs({"Construct", "Setup"}) do
        callbacks[event] = function(context)
            local ok, window = pcall(function() return context:get() end)
            if not ok then return end
            local previous = M.inHook
            M.inHook = true
            dispatch(event, window)
            M.inHook = previous
            if event == "Setup" and window then settle(window) end
        end
    end
    function install()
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
        RegisterLoadMapPreHook(function()
            cancel()
            pending = {}
            dispatch("forget")
        end)
        NotifyOnNewObject(PATH, function(window)
            install()
            dispatch("notice", window)
            settle(window)
        end)
        -- Startup resolves the current screens at execution time.
        later(1000, function()
            install()
            local screens = FindAllOf(CLASS) or {}
            dispatch("initial", screens)
            for _, window in ipairs(screens) do dispatch("scan", window) end
        end)
    end
    return M
end
