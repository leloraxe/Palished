-- Behavioral harness: compass and world map supply markers, driven through the real supply_markers.lua on a fake engine.
-- A marker gets the crate picture when a crate model carries its LocationId, or a crate or a falling capsule
-- lies within 15 m; the meteorite picture when a meteorite or a falling meteor lies within 15 m; otherwise it
-- is never written. A world map icon is judged the same way, from its LocationID and its location point.
-- The pictures are the real files of Icons/, opened from the script's own path.
local root=arg[1] or './'
package.path=root..'Scripts/?.lua;'..package.path -- palished.lua, which the module shares
local realprint,realopen=print,io.open
local PATHFILE=root..'Scripts/supply_markers.lua'
local SRC=assert(realopen(PATHFILE)):read('a')
local ICON='/Game/Pal/Blueprint/UI/UserInterface/InGame/Compass/WBP_IngameCompass_Supply.WBP_IngameCompass_Supply_C'
local MAPICON='/Game/Pal/Blueprint/UI/UserInterface/Map/WBP_Map_IconSupply.WBP_Map_IconSupply_C'
local CRATE='/Game/Pal/Blueprint/MapObject/Supply/BP_MapObject_SupplyDrop.BP_MapObject_SupplyDrop_C'
local CAPSULE='/Game/Pal/Blueprint/Supply/BP_SupplyDropActor_Capsule.BP_SupplyDropActor_Capsule_C'
local ROCK='/Game/Pal/Blueprint/MapObject/Object/BP_MapObject_MeteorDrop_Damagable.BP_MapObject_MeteorDrop_Damagable_C'
local FALLING='/Game/Pal/Blueprint/Supply/BP_SupplyDropActor_Meteor.BP_SupplyDropActor_Meteor_C'
local MODEL='/Script/Pal.PalMapObjectSupplyStorageModel'
local BOXPATH='/Game/Pal/Texture/UI/InGame/T_icon_compass_02.T_icon_compass_02'
local RENDERING='/Script/Engine.Default__KismetRenderingLibrary'
local LOADED='[Palished] Loaded: supply drop pictures on the compass and the map (bandit crate, meteorite)'
local CRATE_LINE='[Palished] Compass: supply crate marker drawn'
local ROCK_LINE='[Palished] Compass: meteorite marker drawn'
local MAP_CRATE_LINE='[Palished] Map: supply crate icon drawn'
local MAP_ROCK_LINE='[Palished] Map: meteorite icon drawn'

local function copy(t) local c={} for k,v in pairs(t) do c[k]=type(v)=='table' and copy(v) or v end return c end

local E -- the fake engine of the running case
local nextId=0
local class={GetAddress=function() return -1 end}
local function obj(t)
    t=t or {};nextId=nextId+1;t.id=nextId;t.alive=true;t.flags=t.flags or 0
    function t:IsValid() return self.alive end
    function t:GetClass() assert(self.alive);return self.class or class end
    function t:GetAddress() assert(self.alive,'address of a dead object') return self.id end
    function t:HasAnyFlags(m) assert(self.alive and math.type(m)=='integer') return self.flags&m~=0 end
    return t
end
local function guid(a,b,c,d) return {A=a,B=b,C=c,D=d} end
local function at(x,y) return {X=x,Y=y,Z=500} end

