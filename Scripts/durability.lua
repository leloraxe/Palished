-- Display durability in the existing weapon tile.
local helpers = require("UEHelpers")
local unarmed = require("unarmed")
local Palished = require("palished")
local valid, live, same, log, Visibility = Palished.valid, Palished.live, Palished.same, Palished.log, Palished.Visibility
local later = Palished.later
local settings = require("settings") -- durabilityBar, unarmedTile
local CLASS = "WBP_Ingame_PlayerGauge_Separated_C"
local PATH = "/Game/Pal/Blueprint/UI/UserInterface/InGame/PlayerGauge/WBP_Ingame_PlayerGauge_Separated.WBP_Ingame_PlayerGauge_Separated_C"
local RED, BLUE = {R=1,G=0.12,B=0.08,A=1}, {R=0.35,G=0.85,B=1,A=1}
local GAP, BAR_HEIGHT = 2, 3
-- Invalidate the cached display whenever the tile is hidden.
local state = {hud=nil, bar=nil, text=nil, last=nil, ratio=nil, color=nil, shown=nil, error=nil}
local system
local function hide()
    if state.shown~=false then
        if valid(state.bar) then state.bar:SetVisibility(Visibility.Collapsed) end
        if valid(state.text) then state.text:SetVisibility(Visibility.Collapsed) end
    end
    state.shown=false;state.ratio=nil;state.color=nil;state.last=nil
end
local function remove()
    unarmed.clear()
    if valid(state.bar) then state.bar:RemoveFromParent() end
    if valid(state.text) then state.text:RemoveFromParent() end
    state.bar=nil;state.text=nil;state.last=nil;state.ratio=nil;state.color=nil;state.shown=nil
end
-- Cap the percentage font so it fits above the bar.
local function create(hud)
    remove()
    assert(valid(hud.WidgetTree) and valid(hud.Canvas_WeaponInfo),"HUD tree unavailable")
    local iconSlot=hud.Icon_Weapon.Slot
    local size,anchors=iconSlot:GetSize(),iconSlot:GetAnchors()
    local _,_,right,bottom=Palished.edges(iconSlot)
    right,bottom=right-GAP,bottom-GAP
    local bar=StaticConstructObject(StaticFindObject("/Script/UMG.ProgressBar"),hud.WidgetTree,FName("PalishedDurabilityBar"))
    local text=StaticConstructObject(StaticFindObject("/Script/UMG.TextBlock"),hud.WidgetTree,FName("PalishedDurabilityText"))
    assert(valid(bar) and valid(text),"Could not construct durability widgets")
    state.bar=bar;state.text=text
    bar.WidgetStyle=hud.ProgressBar_CoolProgress.WidgetStyle
    bar.BorderPadding={X=0,Y=0}
    local bs=hud.Canvas_WeaponInfo:AddChildToCanvas(bar)
    bs:SetAnchors(anchors);bs:SetAlignment({X=1,Y=0})
    bs:SetPosition({X=right,Y=bottom-BAR_HEIGHT});bs:SetSize({X=size.X*0.50,Y=BAR_HEIGHT})
    bar:SetPercent(0)
    local ts=hud.Canvas_WeaponInfo:AddChildToCanvas(text)
    ts:SetAnchors(anchors);ts:SetAlignment({X=1,Y=1})
    local font=math.min(math.max(9,Palished.minFontSize(hud)),12)
    ts:SetPosition({X=right,Y=bottom-BAR_HEIGHT-GAP});ts:SetSize({X=46*font/9,Y=14*font/9})
    text:SetFont(hud.Text_WeaponName.Font)
    text.Font.Size=font;text.Font.FontMaterial=nil;text:SetFont(text.Font);text:SetJustification(2)
    text:SetShadowColorAndOpacity({R=0,G=0,B=0,A=1});text:SetShadowOffset({X=1,Y=1})
    bar:SetVisibility(Visibility.HitTestInvisible);text:SetVisibility(Visibility.HitTestInvisible);state.shown=true
    log("Widgets created inside weapon tile")
end
local function update()
    local hud=state.hud
    if not valid(hud) then return end
    if settings.durabilityBar and (not valid(state.bar) or not valid(state.text)) then create(hud) end
    if settings.unarmedTile and unarmed.update(hud) then hide();return end
    if not settings.durabilityBar then return end
    if hud.isRiding or not hud.Canvas_WeaponInfo:IsVisible() or not hud.Icon_Weapon:IsVisible() then hide();return end
    system=system or helpers.GetKismetSystemLibrary()
    local weapon=system:Conv_SoftObjectReferenceToObject(hud.nowHasWeapon)
    if not valid(weapon) then hide();return end
    local dynamic=weapon.ownWeaponDynamicData
    if not valid(dynamic) then hide();return end
    local current,maximum=dynamic:GetDurability(),dynamic:GetMaxDurability()
    if maximum<=0 or current~=current or maximum~=maximum then hide();return end
    local ratio=math.max(0,math.min(1,current/maximum))
    local percent=math.floor(ratio*100+0.5)
    local color=ratio<0.20 and RED or BLUE -- red under 20 %, as the game's own item gauge
    if state.ratio~=ratio then state.bar:SetPercent(ratio);state.ratio=ratio end
    if state.color~=color then
        state.bar:SetFillColorAndOpacity(color)
        state.text:SetColorAndOpacity({SpecifiedColor=color,ColorUseRule=0})
        state.color=color
    end
    if state.last~=percent then
        state.text:SetText(helpers.GetKismetTextLibrary():Conv_StringToText(tostring(percent).." %"))
        state.last=percent
    end
    if not state.shown then state.shown=true;state.bar:SetVisibility(Visibility.HitTestInvisible);state.text:SetVisibility(Visibility.HitTestInvisible) end
end
local function guarded()
    local ok,err=pcall(update)
    if not ok then
        hide()
        if state.error~=tostring(err) then state.error=tostring(err);log("ERROR "..tostring(err)) end
    end
end
local function adopt(hud)
    if not live(hud) then return end
    if not hud:GetFullName():find("/Engine/Transient.",1,true) then return end
    if same(state.hud,hud) then return end
    remove();state.hud=hud;state.error=nil;guarded()
end
-- Weapon changes trigger the hook. Poll for wear, riding and visibility.
local HOOK=PATH..":Update Weapon"
local hooks=Palished.hooks()
local function follow(context)
    local hud=context:get()
    if not valid(hud) then return end
    if same(state.hud,hud) then guarded() else adopt(hud) end
end
local function installHook() hooks.bind(HOOK,follow) end
unarmed.changed=guarded
-- Drop cached HUD references without touching widgets from the previous world.
local afterHud,cancelHud=Palished.scopedTimer(later)
RegisterLoadMapPreHook(function()
    cancelHud()
    state.hud,state.bar,state.text,state.last,state.ratio,state.color,state.shown=nil,nil,nil,nil,nil,nil,nil
end)
NotifyOnNewObject(PATH,function(hud)
    -- Bind before the new HUD initializes.
    pcall(installHook)
    afterHud(500,function()installHook();adopt(hud)end)
end)
-- Handle a HUD created before this mod loaded.
later(1000,function()
    installHook()
    for _,hud in ipairs(FindAllOf(CLASS) or {}) do adopt(hud) end
end)
LoopInGameThreadWithDelay(250,guarded)
log("Loaded: equipped-tool durability only; no item/stat writes")
