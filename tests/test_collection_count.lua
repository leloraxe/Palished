-- Behavioral harness: the inventory's effigy and note count, driven through the real collection_count.lua on a fake
-- engine. When an inventory window is made, two copies of its money row go above the money: "Effigies" and "Notes",
-- each "picked up / total". Picked up = the record's flags whose value is true, every kind of effigy added up. The
-- game's UpdateMoney gives our rows their count back and never touches the real money row. One pair per window.
local root=arg[1] or './'
local SRC=assert(io.open(root..'Scripts/collection_count.lua')):read('a')
local INVENTORY='/Game/Pal/Blueprint/UI/UserInterface/MainMenu/InventoryEquipment/WBP_InventoryEquipment.WBP_InventoryEquipment_C'
local MONEY='/Game/Pal/Blueprint/UI/UserInterface/MainMenu/WBP_MainMenu_Money.WBP_MainMenu_Money_C'
local UPDATE=MONEY..':UpdateMoney'
local UTILITY='/Script/Pal.Default__PalUtility'
local WIDGETS='/Script/UMG.Default__WidgetBlueprintLibrary'
local TEXTBLOCK='/Script/UMG.TextBlock'
local KINDS={'CapturePower','HungerReduction','SwimSpeed','FoodDecayReduction','JumpPower','GliderSpeed','ClimbSpeed',
    'StatusAilmentResist','StaminaReduction','SphereHoming','ExpBonus','RainbowPassiveRate','MoveSpeed'}
local TE,TN=assert(SRC:match('effigies = (%d+)')),assert(SRC:match('notes = (%d+)'))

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
    function s:SetAutoSize(v) self.auto=v end
    return s end
