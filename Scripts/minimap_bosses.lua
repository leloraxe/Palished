local Palished = require("palished")
local valid, live = Palished.valid, Palished.live
local LONE = "PalLocationPoint_StandaloneBoss"
local BOSSES_MOST = 16

local function readTower(point)
    local tower = point.BossTower
    return tower:IsLocalBossDefeated(), tower.BossType
end

local function isStandalone(point)
    return point:IsA("/Script/Pal." .. LONE)
end

return function(where, texture, stale, log, once)
    -- The compass shares the native table and randomizer. Defeats and marker
    -- rows belong to this minimap and must be discarded on world travel.
    local Bosses = require("bosses")
    local lone, loneHooked, fieldBosses = {}, false, nil
    local M = {}
    -- The final World Tree boss uses the gate icon. Other standalone bosses use a key.
    local KEY_BOSS, GATE_BOSS, LAST_BOSS = texture("T_icon_compass_KeyBoss"), texture("T_icon_compass_BossGate"), 13

    function M.reset()
        lone, fieldBosses = {}, nil
    end

    -- Towers and standalone bosses share BossTower. Only a confirmed defeat
    -- is permanent. An unreadable point may still be loading.
    function M.tower(entry, icon, mode, standalone)
        if not entry.beaten then
            local ok, done, kind = pcall(readTower, entry.point)
            if not ok or type(done) ~= "boolean" then
                if not standalone then return true end
                -- A recycled address can now point to a different class.
                local validType, matches = pcall(isStandalone, entry.point)
                return validType and matches or nil
            end
            if done then entry.beaten = true end
            if standalone and not entry.texture then
                entry.texture = kind == LAST_BOSS and GATE_BOSS or KEY_BOSS
                icon.texture = entry.texture
            end
        end
        if not entry.beaten then return true end
        icon.state = "cleared"
        return mode ~= "unbeaten"
    end

    local function addLone(o)
        if live(o) then lone[o:GetAddress()] = {point = o} end
    end

    function M.standalone(panel, add, found, mode, now)
        if not loneHooked then
            NotifyOnNewObject("/Script/Pal." .. LONE, addLone)
            loneHooked = true
        end
        if not panel.loneAt or now - panel.loneAt > stale then
            lone = {}
            for _, o in ipairs(FindAllOf(LONE) or {}) do addLone(o) end
        end
        panel.loneAt = now
        for address, entry in pairs(lone) do
            if not valid(entry.point) then lone[address] = nil
            else
                local w = where(entry)
                local icon = w and add(address, w.X, w.Y, entry.texture or KEY_BOSS)
                if icon then
                    local show = M.tower(entry, icon, mode, true)
                    if not show then found[#found] = nil end
                    if show == nil then lone[address] = nil end
                end
            end
        end
    end

    local function bossList(panel)
        if not fieldBosses then
            fieldBosses = Bosses.view(true)
            log("Minimap: " .. #fieldBosses.list .. " field bosses read from the map's list")
        end
        Bosses.maps(fieldBosses, panel.data)
        return fieldBosses
    end
    function M.remap(panel, b)
        return Bosses.remap(b.name, panel.pc, panel.utility, fieldBosses.byName, function(err)
            once("Minimap: the randomizer cannot be read, the usual bosses are shown (" .. err .. ")")
        end)
    end

    -- Filter known defeats before applying the icon cap.
    function M.near(panel, at, reach, unbeaten)
        local found = {}
        for _, b in ipairs(bossList(panel).list) do
            if b.map == panel.mapName and not (unbeaten and b.done) then
                local dx, dy = b.at.X - at.X, b.at.Y - at.Y
                local d = dx * dx + dy * dy
                if d <= reach * reach then found[#found + 1] = {key = b.key, x = b.at.X, y = b.at.Y, d = d, boss = b} end
            end
        end
        table.sort(found, function(a, b) return a.d < b.d end)
        while #found > BOSSES_MOST do found[#found] = nil end
        return found
    end

    return M
end
