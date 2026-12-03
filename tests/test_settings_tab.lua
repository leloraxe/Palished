-- Behavioral harness: the Palished tab in Settings, Game Settings, driven through the real settings_tab.lua and
-- config_file.lua on a fake engine that does what the game's Blueprints do (read in the game's files, 2026-12-03):
-- SetupTabs rebuilds the tab bar's ActiveTabs for a menu; the Settings window's SwitchTabTo(i) moves the tab bar and the
-- Game Settings page (SwitchPanel: VerticalBoxs[i] shown, the others collapsed); Q/E move both by one, never past the
-- ends. Our panel and button go at the end of the page's and the tab bar's lists, at the same index, and the game's own
-- switching shows and hides them. Values come from config.lua and go back to it when the game applies.
local root=arg[1] or './'
local SRC=assert(io.open(root..'Scripts/settings_tab.lua')):read('a')
local CONFIG=assert(io.open(root..'Scripts/config_file.lua')):read('a')
local OPT='/Game/Pal/Blueprint/UI/UserInterface/MainMenu/Option/'
local PAGE=OPT..'WBP_Control_Settings.WBP_Control_Settings_C'
local TAB=OPT..'WBP_OptionSettings_Tab.WBP_OptionSettings_Tab_C'
local BUTTON=OPT..'WBP_OptionSettings_TabButton.WBP_OptionSettings_TabButton_C'
local ROW=OPT..'WBP_OptionSettings_ListContent.WBP_OptionSettings_ListContent_C'
local CLICK=BUTTON..':BndEvt__WBP_OptionSettings_TabButton_WBP_PalCommonButton_K2Node_ComponentBoundEvent_0_CommonButtonBaseClicked__DelegateSignature'
local SWITCH=OPT..'WBP_OptionSettings_ListContentSwitch.WBP_OptionSettings_ListContentSwitch_C:ExecuteUbergraph_WBP_OptionSettings_ListContentSwitch'
local LR=OPT..'WBP_OptionSettings_ListContentLR.WBP_OptionSettings_ListContentLR_C:ExecuteUbergraph_WBP_OptionSettings_ListContentLR'
local SETUP,APPLY,DEFAULT=TAB..':SetupTabs',PAGE..':ApplySettings',PAGE..':SetDefault'
local dir=os.tmpname();os.remove(dir);assert(os.execute('mkdir -p "'..dir..'/Scripts"'))
local function put(text) local f=assert(io.open(dir..'/config.lua','w'));f:write(text);f:close() end
local function get() local f=io.open(dir..'/config.lua');local t=f:read('a');f:close();return t end
local SHIPPED=assert(io.open(root..'config.lua')):read('a')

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
    return t end
-- a game array as UE4SS shows it: 1-based, # is its length, one more at the end grows it (E.fixed: it refuses)
local function array(items)
    local data={};for i,v in ipairs(items or {}) do data[i]=v end
    return setmetatable({},{__len=function() return #data end,__index=function(_,i) return data[i] end,
        __newindex=function(_,i,v) if E.fixed or i~=#data+1 then error('array index out of range') end data[i]=v end,
        __pairs=function() return next,data,nil end})
end
local function slot(kind) local s=obj({kind=kind,Padding={Left=0,Top=0,Right=0,Bottom=0},Size={Value=1,SizeRule=0},HorizontalAlignment=0,VerticalAlignment=0})
    function s:SetAnchors(v) self.anchors=v end;function s:GetAnchors() return self.anchors end
    function s:SetOffsets(v) self.offsets=v end;function s:GetOffsets() return self.offsets end
    function s:SetAlignment(v) self.alignment=v end;function s:GetAlignment() return self.alignment end
    function s:SetAutoSize(v) self.auto=v end;function s:GetAutoSize() return self.auto end
    function s:SetZOrder(v) self.z=v end;function s:GetZOrder() return self.z end
    function s:SetPadding(v) self.Padding=v end;function s:SetSize(v) self.Size=v end
    function s:SetHorizontalAlignment(v) self.HorizontalAlignment=v end;function s:SetVerticalAlignment(v) self.VerticalAlignment=v end
    return s end