local function canvas(name) local c=obj({name=name,children={}})
    function c:AddChildToCanvas(w) E.writes=E.writes+1;self.children[#self.children+1]=w;w.parent=self;w.Slot=slot({});return w.Slot end
    function c:GetChildrenCount() return #self.children end
    function c:GetChildAt(i) return self.children[i+1] end
    return c end
local function text(name) local t=obj({name=name,Font={size=16}})
    function t:SetText(v) E.writes=E.writes+1;self.text=v end
    function t:SetFont(f) self.font=f end
    return t end
-- a money row as the game makes it: coin and count in one canvas
local function moneyRow(name)
    local m=obj({name=name});local inner=canvas('CanvasPanel_12')
    local coin=obj({name='IconMoney'});m.Text_Money=text('Text_Money');m.coin=coin
    inner:AddChildToCanvas(coin);inner:AddChildToCanvas(m.Text_Money) -- the coin is no variable of the row (as in the game)
    m.WidgetTree=obj({name='WidgetTree'})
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
    w.root=root
    return w
end
-- the record: for each kind, a list of flag values
local function flags(values)
    return {Items={ForEach=function(_,fn) for i,v in ipairs(values) do fn(i,{get=function() return {Key='id'..i,Value=v} end}) end end}}
end
local function record(effigies,notes)
    local r=obj({})
    for _,k in ipairs(KINDS) do r['RelicObtainForInstanceFlag_'..k]=flags(effigies[k] or {}) end
    r.NoteObtainForInstanceFlag=flags(notes)
    return r
end

local function load()
    nextAddress=0
    E={jobs={},logs={},writes=0,record=nil,created={},moneyLoaded=true}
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
    E.pc=obj({})
    StaticFindObject=function(path)
        if path==UTILITY then return utility end
        if path==WIDGETS then return widgets end
        if path==TEXTBLOCK then return obj({}) end
        if path==UPDATE then return E.moneyLoaded and obj({}) or nil end
        error('unexpected find '..path)
    end
    StaticConstructObject=function(class,outer,name) assert(name=='PalishedCollectionTitle');return text(name) end
    NotifyOnNewObject=function(path,fn) assert(path==INVENTORY);E.notify=fn end
    RegisterHook=function(path,fn) assert(path==UPDATE and not E.hook,'one hook');E.hook=fn end
    local later=function(ms,fn) E.jobs[#E.jobs+1]={ms=ms,fn=fn} end
    assert(_G.load(SRC,'@collection_count.lua'))()(later)
    return E
end
-- runs the waiting jobs of one delay (100 or 600)
local function run(ms) local keep={} for _,j in ipairs(E.jobs) do if j.ms==ms then j.fn() else keep[#keep+1]=j end end
    for _,j in ipairs(E.jobs) do if j.ms~=ms then end end E.jobs=keep end
local function logged(t) local n=0 for _,l in ipairs(E.logs) do if l:find(t,1,true) then n=n+1 end end return n end
local function rows(w) local r={} for _,c in ipairs(w.root.children) do if c~=w.WBP_MainMenu_Money then r[#r+1]=c end end return r end
local function title(row) for _,c in ipairs(row.Text_Money.parent.children) do if c.name=='PalishedCollectionTitle' then return c.text end end end

-- 1. Load line; an inventory window gets two rows above its money, every kind of effigy added up, false flags left out
do
    load();assert(logged('[Palished] Loaded: effigies and notes picked up')==1,'load line')
    assert(TE~='0' and TN~='0','totals filled in')
    E.record=record({CapturePower={true,true,false,true},SwimSpeed={true},MoveSpeed={false}},{true,false,true})
    local w=window();E.notify(w);run(100)
    local r=rows(w);assert(#r==2,'two rows')
    local effigies,notes=r[1],r[2]
    assert(title(effigies)=='Effigies' and effigies.Text_Money.text=='4 / '..TE,'effigies: 3 Lifmunk + 1 other')
    assert(title(notes)=='Notes' and notes.Text_Money.text=='2 / '..TN,'notes: 2 of 3 flags true')
    -- the money's place, size, anchors and alignment, one and two rows (32 + 8) higher
    assert(notes.Slot.position.X==780 and notes.Slot.position.Y==415-40,'notes right above the money')
    assert(effigies.Slot.position.Y==415-80,'effigies above the notes')
    for _,x in ipairs(r) do
        assert(x.Slot.size.X==240 and x.Slot.size.Y==32 and x.Slot.alignment.X==1 and x.Slot.anchors.Minimum.X==0.5,'same box as the money')
        assert(x.coin.visibility==1,'coin hidden')
    end
    assert(w.WBP_MainMenu_Money.Text_Money.text==nil and w.WBP_MainMenu_Money.coin.visibility==nil,'the real money row untouched')
    assert(logged('Collection: effigies 4 / '..TE..', notes 2 / '..TN..' (effigies by kind: CapturePower 3, SwimSpeed 1)')==1,'result line')
    -- the 600 ms pass leaves the same window alone
    run(600);assert(#rows(w)==2 and #E.created==2,'no second pair')
    assert(logged('Collection:')==1,'one result line per window')
end

-- 2. UpdateMoney: our rows get their count back; the real money row is never written
do
    load();E.record=record({CapturePower={true}},{})
    local w=window();E.notify(w);run(100)
    local r=rows(w);assert(E.hook,'hook set once the money class is there')
    r[1].Text_Money.text='123456';E.hook({get=function() return r[1] end})
    assert(r[1].Text_Money.text=='1 / '..TE,'effigy count back after the game wrote money in it')
    local before=E.writes;E.hook({get=function() return w.WBP_MainMenu_Money end})
    assert(E.writes==before,'real money row not written')
    -- an object at the address of one of our rows, but named as the game's money row, is not ours
    local impostor=moneyRow('WBP_MainMenu_Money');impostor.address=r[2].address
    before=E.writes;E.hook({get=function() return impostor end});assert(E.writes==before,'name check')
    -- a row given back by the game is not written
    r[2].alive=false;before=E.writes;E.hook({get=function() return r[2] end});assert(E.writes==before,'dead row')
end

-- 3. Each new window gets its own pair; a window whose record is not there yet waits for the 600 ms pass
do
    load();E.record=record({},{true})
    local a=window();E.notify(a);run(100);run(600);assert(#rows(a)==2,'first window')
    local b=window();E.notify(b);run(100);run(600);assert(#rows(b)==2 and #E.created==4,'second window, its own pair')
    assert(rows(b)[2].Text_Money.text=='1 / '..TN and rows(b)[1].Text_Money.text=='0 / '..TE,'counts')
    E.record=nil
    local c=window();E.notify(c);run(100);assert(#rows(c)==0,'no record: nothing yet')
    E.record=record({},{});run(600);assert(#rows(c)==2,'made on the 600 ms pass')
end

-- 4. A class default is left alone; a window without its money row is left alone
do
    load();E.record=record({},{})
    local d=window({flags=0x10});E.notify(d);run(100);run(600);assert(#rows(d)==0,'class default')
    local w=window();w.WBP_MainMenu_Money.alive=false;E.notify(w);run(100);assert(#E.created==0,'no money row')
end

-- 5. An error is logged once and turns the count off until the game restarts
do
    load();E.fail='boom'
    local w=window();E.notify(w);run(100);run(600)
    assert(logged('ERROR collection count, off until the game restarts')==1,'one error line')
    E.fail=nil;E.record=record({},{})
    local v=window();E.notify(v);run(100);run(600);assert(#rows(v)==0,'stays off')
end

-- 6. The money class not loaded yet: rows still made, hook set at the next window that has it
do
    load();E.record=record({},{});E.moneyLoaded=false
    local w=window();E.notify(w);run(100);assert(#rows(w)==2 and not E.hook,'rows without the hook')
    E.moneyLoaded=true;local v=window();E.notify(v);run(100);assert(E.hook,'hook at the next window')
end

realprint=nil
io.stdout:write('collection count: all checks pass\n')
