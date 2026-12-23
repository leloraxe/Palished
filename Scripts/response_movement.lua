-- Mount transitions only. Evidence: installed 1.1 BP_ActionRideBase SetupRider,
-- InterpRiderLocation and OnEndAction. The game still attaches, interpolates,
-- runs montage notifies, releases IK and completes through its own callbacks.
local P = require("palished")
local CLASS = "/Game/Pal/Blueprint/Action/Common/BP_ActionRideBase.BP_ActionRideBase_C"
local MONTAGES = {
    AM_Player_Female_HorseRide_JumpIn_Front = true,
    AM_Player_Female_HorseRide_JumpIn_Rear = true,
    AM_Player_Female_HorseRide_JumpIn_Left = true,
    AM_Player_Female_HorseRide_JumpIn_Right = true,
    AM_Player_Female_HumanRide_JumpIn = true,
    AM_Player_Female_CarpetRide_JumpIn = true,
}

return function(R)
    if R.mode == "disabled" then return end
    local originals, hooked, tries = {}, {}, {}
    local ready = false
    RegisterLoadMapPreHook(function() originals = {} end)

    local function montage(action)
        local m = action.RideAnimation
        if P.valid(m) and MONTAGES[m:GetFName():ToString()] then return m end
    end
    local function setup(context)
        if not ready then return end
        local action = P.value(context)
        if not R.localAction(action) or not montage(action) then return end
        local a, b = action.ToJunctionTime, action.ToFinalTime
        if type(a) ~= "number" or type(b) ~= "number" or a <= 0 or b <= 0 then return end
        local key = action:GetAddress()
        if originals[key] then return end
        originals[key] = {a, b}
        -- Never divide by zero in InterpRiderLocation. Each interpolation state
        -- still advances on the game's tick; no attachment or endpoint is skipped.
        action.ToJunctionTime = math.max(0.001, R.seconds(a))
        action.ToFinalTime = math.max(0.001, R.seconds(b))
    end
    local function begin(context)
        local action = P.value(context)
        local pawn = R.localAction(action)
        if not pawn or not originals[action:GetAddress()] then return end
        local m = montage(action)
        if not m or not P.same(pawn:GetCurrentMontage(), m) then return end
        local mesh = pawn:GetMainMesh()
        if not P.valid(mesh) then return end
        local anim = mesh:GetAnimInstance()
        if not P.valid(anim) then return end
        -- A finite 100 ms playback retains montage notify traversal and the
        -- original completion callbacks. It is not a montage stop/position jump.
        local rate = R.factor
        if R.instant then rate = math.max(1, m:GetPlayLength() / 0.1) end
        anim:Montage_SetPlayRate(m, rate)
    end
    local function finish(context)
        local action = P.value(context)
        if not R.localAction(action) then return end
        local key = action:GetAddress()
        local old = originals[key]
        if not old then return end
        action.ToJunctionTime, action.ToFinalTime = old[1], old[2]
        originals[key] = nil
    end
    local callbacks = {SetupRider = setup, OnBeginAction = begin, OnEndAction = finish}
    local function install()
        for name, fn in pairs(callbacks) do
            if not hooked[name] and (tries[name] or 0) < 6 then
                tries[name] = (tries[name] or 0) + 1
                hooked[name] = pcall(RegisterHook, CLASS .. ":" .. name, function(...)
                    local ok, err = pcall(fn, ...)
                    if not ok then R.once("Responsiveness mount: " .. tostring(err)) end
                end)
            end
        end
        ready = hooked.SetupRider and hooked.OnBeginAction and hooked.OnEndAction
        return ready
    end
    P.watch(CLASS, P.later, install)
end
