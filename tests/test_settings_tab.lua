-- Behavioral harness: Palished's section of the shared Mod Settings tab in Settings, Game Settings, driven through the real
-- settings_tab.lua, mods_tab.lua and config_file.lua on a fake engine that does what the game's Blueprints do (read in the game's files, 2026-12-03):
-- SetupTabs rebuilds the tab bar's ActiveTabs for a menu; the Settings window's SwitchTabTo(i) moves the tab bar and the
-- Game Settings page (SwitchPanel: VerticalBoxs[i] shown, the others collapsed); Q/E move both by one, never past the
-- ends. The shared panel and button go at the end of the page's and the tab bar's lists, at the same index, and the game's
-- own switching shows and hides them. How several mods share them is tests/test_mods_tab.lua's. Values come from config.lua and go back to it when the game applies.
local root=arg[1] or './'
package.path=root..'Scripts/?.lua;'..package.path -- palished.lua, which config_file.lua and settings_tab.lua share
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
assert(os.execute('mkdir -p "'..dir..'/Pictures"'))
for _,name in ipairs({'settings-hud','settings-compass','settings-effigies-all','settings-effigies-compact','settings-effigies-off'}) do
    local f=assert(io.open(dir..'/Pictures/'..name..'.png','w'));f:write('png');f:close()
end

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
    return t end
-- a game array as UE4SS shows it: 1-based, # is its length, one more at the end grows it (E.fixed: it refuses)
local function array(items)
    local data={};for i,v in ipairs(items or {}) do data[i]=v end
    return setmetatable({},{__len=function() return #data end,__index=function(_,i) return data[i] end,
        __newindex=function(_,i,v) if E.fixed or i<1 or i>#data+1 then error('array index out of range') end data[i]=v end,
        __pairs=function() return next,data,nil end})
