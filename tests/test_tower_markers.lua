-- Behavioral harness: tower bosses on the compass and the map, driven through the real tower_markers.lua on a fake engine.
-- A game compass tower within 350 m gets the map's boss icon in its glyph's box (the leader's or the Pal with its
-- leader, as chosen), the "?" hidden, the blue check once that boss is beaten, then not asked again. boss_markers.lua's
-- own holders (same class) are left alone. A map tower keeps the game's glyph until its boss is beaten, then gets the
-- boss icon with the check, on the next frame. An unknown boss type keeps the glyph, said once; one glyph's error leaves
-- that glyph to the game; a map load forgets everything; the locations are searched at most every 10 s.
local root=arg[1] or './'
package.path=root..'Scripts/?.lua;'..package.path
local realprint=print
local SRC=assert(io.open(root..'Scripts/tower_markers.lua')):read('a')
local COMPASS_ICON='/Game/Pal/Blueprint/UI/UserInterface/InGame/Compass/WBP_IngameCompass_BossTower.WBP_IngameCompass_BossTower_C'
local MAP_ICON='/Game/Pal/Blueprint/UI/UserInterface/Map/WBP_Map_IconTower.WBP_Map_IconTower_C'
local ICON='/Game/Pal/Blueprint/UI/UserInterface/Map/WBP_Map_IconBoss.WBP_Map_IconBoss_C'
local WIDGETS='/Script/UMG.Default__WidgetBlueprintLibrary'
local UTILITY='/Script/Pal.Default__PalUtility'
local BOSS_TYPE='/Script/Pal.EPalBossType'
local TYPES={[1]='GrassBoss',[3]='ForestBoss',[13]='WorldTreeBoss'}

local E
local nextId=0
local class={GetAddress=function() return -1 end}
local function obj(t)
    t=t or {};nextId=nextId+1;t.id=nextId;t.alive=true
    function t:IsValid() return self.alive end
    function t:GetClass() assert(self.alive);return self.class or class end
    function t:HasAnyFlags(mask) assert(self.alive);return ((self.flags or 0)&mask)~=0 end
    function t:GetAddress() assert(self.alive);return self.id end
    return t
