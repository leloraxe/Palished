-- Reuse the native unarmed selection's texture and localized name.
-- An absent weapon alone is not evidence of being unarmed (spheres, riding,
-- loading and special actions can also leave the weapon tile empty).
local Palished=require("palished")
local valid,live,same,Visibility=Palished.valid,Palished.live,Palished.same,Palished.Visibility
local later=Palished.later
local U = {}
local path='/Game/Pal/Blueprint/UI/UserInterface/InGame/PlayerGauge/WBP_Ingame_WeaponChange.WBP_Ingame_WeaponChange_C'
local menu,painted
local hooked=false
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
-- U.changed: set by durability.lua, which draws the tile; called after the game's SelectWeapon, which has just picked
-- the row (the fist's or a weapon's), so the tile follows in the same frame.
local tries=0
local function selected(context)
    adopt(context:get())
    if U.changed then U.changed() end
end
local function installHook()
    -- RegisterHook looks the function up itself and throws when it is missing: one lookup of the /Game path (about 17 ms,
    -- JEU.md), not two. A try that fails leaves the loader a reference to the callback, hence a few tries only.
    if hooked or tries>=6 then return end
    tries=tries+1
    hooked=pcall(RegisterHook,path..':SelectWeapon',selected)
end
NotifyOnNewObject(path,function(candidate)
    -- The class exists once its first menu does: the hook goes in now, before that menu's first call.
    pcall(installHook)
    -- Creation notifications can precede widget initialization. Read its flags
    -- after construction, on the game thread, as the other HUD modules do.
    afterMenu(100,function()
        adopt(candidate);installHook()
    end)
end)
-- A mod loaded in the middle of a game finds the menu that already exists (one second after load: see main.lua).
later(1000,function()
    installHook()
    for _,candidate in ipairs(FindAllOf('WBP_Ingame_WeaponChange_C') or {}) do adopt(candidate) end
end)
return U
