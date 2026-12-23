-- The local pickup ceremony sends the obtain request on its own clock.
-- Never issue a request ourselves or end the ceremony on a timer alone.
local P = require("palished")
local CLASS = "/Game/Pal/Blueprint/Action/Common/BP_Action_Ceremony.BP_Action_Ceremony_C"
local UTILITY = "/Script/Pal.Default__PalUtility"

return function(R)
    local generation = 0
    RegisterLoadMapPreHook(function() generation = generation + 1 end)
    local function count(player, kind)
        local utility = P.find(UTILITY)
        local record = utility and utility:GetLocalRecordData(player)
        if P.valid(record) then return record:GetRelicPossessNumByType(kind) end
    end
    local function begin(action)
        if not P.live(action) then return end
        local player = R.localPlayer()
        if not player or not P.same(action:GetOuter(), player.ActionComponent) then return end
        local interact = player.InteractComponent
        local target = P.live(interact) and interact.TargetInteractiveObject
        local relic = P.live(target) and target:GetOwner()
        if not P.live(relic) or not relic:IsA("/Script/Pal.PalLevelObjectRelic")
            or relic.bPickedInClient or not relic.bObtainItemDuringCeremony then return end
        local kind = relic.RelicType
        local before = count(player, kind)
        local trigger = action.ObtainTriggerRealTime
        if type(before) ~= "number" or type(trigger) ~= "number" or trigger <= 0 then return end
        local factor = R.instant and 60 or R.factor
        local delay = R.instant and math.min(0.025,trigger) or trigger / factor
        local fx = action.PlayObtainFXRealTime
        local rate = action.MontagePlayRate
        if type(fx) ~= "number" or type(rate) ~= "number" or rate <= 0 then return end
        local token, address = generation, action:GetAddress()
        local function confirm(remaining)
            if token ~= generation or not P.live(player) or not P.live(relic) then return end
            local current = player.ActionComponent.CurrentAction
            if not P.live(current) or current:GetAddress() ~= address or current.bIsEndAction then return end
            if relic.bPickedInClient and (count(player, kind) or before) > before then
                current.bIsEndAction = true -- let OnEndAction restore speed and controls
            elseif remaining > 0 then
                P.later(25, function() confirm(remaining - 1) end)
            end
        end
        action.MontagePlayRate = rate * factor
        action.PlayObtainFXRealTime = math.min(fx / factor, delay)
        action.PlayObtainCompleteFXRealTime = delay
        action.ObtainTriggerRealTime = delay
        P.later(math.ceil(delay * 1000), function() confirm(20) end)
    end
    NotifyOnNewObject(CLASS, function(action)
        local ok, err = pcall(begin, action)
        if not ok then R.once("Responsiveness effigy: " .. tostring(err)) end
    end)
end
