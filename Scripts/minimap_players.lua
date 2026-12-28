-- The controller possesses the mount. Use the rider both for flight zoom
-- and for excluding the local player, even when flight zoom is disabled.
local Palished = require("palished")
local live, valid = Palished.live, Palished.valid

local function rider(p, pawn)
    local address = pawn:GetAddress()
    if p.possessed ~= address or not valid(p.rider) then
        p.rider = p.utility:GetPlayerCharacter(p.pc)
        p.possessed = address
    end
    return p.rider
end

local function inFlight(p, pawn)
    local me = rider(p, pawn)
    if not valid(me) then return false end
    local mount = p.utility:GetRidePal(me)
    local movement = valid(mount) and mount.CharacterMovement
    return valid(movement) and movement.MovementMode == 5
end

return function(icon, hide, texture, once)
    local M, players = {}, nil
    local function add(o)
        if players and live(o) then players[o:GetAddress()] = o end
    end
    NotifyOnNewObject("/Script/Pal.PalPlayerCharacter", add)
    function M.reset() players = nil end
    function M.start()
        if players then return end
        players = {}
        for _, o in ipairs(FindAllOf("PalPlayerCharacter") or {}) do add(o) end
    end
    function M.flight(p, pawn, now)
        if now < (p.nextRide or 0) then return end
        p.nextRide = now + 150
        local ok, flying = pcall(inFlight, p, pawn)
        if not ok then
            once("Minimap: flight zoom unavailable (" .. tostring(flying) .. ")")
            p.nextRide, flying = math.huge, false
        end
        p.flying = flying
    end
    function M.show(p, pawn)
        if not next(players) then return end
        local me = pawn:GetAddress()
        if not players[me] then
            local ok, character = pcall(rider, p, pawn)
            if ok and valid(character) then me = character:GetAddress() end
        end
        local mates, n = p.mates, 0
        for address, other in pairs(players) do
            if not live(other) then players[address] = nil
            elseif address ~= me then
                n = n + 1
                local e = mates[n]
                if not e then e = {player = true}; mates[n] = e end
                icon(e, texture)
                local w = other:K2_GetActorLocation()
                e.key, e.x, e.y = address, w.X, w.Y
            end
        end
        for i = n + 1, #mates do hide(mates[i]) end
    end
    return M
end
