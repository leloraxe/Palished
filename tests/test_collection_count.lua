-- Behavioral harness: the inventory's effigy and note count, driven through the real collection_count.lua on a fake
-- engine. When an inventory window is made, a grid of copies of its money row goes above the money: the notes and
-- Lifmunk (two thirds) on the top line, Mimog and the eleven other kinds of effigy three to a line under it, each
-- "picked/total" (Mimog: obtained, kept plus spent at the statue) with its picture where the coin is. The stats box
-- moves up and shortens, its Confirm/Cancel panel moves up as much, the money is stretched to the grid's width. The
-- game's UpdateMoney gives our boxes their count back and never touches the real money row. One grid per window.
local root=arg[1] or './'
package.path=root..'Scripts/?.lua;'..package.path -- palished.lua, which the module shares
local SRC=assert(io.open(root..'Scripts/collection_count.lua')):read('a')
local INVENTORY='/Game/Pal/Blueprint/UI/UserInterface/MainMenu/InventoryEquipment/WBP_InventoryEquipment.WBP_InventoryEquipment_C'
local MONEY='/Game/Pal/Blueprint/UI/UserInterface/MainMenu/WBP_MainMenu_Money.WBP_MainMenu_Money_C'
local UPDATE=MONEY..':UpdateMoney'
local AUTO=MONEY..':WBP_MainMenu_Money_AutoGenFunc'
local TOGGLE=INVENTORY..':ToggleQuickStackPanel'
local CLICK='/Script/UMG.UserWidget:OnMouseButtonDown'
local UTILITY='/Script/Pal.Default__PalUtility'
local WIDGETS='/Script/UMG.Default__WidgetBlueprintLibrary'
local RENDERING='/Script/Engine.Default__KismetRenderingLibrary'
local OPERATION='/Script/Pal.Default__PalCharacterStatusOperation'
local RANKS='/Game/Pal/DataTable/Player/DT_PlayerStatusRankMasterDataTable.DT_PlayerStatusRankMasterDataTable'
local function picture(n) local name=n==0 and 'T_itemicon_Relic' or ('T_itemicon_Relic_%02d'):format(n)
    return '/Game/Others/InventoryItemIcon/Texture/'..name..'.'..name end
-- the kinds as the game's record names them, with the world's count of each (the census of 2026-12-01)
local KINDS={{'CapturePower',155},{'HungerReduction',30},{'SwimSpeed',30},{'FoodDecayReduction',30},{'JumpPower',30},
    {'GliderSpeed',30},{'ClimbSpeed',30},{'StatusAilmentResist',30},{'StaminaReduction',30},{'SphereHoming',4},
    {'ExpBonus',4},{'RainbowPassiveRate',4}}

local E,nextAddress
local function obj(t) t=t or {};t.alive=true;nextAddress=nextAddress+1;t.address=t.address or nextAddress
    function t:IsValid() return self.alive end
    function t:GetAddress() return self.address end
    function t:HasAnyFlags(f) return self.flags and (self.flags & f)~=0 or false end
    function t:SetVisibility(v) self.visibility=v end
    function t:SetRenderOpacity(a) self.opacity=a end
    function t:IsHovered() return self.hovered==true end
    function t:IsVisible() return self.visibility~=1 and self.visibility~=2 and not self.away end
    function t:GetParent() return self.parent end
    function t:GetFName() local n=self.name or 'X';return {ToString=function() return n end} end
    function t:GetClass() local c=self.classAddress or 9000;return {GetAddress=function() return c end} end
    return t end
local function slot(t) local s=obj(t)
    function s:SetAnchors(v) self.anchors=v end;function s:GetAnchors() return self.anchors end
    function s:SetAlignment(v) self.alignment=v end;function s:GetAlignment() return self.alignment end
    function s:SetSize(v) self.size=v end;function s:GetSize() return self.size end
    function s:SetPosition(v) self.position=v end;function s:GetPosition() return self.position end
    function s:SetZOrder(v) self.z=v end;function s:GetZOrder() return self.z end
    return s end
