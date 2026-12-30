-- Behavioral harness: Palished's tab in the shared Mod Settings menu of the Settings window, driven through the real
-- settings_tab.lua, mods_tab.lua and config_file.lua on a fake engine that does what the game's Blueprints do (read in the game's
-- files, 2026-12-11; see the harness below): the left column, the scroll list, the tab bar, the clicks. How several mods share
-- the menu is tests/test_mods_tab.lua's. Values come from config.lua and go back to it when the game applies.
local root=arg[1] or './'
package.path=root..'Scripts/?.lua;'..package.path -- palished.lua, which config_file.lua and settings_tab.lua share
local install=assert(io.open(root..'INSTALL.txt'))
local RELEASE=assert(install:read('l'):match('^(Palished %S+) '))
install:close()
local SRC=assert(io.open(root..'Scripts/settings_tab.lua')):read('a')
local CONFIG=assert(io.open(root..'Scripts/config_file.lua')):read('a')
local MODS=assert(io.open(root..'Scripts/mods_tab.lua')):read('a')
local dir=os.tmpname();os.remove(dir);assert(os.execute('mkdir -p "'..dir..'/Scripts"'))
local function put(text) local f=assert(io.open(dir..'/config.lua','w'));f:write(text);f:close() end
local function get() local f=io.open(dir..'/config.lua');local t=f:read('a');f:close();return t end
local SHIPPED=assert(io.open(root..'config.lua')):read('a')
assert(os.execute('mkdir -p "'..dir..'/Pictures"'))
for _,name in ipairs({'settings-hud','settings-compass','settings-effigies-all','settings-effigies-compact','settings-effigies-off',
        'settings-layout-normal','settings-layout-compact'}) do
    local f=assert(io.open(dir..'/Pictures/'..name..'.jpg','w'));f:write('jpg');f:close()
end
for _,name in ipairs({'settings-spheres.jpg','settings-spheres.mp4'}) do local f=assert(io.open(dir..'/Pictures/'..name,'w'));f:write('x');f:close() end
-- HARNESS BEGIN: the fake game, as the game's Blueprints do it (WBP_OptionSettings, _Tab, _TabButton, _MenuButton, read in the
-- game's files on 2026-12-11): the left column of five designer buttons, the scroll list the pages are added to, the five pages
-- shown and hidden by visibility, the tab bar with its three designer tabs and its Q/E icons, 'Set Tab Action', the click of a
-- left button (the animation and Switching when another page is shown), SetupTabs, NextTab and PreTab.
local OPT='/Game/Pal/Blueprint/UI/UserInterface/MainMenu/Option/'
local WINDOW=OPT..'WBP_OptionSettings.WBP_OptionSettings_C'
local MENU=OPT..'WBP_OptionSettings_MenuButton.WBP_OptionSettings_MenuButton_C'
local TAB=OPT..'WBP_OptionSettings_Tab.WBP_OptionSettings_Tab_C'
local TAB_BUTTON=OPT..'WBP_OptionSettings_TabButton.WBP_OptionSettings_TabButton_C'
local MENU_CLICK=MENU..':BndEvt__WBP_OptionSettings_MenuButton_WBP_PalInvisibleButton_K2Node_ComponentBoundEvent_2_CommonButtonBaseClicked__DelegateSignature'
local MENU_HOVER=MENU..':BndEvt__WBP_OptionSettings_MenuButton_WBP_PalInvisibleButton_K2Node_ComponentBoundEvent_0_CommonButtonBaseClicked__DelegateSignature'
local TAB_CLICK=TAB_BUTTON..':BndEvt__WBP_OptionSettings_TabButton_WBP_PalCommonButton_K2Node_ComponentBoundEvent_0_CommonButtonBaseClicked__DelegateSignature'
local LEFT={graphic={'Graphic',0},sound={'Sound',1},game={'Control',2},other={'Other',3},key={'Key',4}}
local function leftPath(which) return WINDOW..':BndEvt__WBP_OptionSettings_WBP_OptionSettings_MenuButton_'..LEFT[which][1]..'_K2Node_ComponentBoundEvent_'..LEFT[which][2]..'_OnClicked__DelegateSignature' end

local E,n
local function obj(t) t=t or {};n=n+1;t.address=t.address or n;t.alive=true
    function t:IsValid() return self.alive end
    function t:GetAddress() E.addressReads=(E.addressReads or 0)+1;return self.address end
    function t:GetFName() local s=self.name or 'X';return {ToString=function() return s end} end
    function t:HasAnyFlags(f) return self.flags and (self.flags&f)~=0 or false end
    function t:SetVisibility(v) self.visibility=v end
    function t:GetVisibility() return self.visibility or 0 end
    function t:IsVisible() return (self.visibility or 0)~=1 and (self.visibility or 0)~=2 end
    function t:GetParent() return self.parent end
    function t:GetOuter() return self.outer end
    function t:GetClass() return self.class end
    function t:IsA(c) return self.kind==c end
    function t:SetFocus() E.focused=self end
    return t end
local function array(items) -- a game array as UE4SS shows it: 1-based, # is its length
    local data={};for i,v in ipairs(items or {}) do data[i]=v end
    return setmetatable({},{__len=function() return #data end,__index=function(_,i) return data[i] end,
        __newindex=function(_,i,v) if i<1 or i>#data+1 then error('array index out of range') end data[i]=v end,
        __pairs=function() return next,data,nil end})
end
local function slot(kind) local s=obj({kind=kind,Padding={Left=0,Top=0,Right=0,Bottom=0},Size={Value=1,SizeRule=0},HorizontalAlignment=0,VerticalAlignment=0})
    function s:SetLayout(v) assert(v.Offsets and v.Anchors and v.Alignment,'a whole layout');self.offsets=v.Offsets;self.anchors=v.Anchors;self.alignment=v.Alignment end
    function s:GetLayout() return {Offsets=self.offsets,Anchors=self.anchors,Alignment=self.alignment} end
    function s:SetAutoSize(v) self.auto=v end;function s:GetAutoSize() return self.auto end
    function s:SetZOrder(v) self.z=v end;function s:GetZOrder() return self.z end
    function s:SetPosition(v) self.Position=v end
    function s:SetPadding(v) self.Padding=v end;function s:SetSize(v) self.Size=v end
    function s:SetHorizontalAlignment(v) self.HorizontalAlignment=v end;function s:SetVerticalAlignment(v) self.VerticalAlignment=v end
    return s end