local function panel(name) local p=obj({name=name,children={}})
    local function add(w,kind) p.children[#p.children+1]=w;w.parent=p;w.Slot=slot(kind);return w.Slot end
    function p:AddChildToCanvas(w) return add(w,'canvas') end
    function p:AddChildToVerticalBox(w) return add(w,'vertical') end
    function p:AddChildToHorizontalBox(w) return add(w,'horizontal') end
    function p:GetChildrenCount() return #self.children end
    function p:GetChildAt(i) return self.children[i+1] end
    function p:RemoveChildAt(i) local w=table.remove(self.children,i+1);if w then w.parent=nil end return w~=nil end
    return p end
local function text(name) local t=obj({name=name,Font={Size=18},ColorAndOpacity={R=1}})
    function t:SetText(v) self.text=v end;function t:SetFont(f) self.font=f.Size end
    function t:SetColorAndOpacity(c) self.color=c end
    return t end
local function row(name)
    local r=obj({name=name});r.BP_PalTextBlock_Name=text('BP_PalTextBlock_Name');r.Button=obj({name='Button'})
    r.WBP_OptionSettings_ListContentSwitch=obj({name='Switch'});r.WBP_OptionSettings_ListContentLR=obj({name='LR',Current=0})
    function r:SetInteractable(v) self.interactable=v end
    function r:SetSwitcher(on) self.WBP_OptionSettings_ListContentSwitch.CurrentIsOn=on end
    function r:SetSelecter_String(list,i) self.selections=list;self.WBP_OptionSettings_ListContentLR.Current=i end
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
    b1.Slot.Padding={Left=0,Top=0,Right=1,Bottom=0};b2.Slot.Padding={Left=0,Top=0,Right=0,Bottom=0};right.Slot.Padding={Left=20,Top=0,Right=0,Bottom=0}
    tab.Tabs=array({b0,b1,b2});tab.ActiveTabs=array({})
    function tab:SetupTabs(names) -- WBP_OptionSettings_Tab's own SetupTabs, then our hook
        local active={}
        for i=1,#self.Tabs do self.Tabs[i]:SetTabActive(false);self.Tabs[i]:SetVisibility(1) end
        for i,nm in ipairs(names) do if i<=#self.Tabs then local b=self.Tabs[i];b:SetName(nm,i-1);b:SetVisibility(4);active[#active+1]=b end end
        self.ActiveTabs=array(active);self.ActiveTabs[1]:SetTabActive(true);self.Current=0
        if E.hooks[SETUP] then E.hooks[SETUP]({get=function() return self end}) end
    end
    function tab:SwitchTabTo(i) if i~=self.Current then self.ActiveTabs[self.Current+1]:SetTabActive(false);self.Current=i;self.ActiveTabs[i+1]:SetTabActive(true) end end
    function tab:SwitchTab(nx) local c=self.Current
        if nx and c<#self.ActiveTabs-1 then self:SwitchTabTo(c+1) elseif not nx and c>0 then self:SwitchTabTo(c-1) end end
    -- the Game Settings page: three panels, the first rows, SwitchPanel
    local page=obj({name='WBP_Control_Settings_C_1',flags=opts.flags,SomethingChanged=false,Current=0,visibility=1})
    page.WidgetTree=obj({name='WidgetTree',outer=page})
    local base=panel('CanvasPanel_175')
    local common,km,gp=panel('VerticalBox_Common'),panel('VerticalBox_KM'),panel('VerticalBox_GP')
    for _,b in ipairs({common,km,gp}) do base:AddChildToCanvas(b);b.Slot.anchors={Minimum={X=0,Y=0},Maximum={X=1,Y=1}};b.Slot.offsets={Left=0,Top=0,Right=0,Bottom=0};b.Slot.alignment={X=0,Y=0};b.Slot.auto=false;b.Slot.z=0 end
    page.base=base;page.VerticalBox_Common=common
    if not opts.noHeader then
        local h=text('BP_PalTextBlock_C_1');h.class=E.textClass;common:AddChildToVerticalBox(h);h.Slot.Padding={Left=0,Top=6,Right=0,Bottom=6};page.header=h
    end
    local sample=row('WBP_OptionSettings_Common_HideCraftExpLog');common:AddChildToVerticalBox(sample);sample.Slot.Padding={Left=0,Top=0,Right=0,Bottom=4}
    local boxes=opts.xbox and {common,gp} or {common,km,gp}
    page.VerticalBoxs=array(opts.notReady and {} or boxes)
    local firsts={};for _,b in ipairs(boxes) do firsts[#firsts+1]=obj({name='first'}) end
    page.FirstRows=array(opts.notReady and {} or firsts);page.firsts=firsts;page.boxes=boxes
    function page:SwitchPanel(i) self.Current=i;for k=1,#self.VerticalBoxs do self.VerticalBoxs[k]:SetVisibility(1) end;self.VerticalBoxs[i+1]:SetVisibility(4) end
    function page:SwitchTab(nx) local c=self.Current
        if nx and c<#self.VerticalBoxs-1 then self:SwitchPanel(c+1) elseif not nx and c>0 then self:SwitchPanel(c-1) end end
    window.GameSettings=page
    function window:SwitchTabTo(i) self.tab:SwitchTabTo(i);if self.GameSettings:IsVisible() then self.GameSettings:SwitchPanel(i) end end
    -- the menus: Game Settings shows the page then sets up the tabs; Controls hides it then sets them up
    function window:openGame() page:SetVisibility(4);tab:SetupTabs(opts.xbox and {'Common','Controller Pad'} or {'Common','Keyboard','Controller Pad'});page:SwitchPanel(0) end
    function window:openControls() page:SetVisibility(1);tab:SetupTabs({'Common','Keyboard','Controller Pad'}) end
    function window:key(nx) tab:SwitchTab(nx);page:SwitchTab(nx) end -- Q and E
    return window,tab,page
end

local function load(opts)
    opts=opts or {};n=0
    E={jobs={},logs={},hooks={},created=0}
    E.buttonClass=obj({name='WBP_OptionSettings_TabButton_C'});E.textClass=obj({name='BP_PalTextBlock_C'});E.rowClass=obj({name='ListContent_C'});E.vertical=obj({name='VerticalBox'})
    FName=function(s) return s end;FText=function(s) return s end
    print=function(s) E.logs[#E.logs+1]=tostring(s):gsub('\n$','') end
    local widgets,utility=obj({}),obj({})
    function utility:GetLocalPlayerController(c) assert(c.alive);return E.pc end
    function widgets:Create(owner,class,pc)
        assert(owner.alive and pc==E.pc,'made for the local player')
        E.created=E.created+1
        if class==E.rowClass then return row('row') end
        assert(class==E.buttonClass,'unexpected class');return button('ours')
    end
    E.pc=obj({})
    StaticFindObject=function(p)
        if p=='/Script/UMG.Default__WidgetBlueprintLibrary' then return widgets end
        if p=='/Script/Pal.Default__PalUtility' then return utility end
        if p=='/Script/UMG.VerticalBox' then return E.vertical end
        if p==SETUP or p==CLICK or p==APPLY or p==DEFAULT or p==SWITCH or p==LR then return obj({}) end
        error('unexpected find '..p)
    end
    LoadAsset=function(p)
        if p==ROW then return E.rowClass end
        if p=='/Game/Pal/Blueprint/UI/PalTextBlock/BP_PalTextBlock.BP_PalTextBlock_C' then E.textLoads=(E.textLoads or 0)+1;return E.textClass end
        error('unexpected load '..p)
    end
    StaticConstructObject=function(class,outer,name)
        assert(outer.alive)
        if class==E.vertical then return panel(name) end
        assert(class==E.textClass,'a text of the game\'s own class');return text(name)
    end
    RegisterHook=function(p,fn) assert(not E.hooks[p],'one hook each: '..p);E.hooks[p]=fn end
    NotifyOnNewObject=function(p,fn) assert(p==PAGE);E.notify=fn end
    RegisterLoadMapPreHook=function(fn) E.mapHook=fn end
    E.shared={collectionCount=opts.mode or 'all'};E.turnedOn={}
    package.loaded.config_file=nil
    package.preload.config_file=function() return assert(_G.load(CONFIG,'@'..dir..'/Scripts/config_file.lua'))() end
    local later=function(ms,fn) E.jobs[#E.jobs+1]={ms=ms,fn=fn} end
    assert(_G.load(SRC,'@'..dir..'/Scripts/settings_tab.lua'))()(later,E.shared,function(m) E.turnedOn[#E.turnedOn+1]=m end)
    return E
end
local function run(ms) local jobs=E.jobs;E.jobs={} for _,j in ipairs(jobs) do if j.ms==ms then j.fn() else E.jobs[#E.jobs+1]=j end end end
local function logged(t) local c=0 for _,l in ipairs(E.logs) do if l:find(t,1,true) then c=c+1 end end return c end
local function ours(page) for _,c in ipairs(page.base.children) do if c.name=='VerticalBox_Palished' then return c end end end
local function rowsOf(box) local r={} for _,c in ipairs(box.children) do if c.name=='row' then r[#r+1]=c end end return r end
local function names(bar) local t={} for _,c in ipairs(bar.children) do t[#t+1]=c.name end return table.concat(t,',') end
local KEYS={'repairKeys','durabilityBar','unarmedTile','equipmentLayout','craftRing','craftTime','compassSupplyDrops','compassBosses','bedCount','collectionCount'}

-- 1. The page made: our panel, collapsed, like the Common one, with its title, note and ten rows filled from config.lua;
--    at the end of the page's panels and first rows
do
    put((SHIPPED:gsub('craftRing = true,','craftRing = false,'):gsub('collectionCount = "all",','collectionCount = "compact",')))
    load();assert(logged('[Palished] Loaded: a Palished tab in Settings, Game Settings')==1,'load line')
    local window,tab,page=settings();E.notify(page);run(100)
    local box=ours(page);assert(box and box.visibility==1,'our panel, collapsed')
    assert(box.Slot.anchors.Maximum.X==1 and box.Slot.offsets.Right==0 and box.Slot.auto==false,'placed like the Common panel')
    assert(box.children[1].text=='Palished' and box.children[1].font==18 and box.children[1].Slot.Padding.Top==6,'title in the Common title\'s style')
    assert(box.children[2].text:find('next time Palworld starts',1,true) and box.children[2].font==14,'the note')
    local rows=rowsOf(box);assert(#rows==10,'ten rows')
    for i,r in ipairs(rows) do assert(r.interactable and r.Slot.Padding.Bottom==4 and r.BP_PalTextBlock_Name.text~=nil,'row '..i..' like the game\'s') end
    assert(rows[1].BP_PalTextBlock_Name.text:find('Repair keys',1,true),'labels in order')
    assert(rows[5].WBP_OptionSettings_ListContentSwitch.CurrentIsOn==false and rows[6].WBP_OptionSettings_ListContentSwitch.CurrentIsOn==true,'switches from config.lua')
    assert(rows[10].selections[2]=='Compact' and rows[10].WBP_OptionSettings_ListContentLR.Current==1,'the effigy display: Compact')
    assert(#page.VerticalBoxs==4 and page.VerticalBoxs[4]==box,'our panel last in the page\'s panels')
    assert(#page.FirstRows==4 and page.FirstRows[4]==rows[1].Button,'our first row last in the first rows')
    -- 300 ms later the values again, unless something changed
    rows[5]:SetSwitcher(true);run(300);assert(rows[5].WBP_OptionSettings_ListContentSwitch.CurrentIsOn==false,'settled from config.lua')
    E.window,E.tab,E.page,E.rows,E.box=window,tab,page,rows,box
end

-- 2. Game Settings: our button after the game's three, before the E key icon; Controls: hidden; back: reused
do
    local window,tab,page,box=E.window,E.tab,E.page,E.box
    window:openGame()
    assert(names(tab.bar)=='WBP_PalKeyGuideIcon_Left,WBP_OptionSettings_TabButton,WBP_OptionSettings_TabButton_1,WBP_OptionSettings_TabButton_2,ours,WBP_PalKeyGuideIcon_Right','order')
    local b=tab.bar.children[5]
    assert(b.label=='Palished' and b.Index==3 and b.visibility==4 and b.active==false,'named, index 3, shown, inactive')
    assert(b.Slot.Padding.Right==0 and tab.bar.children[6].Slot.Padding.Left==20,'slots kept')
    assert(#tab.ActiveTabs==4 and tab.ActiveTabs[4]==b,'last of the active tabs')
    assert(box.visibility==1 and page.boxes[1].visibility==4,'Common shown')
    window:openControls();assert(b.visibility==1 and #tab.ActiveTabs==3,'Controls: our tab hidden, not in the list')
    local made=E.created;window:openGame();assert(E.created==made and tab.bar.children[5]==b and #tab.ActiveTabs==4,'back in Game Settings: the same button')
end

-- 3. A click on our tab: the window switches to it as for its own; Q/E move through and stop at the ends
do
    local window,tab,page,box=E.window,E.tab,E.page,E.box
    local b=tab.bar.children[5]
    E.hooks[CLICK]({get=function() return b end})
    assert(tab.Current==3 and b.active==true and tab.ActiveTabs[1].active==false,'our tab active')
    assert(page.Current==3 and box.visibility==4 and page.boxes[1].visibility==1 and page.boxes[3].visibility==1,'our panel shown')
    window:key(true);assert(page.Current==3 and box.visibility==4,'E at the end: stays')
    window:key(false);assert(tab.Current==2 and page.Current==2 and box.visibility==1 and page.boxes[3].visibility==4,'Q: Controller Pad')
    window:key(true);assert(box.visibility==4 and b.active,'E: back to ours')
    -- a click on a game tab is not ours
    local before=tab.Current;E.hooks[CLICK]({get=function() return tab.ActiveTabs[1] end});assert(tab.Current==before,'game tabs left to the game')
end

-- 4. A change on one of our rows marks the page changed; Restore to Default on our panel: on and All; Apply writes
do
    local window,tab,page,rows,box=E.window,E.tab,E.page,E.rows,E.box
    rows[2]:SetSwitcher(false);E.hooks[SWITCH]({get=function() return rows[2].WBP_OptionSettings_ListContentSwitch end})
    assert(page.SomethingChanged==true,'changed')
    page.SomethingChanged=false;E.hooks[SWITCH]({get=function() return obj({}) end});assert(page.SomethingChanged==false,'a game row is the game\'s')
    -- Restore to Default while our panel shows
    E.hooks[DEFAULT]({get=function() return page end})
    for i=1,9 do assert(rows[i].WBP_OptionSettings_ListContentSwitch.CurrentIsOn==true,'default on '..i) end
    assert(rows[10].WBP_OptionSettings_ListContentLR.Current==0,'default All')
    -- the player's choices, then the game applies
    rows[6]:SetSwitcher(false);rows[10]:SetSelecter_String(rows[10].selections,2)
    E.hooks[APPLY]({get=function() return page end})
    local t=get();assert(t:find('    craftTime = false,',1,true) and t:find('    craftRing = true,',1,true) and t:find('collectionCount = "off",',1,true),'written')
    assert(t:find('settingsTab = true,',1,true) and t:find('-- the Palished tab',1,true),'other lines kept')
    assert(E.shared.collectionCount=='off' and E.turnedOn[1]=='off','the effigy display follows at once')
    assert(logged('Palished tab: config.lua saved; off: craftTime, collectionCount; effigies off')==1,'saved line')
    -- applying again without a change writes nothing
    put(t..'-- marker\n');E.hooks[APPLY]({get=function() return page end});assert(get():find('-- marker',1,true) and logged('config.lua saved')==1,'no change: no write')
    -- Restore to Default on a game panel leaves ours alone
    window:key(false);rows[1]:SetSwitcher(false);E.hooks[DEFAULT]({get=function() return page end})
    assert(rows[1].WBP_OptionSettings_ListContentSwitch.CurrentIsOn==false,'not our panel: untouched')
end

-- 5. Another console's page (two panels, two tabs): our tab is the third, at the same index
do
    put(SHIPPED);load()
    local window,tab,page=settings({xbox=true});E.notify(page);run(100);window:openGame()
    assert(names(tab.bar)=='WBP_PalKeyGuideIcon_Left,WBP_OptionSettings_TabButton,WBP_OptionSettings_TabButton_1,ours,WBP_OptionSettings_TabButton_2,WBP_PalKeyGuideIcon_Right','after the last tab shown')
    local b=tab.bar.children[4];assert(b.Index==2 and #tab.ActiveTabs==3 and #page.VerticalBoxs==3,'index 2')
end

-- 6. The page not ready at 100 ms: tried again at 600; never ready: said once. No title of its own: the game's text class
do
    load();local window,tab,page=settings({notReady=true});E.notify(page);run(100)
    assert(not ours(page),'not yet')
    page.VerticalBoxs=array(page.boxes);page.FirstRows=array(page.firsts);run(500);assert(ours(page),'made on the second try')
    load();window,tab,page=settings({notReady=true});E.notify(page);run(100);run(500)
    assert(not ours(page) and logged('Palished tab: the Game Settings page was not ready')==1,'said once')
    load();window,tab,page=settings({noHeader=true});E.notify(page);run(100)
    assert(ours(page) and E.textLoads==1,'the text class loaded')
    load();window,tab,page=settings({flags=0x10});E.notify(page);run(100);assert(not ours(page),'class default left alone')
end

-- 7. Lists that disagree: no button, said once; the game refusing to grow its list: one error, the menu left as it is
do
    load();local window,tab,page=settings();E.notify(page);run(100)
    page.VerticalBoxs=array({page.boxes[1],page.boxes[2]}) -- as if the game had fewer panels than our index says
    tab.Tabs=array({tab.Tabs[1],tab.Tabs[2]})
    window:openGame();assert(#tab.ActiveTabs==2 and names(tab.bar):find('ours')==nil,'no button')
    assert(logged('Palished tab: the game has 2 tabs and 3 panels here; tab not shown')==1,'said')
    load();E.fixed=true;window,tab,page=settings();E.notify(page);run(100)
    assert(logged('ERROR Palished tab, off until the game restarts: ')==1 and logged('could not add to the game\'s list')==1,'one error')
    E.fixed=false;window:openGame();assert(#tab.ActiveTabs==3 and names(tab.bar):find('ours')==nil,'the game\'s three tabs only')
    assert(#page.VerticalBoxs==3,'the game\'s panels untouched')
end

-- 8. A map loads: pages and buttons of the world left are forgotten; the new world's page gets its own
do
    put(SHIPPED);load();local window,tab,page=settings();E.notify(page);run(100);window:openGame()
    E.mapHook();page.alive=false
    local w2,t2,p2=settings();E.notify(p2);run(100);w2:openGame()
    assert(ours(p2) and t2.bar.children[5].name=='ours' and #t2.ActiveTabs==4,'the new world\'s tab')
end

os.execute('rm -rf "'..dir..'"')
io.stdout:write('PASS: Palished tab: panel like Common at the end of the page\'s panels and first rows, rows from config.lua and settled;'
    ..' button after the game\'s tabs in Game Settings only, reused; click, Q and E through the game\'s own switching;'
    ..' a change marks the page; Restore to Default on our panel only; Apply writes config.lua (only on a change) and the'
    ..' effigy display follows at once; other consoles; page not ready; lists that disagree; a list that will not grow; map load.\n')
