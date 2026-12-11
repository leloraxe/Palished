-- Behavioral harness: the shared "Mod Settings" tab (Scripts/mods_tab.lua, contract version 1), driven the way several mods
-- drive it. The loader gives each mod its own Lua state, so the file is loaded here as two or three independent copies (a
-- dofile each: separate upvalues, nothing in common but the fake game's widgets), one for each fake mod, which builds its
-- section the way a mod does (section, titles and rows, ready) and hooks SetupTabs and the click as a mod does. The fake
-- game does what the game's Blueprints do (read in its files, 2026-12-03): SetupTabs rebuilds the tab bar's ActiveTabs for a
-- menu, SwitchTabTo(i) moves the tab bar and the Game Settings page (VerticalBoxs[i] shown), Q/E move both by one.
local root=arg[1] or './'
local SRC=root..'Scripts/mods_tab.lua'
local OPT='/Game/Pal/Blueprint/UI/UserInterface/MainMenu/Option/'

local E,n
local function obj(t) t=t or {};n=n+1;t.address=t.address or n;t.alive=true
    function t:IsValid() return self.alive end
    function t:GetAddress() return self.address end
    function t:GetFName() local s=self.name or 'X';return {ToString=function() return s end} end
    function t:SetVisibility(v) self.visibility=v end
    function t:GetVisibility() return self.visibility or 0 end
    function t:IsVisible() return (self.visibility or 0)~=1 and (self.visibility or 0)~=2 end
    function t:GetParent() return self.parent end
    function t:GetOuter() return self.outer end
    function t:GetClass() return self.class end
    function t:IsA(c) return self.kind==c end
    return t end
-- a game array as UE4SS shows it: 1-based, # is its length, one more at the end grows it, an index in it is replaced
local function array(items)
    local data={};for i,v in ipairs(items or {}) do data[i]=v end
    return setmetatable({},{__len=function() return #data end,__index=function(_,i) return data[i] end,
        __newindex=function(_,i,v) if E.fixed or i<1 or i>#data+1 then error('array index out of range') end data[i]=v end,
        __pairs=function() return next,data,nil end})
end
local function slot(kind) local s=obj({kind=kind,Padding={Left=0,Top=0,Right=0,Bottom=0},Size={Value=1,SizeRule=0},HorizontalAlignment=0,VerticalAlignment=0})
    function s:SetLayout(v) assert(v.Offsets and v.Anchors and v.Alignment,'a whole layout');self.offsets=v.Offsets;self.anchors=v.Anchors;self.alignment=v.Alignment end
    function s:GetLayout() return {Offsets=self.offsets,Anchors=self.anchors,Alignment=self.alignment} end
    function s:SetAutoSize(v) self.auto=v end;function s:GetAutoSize() return self.auto end
    function s:SetZOrder(v) self.z=v end;function s:GetZOrder() return self.z end
    function s:SetPadding(v) self.Padding=v end;function s:SetSize(v) self.Size=v end
    function s:SetHorizontalAlignment(v) self.HorizontalAlignment=v end;function s:SetVerticalAlignment(v) self.VerticalAlignment=v end
    return s end
local function panel(name) local p=obj({name=name,children={}})
    -- a widget put (back) into the tree has its Construct run, and its children's: the game's rows reset their label there
    local function construct(w) if w.Construct then w:Construct() end for _,c in ipairs(w.children or {}) do construct(c) end end
    local function add(w,kind) p.children[#p.children+1]=w;w.parent=p;w.Slot=slot(kind);construct(w);return w.Slot end
    function p:AddChildToCanvas(w) return add(w,'canvas') end
    function p:AddChildToVerticalBox(w) return add(w,'vertical') end
    function p:AddChildToHorizontalBox(w) return add(w,'horizontal') end
    function p:AddChildToOverlay(w) return add(w,'overlay') end
    function p:GetChildrenCount() return #self.children end
    function p:GetChildAt(i) return self.children[i+1] end
    function p:RemoveChildAt(i) local w=table.remove(self.children,i+1);if w then w.parent=nil end return w~=nil end
    return p end
local function text(name) local t=obj({name=name,Font={Size=18},ColorAndOpacity={R=1}})
    function t:SetText(v) self.text=v end;function t:SetFont(f) self.font=f.Size;self.Font={Size=f.Size} end
    function t:SetColorAndOpacity(c) self.color=c end
    return t end
local function image(name) local i=obj({name=name,kind='/Script/UMG.Image',Brush={id=name},ColorAndOpacity={R=1,G=0.8}})
    function i:SetBrush(b) self.brush=b end
    function i:SetColorAndOpacity(c) self.color=c end
    return i end
local function row(name)
    local r=obj({name='row',label=name});r.Button=obj({name='Button'})
    function r:Construct() self.label='default' end -- WBP_OptionSettings_ListContent: SetMsgId(the class's default)
    return r end
local function button(name) local b=obj({name=name,class=E.buttonClass})
    function b:SetName(t,i) self.label=t;self.Index=i end
    function b:SetTabActive(a) self.active=a end
    return b end

-- the Settings window: its tab bar and its Game Settings page, as the game builds them
local function settings(opts)
    opts=opts or {}
    local window=obj({name='WBP_OptionSettings_C_1'});local tree=obj({name='WidgetTree',outer=window})
    local tab=obj({name='WBP_OptionSettings_Tab',outer=tree,Current=0});window.tab=tab
    local bar=panel('HorizontalBox_0');tab.bar=bar
    local left,right=obj({name='WBP_PalKeyGuideIcon_Left'}),obj({name='WBP_PalKeyGuideIcon_Right'})
    local b0,b1,b2=button('WBP_OptionSettings_TabButton'),button('WBP_OptionSettings_TabButton_1'),button('WBP_OptionSettings_TabButton_2')
    for _,w in ipairs({left,b0,b1,b2,right}) do bar:AddChildToHorizontalBox(w) end
    b0.Slot.Padding={Left=0,Top=0,Right=1,Bottom=0};b1.Slot.Padding={Left=0,Top=0,Right=1,Bottom=0};b2.Slot.Padding={Left=0,Top=0,Right=0,Bottom=0};right.Slot.Padding={Left=20,Top=0,Right=0,Bottom=0}
    tab.Tabs=array({b0,b1,b2});tab.ActiveTabs=array({})
    function tab:SetupTabs(names) -- WBP_OptionSettings_Tab's own SetupTabs, then the mods' hooks in the order they loaded
        local active={}
        for i=1,#self.Tabs do self.Tabs[i]:SetTabActive(false);self.Tabs[i]:SetVisibility(1) end
        for i,nm in ipairs(names) do if i<=#self.Tabs then local b=self.Tabs[i];b:SetName(nm,i-1);b:SetVisibility(4);active[#active+1]=b end end
        self.ActiveTabs=array(active);self.ActiveTabs[1]:SetTabActive(true);self.Current=0
        for _,hook in ipairs(E.setupHooks) do hook({get=function() return self end}) end
        for _,later in ipairs(E.afterSetup) do later(self) end -- what an old-style mod does one moment after
        local due=E.timers;E.timers={};for _,fn in ipairs(due) do fn() end -- the mods' second tries, 100 ms later
    end
    function tab:SwitchTabTo(i) if i~=self.Current then self.ActiveTabs[self.Current+1]:SetTabActive(false);self.Current=i;self.ActiveTabs[i+1]:SetTabActive(true) end end
    function tab:SwitchTab(nx) local c=self.Current
        if nx and c<#self.ActiveTabs-1 then self:SwitchTabTo(c+1) elseif not nx and c>0 then self:SwitchTabTo(c-1) end end
    local page=obj({name='WBP_Control_Settings_C_1',SomethingChanged=false,Current=0,visibility=1})
    page.WidgetTree=obj({name='WidgetTree',outer=page})
    local base=panel('CanvasPanel_175')
    local common,km,gp=panel('VerticalBox_Common'),panel('VerticalBox_KM'),panel('VerticalBox_GP')
    for _,b in ipairs({common,km,gp}) do base:AddChildToCanvas(b);b.Slot.anchors={Minimum={X=0,Y=0},Maximum={X=1,Y=1}};b.Slot.offsets={Left=0,Top=0,Right=0,Bottom=0};b.Slot.alignment={X=0,Y=0};b.Slot.auto=false;b.Slot.z=0 end
    page.base=base;page.VerticalBox_Common=common
    local h=text('BP_PalTextBlock_C_1');h.class=E.textClass;common:AddChildToVerticalBox(h);h.Slot.Padding={Left=0,Top=6,Right=0,Bottom=6}
    if not opts.noTips then
        local tips=panel('Overlay_Language_Tips');common:AddChildToVerticalBox(tips);tips.Slot.Padding={Left=30,Top=4,Right=30,Bottom=12}
        local bg,tx,ic=image('Image_52'),text('Text_Language_tips'),image('Image_105')
        tx.class=E.textClass;tx.Font={Size=14};tx.ColorAndOpacity={yellow=true}
        for _,w in ipairs({bg,tx,ic}) do tips:AddChildToOverlay(w) end
        tx.Slot.Padding={Left=40,Top=0,Right=12,Bottom=0};ic.Slot.Padding={Left=6,Top=0,Right=0,Bottom=0};ic.Slot.HorizontalAlignment=1
    end
    local boxes={common,km,gp}
    page.VerticalBoxs=array(opts.notReady and {} or boxes)
    local firsts={};for _,_ in ipairs(boxes) do firsts[#firsts+1]=obj({name='first'}) end
    page.FirstRows=array(opts.notReady and {} or firsts);page.firsts=firsts;page.boxes=boxes
    function page:SwitchPanel(i) self.Current=i;for k=1,#self.VerticalBoxs do self.VerticalBoxs[k]:SetVisibility(1) end;self.VerticalBoxs[i+1]:SetVisibility(4) end
    function page:SwitchTab(nx) local c=self.Current
        if nx and c<#self.VerticalBoxs-1 then self:SwitchPanel(c+1) elseif not nx and c>0 then self:SwitchPanel(c-1) end end
    window.GameSettings=page;window.switches=0
    function window:SwitchTabTo(i) self.switches=self.switches+1;self.tab:SwitchTabTo(i);if self.GameSettings:IsVisible() then self.GameSettings:SwitchPanel(i) end end
    function window:openGame() page:SetVisibility(4);tab:SetupTabs({'Common','Keyboard','Controller Pad'});page:SwitchPanel(0) end
    function window:openControls() page:SetVisibility(1);tab:SetupTabs({'Common','Keyboard','Controller Pad'}) end
    function window:key(nx) tab:SwitchTab(nx);page:SwitchTab(nx) end
    return window,tab,page
end

-- the fake game's objects and the loader's globals; then the copies of the file, one for each fake mod
local function load(names)
    n=0
    E={logs={},setupHooks={},afterSetup={},clickHooks={},timers={},created=0,copies={}}
    E.buttonClass=obj({name='WBP_OptionSettings_TabButton_C'});E.textClass=obj({name='BP_PalTextBlock_C'})
    E.vertical=obj({name='VerticalBox'});E.imageClass=obj({name='Image'});E.overlayClass=obj({name='Overlay'})
    FName=function(s) return s end;FText=function(s) return s end
    print=function(s) E.logs[#E.logs+1]=tostring(s):gsub('\n$','') end
    local widgets,utility=obj({}),obj({})
    function utility:GetLocalPlayerController(c) assert(c.alive);return E.pc end
    function utility:GetOptionSubsystem(c) return {GetUISettings=function() return {MinFontSize=0} end} end
    function widgets:Create(owner,class,pc)
        assert(owner.alive and pc==E.pc and class==E.buttonClass,'a tab button made for the local player')
        E.created=E.created+1;return button('ours')
    end
    E.pc=obj({})
    StaticFindObject=function(p)
        if p=='/Script/UMG.Default__WidgetBlueprintLibrary' then return widgets end
        if p=='/Script/Pal.Default__PalUtility' then return utility end
        if p=='/Script/UMG.VerticalBox' then return E.vertical end
        if p=='/Script/UMG.Image' then return E.imageClass end
        if p=='/Script/UMG.Overlay' then return E.overlayClass end
        error('unexpected find '..p)
    end
    LoadAsset=function(p) E.textLoads=(E.textLoads or 0)+1;return E.textClass end
    StaticConstructObject=function(class,outer,name)
        assert(outer.alive)
        if class==E.vertical or class==E.overlayClass then return panel(name) end
        if class==E.imageClass then return image(name) end
        assert(class==E.textClass,'a text of the game\'s own class');return text(name)
    end
    for i,mod in ipairs(names) do
        local copy=assert(dofile(SRC));assert(copy.CONTRACT==1,'contract version 1')
        E.copies[i]=copy
        E.setupHooks[i]=function(c) -- the hook of the mod's own: a guard of its own around it, and a second try when asked
            local t=c:get();if copy.tabs(t)=='later' then E.timers[#E.timers+1]=function() copy.tabs(t,true) end end
        end
        E.clickHooks[i]=function(b) copy.click(b) end
    end
    return E
end
local function logged(t) local c=0 for _,l in ipairs(E.logs) do if l:find(t,1,true) then c=c+1 end end return c end
local function walk(box,fn) for _,c in ipairs(box.children or {}) do fn(c);if c.children then walk(c,fn) end end end
local function named(box,name) local f;walk(box,function(c) if c.name==name and not f then f=c end end);return f end
local function names(bar) local t={} for _,c in ipairs(bar.children) do t[#t+1]=c.name end return table.concat(t,',') end
local function count(parent,name) local k=0 for _,c in ipairs(parent.children) do if c.name==name then k=k+1 end end return k end
local function panelOf(page) return named(page.base,'VerticalBox_ModSettings') end
local function order(p) local t={} for _,c in ipairs(p.children) do t[#t+1]=c.name end return table.concat(t,',') end
local function click(b) for _,h in ipairs(E.clickHooks) do h(b) end end
local function labelsKept() for _,r in ipairs(E.rows or {}) do assert(r.label==r.want,'a row\'s label is still its own: '..tostring(r.label)..' for '..r.want) end end

-- a fake mod: its section built as a mod does, with a title and two rows; true when built
local MODS={Palished={'Palished','1.4.0-beta','changes apply at the next start.'},['Pak of Two']={'Pak of Two','0.9','your own display choices.'},
    ['Growing Grounds']={'Growing Grounds','0.2',nil},['Zeta Mod']={'Zeta Mod','3',nil}}
local function build(copy,page,key)
    local m=MODS[key]
    local box,created=copy.section(page,m[1],m[2],m[3])
    if not box then return false end
    if not created then return box,false end
    copy.title(page,box,key:gsub('%W','')..'Title','Title of '..key)
    local r1,r2=row(key..' one'),row(key..' two')
    box:AddChildToVerticalBox(r1);box:AddChildToVerticalBox(r2)
    r1.label=key..' one';r2.label=key..' two';r1.want,r2.want=r1.label,r2.label -- set once, after the add, as Palished does
    E.rows=E.rows or {};E.rows[#E.rows+1]=r1;E.rows[#E.rows+1]=r2
    assert(copy.ready(page,box,r1.Button),'ready');return box,true,r1
end

-- 1. Both orders of building (and of the hooks): one panel, one button, sections in arrival order, the focus row of the first
for _,case in ipairs({{{'Palished','Pak of Two','Growing Grounds'},false},{{'Growing Grounds','Pak of Two','Palished'},false},
        {{'Palished','Growing Grounds','Pak of Two'},true},{{'Pak of Two','Palished','Growing Grounds'},true}}) do
    local build_order,reversed=case[1],case[2]
    load({'one','two','three'})
    if reversed then E.setupHooks={E.setupHooks[3],E.setupHooks[2],E.setupHooks[1]};E.clickHooks={E.clickHooks[3],E.clickHooks[2],E.clickHooks[1]} end
    local window,tab,page=settings()
    local firsts={}
    for i,key in ipairs(build_order) do
        local box,created,r1=build(E.copies[i],page,key);assert(box and created,'section made for '..key);firsts[key]=r1
        -- the same copy, and another one, asking for the section again: the one there, no duplicate
        local again,made=E.copies[i].section(page,MODS[key][1],MODS[key][2],MODS[key][3]);assert(again==box and made==false,'no duplicate by the same copy')
        local other=E.copies[i%3+1].section(page,MODS[key][1],MODS[key][2],MODS[key][3]);assert(other==box,'no duplicate by another copy')
        local p=panelOf(page);assert(count(page.base,'VerticalBox_ModSettings')==1 and p.visibility==1,'one panel, collapsed')
        assert(#page.VerticalBoxs==4 and page.VerticalBoxs[4]==p and #page.FirstRows==4,'one entry, at the end')
    end
    local p=panelOf(page)
    local want={};for _,k in ipairs(build_order) do want[#want+1]='ModSettings_'..k:gsub('%W','') end
    assert(order(p)==table.concat(want,','),'sections in arrival order, none moved: '..order(p));labelsKept()
    assert(p.Slot.anchors.Maximum.X==1 and p.Slot.offsets.Right==0 and p.Slot.auto==false and p.Slot.z==0,'placed like the Common panel')
    assert(page.FirstRows[4]==firsts[build_order[1]].Button,'the focus row is the first row of the first section')
    -- each section opens with the yellow tips box: "<Name> <version>: <note>"
    local tips=named(p,'ModSettings_Palished_Tips');assert(tips and tips.parent.name=='ModSettings_Palished' and tips.parent.children[1]==tips,'tips box first')
    assert(tips.Slot.Padding.Left==30 and #tips.children==3 and tips.children[1].brush.id=='Image_52' and tips.children[3].Slot.HorizontalAlignment==1,'its background and icon')
    local tx=tips.children[2];assert(tx.text=='Palished 1.4.0-beta: changes apply at the next start.' and tx.font==14 and tx.color.yellow and tx.Slot.Padding.Left==40,'its text')
    assert(named(p,'ModSettings_GrowingGrounds_TipsText1').text=='Growing Grounds 0.2','no note: name and version only')
    assert(named(p,'ModSettings_PakofTwo_TipsText1').text=='Pak of Two 0.9: your own display choices.','the key keeps letters and digits only')
    local title=named(p,'PalishedTitle');assert(title.text=='Title of Palished' and title.font==18 and title.Slot.Padding.Top==6,'titles in the Common titles\' style')
    -- the tab: one button, at the index of the panel, however many copies and whatever order
    window:openGame()
    assert(names(tab.bar)=='WBP_PalKeyGuideIcon_Left,WBP_OptionSettings_TabButton,WBP_OptionSettings_TabButton_1,WBP_OptionSettings_TabButton_2,ours,WBP_PalKeyGuideIcon_Right','order')
    local b=tab.bar.children[5]
    assert(E.created==1 and b.label=='Mod Settings' and b.Index==3 and b.visibility==4 and b.active==false,'one button, named, index 3, shown')
    assert(b.Slot.Padding.Right==0 and tab.bar.children[6].Slot.Padding.Left==20 and tab.bar.children[4].Slot.Padding.Right==1,'slots kept, the gap before ours')
    assert(#tab.ActiveTabs==4 and tab.ActiveTabs[4]==b,'last of the active tabs, once')
    -- SetupTabs again, and a switch to another menu and back: still one button, at its index
    window:openGame();assert(E.created==1 and #tab.ActiveTabs==4 and tab.ActiveTabs[4]==b and b.Index==3,'again: the same button')
    window:openControls()
    assert(b.visibility==1 and #tab.ActiveTabs==3 and tab.bar.children[4].Slot.Padding.Right==0,'Controls: hidden, the game\'s last tab as the game has it')
    window:openControls();assert(b.visibility==1,'still hidden')
    window:openGame()
    assert(E.created==1 and #tab.bar.children==6 and tab.bar.children[5]==b and b.visibility==4 and b.Index==3 and #tab.ActiveTabs==4,'back: the same button')
    assert(tab.bar.children[4].Slot.Padding.Right==1,'the gap again')
    -- a click: the window switches once, whatever the number of copies hooking the click
    click(b);assert(window.switches==1,'a click switches once, switches: '..window.switches)
    assert(tab.Current==3 and b.active and page.Current==3 and p.visibility==4 and page.boxes[1].visibility==1,'the panel shown')
    window:key(true);assert(page.Current==3,'E at the end: stays')
    window:key(false);assert(tab.Current==2 and p.visibility==1,'Q: Controller Pad')
    window:key(true);assert(p.visibility==4 and b.active,'E: back')
    assert(E.copies[1].shown(page) and E.copies[2].shown(page),'the panel shown, for each copy')
    local before=window.switches;click(tab.ActiveTabs[1]);assert(window.switches==before,'a click on a game tab is not ours')
    window:key(false);assert(not E.copies[1].shown(page),'not shown any more')
end

-- 2. Any copy answers a click, but the panel is switched to once: the copy whose hook comes first switches, the other finds
--    the panel shown
do
    load({'one','two'})
    local window,tab,page=settings();build(E.copies[1],page,'Palished');build(E.copies[2],page,'Pak of Two')
    window:openGame();local b=tab.bar.children[5]
    E.copies[2].click(b);assert(window.switches==1 and tab.Current==3,'the copy that did not make it answers')
    E.copies[1].click(b);assert(window.switches==1,'the panel is shown: the maker has nothing to do')
    E.copies[1].click(tab.ActiveTabs[1]);assert(window.switches==1,'not our button')
    window:key(false);E.copies[1].click(b);assert(window.switches==2 and tab.Current==3,'a second click, later: answered again')
end

-- 3. Hook order against build order: a copy whose hook comes first finds the button another made, once, and looks after it
do
    load({'one','two'})
    local window,tab,page=settings();build(E.copies[1],page,'Palished');build(E.copies[2],page,'Pak of Two')
    window:openGame();assert(E.created==1,'made once')
    E.setupHooks={E.setupHooks[2],E.setupHooks[1]} -- the other copy's hook first from now on
    window:openControls();window:openGame()
    assert(E.created==1 and #tab.bar.children==6 and #tab.ActiveTabs==4 and tab.ActiveTabs[4]==tab.bar.children[5] and tab.bar.children[5].visibility==4,'managed once')
    click(tab.bar.children[5]);assert(window.switches==1,'one click, one switch: '..window.switches)
    -- a new window (the player closed the Settings and opened it again): made once more, by whichever hook comes first
    local w2,t2,p2=settings();build(E.copies[1],p2,'Palished');build(E.copies[2],p2,'Pak of Two')
    w2:openGame();assert(E.created==2 and #t2.bar.children==6 and #t2.ActiveTabs==4,'one button for the new window')
    w2:openControls();w2:openGame();assert(E.created==2 and #t2.bar.children==6,'and kept')
end

-- 4. An old-style tab after ours still gets its index: the old Pak of Two adds its panel and, one moment after SetupTabs,
--    its button when the bar holds as many buttons as its panel's index
do
    load({'one','two'})
    local window,tab,page=settings();build(E.copies[1],page,'Palished')
    local old={}
    E.afterSetup[1]=function(t)
        if not old.panel then return end
        if #t.ActiveTabs==old.index then
            if not old.button then -- made once, as the old Pak of Two does; found again at the next SetupTabs
                local last=t.ActiveTabs[#t.ActiveTabs];local bar=last:GetParent()
                local b=button('old');local right=table.remove(bar.children,#bar.children);right.parent=nil
                bar:AddChildToHorizontalBox(b);bar:AddChildToHorizontalBox(right)
                old.button=b
            end
            old.button:SetName('Pak of Two',old.index);old.button:SetVisibility(4)
            t.ActiveTabs[#t.ActiveTabs+1]=old.button
        end
    end
    window:openGame()
    -- the old panel arrives after ours, when every panel has its button
    old.panel=panel('VerticalBox_PakOfTwo');page.base:AddChildToCanvas(old.panel)
    old.index=#page.VerticalBoxs;page.VerticalBoxs[old.index+1]=old.panel;page.FirstRows[#page.FirstRows+1]=obj({name='oldfirst'})
    window:openGame()
    local mine=tab.bar.children[5]
    assert(mine.label=='Mod Settings' and mine.Index==3 and old.index==4,'ours stays at 3, the old one is 4')
    assert(old.button and old.button.Index==4 and tab.ActiveTabs[5]==old.button and tab.ActiveTabs[4]==mine,'the old tab after ours')
    assert(E.created==1 and count(tab.bar,'ours')==1,'still one of ours')
    window:openControls();window:openGame();window:openGame()
    assert(E.created==1 and count(tab.bar,'ours')==1 and #tab.ActiveTabs==5 and mine.Index==3 and tab.ActiveTabs[4]==mine,'repeated: still one of ours, its index')
    window:key(true);window:key(true);window:key(true);window:key(true);assert(tab.Current==4 and page.Current==4 and old.panel.visibility==4,'E reaches the old panel through ours')
    click(mine);assert(tab.Current==3 and page.Current==3 and panelOf(page).visibility==4,'our click lands on our panel')
end

-- 5. A panel before ours without a button (an old-style mod that made no button): ours is not shown, said once
do
    load({'one'})
    local window,tab,page=settings()
    local stray=panel('VerticalBox_Stray');page.base:AddChildToCanvas(stray)
    page.VerticalBoxs[4]=stray;page.FirstRows[4]=obj({name='strayfirst'})
    build(E.copies[1],page,'Palished');assert(#page.VerticalBoxs==5,'ours after it')
    window:openGame();window:openGame()
    assert(E.created==0 and #tab.bar.children==5 and #tab.ActiveTabs==3,'no button')
    assert(logged('Mod Settings tab: the game has 3 tabs and the panel is number 4; tab not shown')==1,'said once')
end

-- 6. A page whose Construct has not run is not touched; ready later
do
    load({'one','two'})
    local window,tab,page=settings({notReady=true})
    local kids=#page.base.children
    assert(E.copies[1].section(page,'Palished','1',nil)==nil,'not ready: no section')
    assert(#page.base.children==kids and #page.VerticalBoxs==0 and #page.FirstRows==0,'nothing made, nothing added')
    page.VerticalBoxs=array(page.boxes);page.FirstRows=array(page.firsts)
    assert(build(E.copies[1],page,'Palished'),'ready later');assert(#page.VerticalBoxs==4)
    -- one list longer than the other: not ready either
    local w2,t2,p2=settings();p2.FirstRows=array({obj({}),obj({})})
    assert(E.copies[1].section(p2,'Palished','1',nil)==nil and not panelOf(p2),'lists that disagree: not touched')
    -- a tab bar of a page that has no panel yet: nothing to show, no error
    local w3,t3,p3=settings({notReady=true});p3:SetVisibility(4);t3:SetupTabs({'Common','Keyboard','Controller Pad'});assert(#t3.ActiveTabs==3 and E.created==0,'no panel: no button')
    -- no tips box on the Common panel: a plain title line instead
    local w4,t4,p4=settings({noTips=true});local box=E.copies[1].section(p4,'Palished','1.0','a note')
    assert(box.children[1].name=='ModSettings_Palished_Title' and box.children[1].text=='Palished 1.0: a note','plain title')
    -- a mod with no letter or digit in its name has no key
    assert(not pcall(E.copies[1].section,p4,'---','1',nil),'no key')
end

-- 7. The focus row is the first mod's, whatever the names; a section added later is not put before it, nothing moves
do
    load({'one','two','three','four'})
    local window,tab,page=settings()
    local a_box,_,a=build(E.copies[1],page,'Palished');assert(page.FirstRows[4]==a.Button,'the first mod\'s')
    local _,_,z=build(E.copies[4],page,'Zeta Mod');assert(page.FirstRows[4]==a.Button and #page.FirstRows==4,'after it: not the focus row')
    local _,_,c=build(E.copies[3],page,'Pak of Two');assert(page.FirstRows[4]==a.Button and #page.FirstRows==4 and #page.VerticalBoxs==4,'a name before it: still not')
    local p=panelOf(page)
    assert(order(p)=='ModSettings_Palished,ModSettings_ZetaMod,ModSettings_PakofTwo','arrival order: '..order(p))
    assert(p.children[1]==a_box and a_box.alive,'the first section stays where it was');labelsKept()
end

-- 8. A map loads: this copy forgets its handles; the new world gets its own button
do
    load({'one','two'})
    local window,tab,page=settings();build(E.copies[1],page,'Palished');build(E.copies[2],page,'Pak of Two')
    window:openGame();local b=tab.bar.children[5]
    for _,c in ipairs(E.copies) do c.forget() end
    click(b);assert(window.switches==0,'forgotten: the click is not answered')
    page.alive=false;tab.alive=false;window.alive=false
    local w2,t2,p2=settings();build(E.copies[2],p2,'Pak of Two');build(E.copies[1],p2,'Palished')
    w2:openGame();assert(E.created==2 and #t2.bar.children==6 and t2.bar.children[5].label=='Mod Settings' and #t2.ActiveTabs==4,'the new world\'s tab')
    click(t2.bar.children[5]);assert(w2.switches==1 and t2.Current==3,'its click, answered once')
end

-- 10. A mod of the old kind that adds its panel and its button inside its SetupTabs hook, with an exact count check (Palished
--     1.4.0-beta as published), beside the new copy, in both hook orders. Its panel is before ours: our hook may run before its
--     own, find the bar one short, and try again 100 ms later.
local function oldStyle(page,old)
    return function(c)
        local t=c:get()
        local idx;for k=1,#page.VerticalBoxs do if page.VerticalBoxs[k]==old.panel then idx=k-1 end end
        if not idx then return end
        if not page:IsVisible() then if old.button then old.button:SetVisibility(1) end return end
        if #t.ActiveTabs~=idx then old.refused=(old.refused or 0)+1 return end
        if not old.button then
            local last=t.ActiveTabs[#t.ActiveTabs];local bar=last:GetParent()
            local b=button('oldpalished');local right=table.remove(bar.children,#bar.children);right.parent=nil
            bar:AddChildToHorizontalBox(b);bar:AddChildToHorizontalBox(right);old.button=b
        end
        old.button:SetName('Palished',idx);old.button:SetVisibility(4);t.ActiveTabs[#t.ActiveTabs+1]=old.button
    end
end
for _,newFirst in ipairs({true,false}) do
    load({'one'})
    local window,tab,page=settings()
    local old={panel=panel('VerticalBox_OldPalished')};page.base:AddChildToCanvas(old.panel)
    page.VerticalBoxs[4]=old.panel;page.FirstRows[4]=obj({name='oldfirst'}) -- its panel arrived first: index 3
    build(E.copies[1],page,'Pak of Two');assert(#page.VerticalBoxs==5,'ours at index 4')
    local hook=E.setupHooks[1];local oldHook=oldStyle(page,old)
    E.setupHooks=newFirst and {hook,oldHook} or {oldHook,hook}
    window:openGame()
    local ours=tab.ActiveTabs[5]
    assert(#tab.ActiveTabs==5 and old.button and tab.ActiveTabs[4]==old.button and old.button.Index==3,'the old tab at 3, newFirst='..tostring(newFirst))
    assert(ours and ours.label=='Mod Settings' and ours.Index==4 and ours.visibility==4 and E.created==1,'ours at 4, newFirst='..tostring(newFirst))
    window:openControls();window:openGame();window:openGame()
    assert(#tab.ActiveTabs==5 and tab.ActiveTabs[5]==ours and tab.ActiveTabs[4]==old.button and E.created==1 and count(tab.bar,'ours')==1,'kept through other menus')
    window:key(true);window:key(true);window:key(true);window:key(true);assert(tab.Current==4 and page.Current==4,'E reaches the panels through the old tab')
    click(ours);assert(tab.Current==4 and page.Current==4 and panelOf(page).visibility==4,'our click lands on our panel')
end

-- 11. The copy that made the button stops (an error in its guard, its tabs step and click no longer called): another copy
--     still hides, shows and fits the button, and answers its click; nothing is orphaned
do
    load({'one','two'})
    local window,tab,page=settings();build(E.copies[1],page,'Palished');build(E.copies[2],page,'Pak of Two')
    window:openGame();local b=tab.bar.children[5];assert(E.created==1 and #tab.ActiveTabs==4,'made by the first copy')
    E.setupHooks={E.setupHooks[2]};E.clickHooks={E.clickHooks[2]} -- the first copy's steps are gone
    window:openControls()
    assert(b.visibility==1 and tab.bar.children[4].Slot.Padding.Right==0,'hidden on Controls, the game\'s last tab as the game has it')
    window:openGame()
    assert(E.created==1 and #tab.bar.children==6 and #tab.ActiveTabs==4 and tab.ActiveTabs[4]==b and b.visibility==4 and b.Index==3,'back: the same button, in the list')
    assert(tab.bar.children[4].Slot.Padding.Right==1,'the gap again')
    click(b);assert(window.switches==1 and tab.Current==3 and page.Current==3,'the click is answered')
    window:key(false);assert(tab.Current==2,'Q reaches Controller Pad and E comes back');window:key(true);assert(tab.Current==3 and page.Current==3,'E: the panel')
end

-- 9. The game refusing to grow its list: an error raised to the mod's guard, nothing half done in the lists
do
    load({'one'})
    local window,tab,page=settings();E.fixed=true
    local ok,err=pcall(build,E.copies[1],page,'Palished');assert(not ok and tostring(err):find("could not add to the game's list",1,true),'raised')
    assert(#page.VerticalBoxs==3,'the game\'s panels untouched')
end

io.stdout:write('PASS: Mod Settings tab: two and three independent copies in both orders give one panel and one button; sections in arrival order'..
    ' with their tips box; the focus row of the first section; the tab kept at its index through repeated SetupTabs and other menus;'..
    ' an old-style tab after ours; a panel before ours without a button; an old-style tab with a synchronous hook in both orders; the button kept by another copy when its maker stops; a click switches once; a page not ready left alone; map load.\n')
