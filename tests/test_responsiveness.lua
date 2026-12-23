-- Run the real client entry, including the shared palished helpers.
package.path = (arg[1] or "./") .. "Scripts/?.lua;" .. package.path
local function object(fields)
    local o = fields or {}
    function o:IsValid() return not self.deleted end
    function o:HasAnyFlags() return self.template end
    function o:GetAddress() return self end
    function o:GetFName() return {ToString=function() return self.name end} end
    return o
end
local hooks, notify, reset, jobs, messages, sample, now
local function init()
    hooks, notify, reset, jobs, messages, sample, now = {}, {}, {}, {}, {}, nil, 0
end
os.clock = function() return now/1000 end
function RegisterLoadMapPreHook(fn) reset[#reset+1] = fn end
function RegisterHook(path, fn) hooks[path] = fn end
function NotifyOnNewObject(path, fn) notify[path] = fn end
function LoopInGameThreadWithDelay(ms, fn) assert(ms == 33 and not sample); sample = fn end
function ExecuteInGameThreadWithDelay(ms, fn) jobs[#jobs+1] = {at=now+ms, fn=fn} end
local function advance(ms)
    local last = now + ms
    while true do
        local first
        for i, job in ipairs(jobs) do
            if job.at <= last and (not first or job.at < jobs[first].at) then first = i end
        end
        if not first then break end
        local job = table.remove(jobs, first)
        now = job.at
        job.fn()
    end
    now = last
end
local function event(substring)
    for path, fn in pairs(hooks) do if path:find(substring, 1, true) then return fn end end
    error("no hook " .. substring)
end
local anim, mesh, weapon, shooter = object(), object(), object(), object()
local actions, interaction, record = object(), object(), object()
local player = object{ShooterComponent=shooter, ActionComponent=actions,
    InteractComponent=interaction, CharacterMovement={MovementMode=1}}
local pc, utility = object{Pawn=player}, object()
local m, rate, calls, accepted, presses, count
function anim:Montage_IsPlaying(which) return which == m end
function anim:Montage_GetPlayRate() return rate end
function anim:Montage_SetPlayRate(which, value)
    assert(which == m)
    rate, calls = value, calls + 1
end
function mesh:GetAnimInstance() return anim end
function player:GetMainMesh() return mesh end
function player:GetCurrentMontage() return m end
function player:IsGliding() return self.gliding end
function shooter:GetOwner() return player end
function shooter:GetHasWeapon() return weapon end
function shooter:CanChangeNextWeapon() return accepted end
function pc:IsLocalPlayerController() return not self.remote end
function pc:IsMoveInputIgnored() return false end
function pc:IsLookInputIgnored() return false end
function pc:OnPressedWeaponNextButtonKeyboard() presses = presses + 1 end
function pc:OnPressedWeaponPrevButton() presses = presses - 1 end
function utility:GetPlayerCharacter(controller) assert(controller == pc); return player end
function utility:GetLocalRecordData(who) assert(who == player); return record end
function record:GetRelicPossessNumByType(kind) assert(kind == 3); return count end
function StaticFindObject() return utility end
package.loaded.UEHelpers = {GetPlayerController=function() return pc end}
require("palished").log = function(s) messages[#messages+1] = s end
local start = require("responsiveness")
local function montage(name)
    m, rate, calls = object{name="AM_Player_Female_" .. name}, 1, 0
end
init()
start("disabled")
assert(not next(hooks) and not next(reset) and not next(notify) and not sample and #jobs == 0)
for _, mode in ipairs({"snappier","instant"}) do
    init()
    local instant = mode == "instant"
    local speed = instant and 100 or 2
    actions.CurrentAction = nil
    shooter.ChangeWeaponInterpTime = 0.1
    start(mode)
    notify["/Script/Pal.PalPlayerCharacter"](player)
    advance(1000)
    assert(shooter.ChangeWeaponInterpTime == (instant and 1/120 or 0.05))
    montage("TwoHandGlide_Start")
    player.gliding = true
    sample(); sample()
    assert(calls == 1 and rate == speed)
    player.gliding = false
    montage("HorseRide_JumpOut"); sample()
    assert(calls == 1)
    montage("Reload_Rifle"); sample()
    assert(calls == 0)
    montage("Draw_Melee"); sample(); sample()
    assert(rate == speed and calls == 1)
    weapon, rate = object(), 1
    sample()
    assert(rate == speed and calls == 2)
    montage("Throw"); sample()
    local sphere = object{name="BP_PalSphere_Giga_C",owner=object()}
    function sphere:GetClass() return self end
    function sphere:GetOwnerCharacter() return self.owner end
    local thrown = event(":On Throw")
    thrown(sphere)
    assert(calls == 0)
    sphere.owner = player
    thrown(sphere)
    assert(rate == speed and calls == 1)
    montage("AirDash_Fwd")
    local dash = object{Montage=m}
    function dash:GetActionCharacter() return player end
    local finish = event("BP_ActionAirDashBase_C:OnEndAction")
    player.CharacterMovement.MovementMode = 3
    finish(dash); sample()
    assert(calls == 0)
    player.CharacterMovement.MovementMode = 1
    advance(50); sample(); sample()
    assert(rate == speed and calls == 1)
    dash.bCancelled = true
    finish(dash)
    assert(calls == 1)
    dash.bCancelled = false
    player.CharacterMovement.MovementMode = 3
    finish(dash); advance(400)
    player.CharacterMovement.MovementMode = 1
    sample()
    assert(calls == 1)

    -- An accepted input is never repeated. Only the last rejected one can run.
    montage("Draw_Melee")
    local nextKey, prevKey = event(":OnPressedWeaponNextButtonKeyboard"), event(":OnPressedWeaponPrevButton")
    accepted, presses = true, 0
    nextKey(pc); advance(32)
    assert(presses == 0)
    accepted = false
    nextKey(pc); prevKey(pc); advance(16)
    accepted, m = true, nil
    advance(32)
    assert(presses == -1)
    for _, reason in ipairs({"cursor","weapon","action","expiry","remote"}) do
        accepted = false
        montage("Draw_Melee")
        nextKey(pc)
        if reason == "cursor" then pc.bShowMouseCursor = true
        elseif reason == "weapon" then weapon = object()
        elseif reason == "action" then montage("Attack")
        elseif reason == "expiry" then advance(150)
        else pc.remote = true end
        accepted = true
        advance(32)
        assert(presses == -1, reason)
        pc.bShowMouseCursor, pc.remote = false, false
    end

    local new = notify["/Game/Pal/Blueprint/Action/Common/BP_Action_Ceremony.BP_Action_Ceremony_C"]
    local relic = object{RelicType=3,bObtainItemDuringCeremony=true}
    function relic:IsA(name) return name == "/Script/Pal.PalLevelObjectRelic" and not self.other end
    interaction.TargetInteractiveObject = object{GetOwner=function() return relic end}
    local function ceremony()
        local a = object{ObtainTriggerRealTime=1.8,PlayObtainFXRealTime=1.6,MontagePlayRate=1}
        function a:GetOuter() return actions end
        actions.CurrentAction, relic.bPickedInClient, count = a, false, 9
        new(a)
        return a
    end
    relic.other = true
    assert(ceremony().ObtainTriggerRealTime == 1.8)
    relic.other = false
    local a = ceremony()
    assert(a.ObtainTriggerRealTime == (instant and 0.025 or 0.9))
    local delay = math.ceil(a.ObtainTriggerRealTime*1000)
    advance(delay)
    assert(not a.bIsEndAction)
    relic.bPickedInClient = true
    advance(25)
    assert(not a.bIsEndAction)
    count = 10
    advance(25)
    assert(a.bIsEndAction)
    a = ceremony()
    count = 10
    advance(delay + 700)
    assert(not a.bIsEndAction and #jobs == 0)
    a = ceremony()
    actions.CurrentAction = object()
    count, relic.bPickedInClient = 10, true
    advance(delay)
    assert(not a.bIsEndAction and not actions.CurrentAction.bIsEndAction)
    a = ceremony()
    accepted = false
    montage("Draw_Melee")
    nextKey(pc)
    for _, fn in ipairs(reset) do fn() end
    accepted, count, relic.bPickedInClient = true, 10, true
    advance(1600); sample()
    assert(shooter.ChangeWeaponInterpTime == 0.1 and not a.bIsEndAction and calls == 0 and presses == -1)
    assert(#messages == 1 and messages[1] == "Responsiveness: "..mode, table.concat(messages," / "))
end
print("PASS: client timing, owner, buffer, action completion, effigy confirmation and map changes")
