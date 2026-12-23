-- Palworld 1.1 checks bActivateOnPress on both edges of a mouse click.
-- Opt into its own press path only for a right-click on a player weapon.
-- Never issue a second equip request or predict the inventory result.
local P = require("palished")
local BUTTON = "/Game/Pal/Blueprint/UI/Thumbnails/Item/Base/WBP_PalItemSlotButtonBase.WBP_PalItemSlotButtonBase_C:"
local WEAPON = 1 -- EPalItemTypeA

local function weapon(window, button)
    if not P.live(button) or button.bActivateOnPress or button.bClickDisabled
        or not button.IsEnableQuickEquip or button.bIsLongPressUsableSLot then return false end
    local tile = button.MyItemSlotWidget
    local slot = P.valid(tile) and tile.targetSlot
    if not P.valid(slot) or slot:IsEmpty() then return false end
    local u = P.find("/Script/Pal.Default__PalUtility")
    if not u then return false end
    local hud = u:GetHUDService(window)
    local lift = P.valid(hud) and hud:GetLiftSlotModel()
    if not P.valid(lift) or lift:IsLift() then return false end
    local data = u:GetItemIDManager(window):GetStaticItemData(slot:GetItemId().StaticId)
    if not P.valid(data) or data.TypeA ~= WEAPON then return false end
    local inv = u:GetLocalInventoryData(window)
    if not P.valid(inv) then return false end
    if inv:IsEquipSlot(slot) then return true end
    local bag = u:GetItemContainerManager(window):GetContainer(inv.MyInventoryInfo.CommonContainerId)
    local i = slot.SlotIndex
    return P.valid(bag) and i >= 0 and i < bag:Num() and P.same(bag:Get(i), slot)
end

return function(inventory)
    local window, pending, changed
    local installed = {}
    local _, once = P.logger()
    local function restore()
        local b = changed
        changed = nil
        if P.live(b) then b.bActivateOnPress = false end
    end
    local function finish()
        pending = false
        restore()
    end
    -- Mouse-up can land on a different item. Let that button consume the
    -- release without acting on it. Its normal mouse-down path is untouched.
    local function hover(context)
        if not pending then return end
        if not P.live(window) or not window:IsVisible() then finish(); return end
        local b = context:get()
        if P.same(changed, b) then return end
        restore()
        if P.live(b) and b.bActivateOnPress == false then
            b.bActivateOnPress = true
            changed = b
        end
    end
    local function preview(context, geometry, event)
        finish() -- also covers a release outside the inventory
        if not P.live(window) or not window:IsVisible() then return end
        local input = P.find("/Script/Engine.Default__KismetInputLibrary")
        if not input or input:PointerEvent_GetEffectingButton(event:get()).KeyName:ToString() ~= "RightMouseButton" then return end
        if weapon(window, context:get()) then
            pending = true
            hover(context)
        end
    end
    local function hook(name, fn)
        if installed[name] then return true end
        local ok = pcall(RegisterHook, BUTTON .. name, function(...)
            local success, err = pcall(fn, ...)
            if not success then once("Quick equip: " .. tostring(err)) end
        end)
        installed[name] = ok
        return ok
    end
    local function bind(w)
        if not P.live(w) then return end
        if not P.same(window, w) then finish(); window = w end
        -- Only enable press once the release guards are bound.
        if hook("OnMouseButtonUp", finish) and hook("On Hovered Internal", hover)
            and hook("OnUnhovered_Internal", function(c)
                if P.same(changed, c:get()) then restore() end
            end) then hook("OnPreviewMouseButtonDown", preview) end
    end
    inventory.subscribe({name="Quick equip", Construct=bind, Setup=bind, scan=bind})
    RegisterLoadMapPreHook(function() window, pending, changed = nil, nil, nil end)
end
