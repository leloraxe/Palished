local Palished = require("palished")
local Layout = require("minimap_layout")
local live, valid, Visibility = Palished.live, Palished.valid, Palished.Visibility
local PALS_MOST = 24

return function(settings, portraitOf, once)
    local M = {}
    local pals, incidents = nil, {}

    function M.reset()
        pals, incidents = nil, {}
    end

    local function track(o)
        if pals and live(o) then pals[o:GetAddress()] = {pawn = o} end
    end
    NotifyOnNewObject("/Script/Pal.PalMonsterCharacter", track)
    NotifyOnNewObject("/Script/Pal.PalInvaderIncidentBase", function(o)
        if settings.minimap ~= "off" and settings.minimapPals ~= "off" and valid(o) then incidents[o:GetAddress()] = o end
    end)

    -- Only the host has raid incidents. All clients can read their own battle list.
    local function foesNow(me)
        local now = {}
        local function add(pawn) if live(pawn) then now[pawn:GetAddress()] = pawn end end
        for address, raid in pairs(incidents) do
            if not valid(raid) then incidents[address] = nil
            else
                pcall(function()
                    for _, list in ipairs({raid.MemberController, raid.OtomoController}) do
                        list:ForEach(function(_, c) local ai = c:get(); if valid(ai) then add(ai.Pawn) end end)
                    end
                end)
            end
        end
        pcall(function()
            local s = me.PlayerBattleSituation
            if not valid(s) then return end
            s.BattleEnemyList:ForEach(function(_, v)
                local actor = v:get().WeakActor
                if actor and actor.Get then actor = actor:Get() end
                add(actor)
            end)
        end)
        return now
    end
    -- Older records can exceed the current capture bonus target.
    -- A failed read leaves the portraits alone. Zero is meaningful only after a successful read.
    local function captures(panel)
        local utility = panel.utility
        if panel.nextCounts and panel.now < panel.nextCounts then return panel.counts end
        panel.nextCounts = panel.now + 2000
        local counts = {}
        local ok, err = pcall(function()
            local target = utility:GetGameSetting(panel.pc).CaptureExpBonusMaxCount
            assert(type(target) == "number" and target > 0, "no capture bonus target")
            panel.target = target
            utility:GetLocalRecordData(panel.pc).PalCaptureBonusCount.Items:ForEach(function(_, entry)
                local item = entry:get()
                counts[item.Key:ToString()] = item.Value
            end)
        end)
        if not ok then once("Minimap: capture progress unavailable (" .. tostring(err) .. ")") end
        panel.counts = ok and counts or nil
        return panel.counts
    end

    -- A wild Pal keeps its portrait and capture progress even when fighting the player.
    local function marker(panel, at, reach, address, p, enemy, counts)
        local w = p.pawn:K2_GetActorLocation()
        local dx, dy = w.X - at.X, w.Y - at.Y
        local d = dx * dx + dy * dy
        if d > reach * reach then return end
        local wild = not p.person and panel.utility:IsWildNPC(p.pawn)
        local foe = not wild and enemy
        if not wild and not foe then return end
        if p.person then
            if not p.texture then p.texture = portraitOf() end
        elseif not p.id then
            local id = p.pawn.CharacterParameterComponent.IndividualParameter.SaveParameter.CharacterID:ToString()
            if id == "" or id == "None" then return end
            p.id, p.alpha = id, id:find("^BOSS_") ~= nil
            p.texture = portraitOf(id)
        end
        local state = p.alpha and (foe and "alpha foe" or "alpha") or (foe and "foe" or false)
        local count
        if wild and counts then
            local n = counts[p.id] or counts[p.id:gsub("^%u+_", "")] or 0
            count = math.max(0, math.min(n, panel.target))
        end
        return {key = address, x = w.X, y = w.Y, d = d, pawn = p.pawn, state = state, count = count, target = count and panel.target,
            texture = p.texture, size = p.alpha and panel.layout.alpha or panel.layout.pal, z = 3}
    end

    function M.near(panel, at, reach)
        if not pals then
            pals = {}
            for _, o in ipairs(FindAllOf("PalMonsterCharacter") or {}) do track(o) end
        end
        local found = {}
        local counts = panel.layout.counts and captures(panel)
        local foes = foesNow(panel.pc.Pawn)
        for address, pawn in pairs(foes) do if not pals[address] then pals[address] = {pawn = pawn, person = true} end end
        for address, p in pairs(pals) do
            if not live(p.pawn) or p.person and not foes[address] then pals[address] = nil
            else
                local ok, result = pcall(marker, panel, at, reach, address, p, foes[address] ~= nil, counts)
                if ok then
                    found[#found + 1] = result
                else
                    -- Newly spawned Pals may not have their character parameters yet.
                    p.fails = (p.fails or 0) + 1
                    if p.fails >= 10 then
                        pals[address] = nil
                        once("Minimap: a Pal left out (" .. tostring(result) .. ")")
                    end
                end
            end
        end
        return Layout.nearest(found, PALS_MOST)
    end

    function M.move(pool, hide)
        for _, e in ipairs(pool) do
            if e.pawn then
                if live(e.pawn) then
                    local w = e.pawn:K2_GetActorLocation()
                    e.x, e.y = w.X, w.Y
                else hide(e) end
            end
        end
    end

    -- Keep the numbers upright on the fixed clip. Try below, above, then either side.
    -- In a crowd omit a label before covering a portrait, the player or another count.
    local function room(panel, e, x, y, radius)
        local ax, ay = math.abs(x), math.abs(y)
        if ax + 14 > radius or ay + 9 > radius then return false end
        if panel.layout.round and (ax + 14)^2 + (ay + 9)^2 > radius^2 then return false end
        if ax < 25 and ay < 20 then return false end
        if panel.coords and ax < 57 and math.abs(y - radius + 27 + panel.coordsLift) < 17 then return false end
        for _, other in ipairs(panel.pals) do
            if other.key and other ~= e then
                local r = other.ringSize / 2
                if math.abs(x - other.px) < r + 13 and math.abs(y - other.py) < r + 8 then return false end
                if other.lx and math.abs(x - other.lx) < 28 and math.abs(y - other.ly) < 17 then return false end
            end
        end
        return true
    end
    function M.labels(panel, at, turn)
        -- One rotation for the whole group. Keep the last layout until a portrait
        -- moves half a HUD unit, appears or disappears (including pooled widgets).
        local c, s = Layout.offset(0, 1, turn)
        c, s = c * panel.scale, s * panel.scale
        local changed = panel.labelsDirty
        for _, e in ipairs(panel.pals) do
            if e.key then
                local dx, dy = e.x - at.X, e.y - at.Y
                local x, y = dy * c + dx * s, dy * s - dx * c
                if not e.px or math.abs(x - e.px) >= 0.5 or math.abs(y - e.py) >= 0.5 then
                    e.px, e.py, changed = x, y, true
                end
                e.lx = nil
            end
        end
        if not changed then return end
        panel.labelsDirty = false
        local half = panel.size / 2
        for _, e in ipairs(panel.pals) do
            if e.count then
                local x, y, r = e.px, e.py, e.ringSize / 2
                local vertical = math.max(20, r + 8)
                local radius = half - 3
                if math.max(math.abs(x), math.abs(y)) <= radius and (not panel.layout.round or x*x + y*y <= radius^2) then
                    if room(panel, e, x, y + vertical, radius) then e.lx, e.ly = x, y + vertical
                    elseif room(panel, e, x, y - vertical, radius) then e.lx, e.ly = x, y - vertical
                    elseif room(panel, e, x + r + 14, y, radius) then e.lx, e.ly = x + r + 14, y
                    elseif room(panel, e, x - r - 14, y, radius) then e.lx, e.ly = x - r - 14, y end
                end
                if e.lx and (e.lx ~= e.lastX or e.ly ~= e.lastY) then
                    e.labelSlot:SetPosition({X = half + e.lx - 23, Y = half + e.ly - 9})
                    e.lastX, e.lastY = e.lx, e.ly
                end
                if (e.lx ~= nil) ~= e.labelOn then
                    e.labelOn = e.lx ~= nil
                    e.label:SetVisibility(e.labelOn and Visibility.HitTestInvisible or Visibility.Collapsed)
                end
            end
        end
    end

    return M
end
