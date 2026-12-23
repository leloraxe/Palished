package.path=(arg[1] or "./").."Scripts/?.lua;"..package.path
local function obj(o)
    o=o or {}
    function o:IsValid() return not self.dead end
    function o:GetAddress() return self end
    function o:HasAnyFlags() return false end
    return o
end
local function button()
    local s=obj{SlotIndex=2}
    function s:IsEmpty() return self.empty end
    function s:GetItemId() return {StaticId=1} end
    return obj{bActivateOnPress=false,IsEnableQuickEquip=true,MyItemSlotWidget=obj{targetSlot=s}}
end
local page, bag, inv, u, input, data = obj(),obj(),obj({MyInventoryInfo={}}),obj(),obj(),obj({TypeA=1})
local b,other=button(),button()
local s=b.MyItemSlotWidget.targetSlot
function page:IsVisible() return not self.hidden end
function u:GetHUDService() return self end
function u:GetLiftSlotModel() return self end
function u:IsLift() return self.held end
function u:GetItemIDManager() return self end
function u:GetStaticItemData() return data end
function u:GetLocalInventoryData() return inv end
function u:GetItemContainerManager() return self end
function u:GetContainer() return bag end
function bag:Num() return 5 end
function bag:Get(i) if i==2 then return s end end
function inv:IsEquipSlot(x) return x.equipped end
function input:PointerEvent_GetEffectingButton(event)
 return {KeyName={ToString=function() return event end}}
end
function StaticFindObject(path) if path:find("KismetInputLibrary") then return input else return u end end
local hooks,sub,map,fail={},nil,nil,true
function RegisterHook(path,fn)
    local name=assert(path:match(":(.+)$"))
    if fail and name=="OnMouseButtonUp" then error("not loaded") end
    assert(not hooks[name]); hooks[name]=fn
end
function RegisterLoadMapPreHook(fn) map=fn end
require("palished").logger=function() return print,error end
require("response_quick_equip")({subscribe=function(s) sub=s end})
sub.Construct(page)
assert(not hooks.OnPreviewMouseButtonDown)
fail=false; sub.Setup(page); sub.Setup(page)
local function ctx(o) return {get=function() return o end} end
local function down(which,k)
 hooks.OnPreviewMouseButtonDown(ctx(which),nil,ctx(k or 'RightMouseButton'))
 return which.bActivateOnPress
end
local function up(which)
 local fire=not which.bActivateOnPress
 hooks.OnMouseButtonUp(ctx(which))
 return fire
end
assert(down(b) and not up(b) and not b.bActivateOnPress)
assert(down(b))
hooks.OnUnhovered_Internal(ctx(b)); assert(not b.bActivateOnPress)
hooks["On Hovered Internal"](ctx(other))
assert(not up(other) and not other.bActivateOnPress)
assert(down(b) and not down(b,'LeftMouseButton')) -- release outside the inventory
assert(not down(b,'MiddleMouseButton'))
for _,r in ipairs({{b,'bClickDisabled'},{b,'bIsLongPressUsableSLot'},{s,'empty'},{page,'hidden'},{u,'held'},{s,'dead'}}) do
 r[1][r[2]]=true;assert(not down(b),r[2]);r[1][r[2]]=false
end
b.IsEnableQuickEquip=false;assert(not down(b));b.IsEnableQuickEquip=true
data.TypeA=7;assert(not down(b));data.TypeA=8;assert(not down(b));data.TypeA=1
assert(not down(other)) -- a different container at the same index
other.MyItemSlotWidget.targetSlot.equipped=true;assert(down(other));assert(not up(other))
b.bActivateOnPress=true;down(b);up(b);assert(b.bActivateOnPress)
map();assert(not down(other))
print('Quick equip: one request per weapon gesture, release guard, normal clicks, foreign slots and map reset passed')
