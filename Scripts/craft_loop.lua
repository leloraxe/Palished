local Palished = require("palished")
local LIMIT = 8

-- One timer per feature. A ring failure must leave countdowns running.
return function(name, interval, clock, update)
    local entries, count, handle, failure = {}, 0
    local M = {}

    function M.reset()
        entries, count = {}, 0
        if handle ~= nil then CancelDelayedAction(handle) end
        handle = nil
    end

    function M.guard(fn)
        return function(...)
            local ok, err = pcall(fn, ...)
            if ok then return end
            M.reset()
            if failure ~= tostring(err) then
                failure = tostring(err)
                Palished.log("ERROR craft " .. name .. ": " .. failure)
            end
        end
    end

    local function remove(address)
        entries[address], count = nil, count - 1
    end

    local tick = M.guard(function()
        local now = clock()
        for address, entry in pairs(entries) do
            if not Palished.valid(entry.widget) or not update(entry, now) then remove(address) end
        end
        if count == 0 then M.reset() end
    end)

    -- A count rewrite can look up a panel but must never start tracking it.
    function M.get(info, create, ...)
        local address = info:GetAddress()
        local entry = entries[address]
        if entry then
            if Palished.valid(entry.widget) then return entry end
            remove(address)
        end
        if not create or count >= LIMIT then return end
        entry = create(info, ...)
        if not entry then return end
        entries[address], count = entry, count + 1
        if handle == nil then handle = LoopInGameThreadWithDelay(interval, tick) end
        return entry
    end

    return M
end
