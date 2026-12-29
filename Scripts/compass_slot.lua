-- Use the native compass for bearing, distance and on-screen movement.
local P = require("palished")
local M = {
    class = "/Game/Pal/Blueprint/UI/UserInterface/InGame/Compass/WBP_Ingame_Compass.WBP_Ingame_Compass_C",
    holder = "/Game/Pal/Blueprint/UI/UserInterface/InGame/Compass/WBP_IngameCompass_BossTower.WBP_IngameCompass_BossTower_C",
}
function M.attach(compass, holder, id, at, range, offset)
    holder:SetTargetLocation(at, false)
    holder:SetLocationID(id)
    holder:SetVisibility(P.Visibility.Collapsed)
    holder:SetDisplayDistance(range)
    compass.CustomMarkerMap:Add(id, holder)
    local slot = compass.IconCanvas:AddChildToCanvas(holder)
    slot:SetAnchors({Minimum={X=0.5, Y=0}, Maximum={X=0.5, Y=0}})
    slot:SetPosition({X=0, Y=offset or 0})
end
function M.remove(compass, holder, id)
    if P.valid(compass) then compass.CustomMarkerMap:Remove(id) end
    if P.valid(holder) then holder:RemoveFromParent() end
end
return M