local function canvas(name) local c=obj({name=name,children={}})
    function c:AddChildToCanvas(w) E.writes=E.writes+1;self.children[#self.children+1]=w;w.parent=self;w.Slot=slot({});return w.Slot end
    function c:GetChildrenCount() return #self.children end
    function c:GetChildAt(i) return self.children[i+1] end
    return c end
local function text(name) local t=obj({name=name,Font={Size=16}})
    function t:SetText(v) E.writes=E.writes+1;self.text=v end
    function t:SetFont(f) self.fontSize=f.Size end
    return t end
local function image(name) local i=obj({name=name,color={R=0,G=0.58,B=1,A=1}}) -- the coin's blue
    function i:SetBrushFromTexture(tex,match) assert(match==false,'keep the brush size');self.tex=tex end
    function i:SetColorAndOpacity(c) self.color=c end
    return i end
-- a money row as the game makes it: coin and count in one canvas
local function moneyRow(name)
    local m=obj({name=name});local inner=canvas('CanvasPanel_12')
    local coin=image('IconMoney');m.Text_Money=text('Text_Money');m.coin=coin
    inner:AddChildToCanvas(coin);inner:AddChildToCanvas(m.Text_Money) -- the coin is no variable of the row (as in the game)
    coin.Slot.size={X=30,Y=30}
    function m:GetClass() return E.moneyClass end
    function m:GetVisibility() return self.visibility or 4 end -- SelfHitTestInvisible
    return m
end
local function window(opts)
    opts=opts or {}
    local w=obj({name='WBP_InventoryEquipment_C_1',flags=opts.flags})
    function w:GetClass() return {GetAddress=function() return self.classAddress or 5000 end} end
    local root=canvas('CanvasPanel_0')
    w.WBP_MainMenu_Money=moneyRow('WBP_MainMenu_Money')
    root:AddChildToCanvas(w.WBP_MainMenu_Money)
    local s=w.WBP_MainMenu_Money.Slot
    s.anchors={Minimum={X=0.5,Y=0.5},Maximum={X=0.5,Y=0.5}};s.alignment={X=1,Y=1};s.size={X=240,Y=32};s.position={X=780,Y=415};s.z=0
    -- the stats box, in its own canvas, where the game puts it
    local chara=canvas('CanvasPanelChara');w.Canvas_StatusPoint=obj({name='Canvas_StatusPoint'})
    chara:AddChildToCanvas(w.Canvas_StatusPoint)
    local st=w.Canvas_StatusPoint.Slot;st.position={X=-20,Y=opts.statsTop or 288};st.size={X=307,Y=opts.statsHeight or 380}
    -- the stats' list, its last child the hidden Confirm/Cancel panel, 40 under the last row
    local list=obj({name='VerticalBox_StatusPointButton',children={}})
    function list:GetChildrenCount() return #self.children end
    function list:GetChildAt(i) return self.children[i+1] end
    for i=1,6 do list.children[i]=obj({name='WBP_InventoryEquipment_StatusPointButton_'..i}) end
    local panel=obj({name='CanvasPanel_62'});panel.Slot=obj({Padding={Left=0,Top=opts.panelTop or 40,Right=0,Bottom=0}})
    function panel.Slot:SetPadding(p) self.Padding=p end
    list.children[7]=panel;w.VerticalBox_StatusPointButton=list;w.panel=panel
    -- the screen's two hover boxes: the root canvas's last children, depth 0, as the game's designer has them
    for _,name in ipairs({'WBP_MainMenu_PalSkillInfo','WBP_MainMenu_PalSkillInfo_SameAccessoryNotice'}) do
        w[name]=obj({name=name});root:AddChildToCanvas(w[name]);w[name].Slot.z=0
    end
    w.root=root
    return w
end
-- the record: for each kind, a list of flag values
local function flags(values)
    return {Items={ForEach=function(_,fn) for i,v in ipairs(values) do fn(i,{get=function() return {Key='id'..i,Value=v} end}) end end}}
end
local function record(effigies,notes)
    local r=obj({})
    for _,k in ipairs(KINDS) do r['RelicObtainForInstanceFlag_'..k[1]]=flags(effigies[k[1]] or {}) end
    r.RelicObtainForInstanceFlag_MoveSpeed=flags(effigies.MoveSpeed or {})
    r.NoteObtainForInstanceFlag=flags(notes)
    function r:GetRelicPossessNumByType(kind) if E.keptFail then error(E.keptFail) end return E.kept[kind] or 0 end
    return r
end

-- opts.path: where the script is said to be (its Icons folder is found from it)
local function load(opts)
    opts=opts or {}
    nextAddress=0
    E={jobs={},logs={},writes=0,record=nil,created={},moneyLoaded=true,textures={},loads=0,missing={},imports={},kept={},ranks={},tableReads=0,hooks={},finds=0,registers={}}
    E.moneyClass=obj({name='WBP_MainMenu_Money_C'})
    FName=function(s) return s end
    FText=function(s) return s end
    print=function(s) E.logs[#E.logs+1]=tostring(s):gsub('\n$','') end
    local utility=obj({})
    function utility:GetLocalRecordData(context) assert(context.alive);if E.fail then error(E.fail) end return E.record end
    function utility:GetLocalPlayerController() return E.pc end
    function utility:GetOptionSubsystem(c) assert(c.alive);return {GetUISettings=function() return {MinFontSize=E.minFont or 0} end} end
    -- the compact box's clock and mouse
    E.t=0;os.clock=function() return E.t end
    local widgets=obj({})
    function widgets:Create(context,class,pc)
        assert(class==E.moneyClass and pc==E.pc,'a copy of the money row for the local player')
        local m=moneyRow('WBP_MainMenu_Money_C_'..(#E.created+1));E.created[#E.created+1]=m;return m
    end
    local rendering=obj({})
    function rendering:ImportFileAsTexture2D(context,file) assert(context.alive);assert(not E.inHook,'nothing imported inside the game\'s call');E.imports[#E.imports+1]=file;if E.refuse then return nil end E.noteTex=obj({name='note'});return E.noteTex end
    local operation=obj({})
    function operation:GetCurrentStatusRankByRelicTypeForLocalPlayer(context,kind) assert(context.alive);return E.ranks[kind] or 0 end
    -- the game's rank table (build 25246127): Lifmunk 1,2,3,4,5,6,7,9...; Mimog 1, then 3
    local rows={}
    for r,n in ipairs({1,2,3,4,5,6,7,9,9,9}) do rows[#rows+1]={RelicType=0,Rank=r,RequiredRelicNum=n} end
    for r=1,92 do rows[#rows+1]={RelicType=12,Rank=r,RequiredRelicNum=r==1 and 1 or r<80 and 3 or 4} end
    local ranks=obj({name='DT_PlayerStatusRankMasterDataTable'})
    function ranks:ForEachRow(fn) E.tableReads=E.tableReads+1;for i,row in ipairs(rows) do fn('r'..i,row) end end
    E.pc=obj({})
    function E.pc:IsInputKeyDown(key) assert(key.KeyName=='LeftMouseButton');return E.down==true end
    StaticFindObject=function(path)
        if path==UTILITY then return utility end
        if path==WIDGETS then return widgets end
        if path==RENDERING then return rendering end
        if path==OPERATION then return operation end
        if path==RANKS then return E.rankTable end
        if path==UPDATE or path==AUTO then return E.moneyLoaded and obj({}) or nil end
        if path==TOGGLE or path==CLICK then return obj({}) end
        if path==INVENTORY..':Construct' or path==INVENTORY..':Setup' then error('the hook path is not looked up by the script: RegisterHook does it (17 ms): '..path,2) end
        if path:find('/InventoryItemIcon/',1,true) then E.finds=E.finds+1;return E.textures[path] end
        error('unexpected find '..path)
    end
    LoadAsset=function(path)
        assert(not E.inHook,'nothing loaded inside the game\'s call: '..path)
        if path==RANKS then E.rankTable=ranks;return ranks end
        assert(path:find('/Game/Others/InventoryItemIcon/Texture/T_itemicon_Relic',1,true),'only effigy pictures and the rank table loaded')
        E.loads=E.loads+1
        if E.missing[path] then return nil end
        if E.textures[path] and E.textures[path].alive then return E.textures[path] end -- the one in memory
        E.textures[path]=obj({name=path});return E.textures[path]
    end
    NotifyOnNewObject=function(path,fn) assert(path==INVENTORY);E.notify=fn end
    RegisterLoadMapPreHook=function(fn) assert(not E.mapHook,'one map hook');E.mapHook=fn end
    RegisterHook=function(path,fn)
        assert(not E.inHook,'no hook put in inside the game\'s call: '..path)
        -- the loader refuses a function whose package is not loaded (no UFunction with the specified name)
        if (path==UPDATE or path==AUTO) and not E.moneyLoaded then error('no UFunction '..path) end
        E.registers[path]=(E.registers[path] or 0)+1
        if E.screenUnloaded and (path==INVENTORY..':Construct' or path==INVENTORY..':Setup') then error('no UFunction '..path) end
        assert((path==UPDATE or path==AUTO or path==TOGGLE or path==CLICK or path==INVENTORY..':Construct' or path==INVENTORY..':Setup')
            and not E.hooks[path],'one hook each')
        E.hooks[path]=fn
    end
    FindAllOf=function(class) assert(class=="WBP_InventoryEquipment_C");return {} end
    local later=function(ms,fn) E.jobs[#E.jobs+1]={ms=ms,fn=fn} end
    assert(_G.load(SRC,'@'..(opts.path or root..'Scripts/collection_count.lua')))()(later,opts.settings)
    return E
end
-- runs the waiting jobs of one delay (100 or 600)
local function run(ms) local jobs=E.jobs;E.jobs={} for _,j in ipairs(jobs) do if j.ms==ms then j.fn() else E.jobs[#E.jobs+1]=j end end end
local function waiting(ms) local n=0 for _,j in ipairs(E.jobs) do if j.ms==ms then n=n+1 end end return n end
local function logged(t) local n=0 for _,l in ipairs(E.logs) do if l:find(t,1,true) then n=n+1 end end return n end
local function hover(w,c) return c==w.WBP_MainMenu_PalSkillInfo or c==w.WBP_MainMenu_PalSkillInfo_SameAccessoryNotice end
local function boxes(w) local r={} for _,c in ipairs(w.root.children) do if c~=w.WBP_MainMenu_Money and not hover(w,c) then r[#r+1]=c end end return r end
-- drawn over our boxes: a higher depth, or the same depth and a later child of the canvas
local function over(w,a,b) local za,zb=a.Slot.z or 0,b.Slot.z or 0
    if za~=zb then return za>zb end
    local ia,ib for i,c in ipairs(w.root.children) do if c==a then ia=i end if c==b then ib=i end end return ia>ib end
local function near(a,b) return math.abs(a-b)<1e-6 end
-- a box's left, top, width and height, from its slot (alignment 1,1: the position is its bottom right corner)
local function rect(b) local p,s=b.Slot.position,b.Slot.size return p.X-s.X,p.Y-s.Y,s.X,s.Y end

-- the box of each world kind, in the game's order: the notes are box 1, Lifmunk 2, Mimog 3, then the others
local function at(i) return i==1 and 2 or i+2 end

-- 1. Load line; an inventory window gets its grid above the money, each kind counted alone, false flags left out
do
    load();assert(logged('[Palished] Loaded: effigies of each kind and notes picked up, out of the world\'s 407 and 64, and Mimog effigies obtained')==1,'load line')
    E.record=record({CapturePower={true,true,false,true},SwimSpeed={true},RainbowPassiveRate={true,true},MoveSpeed={true}},{true,false,true})
    E.kept={[0]=1,[12]=2};E.ranks={[0]=8,[12]=3}
    local w=window();E.notify(w);run(100)
    local b=boxes(w);assert(#b==14,'the notes, Mimog and the twelve world kinds')
    local shown={} for i,x in ipairs(b) do shown[i]=x.Text_Money.text end
    assert(table.concat(shown,' ')=='2/64 3/155 9 0/30 1/30 0/30 0/30 0/30 0/30 0/30 0/30 0/4 0/4 2/4','counts in order')
    -- top line (218): the notes in the first third, Lifmunk over the other two; lines 27 high, 6 apart; the last
    -- line 6 above the money (top 383)
    local cell=(290-12)/3
    local x,y,wd,h=rect(b[1]);assert(near(x,490) and near(y,218) and near(wd,cell) and near(h,27),'notes: first third, top line')
    x,y,wd,h=rect(b[2]);assert(near(x,490+cell+6) and near(y,218) and near(wd,2*cell+6) and near(x+wd,780),'Lifmunk: two thirds')
    for i=3,14 do
        local n=i-3;local bx,by,bw,bh=rect(b[i])
        assert(near(bx,490+(n%3)*(cell+6)) and near(by,218+(1+n//3)*33) and near(bw,cell) and near(bh,27),'box '..i..' in its place')
    end
    local _,lastTop,_,lastH=rect(b[14]);assert(near(lastTop+lastH,377),'the grid ends 6 above the money')
    for i,x in ipairs(b) do
        assert(x.Slot.alignment.X==1 and x.Slot.anchors.Minimum.X==0.5 and x.Slot.z==0,'anchored as the money')
        assert(x.Text_Money.fontSize==14,'count 2 smaller than the money\'s 16')
        assert(x.coin.Slot.size.X==25 and x.coin.Slot.size.Y==25,'smaller picture')
        if i==1 then
            assert(x.coin.tex and x.coin.tex.name=='note' and x.coin.color.G==0.58,'the notes: our picture, in the coin\'s blue')
            assert(#E.imports==1 and E.imports[1]:match('[/\\]Icons[/\\]collection%-note%.png$'),'imported from the Icons folder')
        else
            local kind=i==2 and 0 or i==3 and 12 or i-3
            assert(x.coin.tex==E.textures[picture(kind)],'the effigy\'s own item picture, box '..i)
            assert(x.coin.color.R==1 and x.coin.color.G==1 and x.coin.color.B==1,'in its own colours')
        end
    end
    -- the stats box moved up 40 and shortened by 40, its Confirm/Cancel panel up 40; the money as wide as the grid
    local st=w.Canvas_StatusPoint.Slot;assert(st.position.Y==248 and st.size.Y==340 and st.position.X==-20 and st.size.X==307,'stats moved')
    assert(w.panel.Slot.Padding.Top==0,'Confirm/Cancel moved up as much')
    local ms=w.WBP_MainMenu_Money.Slot;assert(ms.size.X==290 and ms.size.Y==32 and ms.position.X==780 and ms.position.Y==415,'money stretched')
    assert(w.WBP_MainMenu_Money.Text_Money.text==nil and w.WBP_MainMenu_Money.coin.tex==nil,'the money\'s content untouched')
    assert(logged('Collection (all): effigies 6/407, notes 2/64, Mimog 9 (CapturePower 3/155, HungerReduction 0/30,')==1,'result line')
    assert(logged('RainbowPassiveRate 2/4)')==1,'every kind in the result line')
    assert(logged('Collection: Mimog 2 kept + 7 spent (rank 3) = 9; Lifmunk the same way: 1 kept + 37 spent = 38, picked up 3')==1,'how Mimog was counted, with the Lifmunk check')
    -- the screen's hover boxes (a locked food slot's requirement, PK, 2026-12-10) stay drawn over our boxes, one step up
    for _,name in ipairs({'WBP_MainMenu_PalSkillInfo','WBP_MainMenu_PalSkillInfo_SameAccessoryNotice'}) do
        for _,x in ipairs(b) do assert(over(w,w[name],x),name..' drawn over the boxes') end
        assert(w[name].Slot.z==1,name..' one step above the money\'s depth')
    end
    -- the 600 ms pass leaves the same window alone
    run(600);assert(#boxes(w)==14 and #E.created==14,'no second grid')
    assert(st.position.Y==248 and st.size.Y==340 and w.panel.Slot.Padding.Top==0,'moved once')
    assert(logged('Collection (all): effigies')==1,'one result line per window')
end

-- 2. UpdateMoney: our boxes get their count back; the real money row is never written
do
    load();E.record=record({CapturePower={true}},{})
    local w=window();E.notify(w);run(100)
    local b=boxes(w);assert(E.hooks[UPDATE] and E.hooks[AUTO] and E.hooks[TOGGLE],'hooks set once the classes are there')
    b[2].Text_Money.text='123456';E.hooks[UPDATE]({get=function() return b[2] end})
    assert(b[2].Text_Money.text=='1/155','Lifmunk count back after the game wrote money in it')
    b[1].Text_Money.text='123456';E.hooks[UPDATE]({get=function() return b[1] end});assert(b[1].Text_Money.text=='0/64','notes back')
    b[3].Text_Money.text='123456';E.hooks[UPDATE]({get=function() return b[3] end});assert(b[3].Text_Money.text=='0','Mimog back')
    local before=E.writes;E.hooks[UPDATE]({get=function() return w.WBP_MainMenu_Money end})
    assert(E.writes==before,'real money row not written')
    -- an object at the address of one of our boxes, but named as the game's money row, is not ours
    local impostor=moneyRow('WBP_MainMenu_Money');impostor.address=b[4].address
    before=E.writes;E.hooks[UPDATE]({get=function() return impostor end});assert(E.writes==before,'name check')
    -- a box given back by the game is not written
    b[4].alive=false;before=E.writes;E.hooks[UPDATE]({get=function() return b[4] end});assert(E.writes==before,'dead box')
end

-- 3. Each new window gets its own grid and its pictures found again; a window whose record is not there yet waits
do
    load();E.record=record({},{true})
    local a=window();E.notify(a);run(100);run(600);assert(#boxes(a)==14 and E.loads==13,'first window, pictures loaded')
    local b=window();E.notify(b);run(100);run(600);assert(#boxes(b)==14 and #E.created==28,'second window, its own grid')
    assert(E.loads==13 and #E.imports==1,'pictures kept, the notes\' too while the engine keeps it')
    E.noteTex.alive=false;local c=window();E.notify(c);run(100);run(600)
    assert(#E.imports==2 and #boxes(c)==14,'the notes\' imported again once the engine let it go')
    assert(E.finds==0,'pictures never looked up by path (27 ms each in the game)')
    assert(E.tableReads==1,'the rank table read once')
    assert(logged('Collection: built in')==3 and logged('with 13 pictures loaded again')==1 and logged('with 0 pictures loaded again')==2,'timing line, pictures loaded again counted')
    assert(boxes(b)[1].Text_Money.text=='1/64' and boxes(b)[2].Text_Money.text=='0/155' and boxes(b)[3].Text_Money.text=='0','counts')
    -- a picture collected since: loaded again
    E.textures[picture(3)].alive=false
    local c=window();E.notify(c);run(100)
    local tex=boxes(c)[at(4)].coin.tex;assert(E.loads==14 and tex==E.textures[picture(3)] and tex.alive,'loaded again')
    -- a kept picture whose memory is another object's now (it passes IsValid): its name and class tell, loaded again
    local old,oldNote,imports=E.textures[picture(5)],E.noteTex,#E.imports
    old.name='SomethingElse';E.textures[picture(5)]=nil;oldNote.classAddress=9100
    local r=window();E.notify(r);run(100)
    local nt=boxes(r)[at(6)].coin.tex
    assert(E.loads==15 and nt==E.textures[picture(5)] and nt~=old,'a picture whose memory was reused: loaded again')
    assert(#E.imports==imports+1 and boxes(r)[1].coin.tex==E.noteTex and E.noteTex~=oldNote,'the notes\' imported again')
    E.record=nil
    local d=window();E.notify(d);run(100);assert(#boxes(d)==0 and d.Canvas_StatusPoint.Slot.position.Y==288,'no record: nothing yet, stats in place')
    assert(d.WBP_MainMenu_Money.Slot.size.X==240,'money as it is')
    E.record=record({},{});run(600);assert(#boxes(d)==14,'made on the 600 ms pass')
end

-- 4. A class default is left alone; a window without its money row is left alone
do
    load();E.record=record({},{})
    local d=window({flags=0x10});E.notify(d);run(100);run(600);assert(#boxes(d)==0 and d.Canvas_StatusPoint.Slot.position.Y==288,'class default')
    local w=window();w.WBP_MainMenu_Money.alive=false;E.notify(w);run(100)
    assert(#E.created==0 and w.Canvas_StatusPoint.Slot.position.Y==288,'no money row')
end

-- 5. An error is logged once and turns the count off until the game restarts
do
    load();E.fail='boom'
    local w=window();E.notify(w);run(100);run(600)
    assert(logged('ERROR collection count, off until the game restarts')==1,'one error line')
    E.fail=nil;E.record=record({},{})
    local v=window();E.notify(v);run(100);run(600);assert(#boxes(v)==0,'stays off')
end

-- 6. The money class not loaded yet: boxes still made, hook set at the next window that has it
do
    load();E.record=record({},{});E.moneyLoaded=false
    local w=window();E.notify(w);run(100);assert(#boxes(w)==14 and not E.hooks[UPDATE] and not E.hooks[AUTO],'boxes without the money hooks')
    E.moneyLoaded=true;local v=window();E.notify(v);run(100);assert(E.hooks[UPDATE] and E.hooks[AUTO],'hooks at the next window')
end

-- 7. The stats box or its Confirm/Cancel panel somewhere else (a game update): nothing moved, nothing shown, said once
do
    load();E.record=record({},{})
    local w=window({statsTop=300});E.notify(w);run(100);run(600)
    assert(#boxes(w)==0 and #E.created==0 and w.Canvas_StatusPoint.Slot.position.Y==300,'left alone')
    assert(w.panel.Slot.Padding.Top==40 and w.WBP_MainMenu_Money.Slot.size.X==240,'panel and money left alone')
    local v=window({panelTop=24});E.notify(v);run(100)
    assert(#boxes(v)==0 and v.Canvas_StatusPoint.Slot.position.Y==288 and v.panel.Slot.Padding.Top==24,'panel elsewhere: left alone')
    assert(logged('Collection: the stats box is not where this build of the game puts it')==1,'said once')
    -- already moved (by an earlier pass on the same window): taken as it is
    local m=window({statsTop=248,statsHeight=340,panelTop=0});E.notify(m);run(100)
    local st=m.Canvas_StatusPoint.Slot
    assert(#boxes(m)==14 and st.position.Y==248 and st.size.Y==340 and m.panel.Slot.Padding.Top==0,'not moved twice')
end

-- 8. A picture missing: its box shows the count alone, said once
do
    load({path='/nowhere/Palished/Scripts/collection_count.lua'});E.record=record({},{})
    E.missing[picture(5)]=true
    local w=window();E.notify(w);run(100)
    local b=boxes(w);assert(#b==14,'every box made')
    local glider=b[at(6)]
    assert(glider.coin.visibility==1 and glider.coin.tex==nil and glider.Text_Money.text=='0/30','effigy without picture: count alone')
    assert(b[1].coin.visibility==1 and b[1].coin.tex==nil and #E.imports==0,'notes without their file: count alone')
    assert(b[at(5)].coin.visibility==nil and b[at(5)].coin.tex,'the others keep theirs')
    local v=window();E.notify(v);run(100)
    assert(logged('Collection: picture not found')==1 and logged('collection-note.png not found')==1,'each said once')
end

-- 8b. A picture the engine refuses: the notes' box shows the count alone, said once
do
    load();E.record=record({},{});E.refuse=true
    local w=window();E.notify(w);run(100)
    local b=boxes(w);assert(#b==14,'every box made')
    assert(b[1].coin.visibility==1 and b[1].coin.tex==nil and #E.imports==1,'notes refused: count alone')
    local v=window();E.notify(v);run(100)
    assert(logged('Collection: the engine refused')==1,'said once')
end

-- 9. Mimog's count unavailable: its box shows ?, said once; the rest as usual
do
    load();E.record=record({CapturePower={true}},{});E.keptFail='no such function'
    local w=window();E.notify(w);run(100)
    local b=boxes(w);assert(#b==14 and b[3].Text_Money.text=='?' and b[2].Text_Money.text=='1/155','Mimog ?, others counted')
    local v=window();E.notify(v);run(100)
    assert(logged('Collection: Mimog count unavailable, its box shows ?: ')==1 and logged('no such function')==1,'said once')
    assert(logged('kept +')==0,'no count line without the count')
    -- a rank the table does not know: the same
    load();E.record=record({},{});E.ranks={[12]=93}
    local x=window();E.notify(x);run(100);assert(boxes(x)[3].Text_Money.text=='?','unknown rank')
    assert(logged('No cost for rank 93 of effigy kind 12')==1,'said')
end

-- 10. Easy Bulk Storage: the money changed through its auto-generated function, the money hidden and shown back
do
    load();E.record=record({CapturePower={true}},{})
    local w=window();E.notify(w);run(100)
    local b=boxes(w)
    for _,x in ipairs(b) do assert(x.visibility==4,'made as visible as the money') end
    -- each box was written the money by the game's auto-generated function: given its count back
    for _,x in ipairs(b) do x.Text_Money.text='67118';E.hooks[AUTO]({get=function() return x end}) end
    assert(b[1].Text_Money.text=='0/64' and b[2].Text_Money.text=='1/155' and b[3].Text_Money.text=='0' and b[14].Text_Money.text=='0/4','counts back')
    local before=E.writes;E.hooks[AUTO]({get=function() return w.WBP_MainMenu_Money end});assert(E.writes==before,'the money itself left alone')
    -- the panel hides the money: ours hidden as well; shown back with it
    w.WBP_MainMenu_Money.visibility=1;E.hooks[TOGGLE]({get=function() return w end})
    for _,x in ipairs(b) do assert(x.visibility==1,'hidden with the money') end
    w.WBP_MainMenu_Money.visibility=4;E.hooks[TOGGLE]({get=function() return w end})
    for _,x in ipairs(b) do assert(x.visibility==4,'shown with the money') end
    -- another window's panel: ours left as they are
    local other=window();other.WBP_MainMenu_Money.visibility=1;E.hooks[TOGGLE]({get=function() return other end})
    for _,x in ipairs(b) do assert(x.visibility==4,'not our window') end
end

-- 11. A map loads: the pictures and boxes of the world left are forgotten
do
    load();E.record=record({},{})
    local old=window();E.notify(old);E.mapHook();run(100);run(600)
    assert(#boxes(old)==0 and E.loads==0,'old window ignored before loading pictures')
end
do
    load();E.record=record({},{})
    local w=window();E.notify(w);run(100);assert(E.loads==13,'pictures loaded')
    local old=boxes(w)
    E.mapHook()
    -- the old window's toggle no longer reaches its boxes
    w.WBP_MainMenu_Money.visibility=1;E.hooks[TOGGLE]({get=function() return w end})
    for _,x in ipairs(old) do assert(x.visibility==4,'old boxes forgotten') end
    local v=window();E.notify(v);run(100);assert(#boxes(v)==14 and E.loads==26,'pictures taken again in the new world')
end

-- 12. Compact: the same top line, one box under it that cross-fades from kind to kind; the stats stay where they are
do
    local shared={collectionCount='compact'}
    load({settings=shared});E.record=record({CapturePower={true},HungerReduction={true,true}},{true})
    E.kept={[12]=4};E.ranks={[12]=1}
    local w=window();E.notify(w);run(100)
    local b=boxes(w);assert(#b==3,'notes, Lifmunk and one box')
    local cell=(290-12)/3
    local x,y,wd,h=rect(b[1]);assert(near(x,490) and near(y,317) and near(wd,cell),'notes, top line two lines above the money')
    x,y,wd,h=rect(b[2]);assert(near(y,317) and near(x+wd,780),'Lifmunk beside them')
    local c=b[3];x,y,wd,h=rect(c);assert(near(x,490) and near(y,350) and near(wd,290) and near(h,27),'the changing box: the whole width, 6 above the money')
    local st=w.Canvas_StatusPoint.Slot;assert(st.position.Y==288 and st.size.Y==380 and w.panel.Slot.Padding.Top==40,'stats left where the game puts them')
    for _,x in ipairs(b) do assert(over(w,w.WBP_MainMenu_PalSkillInfo,x),'compact: the hover box over ours') end
    assert(w.WBP_MainMenu_Money.Slot.size.X==290,'money as wide as the grid')
    -- it starts with Mimog, in its own colours; it takes no click (PK, 2026-12-05: it changes by itself), as the money
    assert(c.Text_Money.text=='5' and c.coin.tex==E.textures[picture(12)] and c.coin.color.G==1 and c.coin.visibility==4,'Mimog first: 4 kept + 1 spent')
    assert(c.visibility==4 and not E.hooks[CLICK],'as the money, no click hook')
    assert(logged('Collection (compact): effigies 3/407')==1,'result line names the display')
    assert(E.loads==2,'compact prepares only Lifmunk\'s picture and the first kind\'s, not all thirteen')
    -- held 3 s, then 0.25 s out, the next kind, 0.25 s in: asleep through the hold, looking every 50 ms in the fade
    assert(waiting(3000)==1 and waiting(50)==0,'one timer, asleep through the hold')
    E.t=3.0;run(3000);assert(c.coin.opacity==1 and c.Text_Money.text=='5' and waiting(50)==1,'the fade starts at the end of the hold')
    E.t=3.1;run(50);assert(c.coin.opacity<1 and c.coin.opacity>0 and c.Text_Money.opacity==c.coin.opacity,'fading out')
    E.t=3.3;run(50);assert(c.Text_Money.text=='2/30' and c.coin.tex==E.textures[picture(1)] and c.coin.opacity<1,'the next kind, fading in')
    assert(E.loads==3,'the next kind\'s picture loaded by the cycle\'s step, on a timer')
    E.t=3.6;run(50);assert(c.coin.opacity==1 and c.Text_Money.text=='2/30','shown')
    -- the game writes the money in it: its current count comes back
    c.Text_Money.text='67118';E.hooks[AUTO]({get=function() return c end});assert(c.Text_Money.text=='2/30','current count back')
    assert(waiting(3000)==1 and waiting(50)==0,'one timer, asleep through the next hold')
    -- Easy Bulk Storage hides it with the money and gives it back hit-testable
    w.WBP_MainMenu_Money.visibility=1;E.hooks[TOGGLE]({get=function() return w end});assert(c.visibility==1,'hidden')
    run(3000);assert(waiting(3000)==0 and waiting(50)==0 and waiting(500)==1,'not on screen: looks every 500 ms')
    E.t=20;run(500);assert(c.Text_Money.text=='2/30' and c.coin.opacity==1,'no change while away')
    w.WBP_MainMenu_Money.visibility=4;E.hooks[TOGGLE]({get=function() return w end});assert(c.visibility==4 and b[1].visibility==4,'back, as the money')
    run(500);assert(waiting(3000)==1 and waiting(500)==0,'back on screen: a new hold, asleep through it')
    -- the next window starts where this one was; the old box's timer stops
    local v=window();E.notify(v);run(100);assert(waiting(3000)==2,'the old timer and the new one')
    run(3000);local d=boxes(v)[3];assert(d.Text_Money.text=='2/30','the same kind in the next window')
    assert(waiting(3000)==1,'the old timer stopped')
    -- the window let go: its timer stops
    v.alive=false;run(3000);assert(waiting(3000)==0,'stops with its window')
end

-- 12b. Compact: the timer calls over a whole cycle, and the fade alphas as a tick every 50 ms would paint them
do
    local shared={collectionCount='compact'}
    load({settings=shared});E.record=record({CapturePower={true}},{true});E.kept={[12]=4};E.ranks={[12]=1}
    local w=window();E.notify(w);run(100)
    local c=boxes(w)[3]
    local alphas={}
    local paint=c.coin.SetRenderOpacity
    c.coin.SetRenderOpacity=function(self,a) alphas[#alphas+1]=a;paint(self,a) end
    -- the next timer of the box, run at its due time
    local now=0 -- whole milliseconds, so the clock has no rounding drift
    local function advance() for i,j in ipairs(E.jobs) do if j.ms~=600 and j.ms~=1000 then
        table.remove(E.jobs,i);now=now+j.ms;E.t=now/1000;j.fn();return j.ms end end end
    local calls,at,ms=0,{},nil
    while true do ms=advance();calls=calls+1;at[calls]=E.t;if E.t>=3.5-1e-9 then break end end
    -- the old loop looked every 50 ms: the same alphas where something changes (the fade, 3.0 to 3.5 s)
    local function old(t) if t>=3.5 then return 1 elseif t>=3.25 then return (t-3.25)/0.25 elseif t>=3.0 then return 1-(t-3.0)/0.25 end end
    assert(calls==11,'11 timer calls in one cycle, got '..calls)
    assert(near(at[1],3.0) and near(at[2],3.05) and near(at[11],3.5),'one sleep through the hold, then every 50 ms')
    for i=1,11 do assert(near(alphas[i],old(at[i])),('alpha at %.2f s: %s'):format(at[i],tostring(alphas[i]))) end
    assert(c.coin.opacity==1 and waiting(3000)==1 and waiting(50)==0,'back to a hold, one sleep')
    -- and the next cycle is the same
    calls=0;for _=1,11 do advance();calls=calls+1 end
    assert(near(E.t,7.0) and c.coin.opacity==1,'the second cycle ends 3.5 s after the first')
end

-- 12c. Compact: hidden and shown again inside the hold, and the window closed
do
    local shared={collectionCount='compact'}
    load({settings=shared});E.record=record({CapturePower={true}},{true});E.kept={[12]=4};E.ranks={[12]=1}
    local w=window();E.notify(w);run(100);run(600)
    local c=boxes(w)[3]
    -- hidden then shown inside the sleep: nothing more to do, no extra timer, the fade starts when it was due
    c.visibility=1;E.t=1;c.visibility=4
    assert(waiting(3000)==1 and #E.jobs-waiting(1000)==1,'still one timer')
    E.t=3.0;run(3000);assert(waiting(50)==1 and c.coin.opacity==1,'the fade starts at the end of the hold')
    -- the screen closes: the game destroys it, its widgets are the game's to give to others
    local touched=0
    for _,x in ipairs({c,c.coin,c.Text_Money}) do
        for _,f in ipairs({'IsVisible','SetRenderOpacity','SetText','SetVisibility','SetBrushFromTexture'}) do
            local g=x[f];x[f]=function(self,...) if w.closed then touched=touched+1 end return g(self,...) end
        end
    end
    w.closed=true;w.away=true -- released: not visible, still valid
    E.t=3.1;run(50)
    assert(touched==0 and waiting(50)==0 and waiting(500)==1 and #E.jobs-waiting(1000)==1,'closed: no widget touched, one slow look')
    E.t=3.6;run(500);E.t=4.1;run(500)
    assert(touched==0 and waiting(500)==1 and #E.jobs-waiting(1000)==1,'still closed: still no widget touched')
    -- the same screen shown again (if the game ever keeps it): the box comes back whole and cycles again
    w.closed=false;w.away=false
    E.t=4.6;run(500)
    assert(c.coin.opacity==1 and c.Text_Money.opacity==1 and waiting(3000)==1,'shown again: whole, a new hold')
    E.t=7.6;run(3000);assert(waiting(50)==1,'shown again: it fades at the end of the hold')
    w.closed=true;w.away=true;E.t=7.65;run(50) -- closed again for the rest of this block
    -- the memory of the closed window handed to an object of another class: asked its class before anything else
    load({settings=shared});E.record=record({CapturePower={true}},{true});E.kept={[12]=4};E.ranks={[12]=1}
    local u=window();E.notify(u);run(100);run(600)
    local d=boxes(u)[3]
    function u:IsVisible() error('no IsVisible on this object') end
    u.classAddress=9999
    d.IsVisible=function() error('a widget of the closed screen was touched') end
    E.t=3.0;run(3000)
    assert(#E.jobs-waiting(1000)==0 and logged('ERROR collection count')==0,'another object in its place: stops, quietly')
    -- the next opening starts a fresh cycle, from the kind it had reached
    local n=window();E.notify(n);run(100);run(600)
    assert(waiting(3000)==1 and boxes(n)[3].Text_Money.text,'a new opening, a new cycle')
end

-- 13. Off: the inventory as the game makes it; the display followed live from the shared settings
do
    local shared={collectionCount='off'}
    load({settings=shared});E.record=record({},{})
    local w=window();E.notify(w);run(100);run(600)
    assert(#boxes(w)==0 and #E.created==0,'nothing made')
    assert(w.Canvas_StatusPoint.Slot.position.Y==288 and w.WBP_MainMenu_Money.Slot.size.X==240,'stats and money left alone')
    assert(w.WBP_MainMenu_PalSkillInfo.Slot.z==0,'off: the hover box as the game has it')
    shared.collectionCount='all';local v=window();E.notify(v);run(100);assert(#boxes(v)==14,'all, at the next opening')
    shared.collectionCount='compact';local u=window();E.notify(u);run(100);assert(#boxes(u)==3,'compact, at the next opening')
    shared.collectionCount='off';local q=window();E.notify(q);run(100);run(3000);assert(#boxes(q)==0 and waiting(3000)==0,'off again: nothing, and the compact timer gone')
end

-- 14. The game's minimum font size raises the counts up to 16, the count then nearer the right edge
do
    for least,want in pairs({[0]=14,[12]=14,[16]=16,[18]=16}) do
        load();E.record=record({},{});E.minFont=least
        local w=window();E.notify(w);run(100)
        local b=boxes(w)
        for _,x in ipairs(b) do
            assert(x.Text_Money.fontSize==want,'minimum '..least..': '..want)
            assert((x.Text_Money.Slot.position and x.Text_Money.Slot.position.X)==(want>14 and -4 or nil),'count moved only when larger')
        end
    end
end

-- 15. Drawn in the frame the game fills the screen (PK, 2026-12-10: "load up" against the vanilla's instant), with
-- nothing loaded, imported or hooked inside the game's call (PK, 2026-12-10: the game froze at the first opening, its
-- thread spinning in the inventory's Setup while our hook loaded): the timer passes prepare, the hook only uses.
local function call(name,w) E.inHook=true;E.hooks[INVENTORY..':'..name]({get=function() return w end});E.inHook=false end
do
    -- the first screen of a session, before any timer pass: the call leaves it to the next tick, which draws it all
    load();E.record=record({CapturePower={true}},{true})
    local w=window();E.notify(w)
    assert(E.hooks[INVENTORY..':Construct'] and E.hooks[INVENTORY..':Setup'],'hooks put in at the creation notice')
    call('Setup',w);assert(#boxes(w)==0 and waiting(0)==1,'not prepared: nothing in the call, the next tick')
    run(0);local b=boxes(w);assert(#b==14 and b[1].Text_Money.text=='1/64' and b[1].coin.tex==E.noteTex,'drawn on the next tick')
    assert(E.hooks[UPDATE] and E.hooks[AUTO] and E.hooks[TOGGLE],'the money and Easy Bulk Storage hooks put in on that tick')
    call('Construct',w);run(100);run(600);assert(#E.created==14,'the other call and the passes find them made')
    -- prepared: the next screen is drawn in its own call, in either order, nothing loaded
    for _,order in ipairs({{'Construct','Setup'},{'Setup','Construct'}}) do
        local loads,imports=E.loads,#E.imports
        local v=window();E.notify(v);call(order[1],v)
        local c=boxes(v);assert(#c==14 and c[1].Text_Money.text=='1/64' and c[2].Text_Money.text=='1/155','boxes in the '..order[1]..' call')
        for _,x in ipairs(c) do assert(x.coin.tex and x.coin.visibility~=1,'pictures in the same call') end
        assert(v.Canvas_StatusPoint.Slot.position.Y==248 and v.WBP_MainMenu_Money.Slot.size.X==290,'stats moved and money stretched in the same call')
        assert(waiting(0)==0,'nothing left for the next tick')
        call(order[2],v);run(100);run(600)
        assert(#boxes(v)==14 and E.loads==loads and #E.imports==imports,'the other call and the passes find them made')
    end
    assert(logged("; in the game's own call")==2 and logged('; on a timer pass')==1,'the timing line says where')
    -- pictures the engine let go since: the counts in the call, the pictures on the next tick
    E.textures[picture(3)].alive=false;E.noteTex.alive=false
    local u=window();E.notify(u);call('Setup',u)
    local c=boxes(u);assert(#c==14 and c[1].Text_Money.text=='1/64','counts in the call')
    assert(c[1].coin.visibility==1 and c[at(4)].coin.visibility==1,'the two pictures let go: not yet')
    assert(waiting(0)==1,'their loading on the next tick');run(0)
    assert(c[1].coin.tex==E.noteTex and E.noteTex.alive and c[1].coin.visibility==4,'notes picture put on the next tick')
    assert(c[at(4)].coin.tex==E.textures[picture(3)] and c[at(4)].coin.visibility==4 and c[at(4)].coin.color,'effigy picture put, in its own colours')
    assert(#E.created==14*4,'no second grid')
    -- the record not there yet at the screen's calls: the 100 ms pass draws it
    load();local x=window();E.notify(x);run(100);E.record=nil
    local y=window();E.notify(y);call('Setup',y);assert(#boxes(y)==0,'no record: nothing yet')
    E.record=record({},{});run(100);assert(#boxes(y)==14,'drawn on the 100 ms pass')
    -- a screen whose notice was not seen (made before the mod loaded): its own call draws it all the same
    local z=window();call('Setup',z);assert(#boxes(z)==14,'any screen of the class')
end

-- the screen's functions never come: each path tried 6 times at most over any number of screens, none once hooked
do
    load();E.record=record({},{});E.screenUnloaded=true
    for _=1,10 do local v=window();E.notify(v);run(100) end
    local n=E.registers[INVENTORY..':Construct']
    assert(n and n<=6 and E.registers[INVENTORY..':Setup']<=6 and not E.hooks[INVENTORY..':Setup'],'bounded tries, got '..tostring(n))
    load();E.record=record({},{});local v=window();E.notify(v);run(100)
    assert(E.hooks[INVENTORY..':Setup'] and E.registers[INVENTORY..':Setup']==1,'one try, hooked')
    for _=1,5 do E.notify(window());run(100) end
    assert(E.registers[INVENTORY..':Setup']==1,'once hooked, no try')
end

realprint=nil
io.stdout:write('collection count: all checks pass\n')
