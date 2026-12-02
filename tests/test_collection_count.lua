-- Behavioral harness: the inventory's effigy and note count, driven through the real collection_count.lua on a fake
-- engine. When an inventory window is made, a grid of copies of its money row goes above the money: Lifmunk alone on
-- the whole top line, the eleven other kinds of effigy and the notes three to a line under it, each "picked/total"
-- with its picture where the coin is. The stats box moves up and shortens to make the room. The game's UpdateMoney
-- gives our boxes their count back and never touches the real money row. One grid per window.
local root=arg[1] or './'
local SRC=assert(io.open(root..'Scripts/collection_count.lua')):read('a')
local INVENTORY='/Game/Pal/Blueprint/UI/UserInterface/MainMenu/InventoryEquipment/WBP_InventoryEquipment.WBP_InventoryEquipment_C'
local MONEY='/Game/Pal/Blueprint/UI/UserInterface/MainMenu/WBP_MainMenu_Money.WBP_MainMenu_Money_C'
local UPDATE=MONEY..':UpdateMoney'
local UTILITY='/Script/Pal.Default__PalUtility'
local WIDGETS='/Script/UMG.Default__WidgetBlueprintLibrary'
local RENDERING='/Script/Engine.Default__KismetRenderingLibrary'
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
    function t:GetParent() return self.parent end
    function t:GetFName() local n=self.name or 'X';return {ToString=function() return n end} end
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
    return m
end
local function window(opts)
    opts=opts or {}
    local w=obj({name='WBP_InventoryEquipment_C_1',flags=opts.flags})
    local root=canvas('CanvasPanel_0')
    w.WBP_MainMenu_Money=moneyRow('WBP_MainMenu_Money')
    root:AddChildToCanvas(w.WBP_MainMenu_Money)
    local s=w.WBP_MainMenu_Money.Slot
    s.anchors={Minimum={X=0.5,Y=0.5},Maximum={X=0.5,Y=0.5}};s.alignment={X=1,Y=1};s.size={X=240,Y=32};s.position={X=780,Y=415};s.z=0
    -- the stats box, in its own canvas, where the game puts it
    local chara=canvas('CanvasPanelChara');w.Canvas_StatusPoint=obj({name='Canvas_StatusPoint'})
    chara:AddChildToCanvas(w.Canvas_StatusPoint)
    local st=w.Canvas_StatusPoint.Slot;st.position={X=-20,Y=opts.statsTop or 288};st.size={X=307,Y=380}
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
    return r
end

