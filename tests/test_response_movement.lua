package.path = (arg[1] or "./") .. "Scripts/?.lua;" .. package.path
local hooks, mapHook, messages = {}, nil, {}
local function object(o)
    o.IsValid = function(self) return self.valid ~= false end
    o.GetAddress = function(self) return self.address or self end
    return o
end
local m = object {GetFName = function() return {ToString = function() return "AM_Player_Female_HorseRide_JumpIn_Front" end} end,
    GetPlayLength = function() return 1.2 end}
local rate
local anim = object {Montage_SetPlayRate = function(_, which, value) assert(which == m); rate = value end}
local mesh = object {GetAnimInstance = function() return anim end}
local pawn = object {GetMainMesh = function() return mesh end, GetCurrentMontage = function() return m end}
local action = object {RideAnimation = m, ToJunctionTime = 0.4, ToFinalTime = 0.6, owner = pawn}
package.loaded.palished = {
    hooks = require('palished').hooks,
    valid = function(o) return o and o:IsValid() end,
    same = function(a, b) return a == b end,
    value = function(o) return o end,
    watch = function(_, _, install) assert(install()) end,
    later = function() error("unexpected delay") end,
}
RegisterHook = function(path, fn) hooks[path:match(":([^:]+)$")] = fn; return 1, 2 end
RegisterLoadMapPreHook = function(fn) mapHook = fn end
local load = require("response_movement")
local R = {mode = "snappier", factor = 2, seconds = function(n) return n / 2 end,
    once = function(s) messages[#messages + 1] = s end,
    localAction = function(a) if a and a.valid ~= false and a.owner == pawn then return pawn end end}
load(R)
hooks.SetupRider(action)
assert(action.ToJunctionTime == 0.2 and action.ToFinalTime == 0.3)
hooks.SetupRider(action)
assert(action.ToJunctionTime == 0.2, "repeated setup must not compound")
hooks.OnBeginAction(action)
assert(rate == 2)
hooks.OnEndAction(action)
assert(action.ToJunctionTime == 0.4 and action.ToFinalTime == 0.6)
action.owner = {}
hooks.SetupRider(action)
assert(action.ToJunctionTime == 0.4, "remote owner untouched")
action.owner = pawn
action.valid = false
hooks.SetupRider(action)
assert(action.ToJunctionTime == 0.4, "invalid action untouched")
action.valid = true
R.instant = true; R.seconds = function() return 0 end
hooks.SetupRider(action); hooks.OnBeginAction(action)
assert(action.ToJunctionTime == 0.001 and math.abs(rate - 12) < 0.0001)
mapHook()
action.ToJunctionTime, action.ToFinalTime = 0.7, 0.9
hooks.OnEndAction(action)
assert(action.ToJunctionTime == 0.7, "old world values forgotten")
assert(#messages == 0)
hooks = {}; load {mode = "disabled"}; assert(next(hooks) == nil)
print("movement responsiveness: local mount timing, restoration, mode and map guards passed")
