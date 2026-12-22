-- Behavioral harness: the shared "Mod Settings" menu (Scripts/mods_tab.lua, contract version 3), driven the way several mods
-- drive it. The loader gives each mod its own Lua state, so the file is loaded here as two or three independent copies (a
-- dofile each: separate upvalues, nothing in common but the fake game's widgets), one for each fake mod, which builds its
-- panel the way a mod does (window, section, titles and rows, ready) and registers the hooks the file lists. The fake game
-- does what the game's Blueprints do (read in its files, 2026-12-11): see the harness below.
local root=arg[1] or './'
local SRC=root..'Scripts/mods_tab.lua'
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
    function t:GetAddress() return self.address end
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
    function i:SetBrushFromTexture(t,match) assert(match==true,'pictures at their own size');assert(t.alive,'a live texture');self.texture=t end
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
    local w=obj({name='WBP_OptionSettings_C_1',Switching=false,qe=0,switches=0});local tree=obj({name='WidgetTree',outer=w});w.WidgetTree=tree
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
    function statics:GetRealTimeSeconds(c) assert(c.alive);if E.noRealTime then error('no real time') end return E.frame/10 end
    function rendering:ImportFileAsTexture2D(c,file) assert(c.alive);E.imports=E.imports or {};E.imports[#E.imports+1]=file;if opts.refuse then return nil end return obj({name=file:match('([%w%-]+)%.png$')}) end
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
        if p=='/Script/UMG.VerticalBox' then return E.vertical end
        if p=='/Script/UMG.HorizontalBox' then return E.horizontal end
        if p=='/Script/UMG.Image' then return E.imageClass end
        if p=='/Script/UMG.Overlay' then return E.overlayClass end
        if p=='/Script/UMG.TextBlock' then return E.textblock end
        error('unexpected find '..p)
    end
    LoadAsset=function(p)
        assert(not E.inHook,'no LoadAsset inside a hook: '..p)
        if p==OPT..'WBP_OptionSettings_ListContent.WBP_OptionSettings_ListContent_C' then return E.rowClass end
        if p=='/Game/Pal/Blueprint/UI/PalTextBlock/BP_PalTextBlock.BP_PalTextBlock_C' then E.textLoads=(E.textLoads or 0)+1;return E.textClass end
        error('unexpected load '..p)
    end
    StaticConstructObject=function(class,outer,name)
        assert(outer.alive)
        if name==nil then
            E.privateCount=(E.privateCount or 0)+1
            name='AutoWidget_'..n -- fake Unreal's unique automatic name, unrelated to the mod
        else E.namedCount=(E.namedCount or 0)+1 end
        local full=outer.GetFullName and outer:GetFullName():match('^%S+%s+(.+)$');local path=full and full..'.'..name
        assert(not (path and E.named[path]),'a name taken in the window\'s tree is never constructed again (the engine would rebuild the old widget in place): '..tostring(path))
        local o
        if class==E.vertical or class==E.overlayClass or class==E.horizontal then o=panel(name)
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

local function setup(nc,opts)
    opts=opts or {}
    world(opts)
    local w=newWindow(opts)
    E.copies={};E.hooks={}
    for i=1,nc do E.copies[i]=assert(dofile(SRC));assert(E.copies[i].CONTRACT==3,'contract version 3') end
    local order={};for i=1,nc do order[#order+1]=opts.reverse and nc+1-i or i end
    for _,i in ipairs(order) do
        for _,h in ipairs(E.copies[i].hooks()) do E.hooks[h.path]=E.hooks[h.path] or {};table.insert(E.hooks[h.path],h.fn) end
    end
    for _,i in ipairs(order) do assert(E.copies[i].window(w),'window') end
    return w
end
local MODS={Palished={'Palished','1.4.0-beta','changes apply at the next start.'},['Pak of Two']={'Pak of Two','0.9','your own display choices.'},
    ['Growing Grounds']={'Growing Grounds','0.2',nil}}
local function mod(copy,w,key,m)
    m=m or MODS[key] or {key,'1',nil}
    local box,created=copy.section(w,m[1],m[2],m[3])
    if not box then return false end
    if not created then return box,false end
    copy.title(w,box,key:gsub('%W','')..'Title','Title of '..key)
    local r1,r2=row(key..' one'),row(key..' two')
    box:AddChildToVerticalBox(r1);box:AddChildToVerticalBox(r2)
    r1.BP_PalTextBlock_Name.text=key..' one';r2.BP_PalTextBlock_Name.text=key..' two' -- set once, after the add, as Palished does
    E.rows=E.rows or {};E.rows[#E.rows+1]=r1;E.rows[#E.rows+1]=r2
    assert(copy.ready(w,box),'ready');return box,true,r1
end
local function labelsKept() for _,r in ipairs(E.rows or {}) do assert(r.BP_PalTextBlock_Name.text:match(' %a+$') and r.constructs==1,'a row is never moved or built again: '..tostring(r.BP_PalTextBlock_Name.text)) end end
local function row1(w) return named(w.tab.bar,'ModSettingsTabRow1') end
local function row2(w) return named(w.tab.root,'ModSettingsTabRow2') end
local function page(w) return named(w.scroll,'ModSettingsPage') end
local function ours(w) for _,c in ipairs(w.column.children) do if c.name=='menu clone' then return c end end end
local function labels(box) local t={} for _,c in ipairs(box and box.children or {}) do t[#t+1]=c.label end return table.concat(t,',') end
local function lit(w) local k=0 for _,b in ipairs(row1(w).children) do if b.active then k=k+1 end end if row2(w) then for _,b in ipairs(row2(w).children) do if b.active then k=k+1 end end end return k end
local function panelsShown(w) local t={} for _,c in ipairs(page(w).children) do if c.name:find('^ModPanel_') and c:IsVisible() then t[#t+1]=c.name end end return table.concat(t,',') end
local function open(w) w:clickLeft('game');assert(w.GameSettings:IsVisible()) end
local function pagesCollapsed(w) for _,p in pairs(w.pageOf) do if p:IsVisible() then return false end end return true end

-- 1. Both orders of building and of the hooks: one left button under Controls, one page, one panel for each mod in order of
--    arrival, tabs sorted by name in row 1 (the key icon after them), nothing moved, nothing shown until the click
for _,case in ipairs({{{{1,'Palished'},{2,'Pak of Two'},{3,'Growing Grounds'}},false},{{{3,'Growing Grounds'},{2,'Pak of Two'},{1,'Palished'}},true}}) do
    local sequence,reverse=case[1],case[2]
    local w=setup(3,{reverse=reverse})
    local firsts={}
    for _,s in ipairs(sequence) do
        local box,created,r1=mod(E.copies[s[1]],w,s[2]);assert(box and created,'panel made for '..s[2]);firsts[s[2]]=r1
        local again,made=E.copies[s[1]].section(w,MODS[s[2]][1],MODS[s[2]][2],MODS[s[2]][3]);assert(again==box and made==false,'no duplicate by the same copy')
        local other=E.copies[s[1]%3+1].section(w,MODS[s[2]][1],MODS[s[2]][2],MODS[s[2]][3]);assert(other==box,'no duplicate by another copy')
    end
    -- the left button: the sixth child of the column, after Controls, its padding, its label
    assert(#w.column.children==6 and w.column.children[5]==w.leftButtons.key and w.column.children[6]==ours(w),'one button under Controls')
    local btn=ours(w);assert(btn.class==E.menuClass and btn.Slot.Padding.Bottom==28 and btn.BP_PalTextBlock_Name.text=='Mod Settings','its padding and label')
    -- the page: one, in the scroll list beside the game's five
    assert(count(w.scroll,'ModSettingsPage')==1 and #w.scroll.children==6 and page(w).visibility==1,'one page, collapsed')
    local want={};for _,s in ipairs(sequence) do want[#want+1]='ModPanel_'..s[2]:gsub('%W','') end
    local names={};for _,c in ipairs(page(w).children) do if c.name:find('^ModPanel_') then names[#names+1]=c.name end end
    assert(table.concat(names,',')==table.concat(want,','),'panels in order of arrival: '..table.concat(names,','))
    local p1=named(page(w),'ModPanel_Palished');labelsKept()
    assert(p1.visibility==1 and p1.children[1].name=='ModPanel_Palished_Name' and p1.children[1].text=='Palished' and p1.children[1].visibility==1,'its name, hidden')
    local tips=p1.children[2];assert(tips.Slot.Padding.Left==30 and #tips.children==3 and tips.children[1].brush.id=='Image_52' and tips.children[3].Slot.HorizontalAlignment==1,'the tips box')
    local tx=tips.children[2];assert(tx.text=='Palished 1.4.0-beta: changes apply at the next start.' and tx.font==14 and tx.color.yellow and tx.Slot.Padding.Left==40,'its note')
    assert(named(page(w),'ModPanel_GrowingGrounds').children[2].children[2].text=='Growing Grounds 0.2','no note: name and version only')
    assert(named(page(w),'ModPanel_PakofTwo').children[2].children[2].text=='Pak of Two 0.9: your own display choices.','the key keeps letters and digits only')
    local title=named(p1,'PalishedTitle');assert(title.text=='Title of Palished' and title.font==18 and title.Slot.Padding.Top==6,'titles in the Common titles\' style')
    -- nothing of ours was taken out of the tree but the key icon, put back at once
    for _,x in ipairs(E.removed) do assert(x.name=='WBP_PalKeyGuideIcon_Right','only the key icon moves, got '..x.name) end
    -- the tabs: sorted by name, in a row of their own between the game's tabs and the E icon; no second row
    local r=row1(w);assert(r and r.parent==w.tab.bar and w.tab.bar.children[#w.tab.bar.children-1]==r and w.tab.bar.children[#w.tab.bar.children].name=='WBP_PalKeyGuideIcon_Right','row 1 before the E icon')
    assert(labels(r)=='Growing Grounds,Pak of Two,Palished' and r.children[1].Index==0 and r.children[3].Index==2,'tabs sorted by name')
    assert(not row2(w) and r.visibility==1 and E.created==4,'no second row; collapsed until the page shows')
    for i,b in ipairs(r.children) do assert(b:width()==242 and b.Slot.Padding.Right==(i<3 and 1 or 0),'width and gap') end
    assert(w.tab.Slot.Size.Value==0.08,'bar size untouched')
    -- the click: what the game does for its own buttons, by hand
    open(w);local before=#E.tabActions
    w:clickMenu(btn)
    assert(pagesCollapsed(w) and w.canvas:IsVisible() and page(w).visibility==4 and w.tab.visibility==4,'the page on screen, the game\'s five collapsed')
    assert(w.BP_PalTextBlock_Default.visibility==1 and w.WBP_PalKeyGuideIcon_Default.visibility==1,'Restore to Default hidden')
    for _,t in ipairs(w.tab.Tabs) do assert(t.visibility==1,'the game\'s tabs collapsed') end
    assert(r.visibility==4 and panelsShown(w)=='ModPanel_GrowingGrounds' and w.tab.Current==0 and r.children[1].active and lit(w)==1,'first tab lit, its panel alone')
    assert(E.tabActions[before+1]==false and E.tabActions[before+2]==true and #E.tabActions==before+2 and w.qe==1,'Set Tab Action false then true, once')
    assert(w.LastFocus==btn.WBP_PalInvisibleButton and E.focused==firsts['Growing Grounds'].Button and E.scrolls==1,'focus on the first row; last focus is our button')
    E.focused=nil;w:clickMenu(btn);assert(#E.tabActions==before+2 and E.scrolls==1,'a second click, the page being shown: nothing more')
    assert(E.focused==firsts['Growing Grounds'].Button,'...but the first row of the shown tab takes the focus again, as on the game\'s pages')
    -- a click on a tab: switches once whatever the number of copies; never the window's own SwitchTabTo
    local writes=w.tab.writes
    w:clickTab(r.children[2]);assert(w.tab.Current==1 and panelsShown(w)=='ModPanel_PakofTwo' and lit(w)==1 and r.children[2].active,'second tab')
    assert(w.tab.writes==writes+1 and w.switches==0 and E.keyCalls==0,'switched once, the window\'s own path not used')
    w:clickTab(r.children[2]);assert(w.tab.writes==writes+1,'the same tab again: nothing')
    fire(TAB_CLICK,w.tab.Tabs[1]);assert(panelsShown(w)=='ModPanel_PakofTwo' and w.tab.Current==1,'the hooks leave a game tab to the game')
    -- Q and E: one step for a press whatever the number of copies; stop at the ends
    local before2=w.tab.writes
    w:press(true);assert(w.tab.Current==2 and panelsShown(w)=='ModPanel_Palished' and w.tab.writes==before2+1,'E: one step')
    w:press(true);assert(w.tab.Current==2 and w.tab.writes==before2+1,'E at the end: stays')
    w:press(false);w:press(false);assert(w.tab.Current==0 and panelsShown(w)=='ModPanel_GrowingGrounds' and lit(w)==1,'Q twice')
    w:press(false);assert(w.tab.Current==0,'Q at the start: stays')
    assert(E.focused==firsts['Growing Grounds'].Button,'the focus follows to the first row')
end

-- 2. A click on a game left button hides our page at once, gives back the bar, the guide and Q/E; then the game's page shows
--    with the game's three tabs only; an old-style tab (a mod of the old kind in the same bar) is collapsed on our page
--    and left to itself on the game's
do
    local w=setup(2);mod(E.copies[1],w,'Palished');mod(E.copies[2],w,'Pak of Two');open(w)
    -- an old-style mod's button, put before the E icon as they do, and shown by its own hook at each SetupTabs
    local old=tabButton('oldpak');local bar=w.tab.bar;local right=table.remove(bar.children,#bar.children);right.parent=nil
    bar:AddChildToHorizontalBox(old);bar:AddChildToHorizontalBox(right);old:SetVisibility(4)
    E.afterSetup[1]=function(t) old:SetVisibility(w.GameSettings:IsVisible() and 4 or 1) end
    w:clickMenu(ours(w));assert(old.visibility==1 and #row1(w).children==2 and row1(w).visibility==4,'old-style tab collapsed on our page, not ours')
    assert(w.tab.Slot.Size.Value==0.08)
    w:clickTab(row1(w).children[2]);assert(w.tab.Current==1 and lit(w)==1)
    w:clickMenu(w.leftButtons.game)
    assert(w.tab.Current==0 and lit(w)==0,'the bar\'s Current is back inside the game\'s tabs (Controls without SetupTabs reads ActiveTabs[Current]), none of ours lit')
    assert(page(w).visibility==1 and row1(w).visibility==1 and w.BP_PalTextBlock_Default.visibility==4 and w.qe==0 and w.Switching==true,'at the click: page gone, guide back, Q/E off')
    w:finish()
    assert(w.GameSettings:IsVisible() and not page(w):IsVisible() and w.Switching==false and w.qe==1,'the game\'s page')
    for i,t in ipairs(w.tab.Tabs) do assert(t.visibility==4,'the game\'s tab '..i) end
    assert(row1(w).visibility==1 and old.visibility==4,'only the game\'s tabs and the old-style one; ours collapsed')
    w:press(true);assert(w.tab.Current==1 and w.GameSettings.Current==1,'Q/E on the game\'s own page: one step')
    -- ours again, then Controls: the same
    w:clickMenu(ours(w));assert(page(w):IsVisible() and old.visibility==1 and w.tab.Tabs[1].visibility==1)
    w:clickMenu(w.leftButtons.key);w:finish()
    assert(w.KeySettings:IsVisible() and not page(w):IsVisible() and row1(w).visibility==1 and w.tab.Slot.Size.Value==0.08 and w.tab.Tabs[2].visibility==4 and w.tab.Tabs[3].visibility==1,'Controls: its two tabs')
    -- Graphics: the bar goes with the page
    w:clickMenu(ours(w));assert(page(w):IsVisible());w:clickMenu(w.leftButtons.graphic);w:finish()
    assert(w.GraphicSettings:IsVisible() and not page(w):IsVisible() and w.tab.visibility==1 and w.qe==0 and w.BP_PalTextBlock_Default.visibility==4,'Graphics')
    -- while the game switches pages (Switching), our click is ignored; and a game click on its shown page changes nothing of ours
    w:clickMenu(w.leftButtons.sound);assert(w.Switching==true)
    local k=#E.tabActions;w:clickMenu(ours(w));assert(not page(w):IsVisible() and #E.tabActions==k,'Switching: ignored')
    w:finish();assert(w.AudioSettings:IsVisible())
    -- the fade of the window's first page: Switching is still false, and our click is ignored all the same
    E.fading=true;k=#E.tabActions;w:clickMenu(ours(w));assert(not page(w):IsVisible() and #E.tabActions==k,'fading: ignored')
    E.fading=false;w:clickMenu(ours(w));assert(page(w):IsVisible(),'then answered')
end

-- 3. Ten mods: nine tabs, five in row 1 and four in row 2, each centred under a gap; the tenth has none and the log says so
do
    local w=setup(3)
    local names={'Alpha','bravo','Charlie','delta','Echo','Foxtrot','golf','Hotel','India','Juliet'}
    for i=#names,1,-1 do mod(E.copies[i%3+1],w,names[i]) end -- built from the end, by three copies in turn
    assert(labels(row1(w))=='Alpha,bravo,Charlie,delta,Echo' and labels(row2(w))=='Foxtrot,golf,Hotel,India','sorted, case ignored; row 2 after row 1: '..labels(row1(w))..' / '..labels(row2(w)))
    assert(row1(w).children[5].Index==4 and row2(w).children[1].Index==5 and row2(w).children[4].Index==8,'indexes run on')
    assert(row2(w).parent==w.tab.root and row2(w).Slot.auto==true and row2(w).Slot.Position.X==24+40+20+(242+1)/2 and row2(w).Slot.Position.Y==16+36+8,'row 2: half a tab (and the gap) right of row 1, under it')
    assert(row2(w).visibility==1 and w.tab.Slot.Size.Value==0.08,'collapsed until the page shows')
    local tenth=logged('more than 9 mods: no tab for Juliet');assert(tenth>=1 and tenth<=3,'said, once for each copy')
    assert(E.created==10,'nine tabs and one left button made')
    open(w);w:clickMenu(ours(w))
    assert(row1(w).visibility==4 and row2(w).visibility==4 and w.tab.Slot.Size.Value==0.14 and w.tab.Slot.Size.SizeRule==1,'both rows, the bar taller')
    local said3=logged('more than 9 mods');w:clickMenu(w.leftButtons.key);w:finish();w:clickMenu(ours(w));assert(logged('more than 9 mods')==said3 and said3<=3,'said once for each copy, not at each showing')
    for i,b in ipairs(row2(w).children) do assert(b:width()==242 and b.Slot.Padding.Right==(i<4 and 1 or 0),'row 2 widths') end
    w:clickTab(row2(w).children[2]);assert(w.tab.Current==6 and panelsShown(w)=='ModPanel_golf' and lit(w)==1 and row2(w).children[2].active,'a tab of row 2')
    w:press(false);w:press(false);assert(w.tab.Current==4 and panelsShown(w)=='ModPanel_Echo','Q from row 2 back to row 1')
    w:press(true);assert(w.tab.Current==5,'E from the last of row 1 to the first of row 2')
    for _=1,8 do w:press(true) end;assert(w.tab.Current==8 and panelsShown(w)=='ModPanel_India','E stops at the ninth')
    assert(named(page(w),'ModPanel_Juliet').visibility==1,'the tenth\'s panel is never shown')
    w:clickMenu(w.leftButtons.game);w:finish()
    assert(row1(w).visibility==1 and row2(w).visibility==1 and w.tab.Slot.Size.Value==0.08,'back on a game page: the bar as it was')
    -- fewer than six mods: no second row, the bar not taller
    local w2=setup(2);for _,nm in ipairs({'A','B','C','D','E'}) do mod(E.copies[1],w2,nm) end;open(w2);w2:clickMenu(ours(w2))
    assert(not row2(w2) and #row1(w2).children==5 and w2.tab.Slot.Size.Value==0.08 and #w2.tab.root.children==1,'five mods: row 1 only')
end

-- 4. The width of a tab follows the screen: 242 at the game's 1920, 204 at 1728 (16:10), never below 120 nor above 280; the
--    numbers go to the log; an unreadable viewport gives the 16:9 width and says so
do
    local w=setup(1,{scale=1920/1728});mod(E.copies[1],w,'Palished');assert(row1(w).children[1]:width()==204 and row2(w)==nil)
    assert(logged('tabs: viewport 1920, scale 1.1111111111111, area 1168.0, key icon 40.0, tab width 204, 1 tabs')==1 or logged('tab width 204')==1,'numbers logged')
    -- a scale that is not a whole fraction of the screen: the numbers still go to the log (a %d would raise on them)
    w=setup(1,{vpw=1960,scale=0.9388});mod(E.copies[1],w,'Palished');assert(row1(w).children[1]:width()==275 and logged("step 'tab size' failed")==0 and logged('area 1527.8')==1 and logged('tab width 275')==1,'non-integral area logged')
    w=setup(1,{vpw=700});mod(E.copies[1],w,'Palished');assert(row1(w).children[1]:width()==120,'the least')
    w=setup(1,{vpw=4000});mod(E.copies[1],w,'Palished');assert(row1(w).children[1]:width()==280,'the most')
    w=setup(1);E.noViewport=true;mod(E.copies[1],w,'Palished');assert(row1(w).children[1]:width()==242 and logged('viewport ?')==1,'unreadable: the reference width, said')
end

-- 5. Not ready: nothing touched. The window without its tab bar; the Game Settings page before its Construct
do
    local w=setup(1);local c=E.copies[1]
    local w2=newWindow({notReady=true});assert(c.window(w2),'the page can be placed before the Game Settings page ran its Construct')
    assert(c.section(w2,'Palished','1',nil)==nil and not named(page(w2),'ModPanel_Palished'),'no panel yet')
    w2.GameSettings.VerticalBoxs=array({panel('a'),panel('b')});assert(mod(c,w2,'Palished'),'ready later')
    local w3=newWindow();w3.tab.Tabs=array({});assert(c.window(w3)==nil and c.section(w3,'Palished','1',nil)==nil,'no tab bar yet')
    assert(logged('the Settings window is not built yet')>=1 and not page(w3),'said, nothing made')
    assert(not pcall(c.section,w,'---','1',nil),'no key')
    -- no tips box on the Common panel: a plain title line instead
    local w4=newWindow({noTips=true});assert(c.window(w4));local box=c.section(w4,'Palished','1.0','a note')
    assert(box.children[2].text=='Palished 1.0: a note','plain title')
    -- no header either: the game's text class, loaded once
    local w5=newWindow({noTips=true,noHeader=true});c.window(w5);local b5=c.section(w5,'Pak of Two','1',nil);c.title(w5,b5,'x','y');assert(E.textLoads==1,'the text class loaded once')
end

-- 6. A map loads: the window of the world left is forgotten; the new one gets its own button; a copy that stops leaves the
--    menu to the others
do
    local w=setup(2);mod(E.copies[1],w,'Palished');mod(E.copies[2],w,'Pak of Two');open(w)
    for _,c in ipairs(E.copies) do c.forget() end
    w:clickMenu(ours(w));assert(not page(w):IsVisible(),'forgotten: the click is not answered')
    w.alive=false
    local w2=newWindow();for _,c in ipairs(E.copies) do assert(c.window(w2)) end;mod(E.copies[2],w2,'Pak of Two');mod(E.copies[1],w2,'Palished');open(w2)
    assert(#w2.column.children==6 and count(w2.scroll,'ModSettingsPage')==1,'the new world: one button, one page')
    w2:clickMenu(ours(w2));assert(page(w2):IsVisible() and panelsShown(w2)=='ModPanel_PakofTwo','answered once the window is seen again')
    -- the first copy's hooks stop (an error in its guard): the other still answers everything
    for path,list in pairs(E.hooks) do table.remove(list,1) end
    w2:clickTab(row1(w2).children[2]);assert(w2.tab.Current==1,'a click, answered by the other copy')
    w2:press(false);assert(w2.tab.Current==0,'Q likewise')
    w2:clickMenu(w2.leftButtons.game);w2:finish();assert(not page(w2):IsVisible(),'leaving likewise')
end

-- 7. The label survives the clone's Construct; gamepad B on our left button; a step that fails is said and the rest goes on
do
    local w=setup(2);mod(E.copies[1],w,'Palished');open(w);local btn=ours(w)
    btn:Construct();assert(btn.BP_PalTextBlock_Name.text=='default');fire(MENU..':Construct',btn);assert(btn.BP_PalTextBlock_Name.text=='Mod Settings','the label comes back')
    local g=w.leftButtons.graphic;g:Construct();fire(MENU..':Construct',g);assert(g.BP_PalTextBlock_Name.text=='default','the game\'s buttons are the game\'s')
    w['Set Tab Action']=nil
    w:clickMenu(btn);assert(page(w):IsVisible() and logged("step 'Set Tab Action' failed")>=1,'the page shows without Q/E; said')
    E.focused=nil;w:back();assert(E.focused==nil,'focus on a row: B is the game\'s')
    -- gamepad B with focus already on our button (hovered in an earlier frame): Controls takes it
    E.inputType=1;E.frame=E.frame+1;w:hover(btn);E.frame=E.frame+1;w:back();assert(E.focused==w.leftButtons.key.WBP_PalInvisibleButton,'focus on our button: B moves it to Controls')
    -- B from a row: the game's LastFocus.SetFocus() brings the focus to our button in this very press; it stays there
    E.focused=nil;E.frame=E.frame+1;w:hover(btn);w:back();assert(E.focused==nil,'the focus came in this press: it stays on Mod Settings')
    -- mouse or keyboard (Esc with the mouse resting on our button): the game's own close flow, nothing of ours
    E.inputType=0;E.frame=E.frame+1;w:hover(btn);E.frame=E.frame+1;w:back();assert(E.focused==nil,'not a gamepad: left alone')
    -- the input type unreadable: treated as a gamepad's (else B would never close), said once for each copy
    E.noInput=true;w:back();assert(E.focused==w.leftButtons.key.WBP_PalInvisibleButton and logged('the input type is not readable')>=1 and logged('the input type is not readable')<=2,'unreadable: acts, said')
    E.noInput=false;E.inputType=1
    -- an error in a hook is said once and stops nothing
    fire(MENU_CLICK,{IsValid=function() error('boom') end});fire(MENU_CLICK,{IsValid=function() error('boom') end})
    assert(logged('ERROR menu click')>=1 and logged('ERROR menu click')<=2,'said (once for each copy)')
end

-- 8. AddWidget refusing a plain VerticalBox: the pages' parent takes the page, said; the hooks are one list, made once
do
    world();local w=newWindow();E.addWidgetFails=true;local c=assert(dofile(SRC))
    assert(c.window(w) and count(w.scroll,'ModSettingsPage')==1 and logged('page added to ScrollBox_0')==1,'fallback')
    assert(c.window(w) and count(w.scroll,'ModSettingsPage')==1,'found, not made again')
    local list=c.hooks();assert(list==c.hooks() and #list==13,'one list of thirteen hooks')
    local seen={};for _,h in ipairs(list) do assert(not seen[h.path] and type(h.fn)=='function','each path once');seen[h.path]=true end
    assert(seen[leftPath('game')] and seen[leftPath('key')] and seen[WINDOW..':NextTab'] and seen[WINDOW..':PreTab'] and seen[TAB..':SetupTabs'] and seen[MENU_CLICK] and seen[MENU_HOVER] and seen[TAB_CLICK],'the paths')
end

-- 9. The stamp of a key press never comes from the CPU clock: the frame counter, else the real time (one step for a press with
--    three copies either way); both unusable: said, and no pretence
do
    for _,case in ipairs({{},{noFrameCount=true}}) do
        local w=setup(3);for k,v in pairs(case) do E[k]=v end
        for _,nm in ipairs({'A','B','C'}) do mod(E.copies[1],w,nm) end;open(w);w:clickMenu(ours(w))
        w:press(true);assert(w.tab.Current==1,'E: one step for three copies');w:press(true);assert(w.tab.Current==2);w:press(false);assert(w.tab.Current==1,'Q: one step')
        assert(logged('GetFrameCount is not usable')==(case.noFrameCount and 3 or 0),'the fallback to the real time is said, once for each copy')
    end
    local w=setup(2);E.noFrameCount=true;E.noRealTime=true
    for _,nm in ipairs({'A','B','C'}) do mod(E.copies[1],w,nm) end;open(w);w:clickMenu(ours(w))
    w:press(true);assert(w.tab.Current>=1,'without a stamp the key still works')
    assert(logged('GetRealTimeSeconds is not usable either')==2,'said, once for each copy')
end

-- 10. Where the page goes and what a rebuilt window does
do
    -- AddWidget wraps what it adds: the page is taken out of the wrapper and put where the game's pages' parent is, so every copy
    -- finds it there; one page only
    local w=setup(2,{wrapAdd=true});mod(E.copies[1],w,'Palished');mod(E.copies[2],w,'Pak of Two')
    local k=0;walk(w.scroll,function(c) if c.name=='ModSettingsPage' then k=k+1 end end)
    assert(k==1 and page(w).parent==w.GameSettings.parent and labels(row1(w))=='Pak of Two,Palished','a wrapped AddWidget: the page in the game pages\' parent, once')
    open(w);w:clickMenu(ours(w));assert(page(w):IsVisible() and panelsShown(w)=='ModPanel_PakofTwo')
    -- the game builds its pages again (the window reused): the old page is gone from the scroll list but its widgets keep their
    -- names; the new page and panels get fresh names (never built in place), the stale tab goes, the panel of a mod that builds
    -- again is back; one left button
    w=setup(2);mod(E.copies[1],w,'Palished');mod(E.copies[2],w,'Pak of Two');open(w);w:clickMenu(ours(w))
    local old=page(w);for _,c in ipairs(w.scroll.children) do c.parent=nil end;w.scroll.children={}
    for _,x in ipairs({w.GraphicSettings,w.AudioSettings,w.GameSettings,w.OtherSettings,w.KeySettings}) do w.WBP_PalCommonScrollList:AddWidget(x);x:SetVisibility(1) end
    for _,c in ipairs(E.copies) do assert(c.window(w)) end
    local new;for _,c in ipairs(w.scroll.children) do if c.name:find('^ModSettingsPage') then new=c end end
    assert(new and new~=old and new.name=='ModSettingsPage_g1' and #w.column.children==6,'a new page under a fresh name, one left button')
    assert(logged('the Settings window is reused')>=1 and logged('a widget named ModSettingsPage is left')>=1,'the reuse is said')
    local box,made=E.copies[1].section(w,'Palished','1',nil);assert(made==true and box.parent==new and box.name=='ModPanel_Palished_g1','Palished built again, under a fresh name')
    box:AddChildToVerticalBox(row('x'));assert(E.copies[1].ready(w,box))
    assert(row1(w).children[1].label=='Palished','the first tab is Palished')
    assert(row1(w).children[2].visibility==1,'the tab of the mod not yet built again has no panel: collapsed')
    assert(not new:IsVisible());w:clickLeft('game');w:finish();w:clickMenu(ours(w));assert(new:IsVisible() and row1(w).children[2].visibility==1 and box:IsVisible() and w.tab.Current==0)
    -- ModsTab.make: a name taken gets a fresh one
    local a=E.copies[1].make(w,E.vertical,'Same');local b=E.copies[1].make(w,E.vertical,'Same');assert(a.name=='Same' and b.name=='Same_g1')
end

-- Explicit private constructors never inspect names; named APIs retain every collision check.
do
    local w=setup(1);local c=E.copies[1]
    local lookups=E.nameLookups
    local a=c.makePrivate(w,E.vertical);local b=c.makePrivate(w,E.vertical)
    assert(a~=b and a.name~=b.name and E.nameLookups==lookups,'automatic names without name lookup')
    local box=c.section(w,'Palished','1',nil);lookups=E.nameLookups
    local t=c.titlePrivate(w,box,'Private title')
    assert(t.parent==box and t.text=='Private title' and t.font==18 and E.nameLookups==lookups,'private title style without lookup')
    local first=c.title(w,box,'PalishedNamedTitle','One');local second=c.title(w,box,'PalishedNamedTitle','Two')
    assert(first.name=='PalishedNamedTitle' and second.name=='PalishedNamedTitle_g1' and E.nameLookups==lookups+3,'named titles retain collision checks')
    lookups=E.nameLookups
    for i=0,3 do
        local made=c.make(w,E.vertical,'PalishedPrivateLooking')
        assert(made.name==('PalishedPrivateLooking'..(i==0 and '' or '_g'..i)),'explicit name is always protected, irrespective of prefix')
    end
    assert(E.nameLookups==lookups+10,'every occupied generation checked')
end

-- Pass an unchanged released v2 mods_tab.lua as argument 2 for the mixed-contract regression.
-- No sibling mod is modified; this also accepts an extracted release fixture.
if arg[2] then
    for _,oldFirst in ipairs({false,true}) do
        world();local w=newWindow();E.hooks={}
        local current,old=assert(dofile(SRC)),assert(dofile(arg[2]))
        assert(current.CONTRACT==3 and old.CONTRACT==2,'real v3 and v2 implementations')
        local copies=oldFirst and {old,current} or {current,old}
        for _,c in ipairs(copies) do
            for _,h in ipairs(c.hooks()) do E.hooks[h.path]=E.hooks[h.path] or {};table.insert(E.hooks[h.path],h.fn) end
            assert(c.window(w))
        end
        for _,c in ipairs(copies) do mod(c,w,c==old and 'Growing Grounds' or 'Palished') end
        for _,name in ipairs({'A','B','C','D'}) do mod(old,w,name) end
        local p=named(page(w),'ModPanel_Palished');local g=named(page(w),'ModPanel_GrowingGrounds')
        assert(p.children[2].children[2].text:find('Palished',1,true) and g.children[2].name=='ModPanel_GrowingGrounds_Tips','private v3 and named v2 tips coexist')
        assert(old.section(w,'Palished','1',nil)==p and current.section(w,'Growing Grounds','1',nil)==g,'each contract discovers the other panel')
        assert(#w.column.children==6 and count(w.scroll,'ModSettingsPage')==1 and #row1(w).children==5 and #row2(w).children==1,'one menu, shared two-row tabs')
        open(w);w:clickMenu(ours(w));w:press(true)
        assert(w.tab.Current==1 and lit(w)==1,'mixed hooks step once')
        w:clickTab(row2(w).children[1]);assert(p:IsVisible() and not g:IsVisible(),'v2/v3 switch panels')
        w:clickMenu(w.leftButtons.game);w:finish();w:clickMenu(ours(w))
        assert(page(w):IsVisible() and w.tab.Current==0,'menu reopens')
        local before=page(w);before:RemoveFromParent()
        for _,c in ipairs(copies) do assert(c.window(w)) end
        for _,c in ipairs(copies) do mod(c,w,c==old and 'Growing Grounds' or 'Palished') end
        local rebuilt=named(w.scroll,'ModSettingsPage_g1')
        assert(rebuilt and named(rebuilt,'ModPanel_Palished_g1') and named(rebuilt,'ModPanel_GrowingGrounds_g1'),'mixed contracts rebuild using generation suffixes')
        local np=named(rebuilt,'ModPanel_Palished_g1')
        assert(old.section(w,'Palished','1',nil)==np,'v2 discovers rebuilt v3 panel')
    end
    io.stdout:write('PASS: unchanged contract v2 with v3 in both orders; shared rows, navigation, reopening and rebuild.\n')
else
    io.stdout:write('SKIP: mixed v2/v3 regression requires a released v2 mods_tab.lua as argument 2.\n')
end

io.stdout:write('PASS: Mod Settings menu: two and three independent copies in both orders give one left button under Controls, one page, one panel for each mod'..
    ' (never moved) and tabs sorted by name in row 1 then row 2 (staggered, nine at most, the tenth said); a click and Q/E switch once; a game left click, SetupTabs'..
    ' and Switching leave the game\'s own pages, bar, guide and Q/E as they were; old-style tabs untouched; widths follow the screen; not ready left alone; map load; a stopped copy; gamepad B.\n')
