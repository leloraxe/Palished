package.path = (arg[1] or "./") .. "Scripts/?.lua;" .. package.path
local factory = require("response_menus")
local hooks = {}
function RegisterHook(path, pre, post) hooks[path] = {pre, post} end
local function wrap(v) return {get=function() return v end,set=function(_,x) v=x end} end
local function object(t)
    t=t or {}; t.IsValid=function() return true end; t.HasAnyFlags=function() return false end
    t.GetAddress=function(self) return self end; return t
end
local anim=object()
local widget=object({Anm_Open_Main_menu=anim})
widget.GetClass=function() return {GetFullName=function() return "WidgetBlueprintGeneratedClass /Game/Pal/Blueprint/UI/UserInterface/MainMenu/WBP_MainMenu.WBP_MainMenu_C" end} end
local function init(mode)
 hooks={}; factory({mode=mode, instant=mode=="instant",factor=2,once=function(s) error(s) end})
end
init("disabled"); assert(next(hooks)==nil)
init("snappier")
local play=hooks["/Script/UMG.UserWidget:PlayAnimation"][1]
local proxy=hooks["/Script/UMG.WidgetAnimationPlayCallbackProxy:CreatePlayAnimationProxyObject"]
local function run(w,a,loops,speed,direction)
 local rate=wrap(speed); play(wrap(w),wrap(a),wrap(0),wrap(loops),wrap(direction or 0),rate); return rate:get()
end
assert(run(widget,anim,1,1)==2)
assert(run(widget,anim,1,3)==6)
assert(run(widget,anim,0,1)==1)
assert(run(widget,object(),1,1)==1)
assert(run(widget,anim,1,0)==0)
local rate=wrap(1)
proxy[1](nil,nil,wrap(widget),wrap(anim),nil,wrap(1),nil,rate)
assert(rate:get()==2)
play(wrap(widget),wrap(anim),nil,wrap(1),nil,rate); assert(rate:get()==2)
proxy[2](); assert(run(widget,anim,1,1)==2)
widget.HasAnyFlags=function() return true end; assert(run(widget,anim,1,1)==1)
widget.HasAnyFlags=function() return false end
init("instant"); play=hooks["/Script/UMG.UserWidget:PlayAnimation"][1]
assert(run(widget,anim,1,1)==240)
local settings=object({Anm_CloseToOpen=anim, Anm_List_OutToIn=anim})
settings.GetClass=function() return {GetFullName=function() return "WidgetBlueprintGeneratedClass /Game/Pal/Blueprint/UI/UserInterface/MainMenu/Option/WBP_OptionSettings.WBP_OptionSettings_C" end} end
assert(run(settings,anim,1,1)==240)
settings.IsValid=function() return false end; assert(run(settings,anim,1,1)==1)
settings.IsValid=function() return true end
settings.GetClass=function() return {GetFullName=function() return "WidgetBlueprintGeneratedClass /Game/OtherMod.OtherMod_C" end} end
assert(run(settings,anim,1,1)==1)
local function screen(path, fields)
 local w=object(fields)
 w.GetClass=function() return {GetFullName=function() return "WidgetBlueprintGeneratedClass " .. path end} end
 return w
end
local left,right=object(),object()
local pal=screen("/Game/Pal/Blueprint/UI/UserInterface/InGame/PalGauge/WBP_Ingame_PalHPGauge.WBP_Ingame_PalHPGauge_C", {Anm_PalSelect_L=left,Anm_PalSelect_R=right})
local aim=screen("/Game/Pal/Blueprint/UI/WBP_PlayerUI.WBP_PlayerUI_C", {HideShow_Aim=anim})
local hud=screen("/Game/Pal/Blueprint/UI/UserInterface/InGame/PlayerGauge/WBP_Ingame_PlayerGauge_Separated.WBP_Ingame_PlayerGauge_Separated_C", {Anm_ShowHideRight=anim})
for _, mode in ipairs({"snappier","instant"}) do
 init(mode); play=hooks["/Script/UMG.UserWidget:PlayAnimation"][1]
 local expected=mode=="instant" and 240 or 2
 assert(run(pal,left,1,1)==expected); assert(run(pal,right,1,1)==expected)
 assert(run(pal,anim,1,1)==1) -- Damage and unrelated animations untouched.
 for _, w in ipairs({aim,hud}) do
  assert(run(w,anim,1,1,1)==2) -- Reverse HUD reveals need intermediate frames, including in Instant.
  assert(run(w,anim,1,1,0)==1) -- Hide stays vanilla.
  assert(run(w,anim,1,1,2)==1)
 end
 local range=hooks["/Script/UMG.WidgetAnimationPlayCallbackProxy:CreatePlayAnimationTimeRangeProxyObject"]
 local ordinary=hooks["/Script/UMG.WidgetAnimationPlayCallbackProxy:CreatePlayAnimationProxyObject"]
 for _, a in ipairs({left,right}) do
  local speed,start,finish,loops,dir=wrap(1),wrap(0.25),wrap(0.75),wrap(1),wrap(0)
  assert(range[1](nil,nil,wrap(pal),wrap(a),start,finish,loops,dir,speed)==nil)
  assert(speed:get()==expected)
  ordinary[1](nil,nil,wrap(pal),wrap(a),start,loops,dir,speed)
  play(wrap(pal),wrap(a),start,loops,dir,speed)
  assert(speed:get()==expected) -- Nested proxies and PlayAnimation cannot multiply twice.
  ordinary[2](); range[2]()
  assert(start:get()==0.25 and finish:get()==0.75 and loops:get()==1 and dir:get()==0)
  assert(run(pal,a,1,1)==expected) -- Depth restored after native completion.
 end
end
print("response_menus: scope, reveal-only, Pal selection, proxy nesting and time-range parameters passed")
