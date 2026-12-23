local root = assert(arg[1], "pass mod root with trailing slash")
package.path = root .. "Scripts/?.lua;" .. package.path
local function object(id, fields)
    fields = fields or {}; fields.alive = true
    function fields:IsValid() return self.alive end
    function fields:HasAnyFlags() return self.cdo or false end
    function fields:GetAddress() return id end
    function fields:GetOwner() return self.owner end
    return fields
end
local function run(mode)
    local hook, reset, count
    count = 0
    RegisterHook = function(path, fn)
        assert(path == "/Script/Pal.PalShooterComponent:ChangeWeapon")
        count = count + 1; hook = fn
    end
    RegisterLoadMapPreHook = function(fn) reset = fn end
    local player = object("player")
    dofile(root .. "Scripts/response_equipment.lua")({mode=mode, instant=mode=="instant", factor=2,
        localPlayer=function() return player end, once=function(s) error(s) end})
    if mode == "disabled" then assert(count == 0 and not reset); return end
    local remote = object("remote", {owner=object("other"), ChangeWeaponInterpTime=.4})
    hook(remote); assert(remote.ChangeWeaponInterpTime == .4)
    local shooter = object("shooter", {owner=player, ChangeWeaponInterpTime=.4,
        CoolDownTime=2, bIsRequestPullTrigger=false})
    local expected = mode == "instant" and 1/120 or .2
    hook({get=function() return shooter end}); assert(shooter.ChangeWeaponInterpTime == expected)
    hook(shooter); assert(shooter.ChangeWeaponInterpTime == expected)
    assert(shooter.CoolDownTime == 2 and shooter.bIsRequestPullTrigger == false)
    reset(); assert(shooter.ChangeWeaponInterpTime == .4)
    shooter.cdo = true; hook(shooter); assert(shooter.ChangeWeaponInterpTime == .4)
    shooter.cdo = false; player.alive = false; hook(shooter); assert(shooter.ChangeWeaponInterpTime == .4)
    player.alive = true; hook(shooter); shooter.ChangeWeaponInterpTime=.3
    hook(shooter); reset(); assert(shooter.ChangeWeaponInterpTime == .3)
    hook(shooter); shooter.alive=false; reset()
    local nextShooter = object("next", {owner=player, ChangeWeaponInterpTime=.6})
    hook(nextShooter); assert(nextShooter.ChangeWeaponInterpTime == (mode=="instant" and 1/120 or .3))
    reset(); assert(nextShooter.ChangeWeaponInterpTime == .6)
    nextShooter.ChangeWeaponInterpTime=0; hook(nextShooter); assert(nextShooter.ChangeWeaponInterpTime == 0)
end
run("disabled"); run("snappier"); run("instant")
print("response_equipment: local ownership, modes, no compounding, reset, stale objects and external edits passed")