end
local function name(s) return {s=s,ToString=function(self) return self.s end} end
local function canvas()
    local c=obj({children={}})
    function c:AddChildToCanvas(w)
        self.children[#self.children+1]=w;w.parent=self
        local slot={}
        function slot:SetPosition(p) self.position=p end
        function slot:SetSize(s) self.size=s end
        function slot:SetLayout(l) self.layout=l end
        w.Slot=slot;return slot
    end
    return c
end
local function widget(t)
    t=obj(t)
    function t:SetVisibility(v) self.visibility=v end
    function t:GetVisibility() return self.visibility end
    function t:IsVisible() assert(self.alive);return self.visibility~=1 and self.visibility~=2 end
    function t:GetParent() return self.parent end
    return t
end
local function guid(a,b) return {A=a,B=b or 7,C=8,D=9} end
local function tower(kind,x) -- the tower actor
    local t=obj({BossType=kind});function t:K2_GetActorLocation() return {X=x*100,Y=0,Z=0} end;return t
end
local function location(id,t) return obj({ID=id,BossTower=t}) end
-- the game's compass glyph for a tower location, made by the compass
local function holder(id,x)
    local h=widget({MyLocationID=id,['Target Location']={X=x*100,Y=0,Z=0}})
    local box=canvas();local picture=widget({visibility=0});box:AddChildToCanvas(picture)
    picture.Slot.GetPosition=function() return {X=-24,Y=8} end;picture.Slot.GetSize=function() return {X=48,Y=48} end
    h.Image_Icon=picture;return h
end
-- the map's tower icon: its glyph in a canvas, then the button over it
local function mapIcon(t)
    local m=widget({BossTower=t})
    local box=canvas();m.Icon=widget({visibility=0});box:AddChildToCanvas(m.Icon)
    m.Icon.Slot.GetLayout=function() return {Offsets={Left=0,Top=0,Right=0,Bottom=0},Anchors={Minimum={X=0,Y=0},Maximum={X=1,Y=1}},Alignment={X=0.5,Y=0.5}} end
    m.Button=widget({});box:AddChildToCanvas(m.Button)
    return m
end
local function bossIcon()
    local i=widget({kind='boss'})
    i.Image_ClearMark=widget({visibility=4});i.Image_HiddenLocation=widget({visibility=0})
    function i:SetBoss(c,l,s,oc,os_,at,map) self.boss={c=c:ToString(),s=s:ToString(),oc=oc:ToString(),at=at,map=map:ToString()} end
    function i:SetRenderScale(s) self.scale=s end
    return i
end

local function load(choice)
    E={now=0,jobs={},notify={},all={},logs={},locations={},beaten={},records=0,searches=0,me={X=0,Y=0,Z=0}}
    print=function(s) E.logs[#E.logs+1]=tostring(s):gsub('\n$','') end
    os.clock=function() return E.now/1000 end
    FName=function(s) assert(type(s)=='string');return name(s) end
    NotifyOnNewObject=function(path,fn) assert((path==COMPASS_ICON or path==MAP_ICON) and not E.notify[path]);E.notify[path]=fn end
    FindAllOf=function(n)
        if n=='PalLocationPoint_BossTower' then E.searches=E.searches+1;return E.locations end
        return E.all[n] end
    local player=obj({});function player:K2_GetActorLocation() return {X=E.me.X,Y=E.me.Y,Z=E.me.Z} end
    local record=obj({TowerBossDefeatCount={Items={ForEach=function(self,fn)
        E.records=E.records+1
        for k,v in pairs(E.beaten) do fn(nil,{get=function() return {Key=name(k),Value=v} end}) end end}}})
    local utility=obj({})
    function utility:GetLocalPlayerController(c) assert(c.alive);return E.pc end
    function utility:GetPalmi(c) assert(c.alive);return player end
    function utility:GetLocalRecordData(c) assert(c.alive);return record end
    local widgets=obj({})
    function widgets:Create(context,class,pc)
        assert(context.alive and pc==E.pc and class==E.iconClass)
        if E.boom then error('Create refused') end
        local i=bossIcon();E.made=(E.made or 0)+1;return i
    end
    local enum=obj({});function enum:GetNameByValue(v) return name('EPalBossType::'..assert(TYPES[v],'no such value')) end
    E.pc=obj({});E.iconClass=obj({})
    local found={[WIDGETS]=widgets,[UTILITY]=utility,[BOSS_TYPE]=enum}
    local started=false
    StaticFindObject=function(path) assert(started,'asset lookup before the first tick');assert(not path:find('^/Game/'),'looked up by its /Game path: '..path);return found[path] end
    LoadAsset=function(path) assert(path==ICON);E.loads=(E.loads or 0)+1;return E.iconClass end
    RegisterLoadMapPreHook=function(fn) E.mapHook=fn end
    LoopInGameThreadWithDelay=function(ms,fn) assert(ms==1000 and not E.loop);E.loop=fn end
    local later=function(ms,fn) E.jobs[#E.jobs+1]={t=E.now+ms,fn=fn,seq=#E.jobs} end
    assert(_G.load(SRC,'@tower_markers.lua'))()(later,choice)
    started=true
    return E
end
local function advance(ms)
    local stop=E.now+ms
    while true do
        table.sort(E.jobs,function(a,b) if a.t~=b.t then return a.t<b.t end return a.seq<b.seq end)
        local j=E.jobs[1]
        local tick=E.tick or 1000 -- the loop's next pass; jobs due at the same time run first
        if j and j.t<=stop and j.t<=tick then table.remove(E.jobs,1);E.now=j.t;j.fn()
        elseif tick<=stop then E.now=tick;E.tick=tick+1000;E.loop()
        else break end
    end
    E.now=stop
end
local function logged(text) local n=0 for _,l in ipairs(E.logs) do if l:find(text,1,true) then n=n+1 end end return n end
local function iconIn(h) return h.Image_Icon.parent.children[2] end
local function new(path,o) E.notify[path](o);return o end

-- An address can become a different class without IsValid going false.
do
    load('leader')
    local m=new(MAP_ICON,mapIcon(tower(1,300)))
    local h=new(COMPASS_ICON,holder(guid(41),100))
    E.locations={location(guid(41),tower(1,100))}
    m.class,h.class=obj(),obj()
    local reads=0
    function m:IsVisible() reads=reads+1;return true end
    E.beaten={GrassBoss_Normal=2}
    advance(0);advance(1500)
    assert(reads==0 and not iconIn(h) and #m.Icon.parent.children==2,'no reads or writes on recycled glyphs')
    local active=new(MAP_ICON,mapIcon(tower(1,300)));advance(0)
    assert(#active.Icon.parent.children==3,'the next map still works')
end

-- 1. The compass: a tower far away keeps its glyph; within 350 m it gets the leader's icon, no check until beaten
do
    load('leader')
    assert(logged('[Palished] Loaded: tower bosses on the compass, and on the map once beaten (leader)')==1,'load line')
    local grass=tower(1,300)
    E.locations={location(guid(11),grass),location(guid(12),tower(3,2000))}
    local h=new(COMPASS_ICON,holder(guid(0,0),300)) -- made by the compass; its id is set in the same frame
    local mine=new(COMPASS_ICON,holder(guid(0x50616C69,0x73686564),100)) -- a field boss of boss_markers.lua
    h.MyLocationID=guid(11)
    E.me.X=-10000 -- 400 m away
    advance(1000);assert(not iconIn(h) and h.Image_Icon.visibility==0 and E.searches==0,'far: the game\'s glyph, nothing searched')
    E.me.X=0 -- 300 m
    advance(1000)
    local i=iconIn(h);assert(i and i.boss.c=='GrassBoss' and i.boss.oc=='GrassBoss' and i.boss.s=='None' and i.boss.at.X==30000,'the leader\'s icon, at the tower')
    assert(i.Slot.position.X==-24 and i.Slot.size.X==48 and i.scale.X==0.75 and i.visibility==3,'in the glyph\'s box, scaled, not clickable')
    assert(h.Image_Icon.visibility==1 and i.Image_HiddenLocation.visibility==1 and i.Image_ClearMark.visibility==1,'glyph and "?" hidden, no check')
    assert(not iconIn(mine) and mine.Image_Icon.visibility==0,'boss_markers\' holder left alone')
    assert(E.searches==1 and logged('compass icon made for GrassBoss')==1,'one search, one line')
    -- beaten in Hard: the check; then the record is not read again for it
    E.beaten={GrassBoss_Hard=1};advance(1000);assert(i.Image_ClearMark.visibility==3,'the check once beaten')
    local reads=E.records;advance(3000);assert(E.records==reads and E.made==1,'not asked again, made once')
    -- a beaten count of 0 is not a defeat
    local h2=new(COMPASS_ICON,holder(guid(0,0),2000));h2.MyLocationID=guid(12);E.beaten.ForestBoss=0;E.me.X=200000
    advance(1000);local i2=iconIn(h2);assert(i2 and i2.boss.c=='ForestBoss' and i2.Image_ClearMark.visibility==1,'count 0: no check')
end

-- 2. The duo, an unknown id searched again only after 10 s, an unknown boss type said once
do
    load('duo')
    assert(logged('(duo)')==1,'duo in the load line')
    local h=new(COMPASS_ICON,holder(guid(0,0),100));h.MyLocationID=guid(21)
    advance(1000);assert(not iconIn(h) and E.searches==1,'unknown id: searched once')
    E.locations={location(guid(21),tower(1,100))}
    advance(5000);assert(not iconIn(h) and E.searches==1,'not again before 10 s')
    advance(5000);assert(iconIn(h) and iconIn(h).boss.c=='GYM_ElecPanda_Otomo' and E.searches==2,'then found: the Pal with its leader')
    local w=new(COMPASS_ICON,holder(guid(0,0),100));w.MyLocationID=guid(22)
    E.locations[#E.locations+1]=location(guid(22),tower(13,100));advance(10000)
    assert(not iconIn(w) and w.Image_Icon.visibility==0 and logged('no icon known for WorldTreeBoss')==1,'unknown boss type: the glyph, said once')
    advance(20000);assert(logged('no icon known for WorldTreeBoss')==1,'said once')
end

-- 3. The map: the glyph until beaten, then the boss icon with the check, over the glyph, under the button's clicks
do
    load('leader')
    local grass,forest=tower(1,300),tower(3,900)
    E.beaten={GrassBoss_Normal=2}
    local a=new(MAP_ICON,mapIcon(grass));local b=new(MAP_ICON,mapIcon(forest))
    advance(0)
    local i=a.Icon.parent.children[3]
    assert(i and i.boss.c=='GrassBoss' and i.Image_ClearMark.visibility==3 and i.Image_HiddenLocation.visibility==1,'beaten: the boss icon with its check, the next frame')
    assert(a.Icon.visibility==1 and i.Slot.layout.Anchors.Maximum.X==1 and i.visibility==3,'over the glyph, at its place, clicks go to the button')
    assert(#b.Icon.parent.children==2 and b.Icon.visibility==0,'not beaten: the game\'s glyph')
    E.beaten.ForestBoss_Normal=1;advance(1000)
    assert(b.Icon.parent.children[3] and b.Icon.parent.children[3].boss.c=='ForestBoss' and b.Icon.visibility==1,'beaten later: dressed at the next tick')
    advance(3000);assert(#a.Icon.parent.children==3 and #b.Icon.parent.children==3,'made once each')
    -- a map icon that exists at load (mod reloaded in a game) is found by the load pass
    load('leader');E.beaten={GrassBoss=1};local c=mapIcon(tower(1,10));E.all.WBP_Map_IconTower_C={c}
    advance(2000);assert(c.Icon.parent.children[3] and c.Icon.visibility==1,'found at load')
end

-- 4. One glyph's error leaves it to the game, the rest goes on; a dead glyph is let go; a map load forgets everything
do
    load('leader')
    E.locations={location(guid(41),tower(1,100)),location(guid(42),tower(3,100))}
    local h=new(COMPASS_ICON,holder(guid(41),100))
    E.boom=true;advance(1000);E.boom=false
    assert(not iconIn(h) and h.Image_Icon.visibility==0 and logged('ERROR tower bosses, a glyph left to the game: ')==1,'its error: the game\'s glyph')
    advance(3000);assert(not iconIn(h) and logged('ERROR tower bosses')==1,'not tried again, said once')
    local h2=new(COMPASS_ICON,holder(guid(42),100));advance(1000);assert(iconIn(h2),'the next glyph still made')
    h2.alive=false;advance(1000)
    assert(logged('ERROR tower bosses')==1,'dead dressed holder never reaches the defeat record')
    E.mapHook();E.locations={}
    local h3=new(COMPASS_ICON,holder(guid(41),100));advance(1000)
    assert(not iconIn(h3) and E.searches==2,'after a map load: the towers searched again')
end

-- A collected nested icon must not be updated after its entry is discarded.
do
    load('leader')
    E.locations={location(guid(51),tower(1,100))}
    local h=new(COMPASS_ICON,holder(guid(51),100));advance(1000)
    local i=iconIn(h);assert(i)
    local reads=E.records
    i.alive=false
    i.Image_ClearMark.SetVisibility=function() error('write through dead icon') end
    E.beaten.GrassBoss=1
    advance(1000)
    assert(E.records==reads and logged('ERROR')==0,'discarded icon never read or written')
end

-- The next-frame task must ignore a glyph that still looks valid after travel.
do
    load('leader')
    E.beaten={GrassBoss_Normal=1}
    local old=new(MAP_ICON,mapIcon(tower(1,300)))
    E.mapHook();advance(0)
    assert(not E.made and old.Icon.visibility==0 and logged('ERROR')==0,'no deferred write to the old map')
end

-- The map makes a batch of icons together and can keep all of them alive while closed.
do
    load('leader')
    local batch={}
    for i=1,8 do batch[i]=new(MAP_ICON,mapIcon(tower(i<=4 and 1 or 3,i))) end
    E.beaten={GrassBoss_Normal=1}
    E.loop() -- the periodic tick can arrive just before the queued opening pass
    advance(0)
    assert(E.records==1 and E.made==4,'one record read shared by all eight towers on opening')
    for _,m in ipairs(batch) do m.visibility=1 end
    E.beaten.ForestBoss_Normal=1
    advance(3000)
    assert(E.records==1 and E.made==4,'no record reads or new portraits while closed')
    for _,m in ipairs(batch) do m.visibility=0 end
    advance(1000)
    assert(E.records==2 and E.made==8 and logged('ERROR')==0,'refresh reused widgets after reopening')
end

-- Skip templates, hidden widgets and missing towers before asking for player data.
do
    load('leader')
    E.beaten={GrassBoss_Normal=1}
    E.locations={location(guid(71),tower(1,100))}
    for _,flag in ipairs({0x10,0x20}) do
        local m=mapIcon(tower(1,100));m.flags=flag;new(MAP_ICON,m)
        local h=holder(guid(71),100);h.flags=flag;new(COMPASS_ICON,h)
    end
    local hidden=new(MAP_ICON,mapIcon(tower(1,100)));hidden.visibility=2
    local late=new(MAP_ICON,mapIcon(nil))
    advance(1000)
    assert(E.records==0 and not E.made and E.searches==0 and logged('ERROR')==0)
    late.BossTower=tower(1,100);advance(1000)
    assert(E.records==1 and late.Icon.visibility==1,'a late tower can still be dressed')
end

-- A pending first frame and the startup scan both belong to the old world.
do
    load('leader')
    E.beaten={GrassBoss_Normal=1}
    local old=new(MAP_ICON,mapIcon(tower(1,100)))
    E.all.WBP_Map_IconTower_C={old}
    E.mapHook()
    local fresh=mapIcon(tower(1,200));fresh.id=old.id;new(MAP_ICON,fresh)
    advance(0)
    assert(E.records==1 and fresh.Icon.visibility==1,'new world does not wait for an old batch')
    advance(2000)
    assert(old.Icon.visibility==0 and E.made==1 and logged('ERROR')==0,'old startup scan skipped')
end

realprint('tower_markers: all checks passed')
