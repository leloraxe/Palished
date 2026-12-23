-- Installed 1.1 menu transitions, Pal selection and loadout HUD reveal. Inventory
-- opens inside this main menu; its SameAccessoryNoticeAnim is deliberately excluded.
-- Keep the engine's sequence, end events and callback proxies.
local P = require("palished")
local ROOT = "/Game/Pal/Blueprint/UI/UserInterface/MainMenu/"
local PAL = "WidgetBlueprintGeneratedClass /Game/Pal/Blueprint/UI/UserInterface/InGame/PalGauge/WBP_Ingame_PalHPGauge.WBP_Ingame_PalHPGauge_C"
local AIM = "WidgetBlueprintGeneratedClass /Game/Pal/Blueprint/UI/WBP_PlayerUI.WBP_PlayerUI_C"
local RIGHT = "WidgetBlueprintGeneratedClass /Game/Pal/Blueprint/UI/UserInterface/InGame/PlayerGauge/WBP_Ingame_PlayerGauge_Separated.WBP_Ingame_PlayerGauge_Separated_C"
local revealOnly = {[AIM] = true, [RIGHT] = true}
local targets = {
    [PAL] = {"Anm_PalSelect_L", "Anm_PalSelect_R"},
    [AIM] = {"HideShow_Aim"},
    [RIGHT] = {"Anm_ShowHideRight"},
    ["WidgetBlueprintGeneratedClass " .. ROOT .. "WBP_MainMenu.WBP_MainMenu_C"] = {"Anm_Open_Main_menu"},
    ["WidgetBlueprintGeneratedClass " .. ROOT .. "WBP_MainMenu_bg.WBP_MainMenu_bg_C"] = {"Anm_bg_Open"},
    ["WidgetBlueprintGeneratedClass " .. ROOT .. "Option/WBP_OptionSettings.WBP_OptionSettings_C"] = {
        "Anm_CloseToOpen", "Anm_List_OutToIn"},
}
return function(R)
    if R.mode ~= "snappier" and R.mode ~= "instant" then return end
    local proxyDepth = 0
    local function change(widget, animation, loops, direction, rate)
        if P.value(loops) ~= 1 then return end
        widget = P.value(widget)
        if not P.live(widget) then return end
        local class = widget:GetClass():GetFullName()
        local names = targets[class]
        -- Forward hides these HUD elements; reverse reveals them. Leave hide alone.
        if revealOnly[class] and P.value(direction) ~= 1 then return end
        if not names then return end
        animation = P.value(animation)
        if not P.valid(animation) then return end
        for _, name in ipairs(names) do
            if P.same(widget[name], animation) then
                local speed = P.value(rate)
                -- Respect paused/reversed/nonstandard playback supplied by another mod.
                if type(speed) ~= "number" or speed <= 0 or speed ~= speed or speed == math.huge then return end
                -- Fast reverse playback can leave the HUD fully transparent,
                -- even at 4x during world load. Keep both reveals at Snappier.
                local wanted = R.instant and not revealOnly[class] and math.max(speed, 240) or speed * R.factor
                if wanted < math.huge then rate:set(wanted) end
                return
            end
        end
    end
    local function guarded(...)
        local ok, err = pcall(change, ...)
        if not ok then R.once("Responsiveness menu: " .. tostring(err)) end
    end
    local ok, err = pcall(RegisterHook, "/Script/UMG.UserWidget:PlayAnimation",
        function(context, animation, start, loops, direction, rate)
            if proxyDepth == 0 then guarded(context, animation, loops, direction, rate) end
        end)
    if not ok then R.once("Responsiveness PlayAnimation unavailable: " .. tostring(err)) end
    -- Proxy's first explicit parameter is its Result output, then Widget. Avoid
    -- applying the multiplier twice if an engine build routes its nested call via
    -- ProcessEvent. No object is retained beyond the synchronous call.
    ok, err = pcall(RegisterHook, "/Script/UMG.WidgetAnimationPlayCallbackProxy:CreatePlayAnimationProxyObject",
        function(context, result, widget, animation, start, loops, direction, rate)
            if proxyDepth == 0 then guarded(widget, animation, loops, direction, rate) end
            proxyDepth = proxyDepth + 1
        end,
        function() proxyDepth = math.max(0, proxyDepth - 1) end)
    if not ok then R.once("Responsiveness animation proxy unavailable: " .. tostring(err)) end
    ok, err = pcall(RegisterHook, "/Script/UMG.WidgetAnimationPlayCallbackProxy:CreatePlayAnimationTimeRangeProxyObject",
        function(context, result, widget, animation, start, endTime, loops, direction, rate)
            if proxyDepth == 0 then guarded(widget, animation, loops, direction, rate) end
            proxyDepth = proxyDepth + 1
        end,
        function() proxyDepth = math.max(0, proxyDepth - 1) end)
    if not ok then R.once("Responsiveness time-range animation proxy unavailable: " .. tostring(err)) end
end