-- opts.path: where the script is said to be (its Icons folder is found from it)
local function load(opts)
    opts=opts or {}
    nextAddress=0
    E={jobs={},logs={},writes=0,record=nil,created={},moneyLoaded=true,textures={},loads=0,missing={},imports={}}
    E.moneyClass=obj({name='WBP_MainMenu_Money_C'})
    FName=function(s) return s end
    FText=function(s) return s end
    print=function(s) E.logs[#E.logs+1]=tostring(s):gsub('\n$','') end
    local utility=obj({})
    function utility:GetLocalRecordData(context) assert(context.alive);if E.fail then error(E.fail) end return E.record end
    function utility:GetLocalPlayerController() return E.pc end
    local widgets=obj({})
    function widgets:Create(context,class,pc)
        assert(class==E.moneyClass and pc==E.pc,'a copy of the money row for the local player')
        local m=moneyRow('WBP_MainMenu_Money_C_'..(#E.created+1));E.created[#E.created+1]=m;return m
    end
    local rendering=obj({})
    function rendering:ImportFileAsTexture2D(context,file) assert(context.alive);E.imports[#E.imports+1]=file;return obj({name='note'}) end
    E.pc=obj({})
    StaticFindObject=function(path)
        if path==UTILITY then return utility end
        if path==WIDGETS then return widgets end
        if path==RENDERING then return rendering end
        if path==UPDATE then return E.moneyLoaded and obj({}) or nil end
        if path:find('/InventoryItemIcon/',1,true) then return E.textures[path] end
        error('unexpected find '..path)
    end
    LoadAsset=function(path)
        assert(path:find('/Game/Others/InventoryItemIcon/Texture/T_itemicon_Relic',1,true),'only effigy pictures loaded')
        E.loads=E.loads+1
        if E.missing[path] then return nil end
        E.textures[path]=obj({name=path});return E.textures[path]
    end
    NotifyOnNewObject=function(path,fn) assert(path==INVENTORY);E.notify=fn end
    RegisterHook=function(path,fn) assert(path==UPDATE and not E.hook,'one hook');E.hook=fn end
    local later=function(ms,fn) E.jobs[#E.jobs+1]={ms=ms,fn=fn} end
    assert(_G.load(SRC,'@'..(opts.path or root..'Scripts/collection_count.lua')))()(later)
    return E
end
-- runs the waiting jobs of one delay (100 or 600)
local function run(ms) local keep={} for _,j in ipairs(E.jobs) do if j.ms==ms then j.fn() else keep[#keep+1]=j end end E.jobs=keep end
local function logged(t) local n=0 for _,l in ipairs(E.logs) do if l:find(t,1,true) then n=n+1 end end return n end
local function boxes(w) local r={} for _,c in ipairs(w.root.children) do if c~=w.WBP_MainMenu_Money then r[#r+1]=c end end return r end
local function near(a,b) return math.abs(a-b)<1e-6 end
-- a box's left, top, width and height, from its slot (alignment 1,1: the position is its bottom right corner)
local function rect(b) local p,s=b.Slot.position,b.Slot.size return p.X-s.X,p.Y-s.Y,s.X,s.Y end

-- 1. Load line; an inventory window gets its grid above the money, each kind counted alone, false flags left out
do
    load();assert(logged('[Palished] Loaded: effigies of each kind and notes picked up, out of the world\'s 407 and 64')==1,'load line')
    E.record=record({CapturePower={true,true,false,true},SwimSpeed={true},RainbowPassiveRate={true,true},MoveSpeed={true}},{true,false,true})
    local w=window();E.notify(w);run(100)
    local b=boxes(w);assert(#b==13,'twelve kinds and the notes')
    local shown={} for i,x in ipairs(b) do shown[i]=x.Text_Money.text end
    assert(table.concat(shown,' ')=='3/155 0/30 1/30 0/30 0/30 0/30 0/30 0/30 0/30 0/4 0/4 2/4 2/64','counts in order, notes last')
    -- Lifmunk on the whole top line; under it three to a line, 6 apart; the last line 6 above the money (top 383)
    local x,y,wd,h=rect(b[1]);assert(near(x,490) and near(y,213) and near(wd,290) and near(h,28),'Lifmunk: whole width, top line')
    local cell=(290-12)/3
    for i=2,13 do
        local n=i-2;local bx,by,bw,bh=rect(b[i])
        assert(near(bx,490+(n%3)*(cell+6)) and near(by,213+(1+n//3)*34) and near(bw,cell) and near(bh,28),'box '..i..' in its place')
    end
    local _,lastTop,_,lastH=rect(b[13]);assert(near(lastTop+lastH,377),'the grid ends 6 above the money')
    for i,x in ipairs(b) do
        assert(x.Slot.alignment.X==1 and x.Slot.anchors.Minimum.X==0.5 and x.Slot.z==0,'anchored as the money')
        assert(x.Text_Money.fontSize==14,'smaller count')
        assert(x.coin.Slot.size.X==26 and x.coin.Slot.size.Y==26,'smaller picture')
        if i<13 then
            assert(x.coin.tex==E.textures[picture(i-1)],'the effigy\'s own item picture')
            assert(x.coin.color.R==1 and x.coin.color.G==1 and x.coin.color.B==1,'in its own colours')
        else
            assert(x.coin.tex and x.coin.tex.name=='note' and x.coin.color.G==0.58,'the notes: our picture, in the coin\'s blue')
            assert(#E.imports==1 and E.imports[1]:match('[/\\]Icons[/\\]collection%-note%.png$'),'imported from the Icons folder')
        end
    end
    -- the stats box moved up 24 and shortened by 70; the real money row untouched
    local st=w.Canvas_StatusPoint.Slot;assert(st.position.Y==264 and st.size.Y==310 and st.position.X==-20 and st.size.X==307,'stats moved')
    assert(w.WBP_MainMenu_Money.Text_Money.text==nil and w.WBP_MainMenu_Money.coin.tex==nil,'the real money row untouched')
    assert(logged('Collection: effigies 6/407, notes 2/64 (CapturePower 3/155, HungerReduction 0/30,')==1,'result line, Mimog left out')
    assert(logged('RainbowPassiveRate 2/4)')==1,'every kind in the result line')
    -- the 600 ms pass leaves the same window alone
    run(600);assert(#boxes(w)==13 and #E.created==13,'no second grid')
    assert(st.position.Y==264 and st.size.Y==310,'stats moved once')
    assert(logged('Collection:')==1,'one result line per window')
end

-- 2. UpdateMoney: our boxes get their count back; the real money row is never written
do
    load();E.record=record({CapturePower={true}},{})
    local w=window();E.notify(w);run(100)
    local b=boxes(w);assert(E.hook,'hook set once the money class is there')
    b[1].Text_Money.text='123456';E.hook({get=function() return b[1] end})
    assert(b[1].Text_Money.text=='1/155','Lifmunk count back after the game wrote money in it')
    b[13].Text_Money.text='123456';E.hook({get=function() return b[13] end});assert(b[13].Text_Money.text=='0/64','notes back')
    local before=E.writes;E.hook({get=function() return w.WBP_MainMenu_Money end})
    assert(E.writes==before,'real money row not written')
    -- an object at the address of one of our boxes, but named as the game's money row, is not ours
    local impostor=moneyRow('WBP_MainMenu_Money');impostor.address=b[2].address
    before=E.writes;E.hook({get=function() return impostor end});assert(E.writes==before,'name check')
    -- a box given back by the game is not written
    b[2].alive=false;before=E.writes;E.hook({get=function() return b[2] end});assert(E.writes==before,'dead box')
end

-- 3. Each new window gets its own grid and its pictures found again; a window whose record is not there yet waits
do
    load();E.record=record({},{true})
    local a=window();E.notify(a);run(100);run(600);assert(#boxes(a)==13 and E.loads==12,'first window, pictures loaded')
    local b=window();E.notify(b);run(100);run(600);assert(#boxes(b)==13 and #E.created==26,'second window, its own grid')
    assert(E.loads==12 and #E.imports==2,'loaded pictures found again; the notes\' imported again')
    assert(boxes(b)[13].Text_Money.text=='1/64' and boxes(b)[1].Text_Money.text=='0/155','counts')
    -- a picture collected since: loaded again
    E.textures[picture(3)].alive=false
    local c=window();E.notify(c);run(100);assert(E.loads==13 and boxes(c)[4].coin.tex==E.textures[picture(3)] and boxes(c)[4].coin.tex.alive,'loaded again')
    E.record=nil
    local d=window();E.notify(d);run(100);assert(#boxes(d)==0 and d.Canvas_StatusPoint.Slot.position.Y==288,'no record: nothing yet, stats in place')
    E.record=record({},{});run(600);assert(#boxes(d)==13,'made on the 600 ms pass')
end

-- 4. A class default is left alone; a window without its money row is left alone
do
    load();E.record=record({},{})
    local d=window({flags=0x10});E.notify(d);run(100);run(600);assert(#boxes(d)==0 and d.Canvas_StatusPoint.Slot.position.Y==288,'class default')
    local w=window();w.WBP_MainMenu_Money.alive=false;E.notify(w);run(100);assert(#E.created==0,'no money row')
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
    local w=window();E.notify(w);run(100);assert(#boxes(w)==13 and not E.hook,'boxes without the hook')
    E.moneyLoaded=true;local v=window();E.notify(v);run(100);assert(E.hook,'hook at the next window')
end

-- 7. The stats box somewhere else (a game update): nothing moved, nothing shown, said once
do
    load();E.record=record({},{})
    local w=window({statsTop=300});E.notify(w);run(100);run(600)
    assert(#boxes(w)==0 and #E.created==0 and w.Canvas_StatusPoint.Slot.position.Y==300,'left alone')
    local v=window({statsTop=300});E.notify(v);run(100)
    assert(logged('Collection: the stats box is not where this build of the game puts it')==1,'said once')
    -- already moved (by an earlier pass on the same window): taken as it is
    local m=window({statsTop=264});m.Canvas_StatusPoint.Slot.size.Y=310;E.notify(m);run(100)
    assert(#boxes(m)==13 and m.Canvas_StatusPoint.Slot.position.Y==264 and m.Canvas_StatusPoint.Slot.size.Y==310,'not moved twice')
end

-- 8. A picture missing: its box shows the count alone, said once
do
    load({path='/nowhere/Palished/Scripts/collection_count.lua'});E.record=record({},{})
    E.missing[picture(5)]=true
    local w=window();E.notify(w);run(100)
    local b=boxes(w);assert(#b==13,'every box made')
    assert(b[6].coin.visibility==1 and b[6].coin.tex==nil and b[6].Text_Money.text=='0/30','effigy without picture: count alone')
    assert(b[13].coin.visibility==1 and b[13].coin.tex==nil and #E.imports==0,'notes without their file: count alone')
    assert(b[5].coin.visibility==nil and b[5].coin.tex,'the others keep theirs')
    local v=window();E.notify(v);run(100)
    assert(logged('Collection: picture not found')==1 and logged('collection-note.png not found')==1,'each said once')
end

realprint=nil
io.stdout:write('collection count: all checks pass\n')
