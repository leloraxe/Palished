-- Recovery is driven by normal widget notifications and visibility changes.
package.path = (arg[1] or "./") .. "Scripts/?.lua;" .. package.path
local hooks, tick, travel = {}
function RegisterLoadMapPreHook(fn) travel = fn end
function NotifyOnNewObject(path, fn) hooks[path] = fn end
local function object(id)
    return {
        GetAddress = function() return id end,
        GetClass = function() return {GetAddress=function() return 42 end} end,
        HasAnyFlags = function() return false end,
        IsValid = function() return true end,
        IsVisible = function(self) return not self.hidden end,
    }
end
local first, second, pc = object(10), object(11), object(12)
pc.Pawn = object(13)
pc.Pawn.K2_GetActorLocation = function() return {X=0,Y=0,Z=0} end
function StaticFindObject() return {GetLocalPlayerController=function() return pc end} end
function FindAllOf(class) if class == "WBP_Ingame_Compass_C" then return {first} end end

local tracker, attempts, fail = {revision=0}, {}, true
function tracker.query(panel, at, note)
    if not note then
        attempts[#attempts+1] = panel.body
        if fail then error("simulated widget failure") end
    end
    return {}
end

local settings = {minimap="off", compassEffigies="shown", compassRange="150", compassLimit="5"}
require("collection_hud")(function(_,fn) tick=fn end, settings, tracker)
local function step()
    tracker.revision = tracker.revision + 1
    tick()
end
step()
step()
assert(#attempts == 1 and attempts[1] == first, "pause the broken widget")
local replace = hooks[require("compass_slot").class]
replace(second)
step()
assert(#attempts == 2 and attempts[2] == second, "retry on a replacement compass")
fail = false
step()
assert(#attempts == 2, "no retry loop while still visible")
second.hidden = true
step()
second.hidden = false
step()
assert(#attempts == 3 and attempts[3] == second, "reuse after a close and reopen")
travel()
step()
assert(#attempts == 3, "forget old widgets on travel")
print("Collectible overlay recovery passed")