-- a marker as the game builds it: native icon, meteor texture
local function marker(id,place,flags)
    local image=obj({Brush={ResourceObject=E.meteor}})
    function image:SetBrushFromTexture(t,match)
        assert(self.alive and t and t.alive,'bad texture');assert(match==false,'icon size must be kept')
        E.writes[#E.writes+1]='brush';self.Brush.ResourceObject=t
    end
    local m=obj({flags=flags,MyLocationID=id,Image_Icon=image})
    m['Target Location']=place or {X=0,Y=0,Z=0}
    return m
end
-- a world map icon as the game builds it: image Icon, the location id and point given by the map's Setup.
-- place=false: no location point; place='throw': reading the point fails
local function mapIcon(id,place,flags)
    local image=obj({Brush={ResourceObject=E.meteor}})
    function image:SetBrushFromTexture(t,match)
        assert(self.alive and t and t.alive,'bad texture');assert(match==false,'icon size must be kept')
        E.writes[#E.writes+1]='map brush';self.Brush.ResourceObject=t
    end
    local m=obj({flags=flags,LocationID=id,Icon=image,place=place})
    function m:GetLocationPoint()
        assert(self.alive)
        if self.place=='throw' then error('no GetLocationPoint') end
        if not self.place then return nil end
        local point=obj({place=self.place})
        function point:GetLocation() assert(self.alive);return copy(self.place) end
        return point
    end
    return m
end
local function actor(place)
    local c=obj({place=place})
    function c:K2_GetActorLocation() assert(self.alive);return copy(self.place) end
    return c
end

-- load the real module on a fresh fake engine. opts.chunk: the script path the module sees;
-- opts.refuse: the engine refuses the pictures; opts.nobox: the game's box cannot be found
local function load(opts)
    opts=opts or {}
    E={now=0,jobs={},notify={},all={},writes={},logs={},imports={},opened={},meteor=obj({name='T_icon_compass_16'}),
       box=obj({name='T_icon_compass_02'}),loads=0}
    print=function(s) E.logs[#E.logs+1]=tostring(s):gsub('\n$','') end
    io.open=function(path,mode)
        E.opened[#E.opened+1]=path
        return realopen((path:gsub('\\','/')),mode)
    end
    NotifyOnNewObject=function(path,fn) assert(not E.notify[path],'one notice per class');E.notify[path]=fn end
    RegisterLoadMapPreHook=function(fn) assert(not E.travel);E.travel=fn end
    FindAllOf=function(name) E.finds=(E.finds or 0)+1;return E.all[name] end
    local lib=obj({})
    function lib:ImportFileAsTexture2D(context,file)
        assert(context and context.alive,'world context');assert(type(file)=='string')
        E.imports[#E.imports+1]=file
        if opts.refuse then return nil end
        local t=obj({file=file});E.pictures=E.pictures or {};E.pictures[file:match('[^/\\]+$')]=t;return t
    end
    -- the location manager, as the compass's GetVisibleIcons asks it: the point of an id, and its place
    E.points={};E.hooks={};E.registers=0
    local utility=obj({})
    function utility:GetLocationManager(context)
        assert(context and context.alive,'world context');if opts.nomanager then error('no location manager') end
        local manager=obj({})
        function manager:GetLocationPoint(id)
            assert(type(id)=='table' and id.A and id.D,'a FGuid as a table')
            local place=E.points[id.A..'-'..id.B..'-'..id.C..'-'..id.D];if not place then return nil end
            local point=obj({});function point:GetLocation() return copy(place) end;return point
        end
        return manager
    end
    E.utility=utility
    RegisterHook=function(path,fn) E.registers=E.registers+1
        if E.unloaded then error('no UFunction with the specified name was found') end
        assert(not E.hooks[path],'one hook per function');E.hooks[path]=fn end
    StaticFindObject=function(path)
        if path=='/Script/Pal.Default__PalUtility' then return utility end
        if path==RENDERING then return lib end
        assert(path==BOXPATH,'unexpected find '..path)
        if opts.nobox then return nil end
        return E.box
    end
    LoadAsset=function(path) assert(path==BOXPATH);assert(not E.inHook,'nothing loaded inside the game\'s call')
        E.loads=E.loads+1;if opts.loadbox then return E.box end return nil end
    local later=function(ms,fn)
        assert(math.type(ms)=='integer' and ms>=0)
        E.jobs[#E.jobs+1]={t=E.now+ms,fn=fn,seq=#E.jobs}
    end
    local mod=assert(_G.load(SRC,'@'..(opts.chunk or PATHFILE)))()
    E.api=mod(later)
    return E
end
local function advance(ms)
    local stop=E.now+ms
    while true do
        table.sort(E.jobs,function(a,b) if a.t~=b.t then return a.t<b.t end return a.seq<b.seq end)
        local j=E.jobs[1]
        if not j or j.t>stop then break end
        table.remove(E.jobs,1);E.now=j.t
        -- main.lua's later(): an error is logged, never thrown into the game
        local ok,err=pcall(j.fn)
        if not ok then E.logs[#E.logs+1]='[Palished] ERROR '..tostring(err) end
    end
    E.now=stop
end
local function announce(path,o) E.notify[path](o) end
local function logged(line) local n=0 for _,l in ipairs(E.logs) do if l==line then n=n+1 end end return n end
local function loggedLike(text) local n=0 for _,l in ipairs(E.logs) do if l:find(text,1,true) then n=n+1 end end return n end
local function shows(m,name) local r=(m.Image_Icon or m.Icon).Brush.ResourceObject return r and r.file and r.file:match('[^/\\]+$')==name end
local function isCrate(m) return shows(m,'supply-crate.png') end
local function isRock(m) return shows(m,'supply-meteorite.png') end
local function isGame(m) return (m.Image_Icon or m.Icon).Brush.ResourceObject==E.meteor end
local function clean() E.writes={} end

-- 0. the shipped pictures exist, 64 x 64 PNG, next to the scripts
for _,name in ipairs({'supply-crate.png','supply-meteorite.png'}) do
    local f=assert(realopen(root..'Icons/'..name,'rb'),'missing Icons/'..name);local head=f:read(24);f:close()
    assert(head:sub(1,8)=='\137PNG\r\n\26\n','not a PNG: '..name)
    local w=head:byte(17)<<24|head:byte(18)<<16|head:byte(19)<<8|head:byte(20)
    local h=head:byte(21)<<24|head:byte(22)<<16|head:byte(23)<<8|head:byte(24)
    assert(w==64 and h==64,name..' is 64 x 64')
end

-- A foreign object can pass IsValid on a retained handle, both before
-- the first timer and between refreshes. Never re-register it on retry.
for _,elapsed in ipairs({0,250}) do
    load()
    local id,place=guid(6,1,2,3),at(6000,8000)
    local bad,good=mapIcon(id,place),mapIcon(id,place)
    local rock,model=actor(place),obj({LocationId=id})
    announce(MAPICON,bad);announce(ROCK,rock);announce(MODEL,model)
    advance(elapsed)
    local reads=0
    bad.class,rock.class,model.class=obj(),obj(),obj()
    function bad:GetLocationPoint() reads=reads+1 end
    function rock:K2_GetActorLocation() reads=reads+1;return place end
    announce(MAPICON,good);advance(2000)
    assert(reads==0 and isGame(good),'ignore recycled marker, actor and model')
    announce(ROCK,actor(place));advance(500)
    assert(isRock(good),'the live marker still works')
end

-- 1. crate by its model's LocationId, meteorite by the rock at its place; a third marker is never written
do
    load()
    assert(logged(LOADED)==1,'load line')
    local crate=marker(guid(1,2,3,4));local rock=marker(guid(9,9,9,9),at(50000,50000))
    local other=marker(guid(7,7,7,7),at(-90000,10000))
    announce(ICON,crate);announce(ICON,rock);announce(ICON,other)
    announce(MODEL,obj({LocationId=guid(1,2,3,4)}))
    announce(ROCK,actor(at(50000+800,50000-900)))
    advance(2000)
    assert(isCrate(crate),'crate picture');assert(isRock(rock),'meteorite picture');assert(isGame(other),'no match: game icon')
    assert(#E.writes==2,'one write per matched marker')
    assert(logged(CRATE_LINE)==1 and logged(ROCK_LINE)==1,'one line each')
    assert(#E.imports==2 and E.imports[1]:find('/Icons/supply-crate.png',1,true) and E.imports[2]:find('/Icons/supply-meteorite.png',1,true),'pictures read from the mod folder')
    assert(loggedLike('Compass: picture loaded')==2,'one load line per picture')
    clean();announce(MODEL,obj({LocationId=guid(5,5,5,5)}));advance(2000)
    assert(#E.writes==0,'nothing rewritten')
    assert(E.finds==7,'FindAllOf only in the load pass')
end

-- 2. a crate actor near the marker; the marker learns its place on the compass's first tick
do
    load()
    local m=marker(guid(0,0,0,0))
    announce(ICON,m);advance(200)
    m['Target Location']=at(100000,-20000)
    announce(CRATE,actor(at(100000+1000,-20000+1100)));advance(400) -- 14.9 m flat
    assert(isGame(m),'not before the actor is ready (500 ms)')
    advance(100)
    assert(isCrate(m),'crate actor within 15 m')
end

-- 3. falling: a capsule makes a crate, a falling meteor a meteorite; 15.01 m is too far
do
    load()
    local a=marker(guid(1,0,0,0),at(10,10));local b=marker(guid(2,0,0,0),at(200000,10))
    announce(ICON,a);announce(ICON,b)
    announce(CRATE,actor(at(10+1500,10+60)));announce(ROCK,actor(at(200000+1500,10+60)))
    advance(2000)
    assert(isGame(a) and isGame(b) and #E.writes==0,'15.01 m away does not count')
    announce(CAPSULE,obj({TargetLocation=at(-1000,600)}));announce(FALLING,obj({TargetLocation=at(200000,-1400)}))
    advance(500)
    assert(isCrate(a) and isRock(b),'falling capsule and falling meteor')
end

-- 3b. the minimap asks what fell at a place: the crate, the meteorite, nothing far or at the origin; its picture files
do
    load()
    announce(CRATE,actor(at(10,10)));announce(FALLING,obj({TargetLocation=at(90000,-1400)}))
    advance(600)
    assert(E.api.kindAt(at(500,10))=='crate' and E.api.kindAt(at(90000,-1000))=='meteor','the crate and the meteorite near')
    assert(E.api.kindAt(at(50000,0))==nil and E.api.kindAt(at(0,0))==nil and E.api.kindAt(nil)==nil,'nothing far, at the origin or unknown')
    assert(E.api.files.crate=='supply-crate.png' and E.api.files.meteor=='supply-meteorite.png','its picture files')
end

-- 4. what fell is known first, the marker later: the marker's own pass paints it
do
    load()
    announce(MODEL,obj({LocationId=guid(3,1,4,1)}));announce(ROCK,actor(at(700,700)));advance(600)
    local m=marker(guid(3,1,4,1));local r=marker(guid(8,0,0,0),at(0,700))
    announce(ICON,m);announce(ICON,r);advance(199)
    assert(isGame(m) and isGame(r),'not before 200 ms')
    advance(1)
    assert(isCrate(m) and isRock(r),'painted at the marker pass')
end

-- 5. a gone crate or rock, a dead model, mark nothing new
do
    load()
    local c=actor(at(500,500));local r=actor(at(-500,-500));local model=obj({LocationId=guid(8,8,8,8)})
    announce(CRATE,c);announce(ROCK,r);announce(MODEL,model);advance(600)
    c.alive=false;r.alive=false;model.alive=false
    local a=marker(guid(8,8,8,8),at(500,500));local b=marker(guid(6,0,0,0),at(-500,-500))
    announce(ICON,a);announce(ICON,b);advance(2000)
    assert(isGame(a) and isGame(b) and #E.writes==0,'dead things are forgotten')
end

-- 6. the game puts its meteor back: painted again once, no second line, no second import
do
    load()
    local m=marker(guid(4,4,4,4));announce(ICON,m);announce(MODEL,obj({LocationId=guid(4,4,4,4)}))
    advance(2000);assert(isCrate(m))
    m.Image_Icon.Brush.ResourceObject=E.meteor;clean()
    announce(MODEL,obj({LocationId=guid(6,6,6,6)}));advance(600)
    assert(isCrate(m) and #E.writes==1,'repainted with one write')
    assert(logged(CRATE_LINE)==1 and #E.imports==1,'no second line, no second import')
end

-- 7. mod loaded mid-game: the load pass finds markers, models and all four kinds of things
do
    load()
    local ms={}
    for i,p in ipairs({{-300,-300},{3000,0},{6000,0},{9000,0},{12000,0}}) do ms[i]=marker(guid(i,9,9,9),at(p[1],p[2])) end
    E.all.WBP_IngameCompass_Supply_C=ms
    E.all.PalMapObjectSupplyStorageModel={obj({LocationId=guid(1,9,9,9)})}
    E.all.BP_MapObject_SupplyDrop_C={actor(at(3000,100))}
    E.all.BP_SupplyDropActor_Capsule_C={obj({TargetLocation=at(6000,100)})}
    E.all.BP_MapObject_MeteorDrop_Damagable_C={actor(at(9000,100))}
    E.all.BP_SupplyDropActor_Meteor_C={obj({TargetLocation=at(12000,100)})}
    advance(999);for _,m in ipairs(ms) do assert(isGame(m),'not before one second') end
    advance(1)
    assert(isCrate(ms[1]) and isCrate(ms[2]) and isCrate(ms[3]) and isRock(ms[4]) and isRock(ms[5]),'found by the load pass')
end

-- 8. class default objects and archetypes are ignored, whatever they hold
do
    load()
    announce(ICON,marker(guid(1,2,3,4),nil,0x10));announce(ICON,marker(guid(1,2,3,4),nil,0x20))
    announce(MODEL,obj({LocationId=guid(1,2,3,4)}))
    announce(MODEL,obj({LocationId=guid(5,6,7,8),flags=0x10}))
    local m=marker(guid(5,6,7,8));announce(ICON,m)
    local cdoRock=actor(at(40,40));cdoRock.flags=0x10;announce(ROCK,cdoRock)
    local n=marker(guid(2,0,0,0),at(40,40));announce(ICON,n)
    advance(2000)
    assert(#E.writes==0,'nothing written for a default object, nor from a default model or actor')
end

-- 9. blank ids never match; an unknown place is not the world origin
do
    load()
    local m=marker(guid(0,0,0,0),at(0,0))
    announce(ICON,m);announce(MODEL,obj({LocationId=guid(0,0,0,0)}))
    announce(ROCK,actor(at(100,-100)));advance(2000)
    assert(isGame(m) and #E.writes==0,'blank id and unknown place: untouched')
    m['Target Location']=at(300,-300);announce(MODEL,obj({LocationId=guid(1,0,0,0)}));advance(600)
    assert(isRock(m),'once the place is known, the rock counts')
end

-- 10. pictures missing from the mod folder: crate falls back to the game's box, the meteorite keeps the game's
-- meteor; each absence is said once and the disk is not asked again
do
    load({chunk='/nowhere/Palished/Scripts/supply_markers.lua'})
    local a=marker(guid(1,2,3,4));local b=marker(guid(4,3,2,1));local r=marker(guid(5,0,0,0),at(1,1))
    announce(ICON,a);announce(ICON,b);announce(ICON,r)
    announce(MODEL,obj({LocationId=guid(1,2,3,4)}));announce(MODEL,obj({LocationId=guid(4,3,2,1)}));announce(ROCK,actor(at(1,1)))
    advance(2000)
    assert(a.Image_Icon.Brush.ResourceObject==E.box and b.Image_Icon.Brush.ResourceObject==E.box,'game box for crates')
    assert(isGame(r),'meteorite keeps the game meteor')
    assert(#E.imports==0,'nothing imported')
    assert(loggedLike('supply-crate.png not found')==1 and loggedLike('supply-meteorite.png not found')==1,'said once each')
    assert(#E.opened==2,'the disk is asked once per picture')
    assert(logged(CRATE_LINE)==2 and logged(ROCK_LINE)==0,'lines')
end

-- 11. the engine refuses the pictures: same fallbacks, said once
do
    load({refuse=true})
    local a=marker(guid(1,2,3,4));local r=marker(guid(5,0,0,0),at(1,1))
    announce(ICON,a);announce(ICON,r);announce(MODEL,obj({LocationId=guid(1,2,3,4)}));announce(ROCK,actor(at(1,1)))
    advance(2000)
    announce(ICON,marker(guid(1,2,3,4)));advance(2000)
    assert(a.Image_Icon.Brush.ResourceObject==E.box and isGame(r),'fallbacks')
    assert(#E.imports==2 and loggedLike('the engine refused')==2,'one try per picture')
end

-- 12. no picture and no box: an error line naming the box, no write
do
    load({refuse=true,nobox=true})
    local a=marker(guid(1,2,3,4));announce(ICON,a);announce(MODEL,obj({LocationId=guid(1,2,3,4)}))
    advance(2000)
    assert(isGame(a) and #E.writes==0 and E.loads>0,'no write')
    assert(loggedLike('ERROR')>0 and loggedLike('Box texture unavailable')>0,'error names the texture')
end

-- 13. a picture collected by the engine is imported again from the same file, without a new load line
do
    load()
    local a=marker(guid(1,2,3,4));announce(ICON,a);announce(MODEL,obj({LocationId=guid(1,2,3,4)}))
    advance(2000);assert(isCrate(a) and #E.imports==1)
    E.pictures['supply-crate.png'].alive=false
    local b=marker(guid(2,2,2,2));announce(ICON,b);announce(MODEL,obj({LocationId=guid(2,2,2,2)}))
    advance(2000)
    assert(isCrate(b) and #E.imports==2 and E.imports[1]==E.imports[2],'same file again')
    assert(loggedLike('Compass: picture loaded')==1,'one load line')
    clean();advance(2000);assert(#E.writes==0,'nothing more without a new notice')
end

-- 14. a marker that dies is forgotten; its address may come back as a new marker and be judged anew
do
    load()
    local m=marker(guid(1,2,3,4));announce(ICON,m);announce(MODEL,obj({LocationId=guid(1,2,3,4)}))
    advance(2000);assert(isCrate(m))
    m.alive=false
    local again=marker(guid(1,2,3,4));again.id=m.id
    announce(ICON,again);advance(2000)
    assert(isCrate(again) and logged(CRATE_LINE)==2,'new marker at a reused address is painted and logged')
end

-- 15. a Windows script path gives a Windows picture path
do
    local dir=root:gsub('/+$','')
    load({chunk=dir..'\\Scripts\\supply_markers.lua'})
    local a=marker(guid(1,2,3,4));announce(ICON,a);announce(MODEL,obj({LocationId=guid(1,2,3,4)}))
    advance(2000)
    assert(isCrate(a) and E.imports[1]==dir..'\\Icons\\supply-crate.png','backslashes kept: '..tostring(E.imports[1]))
end

-- 16. world map: crate by the model carrying its LocationID, meteorite by the rock at its location point;
-- a third icon is never written; one line each, prefixed Map
do
    load()
    local crate=mapIcon(guid(1,2,3,4),at(-70000,3000));local rock=mapIcon(guid(9,9,9,9),at(50000,50000))
    local other=mapIcon(guid(7,7,7,7),at(-90000,10000))
    announce(MAPICON,crate);announce(MAPICON,rock);announce(MAPICON,other)
    announce(MODEL,obj({LocationId=guid(1,2,3,4)}))
    announce(ROCK,actor(at(50000+800,50000-900)))
    advance(2000)
    assert(isCrate(crate) and isRock(rock) and isGame(other),'map pictures')
    assert(#E.writes==2 and E.writes[1]=='map brush','written into the map icon only')
    assert(logged(MAP_CRATE_LINE)==1 and logged(MAP_ROCK_LINE)==1,'one Map line each')
    assert(logged(CRATE_LINE)==0 and logged(ROCK_LINE)==0,'no Compass line')
end

-- 17. the same meteorite on the compass and the map: both painted, the picture imported once
do
    load()
    local c=marker(guid(5,5,5,5),at(1000,1000));local m=mapIcon(guid(5,5,5,5),at(1000,1000))
    announce(ROCK,actor(at(1200,900)));advance(500)
    announce(ICON,c);announce(MAPICON,m);advance(2000)
    assert(isRock(c) and isRock(m),'both')
    assert(#E.imports==1,'one import for both')
    assert(logged(ROCK_LINE)==1 and logged(MAP_ROCK_LINE)==1,'a line each')
end

-- 18. a map icon without a location point counts by its id only; a failing read is said once and
-- breaks neither the id nor the compass
do
    load()
    local none=mapIcon(guid(0,0,0,0),false);local bad=mapIcon(guid(0,0,0,0),'throw')
    local badCrate=mapIcon(guid(3,3,3,3),'throw');local c=marker(guid(8,0,0,0),at(400,400))
    announce(MAPICON,none);announce(MAPICON,bad);announce(MAPICON,badCrate);announce(ICON,c)
    announce(ROCK,actor(at(0,0)));announce(ROCK,actor(at(400,400)));announce(MODEL,obj({LocationId=guid(3,3,3,3)}))
    advance(2000)
    assert(isGame(none) and isGame(bad),'no place, blank id: untouched')
    assert(isCrate(badCrate),'id still counts')
    assert(isRock(c),'compass unharmed')
    assert(loggedLike("Map: a supply icon's place could not be read")==1,'said once')
    assert(loggedLike('ERROR')==0,'no error line')
end

-- 19. mod loaded mid-game: the load pass finds map icons too; a map icon default object is ignored
do
    load()
    local a=mapIcon(guid(1,9,9,9),at(-300,-300));local b=mapIcon(guid(2,9,9,9),at(9000,0))
    E.all.WBP_Map_IconSupply_C={a,b,mapIcon(guid(1,9,9,9),at(-300,-300),0x10)}
    E.all.PalMapObjectSupplyStorageModel={obj({LocationId=guid(1,9,9,9)})}
    E.all.BP_MapObject_MeteorDrop_Damagable_C={actor(at(9000,100))}
    advance(999);assert(isGame(a) and isGame(b),'not before one second')
    advance(1)
    assert(isCrate(a) and isRock(b) and #E.writes==2,'found by the load pass; default object ignored')
end

-- 20. painted in the frame the marker is set up (PK, 2026-12-10: "load up" against the vanilla's instant), before the
--     game shows it: the hooks go in at the markers' first notices; the crate model and the rock are remembered at
--     their own notices; the compass's SetupTexture, its place read from the location manager as its first tick
--     would, and the map's Setup paint with no timer run; other map icons are left at one table look
do
    local COMPASS_SETUP=ICON..':SetupTexture'
    local MAP_SETUP='/Game/Pal/Blueprint/UI/WorldMap/IconWidgets/WBP_WorldMap_IconBase_NoDesign.WBP_WorldMap_IconBase_NoDesign_C:Setup'
    load()
    local supplyClass=obj({});local otherClass=obj({})
    local function classed(m,c) m.classAsked=0;function m:GetClass() self.classAsked=self.classAsked+1;return c end;return m end
    -- what fell is announced, then its marker in the same frame
    announce(MODEL,obj({LocationId=guid(4,4,4,4)}));announce(ROCK,actor(at(30000,30000)))
    local crate=marker(guid(4,4,4,4));local rock=marker(guid(5,5,5,5));E.points['5-5-5-5']=at(30000+500,30000)
    announce(ICON,crate);announce(ICON,rock)
    assert(E.hooks[COMPASS_SETUP],'compass hook put in at the first marker\'s notice')
    E.hooks[COMPASS_SETUP]({get=function() return crate end});E.hooks[COMPASS_SETUP]({get=function() return rock end})
    assert(isCrate(crate) and isRock(rock) and E.now==0,'painted in SetupTexture, before the compass shows them')
    assert(rock['Target Location'].X==0,'the place read, not written')
    -- the map
    local a=classed(mapIcon(guid(4,4,4,4),at(0,0)),supplyClass);local b=classed(mapIcon(guid(6,0,0,0),at(30000,30000+900)),supplyClass)
    announce(MAPICON,a);announce(MAPICON,b)
    assert(E.hooks[MAP_SETUP],'map hook put in at the first map icon\'s notice')
    E.hooks[MAP_SETUP]({get=function() return a end});E.hooks[MAP_SETUP]({get=function() return b end})
    assert(isCrate(a) and isRock(b) and E.now==0,'painted in the map icon\'s Setup')
    -- another map icon (a fast travel statue) goes through the same Setup: looked up, not asked anything
    local other=classed(mapIcon(guid(4,4,4,4),at(0,0)),otherClass);E.hooks[MAP_SETUP]({get=function() return other end})
    assert(isGame(other) and other.classAsked==0,'another map icon: one table look')
    -- an icon of another class made at the address of a supply icon never set up: not painted
    local ghost=classed(mapIcon(guid(4,4,4,4),at(0,0)),supplyClass);announce(MAPICON,ghost)
    local impostor=classed(mapIcon(guid(4,4,4,4),at(0,0)),otherClass);impostor.id=ghost.id;ghost.alive=false
    E.hooks[MAP_SETUP]({get=function() return impostor end});assert(isGame(impostor),'class checked')
    -- the passes after the notices find them painted; one line each, hooked once
    local writes=#E.writes;advance(2000)
    assert(#E.writes==writes and logged(CRATE_LINE)==1 and logged(ROCK_LINE)==1 and logged(MAP_CRATE_LINE)==1,'painted once')
    assert(E.registers==2 and loggedLike('ERROR')==0,'two hooks, no error')
    -- the location manager unreadable at the setup: said once, painted on the compass's tick
    load({nomanager=true});announce(ROCK,actor(at(30000,30000)))
    local late=marker(guid(7,0,0,0));announce(ICON,late);E.hooks[COMPASS_SETUP]({get=function() return late end})
    assert(isGame(late) and loggedLike("Compass: a supply marker's place could not be read at its setup")==1,'said')
    late['Target Location']=at(30000,30000);advance(200);assert(isRock(late),'painted by the marker pass')
    -- the crate's own picture refused and the game's box not in memory, inside the game's call: nothing loaded there,
    -- the box loaded and painted by the marker's next pass (PK, 2026-12-10: the game froze on a load in a Setup)
    load({refuse=true,nobox=true,loadbox=true});announce(MODEL,obj({LocationId=guid(9,9,9,9)}))
    local held=marker(guid(9,9,9,9));announce(ICON,held)
    E.inHook=true;E.hooks[COMPASS_SETUP]({get=function() return held end});E.inHook=false
    assert(isGame(held) and E.loads==0 and loggedLike('ERROR')==0,'not painted in the call, nothing loaded, no error')
    advance(200);assert(held.Image_Icon.Brush.ResourceObject==E.box and E.loads==1,'the box on the next pass')
    -- the hooked functions not loaded at the first notice: hooked at a later one
    load();E.unloaded=true;local m1=marker(guid(8,0,0,0));announce(ICON,m1);assert(not E.hooks[COMPASS_SETUP],'refused')
    E.unloaded=nil;announce(ICON,marker(guid(8,1,0,0)));assert(E.hooks[COMPASS_SETUP],'hooked at the next notice')
end

-- Travel can leave old objects looking valid, even at an address used again in the next world.
do
    load()
    local id,place=guid(6,1,2,3),at(6000,8000)
    local function icon()
        local m=mapIcon(id,place)
        local class=obj({})
        function m:GetClass() return class end
        return m
    end
    local setup='/Game/Pal/Blueprint/UI/WorldMap/IconWidgets/WBP_WorldMap_IconBase_NoDesign.WBP_WorldMap_IconBase_NoDesign_C:Setup'
    local old=icon()
    announce(ROCK,actor(place));announce(MAPICON,old)
    E.hooks[setup]({get=function() return old end})
    assert(isRock(old) and #E.imports==1)
    local waiting=icon()
    announce(MAPICON,waiting);announce(MODEL,obj({LocationId=id}))
    E.all.WBP_Map_IconSupply_C={old} -- the delayed startup scan would also pick this up
    E.travel()
    assert(not E.api.kindAt(place),'a meteorite cannot follow the player into another world')
    local stale=0
    local function readOld() stale=stale+1 end
    old.GetLocationPoint=readOld;waiting.GetLocationPoint=readOld
    E.hooks[setup]({get=function() return waiting end})
    local current=icon();current.id=old.id
    announce(MAPICON,current)
    E.hooks[setup]({get=function() return current end})
    advance(1600)
    assert(isGame(current) and stale==0 and not E.finds,'old icon, model, timers and startup scan discarded')
    assert(not E.api.kindAt(place),'old actor retry ignored')
    announce(ROCK,actor(place));advance(500)
    assert(isRock(current) and #E.imports==2 and current.Icon.Brush.ResourceObject~=old.Icon.Brush.ResourceObject,
        'fresh texture for the new world')
    assert(E.registers==1 and loggedLike('ERROR')==0,'hook survives travel without duplicate registration')
end

do
    load();E.unloaded=true
    for i=1,50 do announce(MAPICON,mapIcon(guid(i,0,0,0),false)) end
    assert(E.registers==6,'missing map setup has a bounded retry count')
end

-- The initial pass has already run. One burst gets one refresh per delay.
do
    load();advance(1000)
    local reads=0
    local setup='/Game/Pal/Blueprint/UI/WorldMap/IconWidgets/WBP_WorldMap_IconBase_NoDesign.WBP_WorldMap_IconBase_NoDesign_C:Setup'
    for i=1,8 do
        local m=mapIcon(guid(i,1,1,1),false)
        function m:GetLocationPoint() reads=reads+1 end
        announce(MAPICON,m)
        E.hooks[setup]({get=function() return m end})
    end
    assert(reads==8,'Setup never waits for a batch')
    advance(200);assert(reads==16,'one early pass across eight icons')
    advance(1300);assert(reads==24,'one late pass across eight icons')
    for i=1,8 do announce(ROCK,actor(at(i,100))) end
    advance(500);assert(reads==32,'one model pass across eight icons')
end

-- An old 1500 ms refresh must not run against the next world's markers either.
do
    load()
    announce(ICON,marker(guid(1,2,3,4)));advance(1150)
    E.travel()
    local m=mapIcon(guid(4,3,2,1),at(5000,5000))
    local reads=0
    function m:GetLocationPoint() reads=reads+1 end
    announce(MAPICON,m)
    advance(400)
    assert(reads==1,'only the refresh for the new icon ran')
    assert(loggedLike('ERROR')==0)
end

print,io.open=realprint,realopen
print('PASS: painted in the markers own setup calls, before the game shows them; shipped 64x64 PNGs; crate by LocationId, actor or falling capsule; meteorite by rock or falling meteor; 15 m limit; other markers untouched; order of arrival; gone things forgotten; repaint once; load pass over all kinds; default objects; blank ids and unknown place; missing or refused pictures fall back (box / game meteor) and are asked once; collected picture re-imported; reused address; Windows paths; world map icons by LocationID or location point, shared pictures, unreadable place said once, load pass.')