local function panel(name) local p=obj({name=name,children={}})
    -- a widget put (back) into the tree has its Construct run, and its children's: the game's rows reset their label there
    local function construct(w) if w.Construct then w:Construct();w.constructs=(w.constructs or 0)+1 end for _,c in ipairs(w.children or {}) do construct(c) end end
    local function add(w,kind) p.children[#p.children+1]=w;w.parent=p;w.Slot=slot(kind);construct(w);return w.Slot end
    function p:SetWidthOverride(v) self.width=v end
    function p:SetHeightOverride(v) self.height=v end
    function p:AddChild(w) return add(w,'generic') end
    function p:AddChildToCanvas(w) return add(w,'canvas') end
    function p:AddChildToVerticalBox(w) return add(w,'vertical') end
    function p:AddChildToHorizontalBox(w) return add(w,'horizontal') end
    function p:AddChildToOverlay(w) return add(w,'overlay') end
    function p:GetChildrenCount() return #self.children end
    function p:GetChildAt(i) return self.children[i+1] end
    function p:RemoveFromParent() local par=self.parent;if not par then return end for i,c in ipairs(par.children) do if c==self then table.remove(par.children,i);break end end self.parent=nil end
    function p:RemoveChildAt(i) local w=table.remove(self.children,i+1);if w then w.parent=nil;E.removed[#E.removed+1]=w end return w~=nil end
    return p end
local function text(name) local t=obj({name=name,Font={Size=18},ColorAndOpacity={R=1}})
    function t:SetText(v) self.text=v end;function t:GetText() local s=self.text;return {ToString=function() return s end} end
    function t:SetFont(f) self.font=f.Size;self.Font={Size=f.Size} end
    function t:SetColorAndOpacity(c) self.color=c end
    return t end
local function image(name) local i=obj({name=name,kind='/Script/UMG.Image',Brush={id=name},ColorAndOpacity={R=1,G=0.8}})
    function i:SetBrush(b) self.brush=b end
    function i:SetBrushResourceObject(o) assert(o.alive,'a live texture');self.resource=o end
    function i:SetBrushFromTexture(t,match) E.brushWrites=(E.brushWrites or 0)+1;assert(match==true or t.relic or t.name:find('minimap%-'),'pictures at their own size');assert(t.alive,'a live texture');self.texture=t end
    function i:SetColorAndOpacity(c) self.color=c end
    return i end
local function row(name) -- WBP_OptionSettings_ListContent: its Construct sets the label to the class's default text
    local r=obj({name=name or 'row'});r.BP_PalTextBlock_Name=text('BP_PalTextBlock_Name');r.Button=obj({name='Button'})
    r.WBP_OptionSettings_ListContentSwitch=obj({name='Switch'});r.WBP_OptionSettings_ListContentLR=obj({name='LR',Current=0})
    function r:Construct() self.BP_PalTextBlock_Name.text='default' end
    function r:SetInteractable(v) self.interactable=v end
    function r:SetSwitcher(on) self.WBP_OptionSettings_ListContentSwitch.CurrentIsOn=on end
    function r:SetSelecter_String(list,i) self.selections=list;self.WBP_OptionSettings_ListContentLR.Current=i end
    return r end
local function tabButton(name)
    local b=obj({name=name,class=E.buttonClass,lit=0})
    b.WidgetTree={RootWidget=panel('CanvasPanel_0')};b.WidgetTree.RootWidget:AddChildToCanvas(panel('CanvasPanel_69')).Size={X=280,Y=36}
    b.WBP_PalCommonButton={IsPressed=function() return E.pressed==b end}
    function b:GetCachedGeometry() return {} end
    function b:SetName(t,i) self.label=t;self.Index=i end
    function b:SetTabActive(a) if a~=self.active then self.active=a;self.lit=self.lit+1 end end
    function b:width() return self.WidgetTree.RootWidget.children[1].Slot.Size.X end
    return b end
local function menuButton(name,class)
    local b=obj({name=name,class=class or E.menuClass,IsFocusing=false});b.BP_PalTextBlock_Name=text('BP_PalTextBlock_Name');b.WBP_PalInvisibleButton=obj({name='Invisible '..name})
    function b:Construct() self.BP_PalTextBlock_Name.text='default' end
    return b end

local function fire(path,object)
    for _,fn in ipairs(E.hooks[path] or {}) do E.inHook=true;fn({get=function() return object end});E.inHook=false end
end
local NAMES3={'Common','Keyboard','Controller Pad'}
-- the Settings window, as the game builds it for an opening
local function newWindow(opts)
    opts=opts or {}
    local w=obj({name='WBP_OptionSettings_C_1',Switching=false,qe=0,switches=0,class=obj({name='WBP_OptionSettings_C'})});local tree=obj({name='WidgetTree',outer=w});w.WidgetTree=tree
    E.windows=(E.windows or 0)+1;local serial=E.windows;function tree:GetFullName() return 'WidgetTree /Transient.WBP_OptionSettings_C_'..serial..'.WidgetTree' end
    if opts.address then w.address=opts.address end
    w.Anm_List_OutToIn=obj({name='Anm_List_OutToIn'});function w:IsAnimationPlaying(a) return E.fading==true and a==self.Anm_List_OutToIn end
    local col=panel('VerticalBox_0');w.column=col
    w.leftButtons={}
    for which,k in pairs({graphic='Graphic',sound='Sound',game='Game',other='Other',key='Key'}) do w.leftButtons[which]=menuButton('WBP_OptionSettings_MenuButton_'..k) end
    for _,which in ipairs({'graphic','sound','game','other','key'}) do
        local b=w.leftButtons[which];col:AddChildToVerticalBox(b);b.Slot.Padding={Left=0,Top=0,Right=0,Bottom=28}
        w[b.name]=b
    end
    w.leftButtons.other:SetVisibility(1)
    local lower=panel('VerticalBox_137');for _,nm in ipairs({'S_Mod','S_Form','S_EULA'}) do lower:AddChildToVerticalBox(menuButton('WBP_OptionSettings_MenuButton_'..nm,E.menuSClass)) end
    -- the tab bar
    local tab=obj({name='WBP_OptionSettings_Tab',outer=tree});tab.Slot=slot('vertical');tab.Slot.Size={Value=0.08,SizeRule=1};w.WBP_OptionSettings_Tab=tab;w.tab=tab
    local cur=0;local writes=0
    setmetatable(tab,{__index=function(t,k) if k=='Current' then return cur end if k=='writes' then return writes end end,
        __newindex=function(t,k,v) if k=='Current' then cur=v;writes=writes+1 else rawset(t,k,v) end end})
    local root=panel('CanvasPanel_0');local bar=panel('HorizontalBox_0');root:AddChildToCanvas(bar);tab.bar=bar;tab.root=root
    local left,right=obj({name='WBP_PalKeyGuideIcon_Left',class=E.iconClass}),obj({name='WBP_PalKeyGuideIcon_Right',class=E.iconClass})
    function left:GetDesiredSize() return {X=E.iconW,Y=36} end
    local b0,b1,b2=tabButton('WBP_OptionSettings_TabButton'),tabButton('WBP_OptionSettings_TabButton_1'),tabButton('WBP_OptionSettings_TabButton_2')
    for _,x in ipairs({left,b0,b1,b2,right}) do bar:AddChildToHorizontalBox(x) end
    b0.Slot.Padding={Left=0,Top=0,Right=1,Bottom=0};b1.Slot.Padding={Left=0,Top=0,Right=1,Bottom=0};right.Slot.Padding={Left=20,Top=0,Right=0,Bottom=0};left.Slot.Padding={Left=0,Top=0,Right=20,Bottom=0}
    tab.Tabs=array({b0,b1,b2});tab.ActiveTabs=array({})
    function tab:SetupTabs(names) -- the game's SetupTabs, then the mods' hooks, then what an old-style mod does one moment after
        local active={}
        for i=1,#self.Tabs do self.Tabs[i]:SetTabActive(false);self.Tabs[i]:SetVisibility(1) end
        for i,nm in ipairs(names) do if i<=#self.Tabs then local b=self.Tabs[i];b:SetName(nm,i-1);b:SetVisibility(4);active[#active+1]=b end end
        self.ActiveTabs=array(active);self.ActiveTabs[1]:SetTabActive(true);self.Current=0
        fire(TAB..':SetupTabs',self)
        for _,f in ipairs(E.afterSetup) do f(self) end
    end
    function tab:SwitchTabTo(i) if i~=self.Current then self.ActiveTabs[self.Current+1]:SetTabActive(false);self.Current=i;self.ActiveTabs[i+1]:SetTabActive(true) end end
    function tab:SwitchTab(nx) local c=self.Current
        if nx and c<#self.ActiveTabs-1 then self:SwitchTabTo(c+1) elseif not nx and c>0 then self:SwitchTabTo(c-1) end end
    -- the five pages, added to the scroll list, collapsed
    local scroll=panel('ScrollBox_0');w.scroll=scroll
    local list=obj({name='WBP_PalCommonScrollList'});w.WBP_PalCommonScrollList=list
    function list:AddWidget(x) if E.addWidgetFails then error('AddWidget refused a plain VerticalBox') end
        if E.wrapAdd then local wrap=panel('Wrapper');scroll:AddChildToVerticalBox(wrap);wrap:AddChildToVerticalBox(x) else scroll:AddChildToVerticalBox(x) end end
    local game=panel('WBP_Control_Settings_C_1');game.SomethingChanged=false;game.Current=0;game.flags=opts.flags
    game.WidgetTree=obj({name='WidgetTree',outer=game})
    local base=panel('CanvasPanel_175');game.base=base
    local common,km,gp=panel('VerticalBox_Common'),panel('VerticalBox_KM'),panel('VerticalBox_GP')
    for _,b in ipairs({common,km,gp}) do base:AddChildToCanvas(b) end
    game.VerticalBox_Common=common
    if not opts.noHeader then local h=text('BP_PalTextBlock_C_1');h.class=E.textClass;common:AddChildToVerticalBox(h);h.Slot.Padding={Left=0,Top=6,Right=0,Bottom=6} end
    if not opts.noTips then
        local tips=panel('Overlay_Language_Tips');common:AddChildToVerticalBox(tips);tips.Slot.Padding={Left=30,Top=4,Right=30,Bottom=12}
        local bg,tx,ic=image('Image_52'),text('Text_Language_tips'),image('Image_105')
        tx.class=E.textClass;tx.Font={Size=E.tipsSize or 14};tx.ColorAndOpacity={yellow=true}
        for _,x in ipairs({bg,tx,ic}) do tips:AddChildToOverlay(x) end
        tx.Slot.Padding={Left=40,Top=0,Right=12,Bottom=0};ic.Slot.Padding={Left=6,Top=0,Right=0,Bottom=0};ic.Slot.HorizontalAlignment=1
    end
    local sample=row('WBP_OptionSettings_Common_HideCraftExpLog');common:AddChildToVerticalBox(sample);sample.Slot.Padding={Left=0,Top=0,Right=0,Bottom=4}
    local boxes={common,km,gp}
    game.VerticalBoxs=array(opts.notReady and {} or boxes)
    function game:SwitchPanel(i) self.Current=i;for k=1,#self.VerticalBoxs do self.VerticalBoxs[k]:SetVisibility(1) end;self.VerticalBoxs[i+1]:SetVisibility(4) end
    function game:SwitchTab(nx) local c=self.Current
        if nx and c<#self.VerticalBoxs-1 then self:SwitchPanel(c+1) elseif not nx and c>0 then self:SwitchPanel(c-1) end end
    w.GameSettings=game;w.base=base
    w.GraphicSettings,w.AudioSettings,w.OtherSettings,w.KeySettings=panel('WBP_Graphic_Settings_C'),panel('WBP_Sound_Settings_C'),panel('WBP_Other_Settings_C'),panel('WBP_Key_Settings_C')
    for _,x in ipairs({w.GraphicSettings,w.AudioSettings,game,w.OtherSettings,w.KeySettings}) do list:AddWidget(x);x:SetVisibility(1) end
    w.CanvasPanel_Settings=obj({name='CanvasPanel_Settings'});w.CanvasPanel_Settings:SetVisibility(1);w.canvas=w.CanvasPanel_Settings
    w.BP_PalTextBlock_Default,w.WBP_PalKeyGuideIcon_Default=obj({name='Default text'}),obj({name='Default icon'})
    w.pageOf={graphic=w.GraphicSettings,sound=w.AudioSettings,game=game,other=w.OtherSettings,key=w.KeySettings}
    w['Set Tab Action']=function(self,on) E.tabActions[#E.tabActions+1]=on;self.qe=on and self.qe+1 or 0 end
    function w:ResetScroll() E.scrolls=E.scrolls+1 end
    function w:SwitchTabTo(i) self.switches=self.switches+1;self.tab:SwitchTabTo(i);if self.GameSettings:IsVisible() then self.GameSettings:SwitchPanel(i) else E.keyCalls=E.keyCalls+1 end end
    -- what a click on a left button shows, as the game's blocks do (Game Settings and Controls set up the tabs)
    function w:showBlock(which)
        for _,p in pairs(self.pageOf) do p:SetVisibility(1) end
        self.canvas:SetVisibility(4);self.pageOf[which]:SetVisibility(4)
        self.BP_PalTextBlock_Default:SetVisibility(which=='other' and 1 or 4);self.WBP_PalKeyGuideIcon_Default:SetVisibility(which=='other' and 1 or 4)
        if which=='game' or which=='key' then
            tab:SetVisibility(4);tab:SetupTabs(which=='key' and {'Common','Keyboard'} or NAMES3)
            if which=='game' then game:SwitchPanel(0) end
            self['Set Tab Action'](self,which=='game' or true)
        else tab:SetVisibility(1);self['Set Tab Action'](self,false) end
        self.LastFocus=self.leftButtons[which].WBP_PalInvisibleButton
    end
    function w:clickLeft(which) -- the window's own handler for the button, then the hooks of its function
        if not (self.pageOf[which]:IsVisible() or self.Switching) then
            if not self.canvas:IsVisible() then self:showBlock(which)
            else self.Switching=true;self.pending=function() self.Switching=false;self:showBlock(which) end end
        end
        fire(leftPath(which),self)
    end
    function w:finish() local f=self.pending;self.pending=nil;if f then f() end end
    function w:clickMenu(b) -- a click on a left button (the invisible button's click, then OnClicked for the game's own)
        for which,x in pairs(self.leftButtons) do if x==b then self:clickLeft(which) end end
        fire(MENU_CLICK,b)
    end
    function w:clickTab(b) -- the game's three tabs are bound to the window's SwitchTabTo; clones are not
        for i=1,#self.tab.Tabs do if self.tab.Tabs[i]==b then self:SwitchTabTo(b.Index) end end
        fire(TAB_CLICK,b)
    end
    function w:NextTab() if self.GameSettings:IsVisible() or self.KeySettings:IsVisible() then self.tab:SwitchTab(true);if self.GameSettings:IsVisible() then self.GameSettings:SwitchTab(true) end end fire(WINDOW..':NextTab',self) end
    function w:PreTab() if self.GameSettings:IsVisible() or self.KeySettings:IsVisible() then self.tab:SwitchTab(false);if self.GameSettings:IsVisible() then self.GameSettings:SwitchTab(false) end end fire(WINDOW..':PreTab',self) end
    function w:press(forward) E.frame=E.frame+1;for _=1,self.qe do if forward then self:NextTab() else self:PreTab() end end end -- one press, once for each registration
    function w:back() fire(WINDOW..':BackAction',self) end
    function w:hover(b) b.IsFocusing=true;fire(MENU_HOVER,b) end
    w.afterIcons={left,right}
    return w
end

-- the loader's globals and the game's objects; fresh for each test
local function world(opts)
    opts=opts or {};n=0
    E={named={},inputType=0,logs={},hooks={},afterSetup={},tabActions={},removed={},scrolls=0,keyCalls=0,frame=100,iconW=opts.iconW or 40,vpw=opts.vpw or 1920,scale=opts.scale or 1,created=0,wrapAdd=opts.wrapAdd,tipsSize=opts.tipsSize,minFont=opts.minFont}
    E.buttonClass=obj({name='WBP_OptionSettings_TabButton_C'});E.menuClass=obj({name='WBP_OptionSettings_MenuButton_C'});E.menuSClass=obj({name='WBP_OptionSettings_MenuButton_S_C'})
    E.iconClass=obj({name='WBP_PalKeyGuideIcon_C'});E.textClass=obj({name='BP_PalTextBlock_C'});E.rowClass=obj({name='ListContent_C'})
    E.vertical=obj({name='VerticalBox'});E.horizontal=obj({name='HorizontalBox'});E.imageClass=obj({name='Image'});E.overlayClass=obj({name='Overlay'});E.textblock=obj({name='TextBlock'})
    E.media={MediaPlayer=obj({name='MediaPlayer'}),FileMediaSource=obj({name='FileMediaSource'}),MediaTexture=obj({name='MediaTexture'})};E.players={}
    FName=function(s) return s end;FText=function(s) return s end
    print=function(s) E.logs[#E.logs+1]=tostring(s):gsub('\n$','') end
    E.pc=obj({})
    local widgets,utility,layout,statics,rendering,kismet,subsystems=obj({}),obj({}),obj({}),obj({}),obj({}),obj({}),obj({})
    E.commonInput=obj({name='CommonInputSubsystem'})
    function kismet:GetFrameCount() if E.noFrameCount then error('no GetFrameCount') end return E.frame end
    function subsystems:GetLocalPlayerSubsystem(c,class) assert(c.alive and class==E.commonInput,'the common input subsystem');if E.noInput then error('no subsystem') end return {GetCurrentInputType=function() return E.inputType end} end
    function utility:GetLocalPlayerController(c) assert(c.alive);return E.pc end
    function utility:GetOptionSubsystem(c) assert(c.alive);return {GetUISettings=function() return {MinFontSize=E.minFont or 0} end} end
    function layout:GetViewportSize(c) assert(c.alive);if E.noViewport then error('no viewport') end return {X=E.vpw,Y=1080} end
    function layout:GetViewportScale(c) return E.scale end
    function layout:GetMousePositionOnPlatform() return E.mouse end
    function layout:GetMousePositionOnViewport() return E.mouse end
    E.slate=obj();E.sizebox=obj()
    function E.slate:GetLocalSize(g) return {X=E.vpw,Y=1080} end
    function E.slate:AbsoluteToLocal(g,mouse) return mouse end
    function statics:GetRealTimeSeconds(c) assert(c.alive);if E.noRealTime then error('no real time') end return E.frame/10 end
    function rendering:ImportFileAsTexture2D(c,file) assert(c.alive);E.imports=E.imports or {};E.imports[#E.imports+1]=file;if opts.refuse then return nil end return obj({name=file:match('([%w%-]+)%.%a+$')}) end
    function widgets:Create(owner,class,pc)
        assert(owner.alive and pc==E.pc,'made for the local player');E.created=E.created+1
        if class==E.buttonClass then return tabButton('ours') end
        if class==E.menuClass then return menuButton('menu clone') end
        if class==E.rowClass then return row('row') end
        error('unexpected class '..tostring(class and class.name))
    end
    StaticFindObject=function(p)
        if p:find("^/Transient%.") then E.nameLookups=(E.nameLookups or 0)+1 end
        if p=='/Script/UMG.Default__WidgetBlueprintLibrary' then return widgets end
        if p=='/Script/Pal.Default__PalUtility' then return utility end
        if p=='/Script/UMG.Default__WidgetLayoutLibrary' then return layout end
        if p=='/Script/Engine.Default__GameplayStatics' then return statics end
        if p=='/Script/Engine.Default__KismetSystemLibrary' then return kismet end
        if p=='/Script/Engine.Default__SubsystemBlueprintLibrary' then return subsystems end
        if p=='/Script/CommonInput.CommonInputSubsystem' then return E.commonInput end
        if p:find('^/Transient%.') then return E.named[p] end -- an object of a window's tree, by path; nil when none
        if p=='/Script/Engine.Default__KismetRenderingLibrary' then return rendering end
        if p=='/Script/Engine.Default__KismetInternationalizationLibrary' then -- the game's text language, an FString
            return {GetCurrentLanguage=function() return {ToString=function() return E.language or 'en' end} end}
        end
        if p=='/Script/UMG.SizeBox' then return E.sizebox end
        if p=='/Script/UMG.Default__SlateBlueprintLibrary' then return E.slate end
        if p=='/Script/UMG.VerticalBox' then return E.vertical end
        if p=='/Script/UMG.HorizontalBox' then return E.horizontal end
        if p=='/Script/UMG.Image' then return E.imageClass end
        if p=='/Script/UMG.Overlay' then return E.overlayClass end
        if p=='/Script/UMG.TextBlock' then return E.textblock end
        if p:find('^/Script/MediaAssets%.') then return assert(E.media[p:match('%.(%w+)$')],'a media class') end
        error('unexpected find '..p)
    end
    LoadAsset=function(p)
        assert(not E.inHook,'no LoadAsset inside a hook: '..p)
        if p==OPT..'WBP_OptionSettings_ListContent.WBP_OptionSettings_ListContent_C' then return E.rowClass end
        if p=='/Game/Pal/Blueprint/UI/PalTextBlock/BP_PalTextBlock.BP_PalTextBlock_C' then E.textLoads=(E.textLoads or 0)+1;return E.textClass end
        if p:find('T_icon_map_player',1,true) then return obj({relic=true,name=p}) end
        if p:find('T_prt_CheckMark',1,true) then return obj({relic=true,name=p}) end
        if p:find('T_itemicon_Relic',1,true) then E.relicLoads=(E.relicLoads or 0)+1;return not E.noIcon and obj({relic=true,name=p}) or nil,true end
        error('unexpected load '..p)
    end
    StaticConstructObject=function(class,outer,name)
        assert(outer.alive)
        -- the media player (opened, it plays: PlayOnOpen), its file source, its texture (a width once a frame is drawn)
        if class==E.media.MediaPlayer then
            local pl=obj({name='player',state='new',class=class});E.players[#E.players+1]=pl
            function pl:SetLooping(on) self.looping=on end
            function pl:OpenSource(src) self.source=src;if E.noOpen then return false end self.state='playing';return true end
            function pl:Play() self.state='playing' end
            function pl:Pause() self.state='paused' end
            function pl:Close() self.state='closed' end
            return pl
        elseif class==E.media.FileMediaSource then return obj({name='source'})
        elseif class==E.media.MediaTexture then
            local t=obj({name='video'});E.players[#E.players].texture=t -- made after its player
            function t:SetMediaPlayer(pl) self.player=pl end
            function t:GetWidth() return E.videoWidth or 0 end
            return t
        end
        if name==nil then
            E.privateCount=(E.privateCount or 0)+1
            name='AutoWidget_'..n -- fake Unreal's unique automatic name, unrelated to the mod
        else E.namedCount=(E.namedCount or 0)+1 end
        local full=outer.GetFullName and outer:GetFullName():match('^%S+%s+(.+)$');local path=full and full..'.'..name
        assert(not (path and E.named[path]),'a name taken in the window\'s tree is never constructed again (the engine would rebuild the old widget in place): '..tostring(path))
        local o
        if class==E.sizebox or class==E.vertical or class==E.overlayClass or class==E.horizontal then o=panel(name)
        elseif class==E.imageClass then o=image(name)
        else assert(class==E.textClass or class==E.textblock,'a text');o=text(name) end
        if path then E.named[path]=o end
        return o
    end
    return E
end
local function logged(t) local c=0 for _,l in ipairs(E.logs) do if l:find(t,1,true) then c=c+1 end end return c end
local function walk(box,fn) for _,c in ipairs(box.children or {}) do fn(c);if c.children then walk(c,fn) end end end
local function named(box,name) local f;walk(box,function(c) if c.name==name and not f then f=c end end);return f end
local function childNames(p) local t={} for _,c in ipairs(p.children) do t[#t+1]=c.name end return table.concat(t,',') end
local function count(parent,name) local k=0 for _,c in ipairs(parent.children) do if c.name==name then k=k+1 end end return k end
-- HARNESS END

local PAGE=OPT..'WBP_Control_Settings.WBP_Control_Settings_C'
local SWITCH=OPT..'WBP_OptionSettings_ListContentSwitch.WBP_OptionSettings_ListContentSwitch_C:ExecuteUbergraph_WBP_OptionSettings_ListContentSwitch'
local LR=OPT..'WBP_OptionSettings_ListContentLR.WBP_OptionSettings_ListContentLR_C:ExecuteUbergraph_WBP_OptionSettings_ListContentLR'
local APPLY,RESET,SETUP=PAGE..':ApplySettings',WINDOW..':ResetInnerSettingWidgets',TAB..':SetupTabs'
local function load(opts)
    opts=opts or {}
    world(opts)
    E.jobs={};E.registers={};E.shared={collectionCount=opts.mode or 'all',minimap='off',minimapTurn='north',minimapSize='medium',minimapZoom='medium',minimapPlace='topleft',minimapOffsetX='0',minimapOffsetY='0',minimapOpacity='100',minimapInfo='both',minimapEffigies='off',minimapEffigyKind='all',minimapDungeons='off',minimapBosses='off',minimapPals='off',minimapUnderground='off'};E.turnedOn={};E.minimaps=0
    RegisterHook=function(p,fn)
        E.registers[p]=(E.registers[p] or 0)+1
        if E.unloaded then error('no UFunction '..p) end -- the loader refuses a function whose package is not loaded
        E.hooks[p]=E.hooks[p] or {};assert(#E.hooks[p]==0,'one hook each: '..p);E.hooks[p][1]=fn
    end
    NotifyOnNewObject=function(p,fn) assert(p==WINDOW,'the window is the creation watched: '..p);E.notify=fn end
    RegisterLoadMapPreHook=function(fn) E.mapHook=fn end
    package.loaded.config_file=nil;package.loaded.mods_tab=nil -- each load of the mod is a fresh Lua state
    package.preload.config_file=function() return assert(_G.load(CONFIG,'@'..dir..'/Scripts/config_file.lua'))() end
    package.preload.mods_tab=function() return assert(_G.load(MODS,'@'..dir..'/Scripts/mods_tab.lua'))() end
    local later=function(ms,fn) E.jobs[#E.jobs+1]={ms=ms,fn=fn} end
    assert(_G.load(SRC,'@'..dir..'/Scripts/settings_tab.lua'))()(later,E.shared,function(m) E.turnedOn[#E.turnedOn+1]=m end,function() E.minimaps=E.minimaps+1 end,
        function() if E.measure then return table.unpack(E.measure) end end)
    return E
end
local function run(ms) local jobs=E.jobs;E.jobs={} for _,j in ipairs(jobs) do if j.ms==ms then j.fn() else E.jobs[#E.jobs+1]=j end end end
local function page(w) return named(w.scroll,'ModSettingsPage') end
local function ours(w) local p=page(w);return p and named(p,'ModPanel_Palished') end
local function button(w) for _,c in ipairs(w.column.children) do if c.name=='menu clone' then return c end end end
local function row1(w) return named(w.tab.bar,'ModSettingsTabRow1') end
local function rowsOf(box) local r={};walk(box,function(c) if c.name=='row' then r[#r+1]=c end end);return r end
local function byLabel(box,start) for _,r in ipairs(rowsOf(box)) do if r.BP_PalTextBlock_Name.text:sub(1,#start)==start then return r end end end
local function titles(box) local t={} for i,c in ipairs(box.children) do if i>2 and c.text then t[#t+1]=c.text end end return table.concat(t,',') end
-- Private content is located through its panel order and visible title, never its engine name.
local function section(box,label)
    for i,c in ipairs(box.children) do if i>2 and c.text==label then return c,box.children[i+1] end end
end
local function side(box,label) local _,next=section(box,label);return next and next.children and next end
local function picture(box,label)
    local _,next=section(box,label)
    if next and next.kind=='/Script/UMG.Image' then return next end
    local beside=next and next.children and next.children[2]
    if beside and beside.kind=='/Script/UMG.Image' then return beside end
end
local function appear(opts) local w=newWindow(opts);E.notify(w);run(100);return w end

-- 1. The window made: the left button, the page and our panel, collapsed, with its note and twenty-two rows filled from
--    config.lua; our tab in row 1; every hook of the shared menu and of ours registered once
do
    put((SHIPPED:gsub('craftRing = true,','craftRing = false,'):gsub('collectionCount = "all",','collectionCount = "compact",')))
    load();assert(logged('[Palished] Loaded: a Palished tab in the Mod Settings menu of Settings (left column, under Controls)')==1,'load line')
    local w=appear()
    assert(E.privateCount==33 and E.namedCount==5 and E.nameLookups==5,'33 private widgets without name lookups; five shared widgets keep their checks')
    local box=ours(w);assert(box and box.parent==page(w) and box.visibility==1 and page(w).visibility==1 and button(w) and #w.column.children==6,'our panel in the shared page, the button under Controls')
    local tips=box.children[2];assert(tips.Slot.Padding.Left==30 and #tips.children==3,'the tips box')
    assert(tips.children[1].brush.id=='Image_52' and tips.children[3].brush.id=='Image_105' and tips.children[3].Slot.HorizontalAlignment==1,'its background and icon')
    local note=tips.children[2];assert(note.text==RELEASE..': changes apply the next time Palworld starts; the effigy display and the minimap change at once.' and note.font==14 and note.color.yellow and note.Slot.Padding.Left==40,'its text')
    assert(titles(box)=='General,Repair bench,HUD,Workbenches,Equipment,Inventory,Compass and map,Pal Spheres,Minimap,Appearance,Tracking,Collectibles,World map and compass','sections in order')
    local hud=section(box,'HUD');assert(hud.font==18 and hud.Slot.Padding.Top==6,'titles in the Common titles\' style')
    local pic=picture(box,'HUD');assert(pic.texture.name=='settings-hud','HUD picture')
    local hudSide=side(box,'HUD');assert(pic.parent==hudSide and #hudSide.children[1].children==2 and hudSide.children[2]==pic,'HUD: rows on the left, picture on the right')
    assert(hudSide.children[1].Slot.Size.SizeRule==1 and pic.Slot.VerticalAlignment==1 and pic.Slot.Padding.Left==16,'rows fill, picture at the top')
    assert(byLabel(box,'Durability').parent==hudSide.children[1] and byLabel(box,'Fist').parent==hudSide.children[1],'HUD rows beside the picture')
    assert(picture(box,'Equipment').parent==side(box,'Equipment') and byLabel(box,'Equipment layout').parent==side(box,'Equipment').children[1],'Equipment: picture on the right')
    assert(picture(box,'Equipment').texture.name=='settings-layout-normal' and picture(box,'Equipment').visibility==4,'its picture: Normal')
    assert(picture(box,'Inventory').parent==side(box,'Inventory') and byLabel(box,'Effigies').parent==side(box,'Inventory').children[1],'Inventory: picture on the right')
    assert(picture(box,'Compass and map').parent==box and picture(box,'Compass and map').Slot.HorizontalAlignment==2,'compass: above its rows, centred')
    assert(picture(box,'Compass and map').texture.name=='settings-compass','compass picture')
    assert(not picture(box,'Repair bench') and not picture(box,'Workbenches') and not picture(box,'Minimap') and not picture(box,'Appearance'),'no picture where the words are enough')
    local rows=rowsOf(box);assert(#rows==48,'48 standard rows plus both pickers')
    local tower=byLabel(box,'Tower bosses');assert(tower and tower.parent==box and tower.WBP_OptionSettings_ListContentLR.Current==0 and table.concat(tower.selections,'|')=='Leader|Pal + leader|Off','the tower boss row: three words, Leader shown, in the compass section')
    assert(not byLabel(box,"Research lab in each work's color") and not byLabel(box,'Research lab background in motion'),'no research lab rows: moved to Growing Grounds')
    assert(not byLabel(box,'Hardwood stands in'),'no hardwood row: hidden since 1.5.1')
    assert(not byLabel(box,'Bed count') and not byLabel(box,'its bed is put in it') and not byLabel(box,'stuck under a floor') and not byLabel(box,'Base'),'no base care rows: moved to Growing Grounds')
    for i,r in ipairs(rows) do assert(r.interactable and r.Slot.Padding.Bottom==4 and r.BP_PalTextBlock_Name.text~='default' and r.constructs==1,'row '..i..' like the game\'s, its label kept') end
    assert(rows[1]==byLabel(box,'Responsiveness') and rows[1].WBP_OptionSettings_ListContentLR.Current==1 and table.concat(rows[1].selections,'|')=='Disabled|Snappier|Instant','Snappier preselected in General')
    assert(rows[2].BP_PalTextBlock_Name.text:find('Repair keys',1,true),'repair keys after General')
    assert(not byLabel(box,'Hold the repair key'),'no hold repair row: retired since Palworld 1.1')
    local ammoRow=byLabel(box,'Ammo slot');assert(ammoRow and ammoRow.parent==side(box,'Equipment').children[1] and ammoRow.WBP_OptionSettings_ListContentSwitch.CurrentIsOn==true,'the ammo slot row: ON/OFF, in the Equipment section')
    local ring,time,eff=byLabel(box,'Smooth craft ring'),byLabel(box,'Time left'),byLabel(box,'Effigies')
    assert(ring.WBP_OptionSettings_ListContentSwitch.CurrentIsOn==false and time.WBP_OptionSettings_ListContentSwitch.CurrentIsOn==true,'switches from config.lua')
    assert(eff.selections[2]=='Compact' and eff.WBP_OptionSettings_ListContentLR.Current==1,'the effigy display: Compact')
    local ep=picture(box,'Inventory');assert(ep.texture.name=='settings-effigies-compact' and ep.visibility==4,'its picture: Compact')
    assert(#row1(w).children==1 and row1(w).children[1].label=='Palished' and row1(w).children[1].Index==0,'our tab, named for the mod')
    -- the hooks: the shared menu's and ours, each registered once; no Restore to Default
    assert(logged('hook tries in')==1,'the cost of the hook tries is logged, once')
    for _,p in ipairs({MENU_CLICK,MENU_HOVER,MENU..':Construct',SETUP,TAB_CLICK,WINDOW..':NextTab',WINDOW..':PreTab',WINDOW..':BackAction',RESET,APPLY,SWITCH,LR,leftPath('graphic'),leftPath('game'),leftPath('key')}) do
        assert(E.registers[p]==1,'hooked once: '..p) end
    assert(E.registers[PAGE..':SetDefault']==nil,'Restore to Default is not hooked')
    -- 300 ms later the values again, unless something changed
    ring:SetSwitcher(true);run(300);assert(ring.WBP_OptionSettings_ListContentSwitch.CurrentIsOn==false,'settled from config.lua')
    w.GameSettings.SomethingChanged=true;ring:SetSwitcher(true);E.jobs[#E.jobs+1]={ms=300,fn=function() end};run(300)
    E.window,E.rows,E.box=w,rows,box
end

-- 2. The page on screen: our panel, our tab; a left click of the game takes it away; Q and E; the reset hook builds nothing twice
do
    local w,box=E.window,E.box
    w:clickLeft('game');w:clickMenu(button(w))
    assert(page(w):IsVisible() and box:IsVisible() and row1(w).visibility==4 and row1(w).children[1].active and w.tab.Current==0,'our panel and tab shown')
    assert(E.focused==E.rows[1].Button and w.qe==1,'the focus on our first row; Q and E registered once')
    w:press(true);assert(w.tab.Current==0 and box:IsVisible(),'one mod: E stays')
    local made=E.created;fire(RESET,w);run(100);assert(E.created==made and count(w.scroll,'ModSettingsPage')==1 and #w.column.children==6,'a second ResetInnerSettingWidgets without a reset finds all there')
    w:clickMenu(w.leftButtons.game);w:finish();assert(not page(w):IsVisible() and w.GameSettings:IsVisible() and row1(w).visibility==1,'the game\'s page')
end

-- 3. A change on one of our rows marks the window\'s Game Settings page changed; Apply writes config.lua; Restore to Default is not ours
do
    local w,rows,box=E.window,E.rows,E.box
    local dur,time,eff,rep=byLabel(box,'Durability'),byLabel(box,'Time left'),byLabel(box,'Effigies'),byLabel(box,'Repair keys')
    w.GameSettings.SomethingChanged=false
    dur:SetSwitcher(false);fire(SWITCH,dur.WBP_OptionSettings_ListContentSwitch)
    assert(w.GameSettings.SomethingChanged==true,'changed')
    w.GameSettings.SomethingChanged=false;fire(SWITCH,obj({}));assert(w.GameSettings.SomethingChanged==false,'a game row is the game\'s')
    -- the hook fires on hover too: the same value is not a change; the same row changed again is
    fire(SWITCH,dur.WBP_OptionSettings_ListContentSwitch);assert(w.GameSettings.SomethingChanged==false,'hover: nothing changed, nothing to apply')
    dur:SetSwitcher(true);fire(SWITCH,dur.WBP_OptionSettings_ListContentSwitch);assert(w.GameSettings.SomethingChanged==true,'turned back: a change');dur:SetSwitcher(false);fire(SWITCH,dur.WBP_OptionSettings_ListContentSwitch)
    w.GameSettings.SomethingChanged=false;fire(LR,byLabel(box,'Effigies').WBP_OptionSettings_ListContentLR);assert(w.GameSettings.SomethingChanged==false,'hover over the effigy row: nothing')
    local reads, brushes = E.addressReads, E.brushWrites
    fire(LR,byLabel(box,'Top of the minimap').WBP_OptionSettings_ListContentLR)
    assert(E.addressReads-reads<=3 and E.brushWrites==brushes,'hover uses bounded address lookup and no picture refresh')
    local opacity=byLabel(box,'Opacity')
    opacity:SetSelecter_String(opacity.selections,1);fire(LR,opacity.WBP_OptionSettings_ListContentLR)
    assert(E.brushWrites==brushes,'unrelated choice does not refresh pictures')
    opacity:SetSelecter_String(opacity.selections,0);fire(LR,opacity.WBP_OptionSettings_ListContentLR)
    -- the minimap's rows: words, in their own section, the shipped choices shown
    local _,shape=section(box,'Minimap')
    local off,round,square=table.unpack(shape.children)
    assert(off.label=='Off' and round.label=='Round' and square.label=='Square','all three minimap buttons visible together')
    assert(not off.active and round.active and not square.active,'round minimap by default')
    local zoom=byLabel(box,'Map range, centre to edge')
    assert(table.concat(zoom.selections,'|')=='150 m|75 m|300 m','zoom choices')
    assert(not byLabel(box,'Sideways offset') and not byLabel(box,'Vertical offset') and not byLabel(box,'Size'),'no duplicate placement rows')
    assert(table.concat(byLabel(box,'Minimap text').selections,'|')=='Region and coordinates|Coordinates|Region|Nothing' and byLabel(box,'Top of the minimap').selections[2]=='Your view','info and direction')
    local function exact(label) for _,r in ipairs(rowsOf(box)) do if r.BP_PalTextBlock_Name.text==label then return r end end end
    assert(table.concat(exact('Dungeons').selections,'|')=='Off|All, cleared ones greyed|Only those not cleared' and exact('Dungeons').WBP_OptionSettings_ListContentLR.Current==0,'the dungeons row: off by default')
    assert(table.concat(exact('Map range while flying').selections,'|')=='Off|150 m|300 m|450 m|600 m','flight choices')
    assert(table.concat(exact('Hold to enlarge panel').selections,'|')=='Off|H|Left Alt|Right Alt|Mouse 5','hold choices')
    assert(table.concat(exact('Custom map markers').selections,'|')=='Nearby|Off|Nearby and distant at edge','pin choices')
    local bosses=exact('Bosses');assert(bosses and table.concat(bosses.selections,'|')=='Off|All, beaten ones greyed|Only those not beaten' and bosses.WBP_OptionSettings_ListContentLR.Current==0,'the bosses row: three words, off by default')
    local order={};for _,r in ipairs(rowsOf(box)) do order[#order+1]=r.BP_PalTextBlock_Name.text end
    assert(table.concat(order,'|'):find('Dungeons|Bosses|Pals',1,true),'the bosses row: after the dungeons\'')
    assert(not exact('Effigy kind') and not exact('Lifmunk') and not E.relicLoads)
    assert(table.concat(order,'|'):find('Effigies|Journal notes|Effigy and note icons',1,true))
    for _,label in ipairs({"Grey out collected icons","Collected icon transparency"}) do
        assert(table.concat(exact(label).selections,"|")=="Light|Medium|Strong|Off")
    end
    assert(table.concat(exact("Journal notes").selections,"|")=="Off|Shown with checks|Missing only")
    local style=exact("Capture style")
    assert(style and table.concat(style.selections,"|")=="Numbers|Progress ring|Ring and numbers" and style.WBP_OptionSettings_ListContentLR.Current==0,"capture style defaults to numbers")
    assert(exact("Journal notes").WBP_OptionSettings_ListContentLR.Current==1,"Journal notes defaults to Shown with checks")
    assert(table.concat(exact('Effigies').selections,'|')=='Off|Discovered (grey)|Full view' and table.concat(exact('Pals').selections,'|')=='Off|Wild Pals and raiders|With capture progress' and table.concat(exact('Underground').selections,'|')=='Off|View from above','effigies, Pals and underground, off first')
    -- its look, in a section of its own: icon sizes, colours, the combat light off, the smoothness every frame
    local look=section(box,'Appearance');assert(look and look.text=='Appearance','the look\'s section')
    assert(table.concat(exact('Place icons').selections,'|')=='Medium|Large|Extra large|Small' and exact('Pal icons') and exact('Effigy and note icons'),'three icon sizes')
    assert(table.concat(exact('Frame and text colour').selections,'|')=='White|Gold|Black|Red|Blue|Green|Purple' and table.concat(exact('Map picture').selections,'|')=='Normal|Darker|Vivid|Grey','colours and tint')
    local battle=exact('Combat light around the minimap');assert(battle and battle.WBP_OptionSettings_ListContentSwitch.CurrentIsOn==false and exact('Combat light colour').selections[1]=='Red','combat light off, red selected')
    assert(table.concat(exact('Smoothness').selections,'|')=='Every frame|30 a second|15 a second' and exact('Smoothness').WBP_OptionSettings_ListContentLR.Current==0,'smoothness: every frame shown')
    w:clickMenu(button(w));w:finish()
    w:clickTab(round);zoom:SetSelecter_String(zoom.selections,1)
    style:SetSelecter_String(style.selections,2);battle:SetSwitcher(true)
    assert(round.active and not off.active and not square.active,'Round selected')
    -- the player\'s choices, then the game applies; each picture follows its own row
    local layout=byLabel(box,'Equipment layout');assert(layout and layout.parent==side(box,'Equipment').children[1] and layout.WBP_OptionSettings_ListContentLR.Current==0 and table.concat(layout.selections,'|')=="Normal|Compact",'the layout row: two words, Normal shown')
    assert(not byLabel(box,'Food slots') and not byLabel(box,'Aligned'),'one row for the equipment screen')
    time:SetSwitcher(false);eff:SetSelecter_String(eff.selections,2);layout:SetSelecter_String(layout.selections,1)
    fire(LR,eff.WBP_OptionSettings_ListContentLR);assert(picture(box,'Inventory').texture.name=='settings-effigies-off','picture: Off')
    fire(LR,layout.WBP_OptionSettings_ListContentLR);assert(picture(box,'Equipment').texture.name=='settings-layout-compact' and picture(box,'Inventory').texture.name=='settings-effigies-off','layout picture: Compact, the effigy one kept')
    fire(APPLY,w.GameSettings)
    local t=get();assert(t:find('    craftTime = false,',1,true) and t:find('    durabilityBar = false,',1,true) and t:find('    craftRing = true,',1,true) and t:find('collectionCount = "off",',1,true) and t:find('equipmentLayout = "compact",',1,true),'written')
    assert(t:find('settingsTab = true,',1,true) and t:find('Missing settings use their defaults. The minimap starts round.',1,true),'other lines kept')
    assert(t:find('minimapCaptureStyle = "both"',1,true) and t:find('minimapBattle = true',1,true),'saved both display choices')
    assert(E.shared.minimapCaptureStyle=='both' and E.shared.minimapBattle,'applied both display choices live')
    assert(E.shared.collectionCount=='off' and E.turnedOn[1]=='off','the effigy display follows at once')
    assert(t:find('    minimap = "round",',1,true) and t:find('    minimapZoom = "near",',1,true) and t:find('    minimapTurn = "north",',1,true),'the minimap written, its other lines added')
    assert(E.shared.minimap=='round' and E.shared.minimapZoom=='near' and E.minimaps==1,'the minimap follows at once, told once')
    assert(logged('Palished section: config.lua saved; off: durabilityBar, craftTime, collectionCount; effigies off; minimap round')==1,'saved line')
    -- applying again without a change writes nothing; another page\'s apply is not ours
    put(t..'-- marker\n');fire(APPLY,w.GameSettings);assert(get():find('-- marker',1,true) and logged('config.lua saved')==1,'no change: no write')
    rep:SetSwitcher(false);fire(APPLY,w.KeySettings);assert(logged('config.lua saved')==1 and get():find('    repairKeys = true,',1,true),'not the Game Settings page: nothing written')
    fire(APPLY,w.GameSettings);assert(logged('config.lua saved')==2 and get():find('    repairKeys = false,',1,true) and E.minimaps==1,'the Game Settings page: written; the minimap not told again')
    -- the engine let the effigy textures go: the next choice imports its picture again
    local imported=#E.imports;local ep=picture(box,'Inventory');ep.texture.alive=false
    eff:SetSelecter_String(eff.selections,0);fire(LR,eff.WBP_OptionSettings_ListContentLR)
    assert(ep.texture.name=='settings-effigies-all' and ep.texture.alive and #E.imports>=imported,'live texture')
    -- the engine let the Compact picture go and its file is gone: that choice collapses the picture, said once; back to
    -- one that has it, shown again
    local lp=picture(box,'Equipment');assert(lp.texture.name=='settings-layout-compact','Compact shown');lp.texture.alive=false
    os.remove(dir..'/Pictures/settings-layout-compact.jpg')
    layout:SetSelecter_String(layout.selections,0);fire(LR,layout.WBP_OptionSettings_ListContentLR)
    assert(lp.texture.name=='settings-layout-normal' and lp.visibility==4,'Normal')
    layout:SetSelecter_String(layout.selections,1);fire(LR,layout.WBP_OptionSettings_ListContentLR)
    assert(lp.visibility==1 and logged('picture not found: '..dir..'/Pictures/settings-layout-compact.jpg')==1,'missing: collapsed, said')
    layout:SetSelecter_String(layout.selections,0);fire(LR,layout.WBP_OptionSettings_ListContentLR)
    assert(lp.texture.name=='settings-layout-normal' and lp.visibility==4,'Normal: shown again')
    local f=assert(io.open(dir..'/Pictures/settings-layout-compact.jpg','w'));f:write('jpg');f:close()
end

-- 4. The window not ready at 100 ms: tried again at 600; never ready: said once. No title of its own: the game's text class
do
    put(SHIPPED);load();local w=newWindow({notReady=true});E.notify(w);run(100)
    assert(not ours(w),'not yet')
    w.GameSettings.VerticalBoxs=array({panel('a'),panel('b'),panel('c')});run(500);assert(ours(w),'made on the second try')
    load();w=newWindow({notReady=true});E.notify(w);run(100);run(500)
    assert(not ours(w) and logged('Palished section: the Settings window was not ready')==1,'said once')
    load();w=appear({noHeader=true});assert(ours(w) and E.textLoads==1,'the text class loaded')
end

-- 5. A failure of Palished leaves the shared menu working; an error of the shared menu does not turn the panel off
do
    load();local w=appear()
    fire(APPLY,{IsValid=function() return true end,GetAddress=function() error('a row the engine let go') end})
    assert(logged('ERROR Palished section, off until the game restarts: ')==1,'the failure is set')
    w:clickLeft('game');w:clickMenu(button(w));assert(page(w):IsVisible() and ours(w):IsVisible(),'the page still shows')
    w:clickTab(row1(w).children[1]);w:clickMenu(w.leftButtons.game);w:finish();assert(not page(w):IsVisible(),'and goes')
    fire(WINDOW..':NextTab',{IsValid=function() error('boom') end});assert(logged('ERROR next tab')==1,'an error of the shared menu: its own line')
    load();local w2=newWindow();E.notify(w2);w2.WidgetTree.alive=false;run(100) -- the window\'s tree gone: the shared menu fails
    assert(logged('ERROR Mod Settings menu: ')==1 and logged('ERROR Palished section, off until the game restarts: ')==1,'each its own line, once')
end

-- 6. A map loads: windows and panels of the world left are forgotten; the new world's window gets its own
do
    put(SHIPPED);load();local w=appear();w:clickLeft('game')
    E.mapHook();w.alive=false
    local w2=appear();w2:clickLeft('game');assert(ours(w2) and #w2.column.children==6,'the new world\'s panel')
    w2:clickMenu(button(w2));assert(page(w2):IsVisible() and row1(w2).children[1].active,'its page answers')
end

-- Loads and replacement may leave the previous window looking valid until collection.
do
    put(SHIPPED);load()
    local old=newWindow();E.notify(old);E.mapHook()
    function old:IsValid() error('inspected the old window after travel') end
    run(100)
    assert(not ours(old) and not E.players[1],'no late panel or video')
    local waiting=newWindow({notReady=true});E.notify(waiting);run(100)
    waiting.GameSettings.VerticalBoxs=array({panel('a'),panel('b'),panel('c')})
    local active=newWindow({address=waiting.address});E.notify(active)
    run(100);run(500)
    assert(not ours(waiting) and ours(active) and #E.players==1,'a retry cannot replace the new window')
    fire(RESET,active);E.mapHook()
    function active:IsValid() error('inspected the old window during reset or settle') end
    run(100);run(300);run(500)
    assert(logged('ERROR')==0 and #E.players==1,'no delayed work on the old window')
    local hidden=newWindow();E.notify(hidden);hidden.visibility=1;run(100);run(500)
    assert(not ours(hidden) and #E.players==1,'closed before the first build')
    local fresh=appear();assert(ours(fresh) and #E.players==2,'next window still works')
    load()
    local reused=newWindow();E.notify(reused);reused.visibility=1;run(100);run(500)
    assert(not ours(reused) and E.hooks[RESET],'listen for reopening after a quick first close')
    reused.visibility=0;fire(RESET,reused);run(100)
    assert(ours(reused) and #E.players==1,'reopening can reuse the window without a new notice')
    load()
    local fading=newWindow();E.notify(fading)
    fire(WINDOW..':ClosePanel',fading);run(100);run(500)
    assert(fading:IsVisible() and not ours(fading) and #E.players==0,'the closing animation still looks visible')
    fire(RESET,fading);run(100)
    assert(ours(fading) and #E.players==1,'reopening after a close request restores the panel')
    fading:clickLeft('game');fading:clickMenu(button(fading));run(500)
    local player=E.players[1];assert(player.state=='playing')
    fire(WINDOW..':ClosePanel',fading);fire(RESET,fading)
    assert(player.state=='playing','no media calls in the close hook')
    run(0);assert(player.state=='closed','stop before rebuilding, even while the window still looks visible')
    run(100);run(500)
    assert(#E.players==2 and E.players[2].state=='playing' and player.state=='closed','same panel reopens with a working video')
    local recycled=E.players[2]
    fire(WINDOW..':ClosePanel',fading)
    recycled.class=obj({name='other'});run(0);run(500)
    assert(recycled.state=='playing','never close a recycled player handle')
    local closing=appear();local last=E.players[#E.players]
    fire(WINDOW..':ClosePanel',closing);E.mapHook()
    function last:IsValid() error('inspected the old player after travel') end
    run(0);run(500)
    assert(logged('ERROR')==0,'travel cancels pending cleanup')
end

-- 7. The game's minimum font size raises our note; no tips box: a plain note; a missing picture: collapsed, said
do
    put(SHIPPED);load({minFont=18});local w=appear()
    assert(ours(w).children[2].children[2].font==18,'note raised to the minimum')
    load({minFont=12,tipsSize=16});w=appear();assert(ours(w).children[2].children[2].font==16,'already larger: kept')
    load();w=appear({noTips=true})
    assert(ours(w).children[2].text:find(RELEASE..': changes apply the next time',1,true),'plain note')
    os.remove(dir..'/Pictures/settings-compass.jpg')
    load();w=appear()
    assert(picture(ours(w),'Compass and map').visibility==1 and logged('Palished section: picture not found')==1,'missing picture collapsed, said')
    os.remove(dir..'/Pictures/settings-hud.jpg')
    local file=assert(io.open(dir..'/Pictures/settings-hud.jpg','w'));file:write('x');file:close()
    load({refuse=true});w=appear()
    assert(picture(ours(w),'Compass and map').visibility==1 and logged('Palished section: the engine refused')>=1,'refused picture collapsed, said')
    assert(logged('Palished section: the engine refused '..dir..'/Pictures/settings-hud.jpg')==1,'each refused picture said once')
end

-- 8. Another mod's panel (its own copy of mods_tab.lua) already there: ours goes after it in the page, tabs sorted by name
do
    put(SHIPPED);load();local w=newWindow()
    local other=dofile(root..'Scripts/mods_tab.lua')
    assert(other.window(w));local box=other.section(w,'Zeta Mod','0.9','a note');assert(box)
    local r=row('r');box:AddChildToVerticalBox(r);assert(other.ready(w,box))
    E.notify(w);run(100)
    local names={};for _,c in ipairs(page(w).children) do if c.name:find('^ModPanel_') then names[#names+1]=c.name end end
    assert(table.concat(names,',')=='ModPanel_ZetaMod,ModPanel_Palished','in order of arrival')
    assert(#w.column.children==6 and #row1(w).children==2 and row1(w).children[1].label=='Palished' and row1(w).children[2].label=='Zeta Mod','one button, two tabs sorted by name')
    w:clickLeft('game');w:clickMenu(button(w));assert(named(page(w),'ModPanel_Palished'):IsVisible() and not box:IsVisible(),'Palished first by name')
    w:clickTab(row1(w).children[2]);assert(box:IsVisible() and not ours(w):IsVisible(),'the other mod\'s tab shows its panel alone')
end

-- 3b. A window at the address of one that is gone, and a window that is built again: Palished's panel is made in the page that
--     shows, never taken for done by an address
do
    load();local w=appear()
    local w2=newWindow({address=w.address});E.notify(w2);run(100)
    assert(ours(w2) and #rowsOf(ours(w2))==48 and #row1(w2).children==1,'a new window at an old address: its page has the panel')
    byLabel(ours(w2),'Repair keys').WBP_OptionSettings_ListContentSwitch.CurrentIsOn=false;fire(APPLY,w2.GameSettings)
    assert(logged('config.lua saved')==1 and get():find('    repairKeys = false,',1,true),'Apply reads the rows of the new window')
    -- the game builds its pages again: the scroll list cleared, the five added; the reset hook; the panel is made in the new page
    local w3=appear();w3:clickLeft('game');local old=page(w3)
    for _,c in ipairs(w3.scroll.children) do c.parent=nil end;w3.scroll.children={}
    for _,x in ipairs({w3.GraphicSettings,w3.AudioSettings,w3.GameSettings,w3.OtherSettings,w3.KeySettings}) do w3.WBP_PalCommonScrollList:AddWidget(x);x:SetVisibility(1) end
    fire(RESET,w3);run(100);run(500)
    local new;for _,c in ipairs(w3.scroll.children) do if c.name:find('^ModSettingsPage') then new=c end end
    assert(new and new~=old and named(new,'ModPanel_Palished_g1') and #rowsOf(new)==48,'a new page with Palished\'s panel in it')
    assert(#row1(w3).children==1 and row1(w3).children[1].visibility==4,'one tab, visible')
    w3:finish();w3:clickMenu(button(w3));assert(new:IsVisible() and named(new,'ModPanel_Palished_g1'):IsVisible() and #rowsOf(named(new,'ModPanel_Palished_g1'))==48,'shown')
end

-- 8. The Pal Spheres video: its first frame as a picture at the opening, the video in its place once it has drawn a frame;
--    it plays only while the page is on screen and is closed when its window closes (its parent lost, or off the screen as
--    at the title); another window, the window's memory given to another object or a world loaded: never touched again
--    (gone with its window); a game that cannot play it, or a missing video, keeps the picture; an error stops it alone
do
    put(SHIPPED);load();E.imports={};E.players={};E.videoWidth=0
    local w=newWindow();w.parent=obj({name='layer'});E.notify(w);run(100)
    local box=ours(w);local pic=picture(box,'Pal Spheres');local pl=E.players[1]
    assert(pic.parent==box and pic.Slot.HorizontalAlignment==2 and byLabel(box,'A missed Pal Sphere').parent==box,'Pal Spheres: the picture above its row, centred')
    assert(pic.texture.name=='settings-spheres' and pic.visibility~=1 and pic.resource==nil,'its first frame as a picture at the opening')
    assert(#E.players==1 and pl.source.FilePath==dir..'/Pictures/settings-spheres.mp4' and pl.looping and pl.texture.MediaPlayer==pl and pl.texture.player==pl,'the video opened, looping; its texture holds the player')
    assert(pl.state=='paused' and pic.resource==nil,'the page not shown: paused; no frame drawn: the picture stays')
    w:clickLeft('game');w:clickMenu(button(w));assert(box:IsVisible(),'our page shown')
    run(500);assert(pl.state=='playing' and pic.resource==nil,'shown: it plays')
    E.videoWidth=480;run(500);assert(pic.resource==pl.texture and logged('the Pal Spheres video plays')==1,'a frame drawn: the video in the picture, said')
    run(500);assert(logged('the Pal Spheres video plays')==1,'said once')
    w:clickMenu(w.leftButtons.game);w:finish();assert(not page(w):IsVisible(),'the game\'s page')
    run(500);assert(pl.state=='paused','the page away: paused')
    w:clickLeft('game');w:clickMenu(button(w));run(500);assert(pl.state=='playing','back: it plays again')
    w.parent=nil;run(500);assert(pl.state=='closed','the window closed: the video closed')
    w.parent=obj({name='layer'});run(500);run(500);assert(pl.state=='closed','and stays closed')
    local w2=newWindow();w2.parent=obj({name='layer'});E.notify(w2);run(100);local p2=E.players[2]
    w2:clickLeft('game');w2:clickMenu(button(w2));run(500);assert(p2.state=='playing','the new window\'s video plays')
    function p2:Close() self.touched=true end
    w2.class=obj({name='another'});run(500);assert(not p2.touched and p2.state=='playing','another object at its address: its player, gone with it, is not touched')
    E.noOpen=true;local w3=newWindow();E.notify(w3);run(100);E.noOpen=nil
    assert(picture(ours(w3),'Pal Spheres').texture.name=='settings-spheres' and logged('the game cannot play the Pal Spheres video; its picture stays')==1,'cannot play: the picture stays, said')
    os.rename(dir..'/Pictures/settings-spheres.mp4',dir..'/Pictures/x.mp4');local n=#E.players
    local w4=newWindow();E.notify(w4);run(100)
    assert(#E.players==n and picture(ours(w4),'Pal Spheres').texture.name=='settings-spheres' and logged('video not found: '..dir..'/Pictures/settings-spheres.mp4; its picture stays')==1,'no video: the picture stays, said')
    os.rename(dir..'/Pictures/x.mp4',dir..'/Pictures/settings-spheres.mp4')
    local w5=newWindow();E.notify(w5);run(100);local p5=E.players[#E.players]
    w5:clickLeft('game');w5:clickMenu(button(w5));function p5:Play() error('boom') end;run(500)
    assert(logged('Palished section: the Pal Spheres video stopped: ')==1 and logged('off until the game restarts')==0 and p5.state=='closed','the video alone stopped, closed, said')
    run(500);run(500);assert(logged('Palished section: the Pal Spheres video stopped: ')==1,'said once, no more looks')
    local w6=appear();assert(ours(w6) and picture(ours(w6),'Pal Spheres').texture.name=='settings-spheres','the next window has its panel and picture')
    -- PK's game, 2026-12-18: the tab played at the title, a world loaded, the next look closed the player freed with its
    -- window: the game crashed (a call into freed memory)
    local w7=newWindow();E.notify(w7);run(100);local p7=E.players[#E.players]
    w7:clickLeft('game');w7:clickMenu(button(w7));run(500);assert(p7.state=='playing','shown at the title: it plays')
    E.mapHook();w7.alive=false;p7.alive=false
    local touched;for _,k in ipairs({'Close','Play','Pause'}) do p7[k]=function() touched=k end end
    run(500);run(500);assert(not touched,'a world loads: the player, freed with its window, is never called again (called: '..tostring(touched)..')')
    -- at the title the window has no parent and outlives its closing until the engine frees it (sandbox, 2026-12-18: a
    -- crash 7 s after Apply and Yes there): closed as it leaves the screen, then never touched
    local w8=newWindow();E.notify(w8);run(100);local p8=E.players[#E.players]
    w8:clickLeft('game');w8:clickMenu(button(w8));run(500);assert(p8.state=='playing','no parent, on screen: it plays')
    w8.visibility=1;run(500);assert(p8.state=='closed','its window off the screen: closed')
    w8.alive=false;p8.alive=false;local t8
    for _,k in ipairs({'Close','Play','Pause'}) do p8[k]=function() t8=k end end
    function w8:IsVisible() t8='the window' end
    run(500);run(500);assert(not t8,'then never touched, freed (touched: '..tostring(t8)..')')
end

-- Exercise the actual tab-button hook, including the deferred asset load.
do
    local function open(text,width)
        put(text);load({vpw=width})
        local w=appear()
        local header
        walk(ours(w),function(b) if b.label and b.label:find('Effigy species',1,true) then header=b end end)
        return w,assert(header),header.parent.parent
    end
    local function enable(w,index)
        local r
        walk(ours(w),function(b) if b.name=='row' and b.BP_PalTextBlock_Name.text=='Effigies' then r=b end end)
        r:SetSelecter_String(r.selections,index);fire(LR,r.WBP_OptionSettings_ListContentLR)
    end
    local w,h,container=open(SHIPPED)
    assert(container:IsVisible() and not E.relicLoads)
    enable(w,0);assert(not container:IsVisible())
    enable(w,2);assert(container:IsVisible() and h.label:find('All 12',1,true))
    fire(APPLY,w.GameSettings)
    w.GameSettings.SomethingChanged=false
    fire(TAB_CLICK,h);assert(not E.relicLoads,'no asset loads in a hook')
    run(1)
    local grid=container.children[2]
    assert(grid:IsVisible() and #grid.children==4 and #grid.children[2].children==4 and E.relicLoads==12)
    local all,clear=table.unpack(grid.children[1].children)
    local lif,lamb=table.unpack(grid.children[2].children)
    local tick=lif.WidgetTree.RootWidget.children[2]
    assert(tick:IsVisible() and tick.texture.name:find('CheckMark') and lif.WidgetTree.RootWidget.children[3].texture.name:find('Relic'))
    local portrait=lif.WidgetTree.RootWidget.children[3]
    assert(portrait.Slot.anchors.Minimum.X==0 and tick.Slot.anchors.Minimum.X==1 and portrait.Slot.offsets.Right>tick.Slot.offsets.Right,'icon and check use opposite edges even if LoadAsset returns a second value')
    fire(TAB_CLICK,all)
    assert(not w.GameSettings.SomethingChanged,'opening and Select all on an already full set are clean')
    fire(TAB_CLICK,clear)
    assert(w.GameSettings.SomethingChanged and h.label:find('None') and not tick:IsVisible())
    fire(TAB_CLICK,lif);assert(h.label:find('Lifmunk only') and lif.active and tick:IsVisible())
    fire(TAB_CLICK,lamb);assert(h.label:find('2 of 12'))
    fire(TAB_CLICK,h);fire(TAB_CLICK,lif);assert(not grid:IsVisible() and lif.active,'folded buttons ignored')
    fire(TAB_CLICK,h);run(1);assert(E.relicLoads==12,'reuse the same grid')
    enable(w,0);assert(not container:IsVisible())
    enable(w,1);assert(container:IsVisible() and not grid:IsVisible() and h.label:find('2 of 12'))
    fire(APPLY,w.GameSettings)
    assert(E.shared.minimapShowLifmunk and E.shared.minimapShowLamball and not E.shared.minimapShowDepresso)
    local saved=get()
    local old=h;old.alive=false
    w,h,container=open(saved,1280)
    assert(h.label:find('2 of 12'))
    fire(TAB_CLICK,old);run(1);assert(not E.relicLoads,'stale panel ignored')
    E.noIcon=true
    fire(TAB_CLICK,h);run(1)
    grid=container.children[2]
    assert(#grid.children==5 and #grid.children[2].children==3 and grid.children[2].children[1].active)
    fire(TAB_CLICK,grid.children[1].children[1])
    fire(APPLY,w.GameSettings)
    assert(E.shared.minimapShowYakumo and E.shared.minimapShowLifmunk)
    -- Old intersection stays intact through unrelated changes. Editing the set
    -- promotes the displayed selection into the switches and clears the old limit.
    local legacy=SHIPPED:gsub('minimapEffigies = "secret"','minimapEffigies = "shown"')
        :gsub('minimapEffigyKind = "all"','minimapEffigyKind = "yakumo"')
    w,h,container=open(legacy,1080)
    assert(h.label:find('Yakumo only'))
    enable(w,1);fire(APPLY,w.GameSettings)
    assert(E.shared.minimapEffigyKind=='yakumo' and E.shared.minimapShowLifmunk)
    fire(TAB_CLICK,h);run(1)
    grid=container.children[2]
    assert(#grid.children==7 and #grid.children[2].children==2)
    fire(TAB_CLICK,grid.children[2].children[1]);fire(APPLY,w.GameSettings)
    assert(E.shared.minimapEffigyKind=='all' and E.shared.minimapShowYakumo and E.shared.minimapShowLifmunk and not E.shared.minimapShowLamball)
    w,h=open(legacy:gsub('minimapShowYakumo = true','minimapShowYakumo = false'))
    assert(h.label:find('None'))
    fire(TAB_CLICK,h);E.mapHook();run(1);assert(not E.relicLoads,'map change while expanding releases the old panel')
    w,h=open(SHIPPED);enable(w,2)
    fire(TAB_CLICK,h);fire(WINDOW..':ClosePanel',w);fire(RESET,w);run(1)
    assert(not E.relicLoads,'a quick reopen cannot revive the old picker expansion')
end

-- The middle choice is the default. All three survive Apply and reopening.
do
    put(SHIPPED)
    for _, option in ipairs({{2, 'instant'}, {0, 'disabled'}, {1, 'snappier'}}) do
        load()
        local w=appear()
        local r=byLabel(ours(w),'Responsiveness')
        r:SetSelecter_String(r.selections,option[1])
        fire(LR,r.WBP_OptionSettings_ListContentLR)
        fire(APPLY,w.GameSettings)
        assert(get():find('responsiveness = "'..option[2]..'"',1,true),option[2])
        assert(byLabel(ours(appear()),'Responsiveness').WBP_OptionSettings_ListContentLR.Current==option[1])
    end
end

-- Simplified Chinese (PK, 2026-12-18: "Add Chinese"): the game's text in zh-Hans gives the note, the titles, every row and
-- every choice in Chinese; a choice applied writes config.lua's English word; Traditional Chinese reads English
do
    put(SHIPPED);load();E.language='zh-Hans'
    local w=appear();local box=ours(w)
    assert(box.children[2].children[2].text==RELEASE..': 更改将在下次启动幻兽帕鲁时生效；雕像显示和小地图会立即更改。','the note in Chinese')
    assert(titles(box)=='常规,修理台,界面,工作台,装备,物品栏,指南针和地图,帕鲁球,小地图,外观,追踪,收藏品,世界地图和指南针','the titles in Chinese: '..titles(box))
    local cjk='[\228-\233][\128-\191][\128-\191]' -- a character of U+4E00 to U+9FFF in UTF-8
    local rows=rowsOf(box);assert(#rows==48,'all the rows')
    for _,r in ipairs(rows) do
        assert(r.BP_PalTextBlock_Name.text:find(cjk),'every row in Chinese: '..r.BP_PalTextBlock_Name.text)
        for _,c in ipairs(r.selections or {}) do assert(c:find(cjk) or c:find('^%d+%%?$') or (r.BP_PalTextBlock_Name.text:find('地图按键') and c~='Default' and c~='Off'),'every choice in Chinese: '..c) end
    end
    local function exact(label) for _,r in ipairs(rowsOf(box)) do if r.BP_PalTextBlock_Name.text==label then return r end end end
    local place;walk(box,function(b) if b.label and b.label:find('屏幕位置',1,true) then place=b end end);assert(place,'Chinese placement button')
    fire(TAB_CLICK,place);run(1)
    local function press(label)
        local found;walk(box,function(b) if b.label==label then found=b end end)
        fire(TAB_CLICK,assert(found,label..' '..table.concat(E.logs,' ')))
    end
    w:clickMenu(button(w));w:finish()
    press('圆形');press('方形')
    press('任务与据点面板');press('左侧和下方');fire(APPLY,w.GameSettings)
    assert(E.shared.minimap=='square' and get():find('minimap = "square"',1,true),'Chinese Square saves its config value')
    assert(get():find('minimapPanels = "below"',1,true) and E.shared.minimapPanels=='below','applied: config.lua keeps its English word, the minimap is given it')
    local map=exact('地图画面');assert(map and table.concat(map.selections,'|')=='普通|更暗|鲜艳|灰色','the map picture\'s choices')
    assert(exact('雕像') and table.concat(exact('雕像').selections,'|')=='关闭|已发现（灰色）|全部显示','the game\'s word for an effigy')
    local header
    walk(box,function(b) if b.label and b.label:find('雕像筛选',1,true) then header=b end end)
    assert(header and header.label:find('全部 12 种',1,true))
    local show=exact('雕像')
    show:SetSelecter_String(show.selections,2);fire(LR,show.WBP_OptionSettings_ListContentLR)
    fire(TAB_CLICK,header);run(1)
    local tiles={}
    walk(box,function(b) if b.label then tiles[b.label]=b end end)
    assert(tiles['全选'] and tiles['清空'] and tiles['翠叶鼠'] and tiles['八云犬'])
    fire(TAB_CLICK,tiles['清空']);fire(TAB_CLICK,tiles[require('words').say('zh-cn')('Cattiva')])
    fire(APPLY,w.GameSettings)
    assert(E.shared.minimapShowCattiva and not E.shared.minimapShowYakumo and E.shared.minimapEffigyKind=='all')
    map:SetSelecter_String(map.selections,3);fire(LR,map.WBP_OptionSettings_ListContentLR);fire(APPLY,w.GameSettings)
    assert(get():find('    minimapTint = "grey",',1,true),'applied: config.lua keeps its English word')
    E.language='zh-Hant';local w2=appear();assert(titles(ours(w2)):find('^General,Repair bench,HUD,'),'Traditional Chinese: English')
    E.language='zh-cn';local w3=appear();assert(titles(ours(w3)):find('^常规,修理台,'),'zh-cn, any case, as the game compares: Chinese')
    E.language='zh-tw';local w4=appear();assert(titles(ours(w4)):find('^General,Repair bench,'),'zh-tw: English')
    local words=require('words')
    for _,lang in ipairs({'ZH-hAnS','zh-Hans-CN','zh-CN','ZH-sg'}) do
        assert(words.say(lang)('Repair bench')=='修理台',lang)
    end
    for _,lang in ipairs({'zh-Hant-HK','zh-HK','zh-MO','zh','zh-hansx','en'}) do
        assert(words.say(lang)('Repair bench')=='Repair bench',lang)
    end
end

-- All three shapes are direct choices. A stale window or an unrelated Apply
-- must not turn a manually configured square back into a round map.
do
    put(SHIPPED)
    load()
    local function open()
        local w=appear()
        w:clickMenu(button(w));w:finish()
        local _,row=section(ours(w),'Minimap')
        return w,table.unpack(row.children)
    end
    local w,off,round,square=open()
    assert(round.active and not square.active and not off.active)
    w:clickTab(round)
    assert(not w.GameSettings.SomethingChanged,'choosing the current shape does nothing')
    w:clickTab(square);run(300)
    assert(square.active and not round.active and w.GameSettings.SomethingChanged,'selection survives delayed fill')
    assert(get():find('minimap = "round"',1,true) and E.minimaps==0,'wait for confirmation')
    fire(APPLY,w.GameSettings)
    assert(E.shared.minimap=='square' and E.minimaps==1 and get():find('minimap = "square"',1,true))
    w:clickTab(off)
    E.mapHook() -- leave without applying
    local stale=round
    w,off,round,square=open()
    w:clickTab(stale)
    assert(square.active and not w.GameSettings.SomethingChanged,'fresh world keeps Square and ignores the previous window')
    w:clickTab(round);fire(APPLY,w.GameSettings)
    assert(E.shared.minimap=='round' and get():find('minimap = "round"',1,true))
    w:clickTab(square)
    fire(RESET,w);run(100)
    assert(square.active,'a reset while editing preserves the draft')
    fire(WINDOW..':ClosePanel',w);run(0);w.GameSettings.SomethingChanged=false
    local label=byLabel(ours(w),'Repair keys').BP_PalTextBlock_Name
    local savedLabel=label.text
    label.text='No text'
    fire(RESET,w);run(100)
    assert(label.text==savedLabel,'restore a reused row whose Construct reset its text')
    assert(round.active and not square.active,'the same panel discards unconfirmed changes on reopen')
    put((get():gsub('minimap = "round"', 'minimap = "square"'):gsub('minimapZoom = "medium"', 'minimapZoom = "far"')
        :gsub('minimapOffsetX = "0"', 'minimapOffsetX = "230"'):gsub('minimapTurn = "north"', 'minimapTurn = "turn"')
        :gsub('minimapOpacity = "100"', 'minimapOpacity = "80"')))
    byLabel(ours(w),'Repair keys'):SetSwitcher(false)
    fire(APPLY,w.GameSettings)
    assert(square.active and E.shared.minimap=='square' and get():find('minimap = "square"',1,true),'unrelated Apply keeps the file edit')
    local config=require('config_file')
    local saved=config.read()
    local read=config.read
    config.read=function() error('unexpected re-read') end
    fire(APPLY,w.GameSettings)
    config.read=read
    assert(logged('ERROR')==0,'an unrelated Apply skips reading and writing config')
    assert(saved.minimapZoom=='far' and saved.minimapOffsetX=='230' and saved.minimapTurn=='turn' and saved.minimapOpacity=='80' and saved.repairKeys==false)
    w:clickTab(off);fire(APPLY,w.GameSettings)
    assert(require('config_file').read().minimapTurn=='turn','next Apply uses the refreshed controls')
    assert(E.shared.minimap=='off' and get():find('minimap = "off"',1,true),'Off still applies')
end

-- Placement works on a local draft, including values from pre-editor configs.
do
    put('return {\n    minimap = "round",\n    minimapOffsetX = 75,\n    minimapOffsetY = "420", -- mine\n}\n')
    load();E.language='en'
    local w=appear();w:clickMenu(button(w));w:finish()
    local box=ours(w)
    local function pick(label,partial)
        local found
        walk(box,function(b)
            if b.label and (b.label==label or partial and b.label:find(label,1,true)) then found=b end
        end)
        return assert(found,'missing '..label..' '..table.concat(E.logs,' '))
    end
    local head=pick('Place on the screen',true)
    assert(not head.label:find('75',1,true))
    fire(TAB_CLICK,head);run(1)
    local screen=pick('')
    local fist=byLabel(box,'Fist icon');fist:SetSwitcher(false);fire(SWITCH,fist.WBP_OptionSettings_ListContentSwitch)
    fire(APPLY,w.GameSettings)
    local t=get();assert(t:find('minimapOffsetX = "75",',1,true) and t:find('minimapOffsetY = "420", -- mine',1,true),'old exact offsets survive')
    w.GameSettings.SomethingChanged=false
    E.mouse={X=1860,Y=60};fire(TAB_CLICK,screen);assert(w.GameSettings.SomethingChanged and get()==t)
    E.pressed=screen;E.mouse={X=1758,Y=170};run(40)
    E.mouse={X=1677,Y=293};run(16);E.pressed=nil;run(16)
    fire(APPLY,w.GameSettings)
    assert(E.shared.minimapPlace=='topright' and E.shared.minimapOffsetX=='81' and E.shared.minimapOffsetY=='123',table.concat(E.logs,' '))
    E.mouse={X=960,Y=500};fire(TAB_CLICK,pick('Drag to resize',true))
    fire(TAB_CLICK,pick('Quest and base panels'))
    E.mouse={X=480,Y=350};fire(TAB_CLICK,screen);fire(APPLY,w.GameSettings)
    assert(E.shared.minimapSize=='350' and E.shared.minimapPanels=='custom' and E.shared.minimapPanelsX=='158' and E.shared.minimapPanelsY=='97')
    assert(E.shared.minimapOffsetX=='81' and E.shared.minimapOffsetY=='123','independent of the stack')
    fire(TAB_CLICK,pick("Game's place"));fire(TAB_CLICK,pick('Minimap'));fire(TAB_CLICK,pick('Large'))
    E.mouse={X=60,Y=1020};fire(TAB_CLICK,screen);fire(TAB_CLICK,head);run(40)
    assert(head.label:find('Place on the screen',1,true))
    assert(E.shared.minimapSize=='350' and E.shared.minimapPlace=='topright' and E.shared.minimapPanels=='custom','cancel leaves the HUD alone')
    local w2=appear();box=ours(w2)
    fire(TAB_CLICK,pick('Place on the screen',true));run(1);assert(pick('Drag to resize',true).label:find('350',1,true),'reopened from disk')
end

-- A full base, a narrower field quest, and a resolution change in the same editor.
do
    put('return {\n    minimap="square",\n    minimapPlace="topright",\n    minimapSize="491",\n    minimapPanels="below",\n    minimapOffsetX="4",\n}\n')
    load();E.measure={518,609,73.3}
    local w=appear();w:clickMenu(button(w));w:finish()
    local box=ours(w)
    local function pick(label)
        local found;walk(box,function(b) if b.label==label then found=b end end)
        return assert(found,label..' '..table.concat(E.logs,' '))
    end
    fire(TAB_CLICK,pick('+   Place on the screen'));run(1)
    local screen=pick('')
    local function close(a,b) return math.abs(a-b)<0.01 end
    local function column(wide)
        for _,child in ipairs(screen.WidgetTree.RootWidget.children) do
            local s=child.Slot
            if s.z==6 and close(s.offsets.Right,wide*0.38) then return s end
        end
    end
    local quest,base=assert(column(486)),assert(column(388))
    local function right(s) return s.offsets.Left+s.offsets.Right end
    assert(close(right(quest),right(base)) and close(right(quest),(1920-36-491-12)*.38),'full list to left of 491')
    assert(close(base.offsets.Top,(128+73.3)*.38) and close(base.offsets.Bottom,(609-73.3)*.38))
    E.measure={518,560,73.3,70}
    for i=1,12 do run(40) end
    local counts
    for _,child in ipairs(screen.WidgetTree.RootWidget.children) do
        local s=child.Slot
        if s.z==6 and close(s.offsets.Bottom,70*.38) then counts=s end
    end
    assert(counts and close(right(counts),(1920-60)*.38) and close(counts.offsets.Top,(40+491+12)*.38),'header below map')
    assert(close(right(base),right(quest)) and close(base.offsets.Top,(128+73.3+12)*.38),'work mode under quest')
    E.measure={518,210,73.3,70}
    for i=1,12 do run(40) end
    assert(close(right(base),(1920-60)*.38) and close(base.offsets.Top,(40+491+12)*.38),'short list fits below')
    assert(counts.offsets.Right==0,'no separated counts when a short list fits')
    E.measure={518,77,73.3};E.vpw=2560
    for i=1,12 do run(40) end
    assert(base.offsets.Right==0 and close(right(quest),(2560-36-491-12)*.38),'field quest only')
    assert(close(screen.parent.parent.width,2560*.38+4),'opening stays proportional after resizing')
    for i,label in ipairs({'topleft','topright','bottomleft','bottomright','left','right'}) do
        E.mouse={X=(i%2==1 and 60 or E.vpw-60),Y=i<3 and 60 or i<5 and 1020 or 540}
        fire(TAB_CLICK,screen);fire(APPLY,w.GameSettings)
        assert(E.shared.minimapPlace==label and E.shared.minimapSize=='491' and E.shared.minimapOffsetX=='0' and E.shared.minimapOffsetY=='0',label)
    end
end

-- The tested Steam build leaves FGeometry empty. Reproduce the native
-- scroll frame and verify drag after scrolling, without querying all rows per tick.
do
    put(SHIPPED);load();E.language='en'
    local w=appear();w:clickMenu(button(w));w:finish()
    local box,header,screen,slider=ours(w)
    walk(box,function(b) if b.label and b.label:find('Place on the screen',1,true) then header=b end end)
    fire(TAB_CLICK,header);run(1)
    walk(box,function(b)
        if b.label=='' then screen=b end
        if b.label and b.label:find('Drag to resize',1,true) then slider=b end
    end)
    local preview=slider.parent.parent.parent
    local list=w.WBP_PalCommonScrollList
    local function frame(l,t,r,b)
        local s=slot('canvas')
        s:SetLayout({Offsets={Left=l,Top=t,Right=r,Bottom=b},Alignment={Y=0.5},Anchors={Maximum={Y=0.5}}})
        return s
    end
    list.Slot=frame(20,4,-12,0)
    list.parent={Slot={Padding={Left=64,Right=72,Top=12,Bottom=14}}}
    w.CanvasPanel_Settings.Slot=frame(520,0,40,922)
    local samples,offset=0,1298
    function w.scroll:GetDesiredSize() samples=samples+1;return {X=1290,Y=3676} end
    function w.scroll:GetScrollOffsetOfEnd() return 1000 end
    function w.scroll:GetScrollOffset() return offset end
    function E.slate:GetLocalSize() return {X=0,Y=0} end
    local pg=box:GetParent()
    function pg:GetDesiredSize() return {X=1280,Y=3675} end
    local rest=false
    for _,c in ipairs(box.children) do
        if rest then
            c.Slot.Padding={Top=0,Bottom=0}
            function c:GetDesiredSize() return {Y=0} end
        end
        if c==preview then rest=true end
    end
    function screen:GetDesiredSize() return {X=576,Y=324} end
    function slider:GetDesiredSize() return {X=0,Y=42} end
    function slider.parent.parent:GetDesiredSize() return {Y=92} end
    -- Preview left 919, top 264. A drag of 30 HUD units plus 12 of scroll.
    E.mouse={X=919+162*0.3,Y=264+170*0.3};E.pressed=screen;run(40)
    E.mouse.X=E.mouse.X+30;offset=offset+12;run(16)
    E.mouse.X=E.mouse.X+15;run(16);E.pressed=nil;run(16)
    fire(APPLY,w.GameSettings)
    assert(E.shared.minimapOffsetX=='150' and E.shared.minimapOffsetY=='40' and samples==1,
        tostring(E.shared.minimapOffsetX)..' '..tostring(E.shared.minimapOffsetY)..' '..samples..' '..table.concat(E.logs,' '))
    E.mouse={X=1207,Y=650};fire(TAB_CLICK,slider);fire(APPLY,w.GameSettings)
    assert(E.shared.minimapSize=='350' and samples==2)
end

-- the window's functions never come: each path tried 6 times at most over any number of windows, none once hooked
do
    load();E.unloaded=true
    for _=1,10 do local w=newWindow();E.notify(w);run(100) end
    assert(next(E.hooks)==nil and E.registers[SETUP]<=6 and E.registers[APPLY]<=6 and E.registers[RESET]<=6,'bounded tries, got '..tostring(E.registers[SETUP]))
    load();local w=newWindow();E.notify(w);run(100)
    assert(E.hooks[SETUP] and E.registers[SETUP]==1,'one try, hooked')
    for _=1,5 do local w2=newWindow();E.notify(w2);run(100) end
    assert(E.registers[SETUP]==1,'once hooked, no try')
end

os.execute('rm -rf "'..dir..'"')
io.stdout:write('PASS: Palished tab: in the shared Mod Settings menu (left button, page, tab named for the mod), panel like Common, rows from config.lua and settled; in Simplified Chinese when the game is;'
    ..' the page and Q/E through the shared file, the game\'s left click takes it away; a change marks the window\'s Game Settings page; Apply writes config.lua (only on a change) and the'
    ..' effigy display follows at once; no Restore to Default; the Pal Spheres video plays over its first frame, only on screen, closes with its window (off the screen at the title) and is never touched once its window is gone (a world loaded); window not ready; a failure of Palished leaves the shared menu working; map load; another mod\'s panel beside ours; bounded hook tries.\n')
