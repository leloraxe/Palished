-- One client preference. Each feature handles only its own transition.
local P = require("palished")
local H = require("UEHelpers")
local function controller()
    local pc = H.GetPlayerController()
    if P.live(pc) and pc:IsLocalPlayerController() then return pc end
end
local function localPlayer()
    local pc = controller()
    local utility = pc and P.find("/Script/Pal.Default__PalUtility")
    if utility then
        local player = utility:GetPlayerCharacter(pc)
        if P.live(player) then return player end
    end
end
local function localAction(action)
    if not P.live(action) then return end
    local actor = action:GetActionCharacter()
    if P.live(actor) and P.same(actor, localPlayer()) then return actor end
end
local function transition(name)
    if name:match("^AM_Player_Female_%a+HandGlide_Start") then return "glide" end
    if name:match("^AM_Player_[FM][a-z]+_Draw_[%w_]+$") then return "draw" end
    if name:match("^AM_Player_Female_%a+Ride_JumpOut$") then return "dismount" end
    if name:match("^AM_Player_Female_AirDash_%a+$") then return "dash" end
    if name == "AM_Player_Female_Throw" then return "throw" end
end
return function(mode)
    if mode ~= "snappier" and mode ~= "instant" then return end
    local log, once = P.logger()
    local R = {mode = mode, instant = mode == "instant", factor = 2,
        once = once, localPlayer = localPlayer, localAction = localAction, transition = transition}
    function R.seconds(seconds) return R.instant and 0 or seconds / R.factor end
    for _, name in ipairs({"menus", "equipment", "movement", "playback", "effigies", "buffer"}) do
        local ok, err = pcall(function() require("response_" .. name)(R) end)
        if not ok then once("Responsiveness " .. name .. " unavailable: " .. tostring(err)) end
    end
    log("Responsiveness: " .. mode)
end
