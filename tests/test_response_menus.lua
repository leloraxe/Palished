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
local function run(w,a,loops,speed)
 local rate=wrap(speed); play(wrap(w),wrap(a),wrap(0),wrap(loops),wrap(0),rate); return rate:get()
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
print("response_menus: scope, disabled, proxy nesting, invalid handles and templates passed")
