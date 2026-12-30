-- Require the native fist selection. Riding and sphere use also clear the weapon tile.
local Palished=require("palished")
local valid,live,same,Visibility=Palished.valid,Palished.live,Palished.same,Palished.Visibility
local later=Palished.later
local U = {}
local path='/Game/Pal/Blueprint/UI/UserInterface/InGame/PlayerGauge/WBP_Ingame_WeaponChange.WBP_Ingame_WeaponChange_C'
local menu,painted
local hooks=Palished.hooks()
function U.clear()
    if not painted then return end
    local hud=painted.hud
    if valid(hud) then
        -- Native weapon/riding updates may already have replaced our content.
        if same(hud.Icon_Weapon.Brush.ResourceObject,painted.texture) then
            hud.Icon_Weapon:SetVisibility(Visibility.Collapsed)
        end
        if hud.Text_WeaponName:GetText():ToString()==painted.name then
            hud.Text_WeaponName:SetText(FText(''))
        end
    end
    painted=nil
end
function U.update(hud)
    -- A selected weapon actor answers first and cheapest: only then are the rows compared.
    local source=valid(menu) and not valid(menu.LastSelectedWeaponActor) and menu.NonWeaponWidget
    local selected=valid(source) and same(menu.CachedSelectedWeaponListWidget,source)
    if not selected or hud.isRiding or not hud.Canvas_WeaponInfo:IsVisible()
        or not same(menu:GetOwningPlayer(),hud:GetOwningPlayer()) then
        U.clear();return false
    end
    local pawn=menu:GetOwningPlayerPawn()
    local selector=valid(pawn) and pawn.LoadoutSelectorComponent
    if not valid(selector) or selector:GetPrimaryInventoryType()~=3 then
        U.clear();return false
    end
    local texture=source.Icon_Weapon.Brush.ResourceObject
    local name=source.Text_WeaponName:GetText()
    if not valid(texture) or name:ToString()=='' then U.clear();return false end
    if painted and not same(painted.hud,hud) then U.clear() end
    if not same(hud.Icon_Weapon.Brush.ResourceObject,texture) or not hud.Icon_Weapon:IsVisible() then
        hud.Icon_Weapon:SetBrushFromTexture(texture,false) -- preserve the HUD's own icon size/tint
        hud.Icon_Weapon:SetVisibility(Visibility.HitTestInvisible)
    end
    if hud.Text_WeaponName:GetText():ToString()~=name:ToString() then
        hud.Text_WeaponName:SetText(name)
    end
    painted={hud=hud,texture=texture,name=name:ToString()}
    return true
end
local function adopt(candidate)
    if live(candidate) and valid(candidate:GetOwningPlayer()) then menu=candidate end
end
local afterMenu,cancelMenu=Palished.scopedTimer(later)
RegisterLoadMapPreHook(function()
    cancelMenu()
    menu,painted=nil,nil
end)
-- Notify the durability tile after selection changes.
local function selected(context)
    adopt(context:get())
    if U.changed then U.changed() end
end
local function installHook() hooks.bind(path..':SelectWeapon',selected) end
NotifyOnNewObject(path,function(candidate)
    -- Bind before the new menu initializes.
    pcall(installHook)
    -- Creation can precede initialization. Read flags on a later tick.
    afterMenu(100,function()
        adopt(candidate);installHook()
    end)
end)
-- Handle menus created before this mod loaded.
later(1000,function()
    installHook()
    for _,candidate in ipairs(FindAllOf('WBP_Ingame_WeaponChange_C') or {}) do adopt(candidate) end
end)
return U