end
local function slot(kind) local s=obj({kind=kind,Padding={Left=0,Top=0,Right=0,Bottom=0},Size={Value=1,SizeRule=0},HorizontalAlignment=0,VerticalAlignment=0})
    -- FAnchorData as the engine's SetLayout/GetLayout carry it: offsets, anchors and alignment together
    function s:SetLayout(v) assert(v.Offsets and v.Anchors and v.Alignment,'a whole layout');self.offsets=v.Offsets;self.anchors=v.Anchors;self.alignment=v.Alignment end
    function s:GetLayout() return {Offsets=self.offsets,Anchors=self.anchors,Alignment=self.alignment} end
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
    function i:SetBrushFromTexture(t,match) assert(match==true,'pictures at their own size');assert(t.alive,'a live texture');self.texture=t end
    function i:SetColorAndOpacity(c) self.color=c end
    return i end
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
    b0.Slot.Padding={Left=0,Top=0,Right=1,Bottom=0};b1.Slot.Padding={Left=0,Top=0,Right=1,Bottom=0};b2.Slot.Padding={Left=0,Top=0,Right=0,Bottom=0};right.Slot.Padding={Left=20,Top=0,Right=0,Bottom=0}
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
    if not opts.noTips then -- the yellow tips box: background, text, icon
        local tips=panel('Overlay_Language_Tips');common:AddChildToVerticalBox(tips);tips.Slot.Padding={Left=30,Top=4,Right=30,Bottom=12}
        local bg,tx,ic=image('Image_52'),text('Text_Language_tips'),image('Image_105')
        tx.class=E.textClass;tx.Font={Size=E.tipsSize or 14};tx.ColorAndOpacity={yellow=true}
        for _,w in ipairs({bg,tx,ic}) do tips:AddChildToOverlay(w) end
        tx.Slot.Padding={Left=40,Top=0,Right=12,Bottom=0};ic.Slot.Padding={Left=6,Top=0,Right=0,Bottom=0};ic.Slot.HorizontalAlignment=1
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
    E={jobs={},logs={},hooks={},created=0,imports={},minFont=opts.minFont,tipsSize=opts.tipsSize}
    E.buttonClass=obj({name='WBP_OptionSettings_TabButton_C'});E.textClass=obj({name='BP_PalTextBlock_C'});E.rowClass=obj({name='ListContent_C'});E.vertical=obj({name='VerticalBox'});E.imageClass=obj({name='Image'});E.overlayClass=obj({name='Overlay'});E.horizontalClass=obj({name='HorizontalBox'})
    FName=function(s) return s end;FText=function(s) return s end
    print=function(s) E.logs[#E.logs+1]=tostring(s):gsub('\n$','') end
    local widgets,utility=obj({}),obj({})
    function utility:GetLocalPlayerController(c) assert(c.alive);return E.pc end
    function utility:GetOptionSubsystem(c) assert(c.alive);return {GetUISettings=function() return {MinFontSize=E.minFont or 0} end} end
    local rendering=obj({})
    function rendering:ImportFileAsTexture2D(c,file) assert(c.alive);E.imports[#E.imports+1]=file;if opts.refuse then return nil end return obj({name=file:match('([%w%-]+)%.png$')}) end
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
        if p=='/Script/UMG.Image' then return E.imageClass end
        if p=='/Script/UMG.Overlay' then return E.overlayClass end
        if p=='/Script/UMG.HorizontalBox' then return E.horizontalClass end
        if p=='/Script/Engine.Default__KismetRenderingLibrary' then return rendering end
        if p==SETUP or p==CLICK or p==APPLY or p==DEFAULT or p==SWITCH or p==LR then error('the hook path is not looked up by the script: RegisterHook does it (17 ms): '..p,2) end
        error('unexpected find '..p)
    end
    LoadAsset=function(p)
        if p==ROW then return E.rowClass end
        if p=='/Game/Pal/Blueprint/UI/PalTextBlock/BP_PalTextBlock.BP_PalTextBlock_C' then E.textLoads=(E.textLoads or 0)+1;return E.textClass end
        error('unexpected load '..p)
    end
    StaticConstructObject=function(class,outer,name)
        assert(outer.alive)
        if class==E.vertical or class==E.overlayClass or class==E.horizontalClass then return panel(name) end
        if class==E.imageClass then return image(name) end
        assert(class==E.textClass,'a text of the game\'s own class');return text(name)
    end
    E.registers={}
    RegisterHook=function(p,fn)
        E.registers[p]=(E.registers[p] or 0)+1
        -- the loader refuses a function whose package is not loaded (no UFunction with the specified name)
        if E.unloaded then error('no UFunction '..p) end
        assert(not E.hooks[p],'one hook each: '..p);E.hooks[p]=fn
    end
    NotifyOnNewObject=function(p,fn) assert(p==PAGE);E.notify=fn end
    RegisterLoadMapPreHook=function(fn) E.mapHook=fn end
    E.shared={collectionCount=opts.mode or 'all'};E.turnedOn={}
    package.loaded.config_file=nil;package.loaded.mods_tab=nil -- each load of the mod is a fresh Lua state
    package.preload.config_file=function() return assert(_G.load(CONFIG,'@'..dir..'/Scripts/config_file.lua'))() end
    local later=function(ms,fn) E.jobs[#E.jobs+1]={ms=ms,fn=fn} end
    assert(_G.load(SRC,'@'..dir..'/Scripts/settings_tab.lua'))()(later,E.shared,function(m) E.turnedOn[#E.turnedOn+1]=m end)
    return E
end
local function run(ms) local jobs=E.jobs;E.jobs={} for _,j in ipairs(jobs) do if j.ms==ms then j.fn() else E.jobs[#E.jobs+1]=j end end end
local function logged(t) local c=0 for _,l in ipairs(E.logs) do if l:find(t,1,true) then c=c+1 end end return c end
local function panelOf(page) for _,c in ipairs(page.base.children) do if c.name=='VerticalBox_ModSettings' then return c end end end
local function ours(page) local p=panelOf(page);if not p then return end for _,c in ipairs(p.children) do if c.name=='ModSettings_Palished' then return c end end end
local function walk(box,fn) for _,c in ipairs(box.children or {}) do fn(c);if c.children then walk(c,fn) end end end
local function rowsOf(box) local r={};walk(box,function(c) if c.name=='row' then r[#r+1]=c end end);return r end
local function byLabel(box,start) for _,r in ipairs(rowsOf(box)) do if r.BP_PalTextBlock_Name.text:sub(1,#start)==start then return r end end end
local function named(box,name) local f;walk(box,function(c) if c.name==name and not f then f=c end end);return f end
local function titles(box) local t={} for _,c in ipairs(box.children) do if c.name and c.name:find('^PalishedSection') then t[#t+1]=c.text end end return table.concat(t,',') end
local function names(bar) local t={} for _,c in ipairs(bar.children) do t[#t+1]=c.name end return table.concat(t,',') end
local KEYS={'repairKeys','holdRepair','durabilityBar','unarmedTile','equipmentLayout','ammoSlot','hardwoodForWood','craftRing','craftTime','compassSupplyDrops','compassBosses','bedCount','collectionCount'}

-- 1. The page made: the shared panel, collapsed, like the Common one, with our section: its note and thirteen rows filled from
--    config.lua; the panel at the end of the page's panels and first rows
do
    put((SHIPPED:gsub('craftRing = true,','craftRing = false,'):gsub('collectionCount = "all",','collectionCount = "compact",')))
    load();assert(logged('[Palished] Loaded: a Palished section in the Mod Settings tab of Settings, Game Settings')==1,'load line')
    local window,tab,page=settings();E.notify(page);run(100)
    local box,panel=ours(page),panelOf(page);assert(box and panel.visibility==1 and box.parent==panel,'our section in the shared panel, collapsed')
    assert(panel.Slot.anchors.Maximum.X==1 and panel.Slot.offsets.Right==0 and panel.Slot.auto==false,'placed like the Common panel')
    -- the note in a copy of the yellow tips box: background, text, icon, with their slots
    local tips=box.children[1];assert(tips.name=='ModSettings_Palished_Tips' and tips.Slot.Padding.Left==30 and #tips.children==3,'the tips box')
    assert(tips.children[1].brush.id=='Image_52' and tips.children[3].brush.id=='Image_105' and tips.children[3].Slot.HorizontalAlignment==1,'its background and icon')
    local note=tips.children[2];assert(note.text=='Palished 1.4.0-beta: changes apply the next time Palworld starts; the effigy display changes at once.' and note.font==14 and note.color.yellow and note.Slot.Padding.Left==40,'its text')
    assert(titles(box)=='Repair bench,HUD,Workbenches,Inventory,Compass and map,Base,Building','sections in order')
    local hud=named(box,'PalishedSection2');assert(hud.font==18 and hud.Slot.Padding.Top==6,'titles in the Common titles\' style')
    local pic=named(box,'PalishedPicture2');assert(pic.texture.name=='settings-hud','HUD picture')
    local side=named(box,'PalishedSide2');assert(pic.parent==side and side.children[1].name=='PalishedRows2' and side.children[2]==pic,'HUD: rows on the left, picture on the right')
    assert(side.children[1].Slot.Size.SizeRule==1 and pic.Slot.VerticalAlignment==1 and pic.Slot.Padding.Left==16,'rows fill, picture at the top')
    assert(byLabel(box,'Durability').parent==side.children[1] and byLabel(box,'Fist').parent==side.children[1],'HUD rows beside the picture')
    assert(named(box,'PalishedPicture4').parent==named(box,'PalishedSide4') and byLabel(box,'Effigies').parent.name=='PalishedRows4','Inventory: picture on the right')
    assert(named(box,'PalishedPicture5').parent==box and named(box,'PalishedPicture5').Slot.HorizontalAlignment==2,'compass: above its rows, centred')
    assert(named(box,'PalishedPicture5').texture.name=='settings-compass','compass picture')
    assert(not named(box,'PalishedPicture1') and not named(box,'PalishedPicture3') and not named(box,'PalishedPicture6') and not named(box,'PalishedPicture7'),'no picture where the words are enough')
    local rows=rowsOf(box);assert(#rows==13,'thirteen rows')
    local hw=byLabel(box,'Hardwood stands in');assert(hw and hw.parent==box and hw.WBP_OptionSettings_ListContentSwitch.CurrentIsOn==true,'the hardwood row: ON/OFF, in the Building section')
    for i,r in ipairs(rows) do assert(r.interactable and r.Slot.Padding.Bottom==4 and r.BP_PalTextBlock_Name.text~=nil,'row '..i..' like the game\'s') end
    assert(rows[1].BP_PalTextBlock_Name.text:find('Repair keys',1,true),'repair keys first')
    local holdRow=byLabel(box,'Hold the repair key');assert(holdRow and holdRow.WBP_OptionSettings_ListContentSwitch.CurrentIsOn==true,'the hold repair row: ON/OFF')
    local ammoRow=byLabel(box,'Ammo slot');assert(ammoRow and ammoRow.parent.name=='PalishedRows4' and ammoRow.WBP_OptionSettings_ListContentSwitch.CurrentIsOn==true,'the ammo slot row: ON/OFF, in the Inventory section')
    local ring,time,eff=byLabel(box,'Smooth craft ring'),byLabel(box,'Time left'),byLabel(box,'Effigies')
    assert(ring.WBP_OptionSettings_ListContentSwitch.CurrentIsOn==false and time.WBP_OptionSettings_ListContentSwitch.CurrentIsOn==true,'switches from config.lua')
    assert(eff.selections[2]=='Compact' and eff.WBP_OptionSettings_ListContentLR.Current==1,'the effigy display: Compact')
    local ep=named(box,'PalishedPicture4');assert(ep.texture.name=='settings-effigies-compact' and ep.visibility==4,'its picture: Compact')
    assert(#page.VerticalBoxs==4 and page.VerticalBoxs[4]==panel,'the shared panel last in the page\'s panels')
    assert(#page.FirstRows==4 and page.FirstRows[4]==rows[1].Button,'our first row last in the first rows')
    -- 300 ms later the values again, unless something changed
    ring:SetSwitcher(true);run(300);assert(ring.WBP_OptionSettings_ListContentSwitch.CurrentIsOn==false,'settled from config.lua')
    E.window,E.tab,E.page,E.rows,E.box=window,tab,page,rows,panel
end

-- 2. Game Settings: the shared button after the game's three, before the E key icon; Controls: hidden; back: reused
do
    local window,tab,page,box=E.window,E.tab,E.page,E.box
    window:openGame()
    assert(names(tab.bar)=='WBP_PalKeyGuideIcon_Left,WBP_OptionSettings_TabButton,WBP_OptionSettings_TabButton_1,WBP_OptionSettings_TabButton_2,ours,WBP_PalKeyGuideIcon_Right','order')
    local b=tab.bar.children[5]
    assert(b.label=='Mod Settings' and b.Index==3 and b.visibility==4 and b.active==false,'named, index 3, shown, inactive')
    assert(b.Slot.Padding.Right==0 and tab.bar.children[6].Slot.Padding.Left==20,'slots kept')
    assert(tab.bar.children[4].Slot.Padding.Right==1,'Controller Pad gets the gap the other tabs keep')
    assert(#tab.ActiveTabs==4 and tab.ActiveTabs[4]==b,'last of the active tabs')
    assert(box.visibility==1 and page.boxes[1].visibility==4,'Common shown')
    window:openControls();assert(b.visibility==1 and #tab.ActiveTabs==3,'Controls: the tab hidden, not in the list')
    assert(tab.bar.children[4].Slot.Padding.Right==0,'Controller Pad as the game has it')
    local made=E.created;window:openGame();assert(E.created==made and tab.bar.children[5]==b and #tab.ActiveTabs==4,'back in Game Settings: the same button')
    assert(tab.bar.children[4].Slot.Padding.Right==1,'the gap again')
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
    local dur,time,eff,rep=byLabel(box,'Durability'),byLabel(box,'Time left'),byLabel(box,'Effigies'),byLabel(box,'Repair keys')
    dur:SetSwitcher(false);E.hooks[SWITCH]({get=function() return dur.WBP_OptionSettings_ListContentSwitch end})
    assert(page.SomethingChanged==true,'changed')
    page.SomethingChanged=false;E.hooks[SWITCH]({get=function() return obj({}) end});assert(page.SomethingChanged==false,'a game row is the game\'s')
    -- Restore to Default while our panel shows
    E.hooks[DEFAULT]({get=function() return page end})
    for _,r in ipairs(rows) do if r~=eff then assert(r.WBP_OptionSettings_ListContentSwitch.CurrentIsOn==true,'default on') end end
    assert(eff.WBP_OptionSettings_ListContentLR.Current==0 and named(box,'PalishedPicture4').texture.name=='settings-effigies-all','default All, its picture')
    -- the player's choices, then the game applies; the effigy picture follows its row
    time:SetSwitcher(false);eff:SetSelecter_String(eff.selections,2)
    E.hooks[LR]({get=function() return eff.WBP_OptionSettings_ListContentLR end});assert(named(box,'PalishedPicture4').texture.name=='settings-effigies-off','picture: Off')
    E.hooks[APPLY]({get=function() return page end})
    local t=get();assert(t:find('    craftTime = false,',1,true) and t:find('    craftRing = true,',1,true) and t:find('collectionCount = "off",',1,true),'written')
    assert(t:find('settingsTab = true,',1,true) and t:find("-- Palished's section of the Mod Settings tab",1,true),'other lines kept')
    assert(E.shared.collectionCount=='off' and E.turnedOn[1]=='off','the effigy display follows at once')
    assert(logged('Palished section: config.lua saved; off: craftTime, collectionCount; effigies off')==1,'saved line')
    -- applying again without a change writes nothing
    put(t..'-- marker\n');E.hooks[APPLY]({get=function() return page end});assert(get():find('-- marker',1,true) and logged('config.lua saved')==1,'no change: no write')
    -- Restore to Default on a game panel leaves ours alone
    window:key(false);rep:SetSwitcher(false);E.hooks[DEFAULT]({get=function() return page end})
    assert(rep.WBP_OptionSettings_ListContentSwitch.CurrentIsOn==false,'not our panel: untouched')
    -- the engine let the effigy textures go: the next choice imports its picture again
    local imported=#E.imports;local ep=named(box,'PalishedPicture4');ep.texture.alive=false
    eff:SetSelecter_String(eff.selections,0);E.hooks[LR]({get=function() return eff.WBP_OptionSettings_ListContentLR end})
    assert(ep.texture.name=='settings-effigies-all' and ep.texture.alive and #E.imports>=imported,'live texture')
end

-- 5. Another console's page (two panels, two tabs): the shared tab is the third, at the same index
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
    assert(not ours(page) and logged('Palished section: the Game Settings page was not ready')==1,'said once')
    load();window,tab,page=settings({noHeader=true});E.notify(page);run(100)
    assert(ours(page) and E.textLoads==1,'the text class loaded')
    load();window,tab,page=settings({flags=0x10});E.notify(page);run(100);assert(not ours(page),'class default left alone')
end

-- 7. Fewer tabs than the panel's index says: no button, said once; the game refusing to grow its list: one error, the menu left as it is
do
    load();local window,tab,page=settings();E.notify(page);run(100)
    tab.Tabs=array({tab.Tabs[1],tab.Tabs[2]}) -- as if the game had fewer tabs than our index says
    window:openGame();assert(#tab.ActiveTabs==2 and names(tab.bar):find('ours')==nil,'no button')
    assert(logged('Mod Settings tab: the game has 2 tabs')==0,'not said before the second try');run(100) -- the second try, 100 ms later
    window:openGame();run(100);assert(logged('Mod Settings tab: the game has 2 tabs and the panel is number 3; tab not shown')==1,'said once')
    load();E.fixed=true;window,tab,page=settings();E.notify(page);run(100)
    assert(logged('ERROR Palished section, off until the game restarts: ')==1 and logged('could not add to the game\'s list')==1,'one error')
    E.fixed=false;window:openGame();assert(#tab.ActiveTabs==3 and names(tab.bar):find('ours')==nil,'the game\'s three tabs only')
    assert(#page.VerticalBoxs==3,'the game\'s panels untouched')
end

-- 7b. An error in Palished's own hooks (its failure flag) must not take the shared tab with it: the button, made by this
--     copy, is still hidden, shown, put in the tab list and answered; and an error of the shared tab does not turn the section off
do
    load();local window,tab,page=settings();E.notify(page);run(100)
    window:openGame();local b=tab.bar.children[5];assert(b.label=='Mod Settings' and #tab.ActiveTabs==4,'made')
    E.hooks[APPLY]({get=function() error('a row the engine let go') end})
    assert(logged('ERROR Palished section, off until the game restarts: ')==1,'the failure is set')
    window:openControls();assert(b.visibility==1 and #tab.ActiveTabs==3 and tab.bar.children[4].Slot.Padding.Right==0,'Controls: hidden, padding given back')
    window:openGame();assert(#tab.ActiveTabs==4 and tab.ActiveTabs[4]==b and b.visibility==4 and tab.bar.children[4].Slot.Padding.Right==1,'back: in the list, shown, the gap')
    E.hooks[CLICK]({get=function() return b end});assert(tab.Current==3 and page.Current==3,'the click is answered')
    -- an error inside the shared tab: said once, and not a failure of the section
    local logs=#E.logs;E.hooks[SETUP]({get=function() error('boom') end});E.hooks[SETUP]({get=function() error('boom') end})
    assert(logged('ERROR Mod Settings tab: ')==1 and logged('ERROR Palished section, off until the game restarts: ')==1,'its own line, once')
    E.hooks[CLICK]({get=function() error('boom2') end});assert(logged('ERROR Mod Settings tab: ')==2,'a click error likewise')
end

-- 8. A map loads: pages and buttons of the world left are forgotten; the new world's page gets its own
do
    put(SHIPPED);load();local window,tab,page=settings();E.notify(page);run(100);window:openGame()
    E.mapHook();page.alive=false
    local w2,t2,p2=settings();E.notify(p2);run(100);w2:openGame()
    assert(ours(p2) and t2.bar.children[5].name=='ours' and #t2.ActiveTabs==4,'the new world\'s tab')
end

-- 9. The game's minimum font size raises our note; no tips box: a plain note; a missing picture: collapsed, said once
do
    put(SHIPPED);load({minFont=18});local window,tab,page=settings();E.notify(page);run(100)
    assert(ours(page).children[1].children[2].font==18,'note raised to the minimum')
    load({minFont=12,tipsSize=16});window,tab,page=settings();E.notify(page);run(100)
    assert(ours(page).children[1].children[2].font==16,'already larger: kept')
    load();window,tab,page=settings({noTips=true});E.notify(page);run(100)
    assert(named(ours(page),'ModSettings_Palished_Title').text:find('Palished 1.4.0-beta: changes apply the next time',1,true),'plain note')
    os.remove(dir..'/Pictures/settings-compass.png')
    load();window,tab,page=settings();E.notify(page);run(100)
    assert(named(ours(page),'PalishedPicture5').visibility==1 and logged('Palished section: picture not found')==1,'missing picture collapsed, said')
    -- a picture the engine refuses: collapsed too, and said once
    os.remove(dir..'/Pictures/settings-hud.png')
    local file=assert(io.open(dir..'/Pictures/settings-hud.png','w'));file:write('x');file:close()
    load({refuse=true});window,tab,page=settings();E.notify(page);run(100)
    assert(named(ours(page),'PalishedPicture5').visibility==1 and logged('Palished section: the engine refused')>=1,'refused picture collapsed, said')
    local refused=logged('Palished section: the engine refused '..dir..'/Pictures/settings-hud.png')
    assert(refused==1,'each refused picture said once')
end

-- 10. Another mod's section (its own copy of mods_tab.lua) already in the panel: ours goes after it (the order of arrival), the
--     focus row stays with the first section, one button; a mod coming after ours moves nothing, whatever its name
do
    put(SHIPPED);load();local window,tab,page=settings()
    local other=dofile(root..'Scripts/mods_tab.lua') -- the copy of another mod: its own upvalues
    local function mod(copy,name,page)
        local box=copy.section(page,name,'0.9','a note');assert(box)
        local r=obj({name='row'});r.Button=obj({name='Button'});box:AddChildToVerticalBox(r);assert(copy.ready(page,box,r.Button));return r
    end
    local pak=mod(other,'Pak of Two',page);E.notify(page);run(100)
    local panel=panelOf(page);assert(#page.VerticalBoxs==4 and page.VerticalBoxs[4]==panel,'one panel')
    assert(panel.children[1].name=='ModSettings_PakofTwo' and panel.children[2].name=='ModSettings_Palished','Pak of Two, then Palished (arrival)')
    assert(page.FirstRows[4]==pak.Button,'the focus row stays with the first section')
    window:openGame()
    local ours=0;for _,c in ipairs(tab.bar.children) do if c.name=='ours' then ours=ours+1 end end
    assert(ours==1 and #tab.ActiveTabs==4,'one button')
    local first=panel.children[1];mod(other,'Aardvark Mod',page)
    assert(page.FirstRows[4]==pak.Button and panel.children[1]==first and panel.children[3].name=='ModSettings_AardvarkMod','a later section goes last, nothing moves')
    local rep=named(panel,'PalishedSection1');assert(rep.parent.name=='ModSettings_Palished','Palished\'s title in its section')
end

-- the page's functions never come: each path tried 6 times at most over any number of pages, none once hooked
do
    load();E.unloaded=true
    for _=1,10 do local window,tab,page=settings();E.notify(page);run(100) end
    assert(next(E.hooks)==nil and E.registers[SETUP]<=6 and E.registers[APPLY]<=6,'bounded tries, got '..tostring(E.registers[SETUP]))
    load();local window,tab,page=settings();E.notify(page);run(100)
    assert(E.hooks[SETUP] and E.registers[SETUP]==1,'one try, hooked')
    for _=1,5 do local w,t,p=settings();E.notify(p);run(100) end
    assert(E.registers[SETUP]==1,'once hooked, no try')
end

os.execute('rm -rf "'..dir..'"')
io.stdout:write('PASS: Palished section: in the shared Mod Settings panel like Common, at the end of the page\'s panels and first rows, rows from config.lua and settled;'
    ..' the shared button after the game\'s tabs in Game Settings only, reused; click, Q and E through the game\'s own switching;'
    ..' a change marks the page; Restore to Default on the shown panel only; Apply writes config.lua (only on a change) and the'
    ..' effigy display follows at once; other consoles; page not ready; too few tabs; a list that will not grow; a failure of Palished leaves the shared tab working; map load; another mod\'s section beside ours.\n')
