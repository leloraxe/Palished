-- Remember one early next/previous press during a transition, only if the
-- game's weapon-change gate was closed. Never queue attacks or item use.
local P = require("palished")
local function available(pc)
    return P.live(pc) and pc:IsLocalPlayerController() and not pc.bShowMouseCursor
        and not pc:IsMoveInputIgnored() and not pc:IsLookInputIgnored()
end
return function(R)
    local pending
    RegisterLoadMapPreHook(function() pending = nil end)
    local function transition(player)
        local m = player:GetCurrentMontage()
        if not P.valid(m) then return nil end -- the transition finished
        local kind = R.transition(m:GetFName():ToString())
        return kind ~= nil and kind ~= "dismount" and m:GetAddress() -- false for unrelated actions
    end
    local function press(context, method)
        local pc = P.value(context)
        if not P.live(pc) or not pc:IsLocalPlayerController() then return end
        pending = nil
        local player = R.localPlayer()
        if not player or not P.same(pc.Pawn, player) then return end
        local shooter = player.ShooterComponent
        if not P.live(shooter) or shooter:CanChangeNextWeapon() or not available(pc) then return end
        local m = transition(player)
        local weapon = shooter:GetHasWeapon()
        if not m or not P.live(weapon) then return end
        local expires = os.clock() + 0.12
        local function try()
            if pending ~= try then return end
            pending = nil
            if os.clock() > expires or not available(pc) or not P.same(player, pc.Pawn)
                or not P.same(shooter, player.ShooterComponent) or not P.same(weapon, shooter:GetHasWeapon()) then return end
            local now = transition(player)
            if now ~= nil and now ~= m then return end
            if shooter:CanChangeNextWeapon() then pc[method](pc)
            else pending = try; P.later(16, try) end
        end
        pending = try
        P.later(16, try)
    end
    for _, name in ipairs({"OnPressedWeaponNextButtonKeyboard", "OnPressedWeaponPrevButton"}) do
        local ok, err = pcall(RegisterHook, "/Script/Pal.PalPlayerController:" .. name, function(context)
            local success, why = pcall(press, context, name)
            if not success then R.once("Responsiveness input: " .. tostring(why)) end
        end)
        if not ok then R.once("Responsiveness input hook: " .. tostring(err)) end
    end
end
