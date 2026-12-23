-- 1.1 PalShooterComponent.ChangeWeaponInterpTime is the weapon interpolation
-- duration. Only a live local player's component is changed; native ChangeWeapon
-- still owns acceptance, ammo, cooldowns and replication. This does not replay input.
-- BP_ThrowWeaponBase already sets bIgnoreUIDelayForNextWeapon after On Throw;
-- do not touch that flag or skip the throw montage's gameplay notifications.
-- 1.1 native interpolation getter divides elapsed by duration without checking
-- zero (0x142d074ab in the inspected build): instant retains a positive floor.
return function(R)
    if R.mode ~= "snappier" and R.mode ~= "instant" then return end
    local P = require("palished")
    local saved
    local function restore()
        local old = saved
        saved = nil
        if old and P.live(old.object) and old.object.ChangeWeaponInterpTime == old.written then
            old.object.ChangeWeaponInterpTime = old.base
        end
    end
    local function change(context)
        local shooter = P.value(context)
        if not P.live(shooter) then return end
        local player = R.localPlayer()
        if not P.live(player) or not P.same(shooter:GetOwner(), player) then return end
        if saved and not P.same(saved.object, shooter) then restore() end
        local base = shooter.ChangeWeaponInterpTime
        if saved then return end -- already handled, including subsequent edits from another mod
        if type(base) ~= "number" or base ~= base or base <= 0 or base == math.huge then return end
        local duration = R.instant and math.min(base, 1 / 120) or base / R.factor
        shooter.ChangeWeaponInterpTime = duration
        saved = {object=shooter, base=base, written=shooter.ChangeWeaponInterpTime}
    end
    R.equip = change
    local ok, err = pcall(RegisterHook, "/Script/Pal.PalShooterComponent:ChangeWeapon", function(context)
        local success, why = pcall(change, context)
        if not success then R.once("Weapon responsiveness: " .. tostring(why)) end
    end)
    if not ok then R.once("Weapon responsiveness unavailable: " .. tostring(err)) end
    RegisterLoadMapPreHook(function()
        local success, why = pcall(restore)
        if not success then saved = nil; R.once("Weapon responsiveness reset: " .. tostring(why)) end
    end)
end
