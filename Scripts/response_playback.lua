-- Several native player transitions bypass the Blueprint input functions.
-- Watch only the local character's montage, leaving notifies and completion
-- callbacks to the engine. Throws and dashes require a separate game event.
local P = require("palished")
local HUD = "/Game/Pal/Blueprint/UI/WBP_PlayerUI.WBP_PlayerUI_C"
local AIR = "/Game/Pal/Blueprint/Action/Common/BP_ActionAirDashBase.BP_ActionAirDashBase_C"
local THROW = "/Game/Pal/Blueprint/Weapon/BP_ThrowWeaponBase.BP_ThrowWeaponBase_C"

return function(R)
    local player, active, draw, recovery
    local generation = 0
    local function track(p)
        player, active, draw, recovery = p, nil, nil, nil
    end
    RegisterLoadMapPreHook(function()
        generation = generation + 1
        track(nil)
    end)
    local function ready(object)
        if object and not P.live(object) then return end
        local token = generation
        local function retry(attempt)
            if token ~= generation then return end
            local p = R.localPlayer()
            if p then
                if not P.same(player, p) then track(p) end
                if R.equip then R.equip(p.ShooterComponent) end
            elseif attempt < 8 then
                P.later(500, function() retry(attempt + 1) end)
            end
        end
        P.later(150, function() retry(1) end)
    end
    NotifyOnNewObject(HUD, ready)
    NotifyOnNewObject("/Script/Pal.PalPlayerCharacter", ready)

    local function play(p, m)
        local mesh = p:GetMainMesh()
        local anim = P.valid(mesh) and mesh:GetAnimInstance()
        if not P.valid(anim) or not anim:Montage_IsPlaying(m) then return end
        local rate = anim:Montage_GetPlayRate(m)
        if type(rate) ~= "number" or rate <= 0 or rate ~= rate or rate == math.huge then return end
        anim:Montage_SetPlayRate(m, R.instant and math.max(100, rate) or rate * R.factor)
    end
    -- The dash often has no animation left by the time the player lands.
    -- Only follow the original montage briefly after natural action completion.
    local function recover(m)
        local current = player.ActionComponent.CurrentAction
        if os.clock() > recovery.expires or m:GetAddress() ~= recovery.montage
            or (P.valid(current) and current:GetAddress() ~= recovery.action) then
            recovery = nil
        elseif player.CharacterMovement.MovementMode == 1 then
            recovery = nil
            if P.same(player, R.localPlayer()) then play(player, m) end
        end
    end
    local function dash(context)
        local action = P.value(context)
        local p = R.localAction(action)
        if not p or action.bCancelled or not P.same(player, p) then return end
        local m = action.Montage
        if not P.same(m, p:GetCurrentMontage()) or R.transition(m:GetFName():ToString()) ~= "dash" then return end
        recovery = {montage = m:GetAddress(), action = action:GetAddress(), expires = os.clock() + 0.35}
        recover(m)
    end
    local function sample()
        if not player then return end
        if not P.live(player) then track(nil); return end
        local m = player:GetCurrentMontage()
        if not P.valid(m) then active, draw, recovery = nil, nil, nil; return end
        if recovery then recover(m) end
        local id = m:GetAddress()
        -- Two tools can start the same draw montage without a blank frame.
        if id == active and not draw then return end
        local which = R.transition(m:GetFName():ToString())
        if which == "draw" then
            local weapon = player.ShooterComponent:GetHasWeapon()
            local key = P.valid(weapon) and weapon:GetAddress()
            if id == active and key == draw then return end
            draw = key
        else
            draw = nil
        end
        active = id
        if which == "draw" or which == "dismount" or (which == "glide" and player:IsGliding()) then
            if P.same(player, R.localPlayer()) then play(player, m) end
        end
    end
    LoopInGameThreadWithDelay(33, function()
        local ok, err = pcall(sample)
        if not ok then R.once("Responsiveness playback: " .. tostring(err)) end
    end)
    -- On Throw includes the spawn and item debit. This Blueprint post-hook
    -- speeds up the follow-through without dispatching another throw.
    local function sphere(context)
        local w = P.value(context)
        if not P.live(w) or not w:GetClass():GetFName():ToString():match("^BP_PalSphere[_%w]*_C$") then return end
        local p = R.localPlayer()
        if not p or not P.same(w:GetOwnerCharacter(), p) then return end
        local m = p:GetCurrentMontage()
        if P.valid(m) and R.transition(m:GetFName():ToString()) == "throw" then play(p, m) end
    end
    local function after(path, event, fn)
        local done, attempts = false, 0
        P.watch(path, P.later, function()
            if done or attempts >= 6 then return true end
            attempts = attempts + 1
            done = pcall(RegisterHook, path .. ":" .. event, function(context)
                local ok, err = pcall(fn, context)
                if not ok then R.once("Responsiveness " .. event .. ": " .. tostring(err)) end
            end)
            return done
        end)
    end
    after(THROW, "On Throw", sphere)
    after(AIR, "OnEndAction", dash)
end
