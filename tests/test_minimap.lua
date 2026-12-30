-- Behavioral harness: the minimap, driven through the real minimap.lua on a fake engine.
-- Off: nothing drawn. On: a panel in the live HUD's root canvas at the chosen place, cut by the round or square mask, with
-- its frame; hidden until a step knows the map; the map's picture on a layer the size of the whole map at the zoom, moved so
-- that the player is at the centre; the fog added once the game has made it; the places near enough on the layer (a hidden
-- one, a far one left out), custom markers with their own picture, other players following them, not you; the dungeons and
-- the bosses near, the beaten ones grey with the game's check or left out; a move writes
-- the layer's place alone; hidden while the world map is open and where the game knows no map (said once); + and - step the
-- zoom within its steps; the view that turns with you turns the layer, keeps the icons upright and puts the N where north
-- is; underground, the view from above in place of the picture; the region above it and the coordinates on it; the settings applied at once (redrawn, or taken away); a map load forgets all;
-- an error said once and the panel taken away, with no widget left behind by a panel that failed half made.
local root=arg[1] or './'
package.path=root..'Scripts/?.lua;'..package.path
local SRC=assert(io.open(root..'Scripts/minimap.lua')):read('a')
local dir=os.tmpname();os.remove(dir);assert(os.execute('mkdir -p "'..dir..'/Scripts" "'..dir..'/Icons"'))
local function touch(name) local f=assert(io.open(dir..'/Icons/'..name,'w'));f:write('png');f:close() end
for _,n in ipairs({'collection-note.png','minimap-round.png','minimap-square.png','minimap-round-frame.png','minimap-square-frame.png','minimap-effigy.png','minimap-check.png','minimap-pal.png','minimap-alpha.png','minimap-glow.png','minimap-spark.png','supply-crate.png','supply-meteorite.png'}) do touch(n) end
for step=0,5 do touch("minimap-catch-"..step..".png");touch("minimap-alpha-"..step..".png") end
local realprint=print
local checks=0
local function check(c,m) checks=checks+1;if not c then error(m,2) end end
local HUD='/Game/Pal/Blueprint/UI/WBP_PlayerUI.WBP_PlayerUI_C'
local MAP='/Game/Pal/Blueprint/UI/UserInterface/Map/WBP_Map_Base.WBP_Map_Base_C'
local FT='/Game/Pal/Texture/UI/InGame/T_icon_compass_FTtower.T_icon_compass_FTtower'

local E
local nextId=0
local function obj(t)
    t=t or {};nextId=nextId+1;t.id=nextId;t.alive=t.alive~=false
    function t:IsValid() return self.alive end
    function t:GetAddress() assert(self.alive);return self.id end
    function t:HasAnyFlags(m) return (self.flags or 0)&m~=0 end
    return t
end
local function name(s) return {s=s,ToString=function(self) return self.s end} end
local function slot()
    local s={writes=0}
    function s:SetAnchors(a) self.anchors=a end
    function s:SetAlignment(a) self.align=a end
    function s:SetPosition(p) self.position=p;self.writes=self.writes+1 end
    function s:SetSize(z) self.size=z end
    function s:SetZOrder(z) self.z=z end
    return s
end
local function widget(class,t)
    t=obj(t);t.class=class;t.children={}
    function t:IsA(path) return path=='/Script/UMG.'..self.class end
    function t:SetVisibility(v) self.visibility=v end
    function t:GetVisibility() return self.visibility end
    function t:SetRenderScale(v) self.scale=v end
    function t:SetRenderOpacity(o) self.opacity=o end
    function t:SetRenderTransformPivot(p) self.pivot=p end
    function t:SetRenderTransformAngle(a) self.angle=a;self.turns=(self.turns or 0)+1 end
    function t:RemoveFromParent() self.removed=true;if self.parent then for i,c in ipairs(self.parent.children) do if c==self then table.remove(self.parent.children,i) end end end end
    function t:AddChildToCanvas(w) assert(self.class=='CanvasPanel');self.children[#self.children+1]=w;w.parent=self;w.Slot=slot();return w.Slot end
    function t:SetBrushFromTexture(tex) self.texture=tex;self.brush='texture' end
    function t:SetBrushFromMaterial(m) self.material=m;self.brush='material' end
    function t:SetBrushResourceObject(o) self.resource=o end
    function t:SetColorAndOpacity(c) self.tint=c end
    function t:SetFont(f) self.Font={Size=f.Size,FontMaterial=f.FontMaterial} end
    function t:SetShadowColorAndOpacity() end
    function t:SetShadowOffset() end
    function t:SetJustification(j) self.justify=j end
    function t:SetText(x) self.text=x end
    function t:SetTextureParameter(n) self.target=n:ToString() end
    function t:SetEffectMaterial(m) self.effect=m end
    function t:SetContent(w) self.content=w;w.parent=self end
    function t:SetStretch(x) self.stretch=x end
    function t:SetStretchDirection(x) self.direction=x end
    function t:GetChildrenCount() return #self.children end
    function t:GetChildAt(i) return self.children[i+1] end
    function t:GetFName() return name(self.name or self.class) end
    function t:GetParent() return self.parent end
    function t:GetClass() local me=self;return {GetFName=function() return name(me.bpClass or me.class) end} end
    function t:SetRenderTranslation(v) self.moves=(self.moves or 0)+1;self.translation=v end
    return t
end
local function find(w,part) -- our widget by its name's part
    if w.name and w.name:find('PalishedMinimap'..part,1,true) then return w end
    for _,c in ipairs(w.children or {}) do local r=find(c,part);if r then return r end end
    if w.content then return find(w.content,part) end
end
local function all(w,part,out)
    out=out or {}
    if w.name and w.name:find('PalishedMinimap'..part,1,true) then out[#out+1]=w end
    for _,c in ipairs(w.children or {}) do all(c,part,out) end
    if w.content then all(w.content,part,out) end
    return out
end
local function newHud(t)
    local rootCanvas=widget('CanvasPanel')
    return obj({flags=t and t.flags,WidgetTree=obj({RootWidget=rootCanvas}),root=rootCanvas})
end
local function point(x,y,shown) return obj({bShowInMap=shown~=false,GetLocation=function() return {X=x*100,Y=y*100,Z=0} end}) end
local function pawn(x,y,yaw)
    local p=obj({at={X=x*100,Y=y*100,Z=0},yaw=yaw or 0})
    function p:K2_GetActorLocation() return {X=self.at.X,Y=self.at.Y,Z=self.at.Z} end
    function p:K2_GetActorRotation() return {Yaw=self.yaw} end
    return p
end
local function relic(x,y,kind,picked,n)
    local r=obj({RelicType=kind,bPickedInClient=picked==true,LevelObjectInstanceId={A=n,B=0,C=-1,D=255}})
    function r:K2_GetActorLocation() return {X=x*100,Y=y*100,Z=0} end
    return r
end
local function pal(x,y,id,wild)
    local p=pawn(x,y);p.wild=wild~=false
    p.CharacterParameterComponent={IndividualParameter={SaveParameter={CharacterID=name(id)}}}
    return p
end
local function volume(x,y,z,hx,hy,hz) -- a dungeon's volume: its box
    local v=obj({});function v:GetActorBounds(_,o,e) o.X,o.Y,o.Z=x,y,z;e.X,e.Y,e.Z=hx,hy,hz end;return v
end
local function logged(s) local n=0;for _,l in ipairs(E.logs) do if l:find(s,1,true) then n=n+1 end end return n end
local function jobs() -- the timers due, in order
    while #E.jobs>0 do local j=table.remove(E.jobs,1);j() end
end
local function step(n) for _=1,n or 1 do E.n=E.n+1;E.tick() end end -- a step each 1/30 s of the test's clock

local function load(s,supply)
    E={logs={},jobs={},notify={},keys={},all={},markers={},map='MainMap',rt=nil,names=0,settings=s,supply=supply,viewport={X=1920,Y=1080},scale=1}
    package.loaded.palished=nil;package.loaded.minimap=nil;package.loaded.bosses=nil
    print=function(x) E.logs[#E.logs+1]=tostring(x):gsub('\n$','') end
    FName=function(x) assert(type(x)=='string');return name(x) end
    FText=function(x) return x end
    Key={OEM_PLUS=1,OEM_MINUS=2,ADD=3,SUBTRACT=4}
    RegisterKeyBind=function(k,fn) E.keys[k]=fn end
    LoadAsset=function(path) E.loads=(E.loads or 0)+1;if path:find('T_Ghost_',1,true) or E.missing and E.missing[path:match('[^.]+$')] then return nil end
        if path:find('DT_BossSpawnerLoactionData',1,true) then -- the map's boss list: E.bossRows {spawner, character, level, x, y} (m)
            E.listReads=(E.listReads or 0)+1
            local t=obj({path=path})
            function t:ForEachRow(fn) for _,r in ipairs(E.bossRows or {}) do fn(name(r[1]),{SpawnerID=name(r[1]),CharacterID=name(r[2]),Level=r[3],Location={X=r[4]*100,Y=r[5]*100,Z=0}}) end end
            return t
        end
        return obj({path=path}) end
    NotifyOnNewObject=function(path,fn) assert(not E.notify[path]);E.notify[path]=fn end
    E.pickups={}
    RegisterHook=function(path,fn) assert(not E.pickups[path]);E.pickups[path]=fn end
    RegisterLoadMapPreHook=function(fn) local previous=E.preload;E.preload=function() if previous then previous() end;fn() end end
    LoopInGameThreadWithDelay=function(ms,fn) assert(ms==1 and not E.tick);E.tick=fn end
    FindAllOf=function(class) E.searches=(E.searches or 0)+1;return E.all[class] end
    E.pc=obj({Pawn=pawn(0,0),ControlRotation={Yaw=0}})
    local data=obj({})
    function data:GetMapNameByWorldLocation(at) assert(at.X and at.Z);if E.mapError then error(E.mapError) end;if E.mapOf and E.mapOf(at) then return name(E.mapOf(at)) end return name(E.map) end
    function data:GetRenderTargetByMapName(n) return E.rt end
    local manager=obj({CustomMarkers={ForEach=function(_,fn) for _,m in ipairs(E.markers) do fn(nil,{get=function() return m end}) end end}})
    local utility=obj({})
    function E.pc:IsInputKeyDown(key) E.keyRead=key.KeyName:ToString();return E.held==true end
    function utility:GetPlayerCharacter(pc) assert(pc==E.pc);return E.rider or pc.Pawn end
    function utility:GetRidePal(me)
        E.rides=(E.rides or 0)+1
        if me==E.rider then return E.mount end
    end
    function utility:GetGameSetting() return {CaptureExpBonusMaxCount=E.target} end
    function utility:GetLocalPlayerController() return E.pc end
    function utility:GetLocalWorldMapData() return data end
    function utility:GetLocationManager()
        if E.managerError then error('marker manager unavailable') end
        return manager
    end
    function utility:IsWildNPC(p) return p.wild==true end
    function utility:GetRandomizerManager() return E.randomizer end
    function utility:GetLocalRecordData() -- the effigies picked up before, by kind
        E.recordReads=(E.recordReads or 0)+1
        if E.recordUnavailable then error('record still loading') end
        local rec={}
        if E.bonus then rec.PalCaptureBonusCount={Items={ForEach=function(_,fn)
            E.reads=(E.reads or 0)+1
            for k,v in pairs(E.bonus) do fn(nil,{get=function() return {Key=name(k),Value=v} end}) end
        end}} end
        for kind,ids in pairs(E.record or {}) do
            rec[kind=='Notes' and 'NoteObtainForInstanceFlag' or 'RelicObtainForInstanceFlag_'..kind]={Items={ForEach=function(_,fn) for _,id in ipairs(ids) do fn(nil,{get=function() return {Key=name(id),Value=true} end}) end end}}
        end
        return setmetatable(rec,{__index=function(_,k) error('no property '..k) end})
    end
    local materials=obj({})
    function materials:CreateDynamicMaterialInstance(_,parent) local m=obj({parent=parent.path,params={}});function m:SetTextureParameterValue(n,v) self.params[n:ToString()]=v end function m:SetScalarParameterValue(n,v) self.params[n:ToString()]=v end return m end
    local rendering=obj({})
    function rendering:ImportFileAsTexture2D(_,file) return obj({file=file:match('[^/]+$')}) end
    function rendering:CreateRenderTarget2D(_,w,h,f) return obj({w=w,h=h,format=f}) end
    function rendering:ClearRenderTarget2D(_,rt,c) rt.cleared=c.A end
    function rendering:BeginDrawCanvasToRenderTarget(_,rt,canvas) -- its Canvas given back in the table, as the engine does
        assert(not E.drawing);E.drawing=rt
        canvas.Canvas=obj({K2_DrawTexture=function(_,tex,at,size,uv,uvs,tint,blend) E.drawn={tex=tex,into=rt,size=size.X,blend=blend} end})
    end
    function rendering:EndDrawCanvasToRenderTarget() assert(E.drawing);E.drawing=nil end
    local statics=obj({})
    function statics:BeginDeferredActorSpawnFromClass(_,class,xf,how)
        assert(class.path=='/Script/Engine.SceneCapture2D' and xf.Rotation.Y>0.7 and how==1)
        local comp=obj({captures=0})
        function comp:CaptureScene() self.captures=self.captures+1;E.shot={at=E.cap.at,width=self.OrthoWidth,into=self.TextureTarget} end
        local a=obj({CaptureComponent2D=comp})
        function a:K2_SetActorLocation(p) self.at=p end
        function a:K2_DestroyActor() self.alive=false end
        E.cap=a;E.spawns=(E.spawns or 0)+1
        return a
    end
    function statics:FinishSpawningActor(a) a.finished=true end
    local system=obj({}) -- E.hits: how many of the five rays meet rock; E.roof: a roof's height over the capture ray
    function system:LineTraceSingleForObjects(me,from,to,types,complex,ignore,draw,hit,self_)
        assert(me==E.pc.Pawn and types[1]==0 and self_==true)
        E.traces=(E.traces or 0)+1
        if to.Z-from.Z<1000 then if E.roof then hit.Location={Z=E.roof};return true end return false end
        E.ray=from==E.origin and E.ray+1 or 1
        E.origin=from
        if E.mask then return E.mask & (1 << (E.ray-1)) ~= 0 end
        return E.ray<=(E.hits or 0)
    end
    local layouts=obj({}) -- the window: E.viewport (pixels) over E.scale; E.layouts false: the library is not there
    function layouts:GetViewportSize(ctx) assert(ctx==E.hud or E.hud==nil);E.viewReads=(E.viewReads or 0)+1;if E.viewError then error(E.viewError) end return E.viewport end
    function layouts:GetViewportScale(ctx) return E.scale end
    E.created={}
    local widgets=obj({})
    function widgets:Create(ctx,class,pc)
        assert(ctx==E.hud and class.path:find('WBP_Map_IconBoss.WBP_Map_IconBoss_C',1,true) and pc==E.pc)
        local w=widget('UserWidget',{sets=0,updates=0})
        w.CanvasPanel_Boss=widget('CanvasPanel');w.Image_ClearMark=widget('Image')
        function w:SetBoss(ch,level,spawner,och,ospawner,at,map) if E.setBossError then error('no such boss') end self.sets=self.sets+1;self.args={ch:ToString(),level,spawner:ToString(),och:ToString(),ospawner:ToString(),at,map:ToString()} end
        function w:UpdateBossIconState()
            self.updates=self.updates+1;E.updates=(E.updates or 0)+1
            local done=E.defeated~=nil and E.defeated[self.args[3]]==true
            self['Is Defeated']=done
            self.Image_ClearMark:SetVisibility(done and 4 or 1)
            self.CanvasPanel_Boss:SetVisibility(self.args[1]=='None' and 1 or 4) -- a person: the poster, no boss frame
        end
        E.created[#E.created+1]=w
        return w
    end
    StaticFindObject=function(path)
        if path=='/Script/UMG.Default__WidgetBlueprintLibrary' then return widgets end
        if path=='/Script/UMG.Default__WidgetLayoutLibrary' then if E.layouts==false then error('unknown '..path) end return layouts end
        if path=='/Script/Pal.Default__PalUtility' then return utility end
        if path=='/Script/Engine.Default__KismetMaterialLibrary' then return materials end
        if path=='/Script/Engine.Default__KismetRenderingLibrary' then return rendering end
        if path=='/Script/Engine.Default__GameplayStatics' then return statics end
        if path=='/Script/Engine.Default__KismetSystemLibrary' then return system end
        if path=='/Script/Engine.SceneCapture2D' then return {path=path} end
        local class=path:match('^/Script/UMG%.(%w+)$');if class then return {class=class} end
        error('unknown '..path)
    end
    StaticConstructObject=function(class,outer,n) assert(outer and n);E.names=E.names+1;local w=widget(class.class);w.name=n:ToString();return w end
    local M=assert(_G.load(SRC,'@'..dir..'/Scripts/minimap.lua'))()
    E.n=0;M.clock=function() return E.n*100/3 end -- ms
    local later=function(ms,fn) E.jobs[#E.jobs+1]=fn end
    E.module=M
    E.api=M(later,s,E.supply)
    return M
end
local function settings(t)
    local s={minimap='round',minimapTurn='north',minimapSize='medium',minimapZoom='medium',minimapPlace='topleft',minimapOpacity='100',minimapInfo='both'}
    for k,v in pairs(t or {}) do s[k]=v end
    return s
end
-- a world: the HUD made (its template too), its timers run
local function world()
    local template=newHud({flags=0x20});E.notify[HUD](template)
    local hud=newHud();E.notify[HUD](hud);E.hud=hud
    jobs()
    return hud
end

-- Travel before the 200 ms HUD pass. The old HUD remains valid in the simulator.
do
    load(settings());jobs()
    local old=newHud();E.hud=old;E.notify[HUD](old)
    E.preload();jobs()
    assert(#old.root.children==0,'the old HUD received a minimap')
    local fresh=world();assert(#fresh.root.children>0,'no minimap on the new HUD')
end

-- Rebinding and changing other displays must leave the live HUD intact.
do
    local schema=require('settings_schema')
    local s=settings()
    load(s)
    local hud=world();step()
    local original,n=hud.root.children[1],E.names
    local function apply(key, value)
        local draft={}
        for k,v in pairs(s) do draft[k]=v end
        draft[key]=value
        E.api.apply(assert(schema.applyLive(s,draft)))
        step()
    end
    Key.PAGE_UP=5
    apply('minimapZoomIn','PAGE_UP')
    check(E.keys[5] and E.names==n and hud.root.children[1]==original,'rebind without rebuilding')
    local layer=find(original,'Layer')
    local width=layer.Slot.size.X
    E.keys[5]();step(12)
    check(layer.Slot.size.X>width,'new binding zooms the original layer')
    apply('compassRange','300')
    apply('worldMapNotes','shown')
    check(E.names==n and hud.root.children[1]==original,'overlay settings preserve the minimap')
    apply('minimapEffigyIcons','large')
    check(hud.root.children[1]~=original,'shared icon size refreshes the minimap')
end

-- Ground, air and held size are separate. A mid-flight turn-around starts at the visible range.
do
    load(settings());world();step(10)
    check(not E.rides and not E.keyRead,'no input or mount polling by default')
    load(settings({minimapFlyZoom='450',minimapEnlarge='h',minimapPlace='topright'}))
    local hud=world();step()
    local holder=hud.root.children[1];local layer=find(holder,'Layer')
    local base=layer.Slot.size.X
    E.held=true;step(2)
    check(E.keyRead=='H' and holder.scale.X==1.75 and holder.pivot.X==1 and layer.Slot.size.X==base,'hold grows inward without zooming')
    E.held=false;step(2)
    check(holder.scale.X==1 and holder==hud.root.children[1],'release restores the same panel')
    E.rider=E.pc.Pawn
    E.mount=pawn(0,0);E.mount.CharacterMovement=obj({MovementMode=1})
    E.pc.Pawn=E.mount;step(6)
    check(layer.Slot.size.X==base,'a grounded mount keeps the walking range')
    E.mount.CharacterMovement.MovementMode=5;step(9)
    check(layer.Slot.size.X<base and layer.Slot.size.X>base/3,'smooth takeoff')
    E.mount.CharacterMovement.MovementMode=1;step(20)
    check(math.abs(layer.Slot.size.X-base)<0.01,'landing mid-transition restores ground zoom')
    E.mount.CharacterMovement.MovementMode=5;step(20)
    check(math.abs(layer.Slot.size.X-base/3)<0.01,'450 m in the air')
    E.keys[Key.SUBTRACT]();step()
    check(math.abs(layer.Slot.size.X-base/4)<0.01,'manual airborne zoom')
    E.settings.minimapMarkers='edge';E.api.apply();step()
    layer=find(hud.root,'Layer')
    check(math.abs(layer.Slot.size.X-base/4)<0.01,'pin setting keeps the airborne zoom without a flash of ground zoom')
    E.settings.minimapFlyZoom='300';E.api.apply();step()
    layer=find(hud.root,'Layer')
    check(math.abs(layer.Slot.size.X-base/2)<0.01,'an explicit flying range replaces the manual airborne zoom')
    E.pc.Pawn=E.rider;E.mount=nil;step(20)
    check(math.abs(layer.Slot.size.X-base)<0.01,'dismount restores 150 m')
end
do
    local s=settings({minimapMarkers='edge',minimapTurn='turn'})
    load(s);E.markers={{IconLocation={X=40000,Y=40000,Z=0},IconType=3},{IconLocation={X=10000,Y=0,Z=1},IconType=2}}
    E.mapOf=function(at) if at.Z==1 then return 'AnotherMap' end end
    local hud=world();step()
    local function offset()
        local holder=hud.root.children[1]
        local icons=all(holder,'Icon')
        check(#icons==1,'only the pin on this map')
        local pos,origin=icons[1].Slot.position,find(holder,'Layer').Slot.position
        return pos.X+15+origin.X-130,pos.Y+15+origin.Y-130
    end
    local x,y=offset()
    check(math.abs(math.sqrt(x*x+y*y)-110)<0.2 and x>0 and y<0,'round edge keeps the bearing')
    s.minimap='square';E.api.apply();step();x,y=offset()
    check(math.abs(x-110)<0.2 and math.abs(y+110)<0.2,'square pin reaches the corner')
    E.pc.ControlRotation.Yaw=45;step();x,y=offset()
    check(math.abs(math.sqrt(x*x+y*y)-110)<0.2,'square clamp follows rotation')
    E.pc.Pawn.at={X=39000,Y=40000,Z=0};step();x,y=offset()
    check(math.abs(y+260/30)<0.2,'approach restores original pin position')
    s.minimapMarkers='off';E.api.apply();step()
    check(#all(hud.root.children[1],'Icon')==0,'pins off even when near')
end
do
    load(settings({minimapMarkers='edge'}))
    E.markers={{IconType=1},{IconLocation={X=60000,Y=0,Z=0},IconType=2},
        {IconLocation={X=70000,Y=0,Z=0},IconType=3},{IconLocation={X=80000,Y=0,Z=0},IconType=4}}
    E.mapOf=function(at) if at.X==60000 then error('stale marker') end end
    E.missing={T_icon_compass_03=true}
    E.all.PalLocationPointFastTravel={point(10,10)}
    local hud=world();step()
    local function visible()
        local n=0
        for _,i in ipairs(all(hud.root,'Icon')) do if i.visibility==3 then n=n+1 end end
        return n
    end
    check(visible()==2 and hud.root.children[1].visibility==3,'bad marker data, map lookup or texture leaves the valid pin and nearby place')
    E.managerError=true;step(31)
    check(visible()==1,'manager failure drops only pins')
    E.managerError=false;E.mapOf=nil;E.missing=nil;step(31)
    check(visible()==4,'pin lookup and texture recover without reloading')
end
do
    load(settings({minimapMarkers='edge'}))
    local places={}
    for i=1,48 do places[i]=point(i*2,0) end
    E.all.PalLocationPointFastTravel=places
    for i=6,1,-1 do E.markers[#E.markers+1]={IconLocation={X=50000,Y=i*10000,Z=0},IconType=i} end
    local hud=world();step()
    local function counts()
        local pins,n={},0
        for _,i in ipairs(all(hud.root,'Icon')) do
            if i.visibility==3 then
                local k=i.texture.path:match('T_icon_compass_(%d+)')
                if k then pins[#pins+1]=k end
                n=n+1
            end
        end
        table.sort(pins)
        return table.concat(pins,','),n
    end
    local pins,n=counts()
    check(n==48 and pins=='01,02,03,04','a crowded map reserves slots for four closest distant pins and stays bounded')
    E.markers={};step(31);pins,n=counts()
    check(n==48 and pins=='','removing pins returns all slots to nearby places')
end
do
    local s=settings({minimapEffigies='missing',minimapShowLamball=false})
    load(s)
    local a={relic(1,0,1,false,1),relic(2,0,0,false,2)}
    E.record={CapturePower={string.format('%08X%08X%08X%08X',2,0,0xffffffff,255)}}
    for i=3,41 do a[i]=relic(i,0,3,true,i) end
    a[42]=relic(42,0,11,false,42);E.all.PalLevelObjectRelic=a
    local hud=world();step()
    local function visible()
        local t={}
        for _,e in ipairs(all(hud.root.children[1],'Icon')) do if e.visibility==3 then t[#t+1]=e end end
        return t
    end
    check(#visible()==1 and visible()[1].texture.path:find('Relic_11'),'disabled, previously picked and freshly picked filtered before the 32 limit')
    local changed=assert(E.pickups['/Game/Pal/Blueprint/MapObject/Object/LevelObject/BP_LevelObject_Relic.BP_LevelObject_Relic_C:OnUpdatePickupStatus'])
    a[42].bPickedInClient=true;changed();step()
    check(#visible()==0,'last pickup removes the species on the next HUD step')
    s.minimapShowLamball=true;E.api.apply();step()
    check(#visible()==1 and visible()[1].texture.path:find('Relic_01'),'turning one species back on')
    s.minimapEffigyKind='lamball';s.minimapShowLamball=false;E.api.apply();step()
    check(#visible()==0,'an explicit switch also applies to a single selected kind')
end
do
    load(settings({minimapEffigies='missing'}))
    E.all.PalLevelObjectRelic={relic(42,0,0,false,42),relic(23,0,1,false,23)}
    E.recordUnavailable=true
    local hud=world();step(60)
    local function visible()
        local n=0
        for _,e in ipairs(all(hud.root,'Icon')) do if e.visibility==3 then n=n+1 end end
        return n
    end
    check(E.recordReads==1 and visible()==2,'delayed record leaves the map up, one read for both species')
    E.recordUnavailable=false
    E.record={CapturePower={string.format('%08X%08X%08X%08X',42,0,0xffffffff,255)},HungerReduction={}}
    step(150)
    check(visible()==1,'late record hides a collected effigy without a settings reload')
    E.record={HungerReduction={string.format('%08X%08X%08X%08X',23,0,0xffffffff,255)}}
    step(180)
    check(visible()==0,'initially empty list fills in and prior confirmed pickups survive a partial read')
    local reads=E.recordReads;step(180)
    check(E.recordReads==reads,'no retries when every nearby pickup is confirmed')
end
do
    load(settings({minimapPals='counts',minimapTurn='turn'}))
    E.target=5;E.bonus={SheepBall=12,PinkCat=2}
    E.all.PalMonsterCharacter={pal(50,0,'BOSS_SheepBall'),pal(20,0,'PinkCat'),pal(0,90,'PinkCat_Ice'),pal(0,-80,'Tame',false)}
    local hud=world();step()
    local function labels()
        local t,n={},0
        for _,w in ipairs(all(hud.root,'Count')) do if w.visibility==3 then t[w.text]=w;n=n+1 end end
        return t,n
    end
    local t,n=labels()
    check(n==3 and t['0/5'] and t['2/5'] and t['5/5'] and t['5/5'].tint.SpecifiedColor.G==E.module.COLORS.green[2],'live goal, legacy overrun clamped, variant separate, tame excluded')
    check(t['5/5'].Slot.position.Y+9<130-50*260/30000*100,'count moves above a neighbouring portrait')
    E.pc.ControlRotation.Yaw=90;step(5)
    check(not t['5/5'].angle and E.reads==1,'upright without rereading the record every frame')
    E.bonus.PinkCat=3;E.target=8;E.pc.ControlRotation.Yaw=0;step(90)
    t,n=labels();check(n==3 and t['3/8'] and t['8/8'] and not t['2/5'],'counter refresh and custom goal')
    E.bonus=nil;step(90);t,n=labels()
    check(n==0 and #all(hud.root,'Icon')==3 and hud.root.children[1].visibility==3,'missing record hides counts and leaves portraits')
end

for _,style in ipairs({'ring','both'}) do
    load(settings({minimapPals='counts',minimapTurn='turn',minimapCaptureStyle=style}))
    E.target=5;E.bonus={SheepBall=8,PinkCat=2}
    E.all.PalMonsterCharacter={pal(50,0,'BOSS_SheepBall'),pal(-50,0,'PinkCat'),pal(0,90,'PinkCat_Ice')}
    local hud=world();step()
    local function rings()
        local t={}
        for _,w in ipairs(all(hud.root,'Ring')) do if w.visibility==3 then t[w.texture.file]=w end end
        return t
    end
    local t=rings()
    check(t['minimap-alpha-5.png'] and t['minimap-catch-2.png'] and t['minimap-catch-0.png'],'full alpha, partial and empty wild progress')
    check(#all(hud.root,'Count')==(style=='both' and 3 or 0),'labels only in combined mode')
    E.pc.ControlRotation.Yaw=90;step(3)
    local ring=t['minimap-catch-2.png']
    check(ring.angle==find(hud.root,'Icon').angle and ring.angle~=0,'ring stays upright as the map turns')
    E.target=12;E.bonus.PinkCat=11;step(90)
    check(rings()['minimap-catch-4.png'] and not rings()['minimap-catch-5.png'],'custom goal not complete early')
    E.bonus=nil;step(90)
    check(rings()['minimap-pal.png'] and rings()['minimap-alpha.png'],'missing record restores ordinary and alpha outlines')
end

do
    load(settings({minimapPals='counts',minimapTurn='turn'}))
    E.target=5;E.bonus={PinkCat=1}
    local p=pal(60,0,'PinkCat')
    E.all.PalMonsterCharacter={p}
    local hud=world();step()
    local label=find(hud.root,'Count')
    local slot=label.Slot
    local writes=slot.writes
    p.at.Y=25;step(10)
    check(slot.writes==writes,'subpixel movement leaves the label alone')
    p.at.Y=65;step()
    check(slot.writes==writes+1,'small movements accumulate until the position needs updating')
    E.pc.ControlRotation.Yaw=90;step()
    check(slot.position.X+23<130 and slot.position.Y+9>130,'one shared rotation keeps the count under the portrait')
    local lower=slot.position.Y
    local blocker=pal(60,-23,'Other')
    E.notify['/Script/Pal.PalMonsterCharacter'](blocker);step(31)
    check(slot.position.Y<lower,'a new neighbour moves a stationary label')
    blocker.alive=false;step()
    check(slot.position.Y==lower,'removing a neighbour frees its space at once')
    E.bonus.PinkCat=5;step(90)
    local active=0
    for _,w in ipairs(all(hud.root,'Count')) do if w.visibility==3 and w.text=='5/5' then active=active+1 end end
    check(active==1,'a pooled label can change at the same position')
end

-- 1. the sums: the map's own place of a point, its coordinates, the zoom's steps, a direction turned, what the settings mean
do
    local M=load(settings({minimap='off'}))
    local map=M.MAPS.MainMap
    local u,v=M.uv(map,map.maxX,map.minY);check(u==0 and v==0,'north-west corner: top left')
    u,v=M.uv(map,map.minX,map.maxY);check(u==1 and v==1,'south-east corner: bottom right')
    check(M.coords(-123888-459*128,158000+459*210)=='210, -128','the world map\'s numbers')
    check(M.zoom(15000,1)==20000 and M.zoom(15000,-1)==10000 and M.zoom(7500,-1)==7500 and M.zoom(60000,1)==60000 and M.zoom(16000,1)==20000,'zoom steps, bounded')
    local x,y=M.offset(1,0,0);check(x==0 and y==-1,'north is up')
    x,y=M.offset(0,1,90);check(math.abs(x)<1e-9 and math.abs(y+1)<1e-9,'facing east, east is up')
    x,y=M.offset(1,0,90);check(math.abs(x+1)<1e-9 and math.abs(y)<1e-9,'facing east, north is left')
    check(M.layout(settings({minimap='off'}))==nil,'off: no layout')
    local l=M.layout(settings({minimapSize='huge',minimapZoom='x',minimapPlace='y',minimapOpacity='5',minimapInfo='region'}))
    check(l.round and not l.turn and l.size==260 and l.range==15000 and l.place==M.PLACES.topleft and l.opacity==1 and l.region and not l.coords,'wrong words: the defaults')
    check(M.markerTexture(3):find('T_icon_compass_03',1,true) and M.markerTexture(99):find('T_icon_compass_00',1,true),'a marker\'s picture by its type')
    check(logged('[Palished] Loaded: minimap, off')==1,'load line, off')
end

-- 2. off: no panel, nothing searched each step
do
    load(settings({minimap='off'}))
    local hud=world();step(40)
    check(#hud.root.children==0 and E.names==0,'off: nothing drawn')
end

-- 3. on: the panel, hidden until the first step; the picture, no fog yet; the layer around the player
do
    load(settings())
    check(logged('Loaded: minimap (round, north up, 260 wide, 150 m; + and - zoom)')==1,'load line')
    local hud=world()
    check(#hud.root.children==1,'one panel, in the live HUD, not the template')
    local holder=hud.root.children[1]
    check(holder.Slot.anchors.Minimum.X==0 and holder.Slot.position.X==32 and holder.Slot.size.X==260 and holder.opacity==1 and holder.visibility==1,'top left, 260 wide, hidden at first')
    local box=find(holder,'Box');check(box.target=='Target' and box.effect.parent:find('MI_UI_RetainerMask_00',1,true) and box.effect.params.Mask.file=='minimap-round.png','the round mask')
    check(find(holder,'Frame').texture.file=='minimap-round-frame.png','its frame')
    check(logged('Minimap: drawn on the HUD (round, north up, 260 wide, 150 m)')==1,'said')
    E.pc.Pawn=pawn(1000,-2000,30)
    step()
    check(holder.visibility==3,'shown once the map is known')
    local image,fog,layer=find(holder,'Picture'),find(holder,'Fog'),find(holder,'Layer')
    check(image.texture.path:find('T_WorldMap',1,true) and fog.visibility==1,'the map\'s picture; no fog yet')
    local M=E.module;local map=M.MAPS.MainMap;local side=(map.maxX-map.minX)*260/30000
    check(math.abs(layer.Slot.size.X-side)<1e-6 and math.abs(image.Slot.size.X-side)<1e-6,'the layer: the whole map at 150 m')
    local u,v=M.uv(map,100000,-200000)
    check(math.abs(layer.Slot.position.X-(130-u*side))<1e-6 and math.abs(layer.Slot.position.Y-(130-v*side))<1e-6,'the player at the centre')
    check(find(holder,'Arrow').angle==30,'the arrow: the character\'s yaw')
    -- the fog, once the game has made it: asked at the slow steps
    E.rt=obj({});step(28);check(fog.visibility==1,'not asked between slow steps')
    step(1);check(fog.visibility==3 and fog.material.params.TargetTexture==E.rt and fog.material.params.DefaultMaskTexture.path:find('T_MainWorld5_DefaultMask',1,true),'the fog, over the render target and the map\'s mask')
    check(logged('Minimap: the fog of MainMap shown')==1,'said once')
    -- a small move: the layer alone is written
    local writes=layer.Slot.writes;E.pc.Pawn.at.X=E.pc.Pawn.at.X+50;step()
    check(layer.Slot.writes==writes+1,'moved: the layer placed again')
    E.pc.Pawn.at.X=E.pc.Pawn.at.X+1;step();check(layer.Slot.writes==writes+1,'a tenth of a unit is not a move')
    -- the texts: the region above the panel, the coordinates on it
    local coords=find(holder,'Coords');check(coords.text==M.coords(E.pc.Pawn.at.X,E.pc.Pawn.at.Y),'the coordinates')
    local region=find(holder,'Region');local fit=find(holder,'Title');check(region and region.text==nil and fit.content==region and fit.stretch==3 and fit.direction==1 and fit.Slot.position.Y<0 and fit.Slot.position.X>=-24,'the region above the panel, in a box that shrinks a long name to fit, empty while no region is known')
    check(coords.Slot.position.Y>0 and coords.Slot.position.Y+coords.Slot.size.Y<=260-20,'the coordinates on the panel, clear of the N\'s band')
end

-- 4. icons: near places, a hidden one and a far one left out; markers; other players; a move writes no icon
do
    load(settings())
    E.all.PalLocationPointFastTravel={point(100,0),point(5000,0),point(0,50,false)}
    E.all.PalLocationPointBaseCamp={point(0,-60)}
    local hud=world();jobs()
    E.markers={{IconLocation={X=-3000,Y=0,Z=0},IconType=3}}
    step()
    local holder=hud.root.children[1];local layer=find(holder,'Layer')
    local icons={};for _,i in ipairs(all(holder,'Icon')) do if i.visibility==3 then icons[#icons+1]=i end end
    check(#icons==3,'three near places shown: fast travel, base, marker ('..#icons..')')
    local seen={};for _,i in ipairs(icons) do seen[i.texture.path:match('T_icon_compass_[%w]+')]=i end
    check(seen.T_icon_compass_FTtower and seen.T_icon_compass_camp and seen.T_icon_compass_03,'each its own picture')
    check(seen.T_icon_compass_FTtower.parent==layer,'icons on the layer')
    check(seen.T_icon_compass_FTtower.Slot.size.X==30 and seen.T_icon_compass_camp.Slot.size.X==38 and seen.T_icon_compass_03.Slot.size.X==30,'a base a quarter larger than the other places')
    local M=E.module;local map=M.MAPS.MainMap;local side=(map.maxX-map.minX)*260/30000;local u,v=M.uv(map,10000,0)
    check(math.abs(seen.T_icon_compass_FTtower.Slot.position.X-(math.floor(u*side*10+0.5)/10-15))<1e-6,'placed where the map has it')
    -- later places, from the game's notice; a move writes no icon
    E.notify['/Script/Pal.PalLocationPoint_Supply'](point(-80,-80))
    local writes=seen.T_icon_compass_FTtower.Slot.writes
    E.pc.Pawn.at.Y=E.pc.Pawn.at.Y+500;step(30)
    check(seen.T_icon_compass_FTtower.Slot.writes==writes,'a move: the icons stay on the layer')
    local n=0;for _,i in ipairs(all(holder,'Icon')) do if i.visibility==3 then n=n+1 end end
    check(n==4,'the supply drop the game made, shown')
    check(E.searches==9,'searched at the start alone: eight kinds of object, and the region\'s font ('..E.searches..')')
    -- another player follows; you are not shown
    local mate=pawn(30,30);E.notify['/Script/Pal.PalPlayerCharacter'](mate);E.notify['/Script/Pal.PalPlayerCharacter'](E.pc.Pawn)
    step()
    local member;for _,i in ipairs(all(holder,'Icon')) do if i.texture and i.texture.path:find('T_icon_map_member',1,true) and i.visibility==3 then member=(member or 0)+1;E.mateIcon=i end end
    check(member==1,'one other player, not you')
    local before=E.mateIcon.Slot.position.X;mate.at.Y=mate.at.Y+2000;step()
    check(E.mateIcon.Slot.position.X>before,'their icon follows them')
    E.rider=E.pc.Pawn;E.pc.Pawn=pawn(0,0);step()
    local function members()
        local count=0
        for _,i in ipairs(all(holder,'Icon')) do
            if i.texture and i.texture.path:find('T_icon_map_member',1,true) and i.visibility==3 then count=count+1 end
        end
        return count
    end
    check(members()==1,'a mounted rider is still local with flight zoom disabled')
    mate.alive=false;step();check(members()==0,'solo while mounted')
    E.pc.Pawn=E.rider;step();check(E.mateIcon.visibility==1,'gone: hidden')
    -- a place the game let go
    E.all.PalLocationPointBaseCamp[1].alive=false;step(30)
    n=0;for _,i in ipairs(all(holder,'Icon')) do if i.visibility==3 then n=n+1 end end
    check(n==3,'a place gone: its icon hidden')
end

-- 5. the world map open, then closed (looked at ten times a second); where the game knows no map
do
    load(settings())
    local hud=world();step()
    local holder=hud.root.children[1];check(holder.visibility==3,'shown')
    local screen=obj({visible=false});function screen:IsVisible() return self.visible end
    E.notify[MAP](screen);screen.visible=true;step(2);check(holder.visibility==3,'the map open: seen at the next look, a tenth of a second apart')
    step(2);check(holder.visibility==1,'the map open: hidden')
    local looks=0;function screen:IsVisible() looks=looks+1;return self.visible end
    step(30);check(looks>=9 and looks<=11,'about ten looks a second, not one each frame ('..looks..')')
    screen.visible=false;step(4);check(holder.visibility==3,'closed: shown again')
    E.map='None';step(30);check(holder.visibility==1 and logged('Minimap: hidden where the game knows no map (None)')==1,'no map here: hidden, said')
    step(30);check(logged('knows no map')==1,'said once')
    E.map='Tree';step(30);check(holder.visibility==3 and find(holder,'Picture').texture.path:find('T_TreeMap',1,true),'the World Tree: its own picture')
end

-- 6. + and -: the zoom steps, the layer and the icons follow; within the steps
do
    load(settings({minimapZoom='near'}))
    E.all.PalLocationPointFastTravel={point(50,0)}
    local hud=world();step()
    local holder=hud.root.children[1];local layer=find(holder,'Layer');local M=E.module;local map=M.MAPS.MainMap
    check(math.abs(layer.Slot.size.X-(map.maxX-map.minX)*260/15000)<1e-6,'near: 75 m')
    E.keys[Key.OEM_PLUS]();step();check(math.abs(layer.Slot.size.X-(map.maxX-map.minX)*260/15000)<1e-6,'75 m is the nearest')
    E.keys[Key.OEM_MINUS]();E.keys[Key.SUBTRACT]();step()
    check(math.abs(layer.Slot.size.X-(map.maxX-map.minX)*260/30000)<1e-6,'two presses: 150 m')
    local ft;for _,i in ipairs(all(holder,'Icon')) do if i.visibility==3 then ft=i end end
    local u=M.uv(map,5000,0);check(ft and math.abs(ft.Slot.position.X-(math.floor(u*layer.Slot.size.X*10+0.5)/10-15))<1e-6,'the icon placed again for the zoom')
    E.keys[Key.ADD]();step();check(math.abs(layer.Slot.size.X-(map.maxX-map.minX)*260/20000)<1e-6,'+: 100 m')
    E.settings.minimapShowLamball=false;E.api.apply();step()
    check(find(hud.root,'Layer').Slot.size.X==layer.Slot.size.X,'a species switch keeps the manual ground zoom')
    E.settings.minimapZoom='medium';E.api.apply();step()
    local again=hud.root.children[1];check(again~=holder and holder.removed and math.abs(find(again,'Layer').Slot.size.X-(map.maxX-map.minX)*260/30000)<1e-6,'applied: redrawn, the setting\'s zoom')
end

do
    load(settings({minimapUnderground='view'}))
    E.hits=5;local hud=world();step(61)
    E.keys[Key.ADD]();step(8)
    local side=find(hud.root,'Layer').Slot.size.X
    E.settings.minimapEffigies='missing';E.api.apply();step(61)
    check(find(hud.root,'Layer').Slot.size.X==side and E.shot.width==3.2*2500,'changing a filter preserves the underground zoom')
end
-- 6b. the places: top right is top left mirrored across the vertical axis (same offsets, the right edge); the old three as before
do
    local M=load(settings());local P=M.PLACES
    check(P.topleft.anchor.X==0 and P.topleft.anchor.Y==0 and P.topleft.at.X==32 and P.topleft.at.Y==40,'topleft as before')
    check(P.topright and P.topright.anchor.X==1 and P.topright.anchor.Y==0 and P.topright.align.X==1 and P.topright.align.Y==0
        and P.topright.at.X==-32 and P.topright.at.Y==P.topleft.at.Y,'topright: topleft mirrored, same margins')
    check(P.left.anchor.Y==0.5 and P.right.anchor.X==1 and P.right.at.X==-32 and P.right.at.Y==-60,'left and right as before')
    check(M.layout(settings({minimapPlace='topright'})).place==P.topright,'the layout takes topright')
    load(settings({minimapPlace='topright',minimap='square'}))
    local hud=world();step()
    local holder=hud.root.children[1]
    local s=holder.Slot
    check(s.anchors.Minimum.X==1 and s.anchors.Maximum.X==1 and s.anchors.Minimum.Y==0 and s.align.X==1 and s.align.Y==0 and s.position.X==-32 and s.position.Y==40 and s.size.X==260,'drawn at the top right: anchor (1,0), alignment (1,0), offset (-32,40)')
end

-- 6c. the six places (the bottom corners are the top ones mirrored across the horizontal axis) and the player's offsets (19 Dec
-- 2026): sideways moves the panel away from its side edge, toward the middle; vertically away from the top or bottom edge,
-- toward the middle, and down for the middle places; whole pixels of the 1080p canvas, 0 for anything else
do
    local M=load(settings());local P=M.PLACES
    check(P.bottomleft and P.bottomleft.anchor.X==0 and P.bottomleft.anchor.Y==1 and P.bottomleft.align.X==0 and P.bottomleft.align.Y==1
        and P.bottomleft.at.X==32 and P.bottomleft.at.Y==-40,'bottomleft: topleft mirrored across the horizontal axis')
    check(P.bottomright and P.bottomright.anchor.X==1 and P.bottomright.anchor.Y==1 and P.bottomright.align.X==1 and P.bottomright.align.Y==1
        and P.bottomright.at.X==-32 and P.bottomright.at.Y==-40,'bottomright: topright mirrored across the horizontal axis')
    local n=0;for _ in pairs(P) do n=n+1 end;check(n==6,'six places')
    local function at(place,x,y) local l=M.layout(settings({minimapPlace=place,minimapOffsetX=x,minimapOffsetY=y}));return l.at.X,l.at.Y end
    local function same(place,ex,msg) local x,y=at(place,ex[1],ex[2]);check(x==ex[3] and y==ex[4],msg..': '..x..','..y) end
    -- offsets 0 or absent: each place's own slot value (the default draws as before)
    for name,pl in pairs(P) do local x,y=at(name);check(x==pl.at.X and y==pl.at.Y,name..' with no offset: its own position') end
    check(M.layout(settings()).at.X==32 and M.layout(settings()).at.Y==40,'the default: topleft, 32 and 40 as before')
    check(M.layout(settings({minimapPlace='nowhere'})).place==P.topleft,'an unknown place: topleft')
    -- the signs: corners (away from the edges), the middle places (sideways away from the edge, vertical down)
    same('topleft',{'100','50',132,90},'topleft: right and down')
    same('topright',{'100','50',-132,90},'topright: left and down')
    same('bottomleft',{'100','50',132,-90},'bottomleft: right and up')
    same('bottomright',{'100','50',-132,-90},'bottomright: left and up')
    same('left',{'100','50',132,-10},'left: right, and down')
    same('right',{'100','50',-132,-10},'right: left, and down')
    -- A drag from the preview lands at the same centre on the HUD.
    for _,width in ipairs({1440,1920,2560,3840}) do
        local canvas={X=width,Y=1080}
        for _,size in ipairs({160,317,540}) do
            for name,pl in pairs(P) do
                local x=width*pl.anchor.X+pl.at.X+(0.5-pl.align.X)*size
                local y=1080*pl.anchor.Y+pl.at.Y+(0.5-pl.align.Y)*size
                local where,ox,oy=M.placeAt(x,y,size,canvas)
                check(where==name and ox==0 and oy==0,'round trip '..name)
            end
            for _,x in ipairs({width*0.25,width*0.5,width*0.75}) do
                local where,ox,oy=M.placeAt(x,360,size,canvas)
                local pl=P[where]
                local at=M.fit(pl,size,ox,oy,0,canvas)
                check(math.abs(width*pl.anchor.X+at.X+(0.5-pl.align.X)*size-x)<=0.5 and
                    math.abs(1080*pl.anchor.Y+at.Y+(0.5-pl.align.Y)*size-360)<=0.5,'drag at '..width)
            end
        end
    end
    -- Whole numbers and strings only.
    same('topleft',{75,'0',107,40},'a number as it is')
    same('topleft',{'75','1000',107,1040},'a free number as it is, up to 1000')
    same('topleft',{'-5','20.5',32,40},'negative or fractional: 0')
    same('topleft',{'4097','soon',32,40},'too large or not a number: 0')
    same('topleft',{true,{},32,40},'nothing like a number: 0')
    -- what is drawn takes the offsets: the slot of the bottom right with 60 and 20, and of the right with 0 and 100
    load(settings({minimapPlace='bottomright',minimap='square',minimapOffsetX='60',minimapOffsetY=20}))
    local hud=world();step()
    local s=hud.root.children[1].Slot
    check(s.anchors.Minimum.X==1 and s.anchors.Maximum.Y==1 and s.align.X==1 and s.align.Y==1 and s.position.X==-92 and s.position.Y==-60 and s.size.X==260,'drawn at the bottom right: anchor and alignment (1,1), 60 and 20 away from the corner')
    load(settings({minimapPlace='right',minimap='round',minimapOffsetY='100'}))
    hud=world();step()
    s=hud.root.children[1].Slot
    check(s.anchors.Minimum.Y==0.5 and s.position.X==-32 and s.position.Y==40,'drawn at the right: 100 down from the middle')
    -- the pieces that follow the panel stay in it: the title above, at the bottom corners as at the top ones
    load(settings({minimapPlace='bottomleft',minimap='square'}))
    hud=world();step()
    local holder=hud.root.children[1]
    check(holder.Slot.align.Y==1 and find(holder,'Title').Slot.position.Y==-22,'the region title stays 22 above the panel, in its holder')
end

-- 6d. the panel stays on the screen (19 Dec 2026): the drawn position is limited so that the whole panel, with the region's title
-- above it when shown, lies inside the HUD canvas (the viewport over its scale); the player's numbers are never changed; a
-- canvas that is not known (no library, an error, under 640x360) limits nothing and is said once; looked at again each 3 s
do
    local M=load(settings());local P=M.PLACES
    local function fit(place,x,y,above,c,size) local a=M.fit(P[place],size or 260,x,y,above,c);return a.X,a.Y end
    local C1,C2={X=1920,Y=1080},{X=2560,Y=1080}
    local function is(place,x,y,above,c,ex,ey,msg) local ax,ay=fit(place,x,y,above,c);check(ax==ex and ay==ey,msg..': '..ax..','..ay) end
    -- offsets 0: each place as it is, with or without the title, on both canvases
    for _,c in ipairs({C1,C2}) do for _,above in ipairs({0,22}) do for name,pl in pairs(P) do
        local ax,ay=fit(name,0,0,above,c);local px,py=fit(name,0,0,above,nil)
        check(ax==pl.at.X and ay==pl.at.Y and px==ax and py==ay,name..' at 0: unchanged ('..ax..','..ay..')')
    end end end
    -- a limit of each edge. On 1920x1080 a panel of 260 cannot leave by a side with offsets up to 1000; the bottom and top it can
    is('topleft',0,1000,0,C1,32,820,'1920: topleft, bottom edge')
    is('topright',0,1000,22,C1,-32,820,'1920: topright, bottom edge')
    is('bottomleft',0,1000,0,C1,32,-820,'1920: bottomleft, top edge, no title')
    is('bottomleft',0,1000,22,C1,32,-798,'1920: bottomleft, top edge, the title kept in')
    is('bottomright',0,1000,22,C1,-32,-798,'1920: bottomright, top edge, the title kept in')
    is('left',0,1000,0,C1,32,820-540+130,'1920: left, bottom edge')
    is('right',0,1000,22,C1,-32,820-540+130,'1920: right, bottom edge')
    is('topleft',1000,0,0,C1,1032,40,'1920: topleft, 1000 sideways still inside')
    -- 2560x1080: the side follows the canvas, the vertical limit does not
    is('topleft',1000,1000,0,C2,1032,820,'2560: topleft, bottom edge only')
    is('topright',1000,0,0,C2,-1032,40,'2560: topright, 1000 sideways still inside')
    is('bottomright',0,0,22,C2,-32,-40,'2560: bottomright unchanged')
    -- a small window, 1280x720: every edge
    local C3={X=1280,Y=720}
    is('topleft',1000,0,0,C3,1020,40,'1280: topleft, right edge')
    is('topright',1000,0,0,C3,-1020,40,'1280: topright, left edge')
    is('topright',0,1000,22,C3,-32,460,'1280: topright, bottom edge')
    is('bottomleft',0,1000,0,C3,32,-460,'1280: bottomleft, top edge')
    is('bottomleft',0,1000,22,C3,32,-438,'1280: bottomleft, top edge with the title')
    is('bottomright',1000,1000,22,C3,-1020,-438,'1280: bottomright, left and top edges')
    is('left',0,1000,0,C3,32,230,'1280: left, bottom edge')
    is('right',1000,1000,22,C3,-1020,230,'1280: right, left and bottom edges')
    -- within the screen: the player's numbers as they are
    is('topleft',100,50,22,C1,132,90,'inside: as asked')
    is('bottomright',100,50,22,C1,-132,-90,'inside at the bottom right: as asked')
    -- unknown: nothing limited
    is('topleft',1000,1000,22,{X=639,Y=1080},1032,1040,'under 640 wide: unknown')
    is('topleft',1000,1000,22,{X=1920,Y=359},1032,1040,'under 360 high: unknown')
    is('topleft',1000,1000,22,{X=0,Y=0},1032,1040,'0x0: unknown')
    is('topleft',1000,1000,22,{X=640,Y=360},640-260,360-260,'640x360 is believed')
    is('bottomright',0,0,22,{X=640,Y=360},-32,-40,'640x360: the corner still fits')
    -- what is drawn: the slot, with the player's numbers left as they are
    local s=settings({minimapPlace='topright',minimap='square',minimapOffsetX='1000',minimapOffsetY='1000',minimapInfo='region'})
    load(s);E.viewport={X=1280,Y=720};local hud=world();step()
    local slot=hud.root.children[1].Slot
    check(slot.position.X==-1020 and slot.position.Y==460 and slot.size.X==260,'drawn: kept on a 1280x720 canvas, the left edge and the bottom ('..slot.position.X..','..slot.position.Y..')')
    check(s.minimapOffsetX=='1000' and s.minimapOffsetY=='1000' and E.module.layout(s).at.X==-1032,'the player\'s numbers untouched')
    check(logged('canvas')==0,'known: nothing said')
    -- the title shown asks 22 more at the bottom corners
    load(settings({minimapPlace='bottomleft',minimap='square',minimapOffsetY='1000',minimapInfo='region'}))
    hud=world();step()
    check(hud.root.children[1].Slot.position.Y==-798,'bottomleft with the title: 22 more room above')
    load(settings({minimapPlace='bottomleft',minimap='square',minimapOffsetY='1000',minimapInfo='coordinates'}))
    hud=world();step()
    check(hud.root.children[1].Slot.position.Y==-820,'bottomleft without the title: none')
    -- the viewport is scaled: 3840x2160 at 2 is a 1920x1080 canvas
    load(settings({minimapPlace='topleft',minimap='square',minimapOffsetY='1000'}));E.viewport={X=3840,Y=2160};E.scale=2
    hud=world();step()
    check(hud.root.children[1].Slot.position.Y==1080-260,'viewport over scale')
    -- unknown: today's behaviour, said once
    for _,how in ipairs({'nolib','error','small'}) do
        load(settings({minimapPlace='bottomright',minimap='square',minimapOffsetX='1000',minimapOffsetY='1000'}))
        if how=='nolib' then E.layouts=false elseif how=='error' then E.viewError='no' else E.viewport={X=500,Y=300} end
        hud=world();step()
        check(hud.root.children[1].Slot.position.X==-1032 and hud.root.children[1].Slot.position.Y==-1040,how..': drawn as before')
        step(200)
        check(logged('canvas')==1,how..': said once ('..logged('canvas')..')')
    end
    -- a window resized: seen at the next look, 3 s later at most; the slot written only when it moved; no look each frame
    load(settings({minimapPlace='topleft',minimap='square',minimapOffsetX='900'}))
    hud=world();step()
    local slot=hud.root.children[1].Slot
    check(slot.position.X==900+32-0 and slot.position.Y==40,'1920 wide: inside')
    local reads,writes=E.viewReads,slot.writes
    step(80);check(E.viewReads==reads and slot.writes==writes,'no look within 3 s')
    E.viewport={X=1000,Y=1080};step(20)
    check(E.viewReads==reads+1 and slot.position.X==740 and slot.writes==writes+1,'resized: looked at again, the panel pulled in ('..slot.position.X..')')
    step(200);check(slot.writes==writes+1 and E.viewReads<=reads+3,'then no more writes')
    E.viewport={X=1920,Y=1080};step(100)
    check(slot.position.X==932,'the window large again: back where the numbers say')
end

-- 6e. With "below" at the top right, split the quest from the base list.
-- Preserve native transforms, leave them alone while the big map is open
-- and forget it at a map load. Never shift the worker inspection card.
do
    local QUEST='WBP_QuestAndBaseCampInfoCanvas_C'
    local function part(class,name)
        return widget(class,{name=name,reads=0,RenderTransformPivot={X=.5,Y=.5},
            RenderTransform={Translation={X=0,Y=0},Scale={X=1,Y=1}}})
    end
    local function newQuest(stack)
        local quest=part('Overlay','Overlay_QuestInfo')
        quest.parent=stack
        function quest:IsVisible() return not self.hidden end
        function quest:GetDesiredSize() return {X=518,Y=self.high or 73} end
        stack.children[1]=quest
        return quest
    end
    local function newStack(root)
        local stack=part('VerticalBox')
        function stack:GetDesiredSize()
            self.reads=self.reads+1
            if self.broken then error('no size') end
            return {X=518,Y=self.high or 0}
        end
        root:AddChildToCanvas(stack)
        newQuest(stack)
        stack.children[2]=widget('SizeBox',{name='GG_Timers'})
        return stack
    end
    local function questIn(parent,class)
        local canvas=widget('CanvasPanel',{bpClass=class or QUEST})
        parent:AddChildToCanvas(canvas)
        local root=widget('CanvasPanel',{name='MainCanvas'})
        canvas.WidgetTree=obj({RootWidget=root})
        -- Deliberately put the worker card first. Child order is not a contract.
        local worker=widget('CanvasPanel',{name='CanvasPanel_WorkerSimpleInfo'})
        root:AddChildToCanvas(worker)
        worker:AddChildToCanvas(widget('UserWidget',{name='WBP_WorkerSimpleDetail'}))
        local stack=newStack(root)
        return stack,canvas,worker
    end
    local function worldQ(opts) -- a world whose HUD has its quest panels (and what is around them) before the minimap is drawn
        local template=newHud({flags=0x20});E.notify[HUD](template)
        local hud=newHud();E.hud=hud
        local q={}
        if not (opts and opts.none) then
            questIn(hud.root,'WBP_Other_C');q.live,q.canvas,q.worker=questIn(hud.root);questIn(hud.root,'WBP_Other2_C')
            local other=newHud();q.stray=questIn(other.root) -- another HUD's (a template's, an old one): never touched
            E.all[QUEST]={q.stray,q.live}
        end
        E.notify[HUD](hud);jobs()
        return hud,q
    end
    local function tr(q) return q.translation and string.format('%g,%g',q.translation.X,q.translation.Y) or 'none' end
    local function below(t) local s=settings({minimap='square',minimapPlace='topright',minimapPanels='below'});for k,v in pairs(t or {}) do s[k]=v end;return s end
    local function others(hud) local n=0;for _,c in ipairs(hud.root.children) do if c.moves then n=n+1 end end return n end
    -- the sum: the drawn bottom edge, the 12 gap, less the 28 the game's quest list sits down; never negative
    local M=load(settings())
    check(M.below(40,260)==284 and M.below(140,260)==384 and M.below(40,310)==334 and M.below(0,10)==0 and M.PANEL_GAP==12 and M.QUEST_TOP==28,'the sum')
    check(M.layout(settings({minimapPanels='below'})).panels==true and not M.layout(settings()).panels and not M.layout(settings({minimapPanels='game'})).panels,'the layout takes the word')
    -- the game's place: nothing touched, no call at all (default, "game", "below" away from the top right)
    for _,t in ipairs({{},{minimapPanels='game',minimapPlace='topright'},{minimapPanels='below',minimapPlace='topleft'},{minimapPanels='below',minimapPlace='right'},{minimapPanels='below',minimap='off',minimapPlace='topright'}}) do
        load(settings(t));local hud,q=worldQ();step(300)
        check(q.live.moves==nil and q.stray.moves==nil and others(hud)==0,'the game\'s place: no call ('..tostring(t.minimapPanels)..','..tostring(t.minimapPlace)..','..tostring(t.minimap)..')')
    end
    do
        local s=below({minimapPlace='bottomleft',minimapPanels='custom',minimapPanelsX='500',minimapPanelsY='250',minimapSize='317'})
        load(s)
        local hud,q=worldQ()
        q.live.high=400;step(120)
        check(tr(q.live)=='-641,142','custom position independent of minimap corner '..tr(q.live))
        q.live.high=600;step(120)
        check(tr(q.live)=='-641,92' and not q.canvas.moves and not q.worker.moves,'growing stack, separate Pal inspection')
        s.minimapPanels='game';E.api.apply()
        check(tr(q.live)=='0,0','restore after a custom position')
    end
    -- below, top right, medium, offsets 0: 40 + 260 + 12 - 28 = 284; once; the other instance and the other children untouched
    load(below());local hud,q=worldQ();step()
    check(q.live.moves==1 and tr(q.live)=='0,284','below: (0, 284) ('..tr(q.live)..')')
    check(q.stray.moves==nil and others(hud)==0,'only the HUD\'s own panels moved')
    step(300);check(q.live.moves==1,'no call while nothing changes ('..q.live.moves..')')
    check(not q.canvas.moves and not q.worker.moves and not q.worker.children[1].moves,'the worker inspection card and its canvas keep their positions')
    check(not q.live.children[2].moves,'a Growing Grounds timer follows its parent once')
    load(below());hud,q=worldQ()
    q.live.name='UnknownPanel'
    step(120)
    check(not q.live.moves and not q.canvas.moves and not q.worker.moves,'never move an unknown panel or its full parent')
    q.live.name='VerticalBox';step(120)
    check(tr(q.live)=='0,284','a late stack is found by name')
    load(below());hud,q=worldQ()
    q.live.children[1].name='SomethingElse'
    step(3)
    check(not q.live.moves and not q.canvas.moves,'a generic VerticalBox without the quest overlay is not a target')
    load(below());hud,q=worldQ();q.live.RenderTransform.Translation={X=7,Y=-5};step()
    check(tr(q.live)=='7,279','preserves existing offsets while moving the stack')
    E.settings.minimapPanels='game';E.api.apply()
    check(tr(q.live)=='7,-5' and not q.canvas.moves,'restores the original offset only on the stack')
    -- another size, a vertical offset, the limit
    load(below({minimapSize='large'}));hud,q=worldQ();step();check(tr(q.live)=='0,334','large: 40 + 310 + 12 - 28')
    load(below({minimapOffsetY='100'}));hud,q=worldQ();step();check(tr(q.live)=='0,384','100 down: 384')
    -- Until the list has a height, only move it below a map that covers the
    -- column and leaves space for its top edge in the upper half of the HUD.
    local C={X=1920,Y=1080}
    local function pos(x,y,canvas,high,wide,size)
        local at={X=x,Y=y}
        if not M.inColumn(at,canvas) then return '0,0' end
        local y,dx=M.panels(at,size or 260,canvas,high,wide)
        return string.format('%g,%g',dx,y)
    end
    check(pos(-32,40,C)=='0,284' and pos(-32,268,C)=='0,512' and pos(-32,269,C)=='0,0','unknown height: keep the upper half rule')
    check(pos(-545,40,C)=='0,284' and pos(-546,40,C)=='0,0' and pos(-1032,40,C)=='0,0','beside the column: nothing to clear')
    check(pos(-32,40,nil)=='0,284' and pos(-32,820,nil)=='0,0' and pos(-32,40,{X=1280,Y=720})=='0,284' and pos(-32,140,{X=1280,Y=720})=='0,0','a canvas not known counts as 1080 high; a lower one has less room')
    load(below({minimapOffsetY='1000'}));hud,q=worldQ();step(300);check(q.live.moves==nil,'1920x1080, drawn at 820 by the limit: the panels stay on screen, at the game\'s place, no call')
    load(below({minimapOffsetY='1000'}));E.viewport={X=1280,Y=720};hud,q=worldQ();step(300);check(q.live.moves==nil,'1280x720, drawn at 460: the same')
    load(below({minimapOffsetX='1000'}));hud,q=worldQ();step(300);check(q.live.moves==nil,'1000 sideways: the minimap is beside the panels, no call')
    load(below({minimapOffsetX='500'}));hud,q=worldQ();step();check(tr(q.live)=='0,284','500 sideways: still over the column\'s left edge, below')
    load(below({minimapOffsetY='200'}));hud,q=worldQ();step();check(tr(q.live)=='0,484' and q.live.moves==1,'200 down: 484, the last step that fits')
    E.viewport={X=1280,Y=720};step(100);check(tr(q.live)=='0,0' and q.live.moves==2,'the window resized lower: no room below any more, back to the game\'s place, one call')
    -- live changes: the place, the offset, the setting, off and on again; back at once, one call for each change
    local s=below();load(s);hud,q=worldQ();step();check(q.live.moves==1,'start')
    s.minimapOffsetY='100';E.api.apply();check(q.live.moves==1,'a new offset: no step back to the game\'s place in between')
    step();check(tr(q.live)=='0,384' and q.live.moves==2,'a new offset: 384')
    s.minimapPlace='left';E.api.apply();check(tr(q.live)=='0,0' and q.live.moves==3,'the place leaves the top right: back at once, before any step')
    step(300);check(q.live.moves==3,'and stays')
    s.minimapPlace='topright';E.api.apply();step();check(tr(q.live)=='0,384' and q.live.moves==4,'the top right again: below again')
    s.minimapPanels='game';E.api.apply();check(tr(q.live)=='0,0' and q.live.moves==5,'"game": back at once')
    step(100);check(q.live.moves==5,'and stays')
    s.minimapPanels='below';E.api.apply();step();check(tr(q.live)=='0,384' and q.live.moves==6,'"below" again')
    s.minimap='off';E.api.apply();check(tr(q.live)=='0,0' and q.live.moves==7,'the minimap off: back at once')
    step(100);check(q.live.moves==7 and q.stray.moves==nil,'and stays')
    s.minimap='square';E.api.apply();step();check(tr(q.live)=='0,384' and q.live.moves==8,'the minimap on: below')
    -- the big map open: the minimap hides, the panels stay where they are, no back-and-forth; no map in the zone: back
    s=below();load(s);hud,q=worldQ();step()
    local screen=obj({visible=false});function screen:IsVisible() return self.visible end
    E.notify[MAP](screen);screen.visible=true;step(5)
    check(find(hud.root,'Holder').visibility==1 and tr(q.live)=='0,284' and q.live.moves==1,'the big map open: the minimap hidden, the panels stay')
    step(30);screen.visible=false;step(5);check(find(hud.root,'Holder').visibility==3 and q.live.moves==1,'closed: shown, the panels not touched again')
    E.map='None';step(30);check(find(hud.root,'Holder').visibility==1 and tr(q.live)=='0,0' and q.live.moves==2,'a zone with no map: back at the game\'s place')
    E.map='MainMap';step(30);check(tr(q.live)=='0,284' and q.live.moves==3,'the map back: below')
    -- not found: nothing done, said once, the minimap still drawn, looked for again but not said again
    load(below());hud,q=worldQ({none=true});step(300)
    check(find(hud.root,'Holder').visibility==3 and logged('quest and base panels were not found')==1 and logged('ERROR')==0,'not found: said once, the minimap drawn')
    step(400);check(logged('quest and base panels were not found')==1,'still once')
    -- 73 units for the quest, 478 under the map before the Pal commands.
    local function near(a,b) return math.abs(a-b)<.001 end
    local function split(s,x,y,k)
        local quest=s.children[1]
        local scale=s.scale and s.scale.X or 1
        local inverse=quest.scale and quest.scale.X or 1
        return near(scale,k) and near(scale*inverse,1) and s.translation.X==0
            and near(s.translation.Y,y) and near(quest.translation.X*scale,x)
            and near(s.translation.Y+quest.translation.Y*scale,100)
    end
    local function stack(q,high) q.high=high;return q end
    check(M.PROMPTS==290 and pos(-32,40,C,478)=='0,284' and pos(-32,40,C,557)=='0,205','quest not measured yet: keep the vertical limit')
    check(pos(-32,40,C,0)=='0,284' and pos(-32,40,C,'x')=='0,284','a height not known limits nothing')
    check(pos(-32,40,{X=1280,Y=720},200)=='0,202' and pos(-32,269,C,100)=='0,0' and pos(-546,40,C,557)=='0,0','short viewport and non-overlapping offsets')
    local function placement(canvas,high,width,qh,size)
        return M.panels({X=-32,Y=40},size or 260,canvas,high,width,qh)
    end
    local dy,dx,qy,k=placement(C,551,518,73)
    check(dy==211 and dx==-244 and qy==-111 and k==1,'exact fit: base starts at 28+211+73, quest at 128')
    dy,dx,qy,k=placement(C,609,518,73)
    check(near(k,478/536) and near(dy+609*k,762) and near(dy+73*k,284),'tall base fits between map and commands including decoration')
    dy,dx,qy,k=placement(C,900,518,73)
    check(k==.75 and near(dy+900*k,762),'do not make an extreme list unreadably small')
    do
        local cfg=below({minimapSize='491',minimapOffsetX='4'})
        load(cfg);local h,panels=worldQ();local col=stack(panels.live,609)
        local quest=col.children[1];step()
        local width,height,qh=E.api.panelMetrics()
        check(width==518 and height==609 and qh==73,'preview gets current column, quest and GG heights')
        check(tr(col)=='-479,100' and not quest.moves,'491 at X offset 4 moves the whole worker list left '..tr(col)..' '..tr(quest))
        check(not panels.worker.moves and not panels.canvas.moves and not col.children[2].moves,'worker card fixed and GG child inherits the column once')
        col.high=400;step(4)
        check(near(col.translation.X,0) and near(col.translation.Y+73*col.scale.Y,515),'returns below as soon as the list fits')
        col.high=403;step(4)
        check(tr(col)=='-479,100' and near(col.scale.X,1),'one more row would overlap, split again')
        cfg.minimapSize='260';E.api.apply();step()
        check(split(col,-248,211,1),'resize back restores the normal split')
        cfg.minimapPanels='game';E.api.apply()
        check(tr(col)=='0,0' and tr(quest)=='0,0','all native translations restored')
        E.preload()
        check(not E.api.panelMetrics(),'no worker measurement carried across a map change')
    end
    -- Native Base Info is a separate CampName header above the work
    -- mode and worker list. Growing Grounds can replace those children.
    do
        local cfg=below({minimapSize='large',minimapOffsetX='4'})
        load(cfg);local hud,p=worldQ();local col=stack(p.live,560)
        local function item(parent,key,h)
            local w=part('CanvasPanel',key)
            function w:GetDesiredSize() return {X=336,Y=self.high or h or 0} end
            function w:IsVisible() return not self.hidden end
            if parent then w.parent=parent;parent.children[#parent.children+1]=w end
            return w
        end
        local line=item(col,'HorizontalBox_Border_Top',4)
        local panel=item(col,'WBP_IngameMenu_Task_Simple')
        local root=item(nil,'CanvasPanel_0');panel.WidgetTree=obj({RootWidget=root})
        local outer=item(root,'VerticalBox_0')
        local info=item(outer,'CanvasPanel_BaseInfo')
        local blur=item(info,'BackgroundBlur_54')
        local all=item(info,'VerticalBox_All')
        local header=item(all,'CampName',70)
        local work=item(all,'VerticalBox_SimpleInfoToggle_01',387)
        local order=item(work,'CanvasPanel_Order')
        local workers=item(work,'CanvasPanel_WorkerInfo')
        local extra=item(work,'Canvas_RemainPalNum')
        local mission=item(outer,'Overlay_SimpleInfoToggle_01')
        function all:GetDesiredSize()
            return {Y=header:GetDesiredSize().Y+work:GetDesiredSize().Y+(mission.parent==self and 52 or 0)}
        end
        step()
        local function positions(size)
            local tx,ty=col.translation.X,col.translation.Y
            local quest=col.children[1]
            check(near(tx,math.min(-36-size+60,-388)-12) and near(ty+quest.translation.Y+28,128),'left column clears compass')
            check(near(tx+header.translation.X,0) and near(ty+28+73+header.translation.Y,40+size+12),
                'base counts below the map at '..size)
            check(tr(header)==tr(line) and near(ty+28+73+header:GetDesiredSize().Y,128+73+12),'work panel follows quest')
            local rows=mission.parent==all and 439 or 387
            check(near(blur.scale.Y,rows/(rows+header:GetDesiredSize().Y)) and blur.pivot.Y==1,'no orphaned background')
            check(not order.moves and not workers.moves and not extra.moves and not mission.moves and not p.worker.moves and not col.children[2].moves,
                'retain native ownership of worker rows, missions, timers and inspection')
        end
        check(not header.moves and not line.moves and not blur.scale and near(col.translation.X,0),
            '310 fits below: do not move Base Info or the work mode')
        local _,_,_,head=E.api.panelMetrics();check(head==70,'preview gets native header height')
        cfg.minimapSize='491';E.api.apply();step();positions(491)
        step(60);check(header.moves==1 and line.moves==1,'stationary base leaves widgets alone')
        header.high=47;step(5);positions(491)
        cfg.minimapSize='xsmall';E.api.apply();step()
        check(tr(header)=='0,0' and tr(line)=='0,0' and col.translation.X==0 and blur.scale.Y==1,
            'shrinking the map restores the intact panel')
        cfg.minimapSize='491';E.api.apply();step();positions(491)
        panel.hidden=true;col.high=77;step(5)
        check(tr(header)=='0,0' and tr(line)=='0,0' and blur.scale.Y==1 and blur.pivot.Y==.5,'leaving the base restores real header and blur')
        panel.hidden=false;col.high=560;step(5);positions(491)
        order.hidden=true;step(5)
        check(tr(header)=='0,0' and blur.scale.Y==1,'collapsed work rows no longer leave a gap')
        order.hidden=false;step(5);positions(491)
        order.parent=item(nil,'GG_Card_Holder');step(5)
        check(tr(header)=='0,0' and tr(line)=='0,0' and blur.scale.Y==1,'GG replacement stays together')
        work.children={workers,extra};step(5);check(tr(header)=='0,0','no native work mode, no split')
        -- Replace the rows on the same HUD. The provider keeps its own
        -- sections, the mission slot and the hidden game rows throughout.
        work.children={}
        local section=item(work,'ThirdPartyRows')
        local function holder(name)
            local w=item(work,name)
            w.class='VerticalBox';w:SetVisibility(1)
            return w
        end
        local signal=holder('GG_Card_29333e2e_Holder')
        signal.children={order,workers,extra}
        order.parent,workers.parent,extra.parent=signal,signal,signal
        mission.parent=all;all.children={header,mission,work};outer.children={info}
        local function grouped(reason)
            step(5)
            local _,_,_,h=E.api.panelMetrics()
            check(not h and tr(header)=='0,0' and tr(line)=='0,0' and blur.scale.Y==1,reason)
        end
        grouped('older replacement card remains grouped')
        for _,suffix in ipairs({'v2_abc','v1_','v1_abc_extra','v1_nonhex'}) do
            signal.name='OPK_BaseSplit_'..suffix;grouped('ignore '..suffix)
        end
        signal.name='OPK_BaseSplit_v1_0123AbCd'
        signal.class='CanvasPanel';grouped('unexpected marker type')
        signal.class='VerticalBox';signal:SetVisibility(0);grouped('marker must be collapsed')
        signal:SetVisibility(1);step(5);positions(491)
        local _,_,_,hh=E.api.panelMetrics();check(hh==47,'opted-in preview follows current header')
        check(not signal.moves and not section.moves and signal:GetVisibility()==1,'card remains provider-owned')
        local duplicate=holder('OPK_BaseSplit_v1_cafe');grouped('ambiguous opt-in')
        duplicate:RemoveFromParent();step(5);positions(491)
        cfg.minimapSize='large';E.api.apply();step()
        check(tr(header)=='0,0' and near(col.translation.X,0),'opt-in leaves a fitting card intact')
        cfg.minimapSize='491';E.api.apply();step();positions(491)
        signal:RemoveFromParent();signal.alive=false;grouped('removing marker revokes the split immediately')
        local nested=holder('OPK_BaseSplit_v1_bed');nested:RemoveFromParent()
        section.children={nested};nested.parent=section;grouped('ignore nested marker')
        holder('OPK_BaseSplit_v1_beef');step(5);positions(491)
        mission.parent=outer;outer.children={info,mission};all.children={header,work}
        work.children={order,workers,extra};order.parent,workers.parent,extra.parent=work,work,work
        step(5);positions(491)
        cfg.minimapPanels='custom';E.api.apply();step()
        check(tr(header)=='0,0' and tr(line)=='0,0' and blur.scale.Y==1,'custom position remains grouped')
        cfg.minimapPanels='below';E.api.apply();step();positions(491)
        cfg.minimapPanels='game';E.api.apply()
        check(tr(col)=='0,0' and tr(header)=='0,0' and tr(line)=='0,0' and blur.scale.Y==1 and blur.pivot.Y==.5,
            'restoring the game puts every original widget back')
    end
    dy,dx,qy,k=placement({X=822,Y=1080},557,518,73)
    check(dx<0,'the last pixel fits beside the map')
    for _,canvas in ipairs({{X=821,Y=1080},{X=640,Y=1080},false}) do
        dy,dx,qy,k=placement(canvas,557,518,73)
        check(dy==205 and dx==0 and qy==0 and k==1,'unknown or narrow canvas: keep the safe vertical limit')
    end
    load(below());hud,q=worldQ();local s=stack(q.live,557);local quest=s.children[1];step()
    local ratio=478/484
    check(split(s,-244,284-73*ratio,ratio),'the quest alone goes left and stays full size')
    check(not q.canvas.moves and not q.worker.moves and not q.worker.children[1].moves and not s.children[2].moves,'inspection stays anchored, timers follow the base')
    step(300);check(s.moves==1 and quest.moves==1 and s.reads>=75 and s.reads<=102,'no idle transform writes, read every 100 ms')
    s.high=609;step(4);check(split(s,-244,284-73*478/536,478/536),'a growing base leaves the quest stationary')
    s.high=77;step(4);check(split(s,-244,211,1) and s.pivot.X==.5 and quest.pivot.Y==.5,'leaving the base restores both scales and pivots')
    s.high=500;quest.high=140;step(4);check(split(s,-244,144,1),'a second quest consumes no extra space below the map')
    s.broken=true;step(62);check(split(s,-244,144,1) and logged('ERROR')==0,'keep the last good measurement')
    s.broken=false;quest.hidden=true;step(4)
    check(tr(quest)=='0,0' and tr(s)=='0,284' and near(s.scale.X,478/500),'a collapsed quest leaves the base below the map')
    quest.hidden=false;step(4);check(split(s,-244,144,1),'quest reappears')
    E.settings.minimapOffsetX='100';E.api.apply();step()
    check(split(s,-344,144,1),'horizontal map offset adjusts the quest alone')
    E.settings.minimapPanels='game';E.api.apply()
    check(tr(s)=='0,0' and tr(quest)=='0,0','reset both translations')
    load(below({minimapEnlarge='h'}));hud,q=worldQ();s=stack(q.live,300);step()
    E.held=true;step(2);check(split(s,-439,406,1),'hold to enlarge: extra space below, quest further left')
    E.held=false;step(2);check(split(s,-244,211,1),'release restores both positions')
    load(below());hud,q=worldQ();s=stack(q.live,609);quest=s.children[1]
    s.RenderTransform.Translation={X=7,Y=-5};quest.RenderTransform.Translation={X=2,Y=4}
    s.RenderTransform.Scale={X=.9,Y=.95};quest.RenderTransformPivot={X=.25,Y=.6};step()
    E.settings.minimap='off';E.api.apply()
    check(tr(s)=='7,-5' and tr(quest)=='2,4' and s.scale.X==.9 and s.scale.Y==.95 and quest.pivot.X==.25 and quest.pivot.Y==.6,'restore native transforms on both widgets')
    load(below());hud,q=worldQ();s=stack(q.live,557);s.broken=true;step(62);check(tr(q.live)=='0,284' and q.live.moves==1 and logged('ERROR')==0,'a height never read limits nothing')
    load(below());hud,q=worldQ();s=stack(q.live,609);step()
    quest=s.children[1];quest.parent=widget('VerticalBox');local replacement=newQuest(s);step(4)
    check(quest.moves==1 and replacement.moves==1 and split(s,-244,284-73*478/536,478/536),'a replaced quest is reacquired without writing to the detached one')
    -- the stack replaced by the game (the kept one no longer valid): the new one is found through the widget and read
    load(below());hud,q=worldQ();s=stack(q.live,557);step();local root=s.parent
    s:RemoveFromParent();s.alive=false;local s2=stack(newStack(root),300);step(31)
    check(tr(s2)=='0,211' and s2.reads>=1 and not q.canvas.moves,'a new stack: found again and read')
    s2:RemoveFromParent();s2.parent=widget("CanvasPanel");local s3=stack(newStack(root),300);step(31)
    check(tr(s3)=='0,211' and s3.moves==1,'detached stack replaced even at unchanged height')
    s3:RemoveFromParent();s3.parent=widget("CanvasPanel")
    E.settings.minimapPanels='game';E.api.apply()
    check(s3.moves==1 and s3.children[1].moves==1,'a stack now owned by another panel and its quest are never reset')
    -- the panels found late (not there at the first step): one move, straight to where the block fits
    load(below());hud,q=worldQ({none=true});step(10);local late=questIn(hud.root);s=stack(late,557);step(200)
    check(split(late,-244,284-73*478/484,478/484) and late.moves==1,'found late: one split ('..tr(late)..', '..tostring(late.moves)..' moves)')
    -- a new HUD in the same world (no map load) while the old one is still valid: its own block is read, not the old one's
    load(below());hud,q=worldQ();s=stack(q.live,300);step(40);check(tr(q.live)=='0,211','the first HUD: 211')
    local hudB=newHud();local wB=questIn(hudB.root);local sB=stack(wB,557);local before=s.reads
    E.all[QUEST]={q.live,wB};E.hud=hudB;E.notify[HUD](hudB);jobs();step(100)
    check(split(wB,-244,284-73*478/484,478/484) and wB.moves==1 and sB.reads>=1 and s.reads==before,'a new HUD: its own block read, one split ('..tr(wB)..', '..tostring(wB.moves)..' moves)')
    -- outside the column or down among the controls: no height read
    load(below({minimapOffsetX='600'}));hud,q=worldQ();s=stack(q.live,557);step(300);check(s.reads==0 and q.live.moves==nil,'beside the column: not read ('..s.reads..')')
    load(below({minimapOffsetY='1000'}));hud,q=worldQ();s=stack(q.live,557);step(300);check(s.reads==0 and q.live.moves==nil,'in the prompt area: not read ('..s.reads..')')
    load(settings({minimap='square',minimapPlace='topright',minimapPanels='game'}));hud,q=worldQ();s=stack(q.live,557);step(100)
    check(s.reads==0 and q.live.moves==nil,'"game": the height is not read')
    load(below({minimapPlace='topleft'}));hud,q=worldQ();s=stack(q.live,557);step(100);check(s.reads==0,'away from the top right: not read')
    -- a map load forgets the handle: the old world's panels are not touched again, the next world's HUD gets its own
    load(below());hud,q=worldQ();step();check(q.live.moves==1,'a world')
    E.preload();step(5);local hud2,q2=worldQ();step()
    check(q.live.moves==1 and tr(q2.live)=='0,284' and q2.live.moves==1,'the next world: its own panels moved, the old ones left')
end
-- 6f. the dungeons (PK, 20 Dec 2026: "id like that on the minimap, the dungeon that are done are grey out like the effigies,
-- customisable so the player can disabled it or remote the already done dungeons"): drawn from the game's dungeon models
-- (the game makes no place for them on 1.1), at each one's entrance on the land; cleared while its BossState is Dead (1).
-- "off" (default): none, the models not looked for; "all": those near, a cleared one grey with the game's check;
-- "open": only those not cleared
do
    local function model(x,y,state,t) local m=obj({BossState=state,RepFieldWarpPointLocation={X=x*100,Y=y*100,Z=0}});for k,v in pairs(t or {}) do m[k]=v end;return m end
    local function shown(hud)
        local by,n={},0
        for _,i in ipairs(all(hud.root.children[1],'Icon')) do if i.visibility==3 then n=n+1;local k=i.texture.path:match('T_icon_compass_[%w]+');by[k]=by[k] or {};by[k][#by[k]+1]=i end end
        return by,n
    end
    local function checks(hud) local t={};for _,c in ipairs(all(hud.root.children[1],'Check')) do if c.visibility==3 then t[#t+1]=c end end return t end
    local function grey(i) return i.brush=='texture' and i.tint and i.tint.R==0.5 and i.tint.G==0.5 and i.tint.B==0.5 and i.tint.A==0.92 end
    local function plain(i) return i.brush=='texture' and (i.tint==nil or i.tint.R==1 and i.tint.A==1) end
    local function count(by) return by.T_icon_compass_dungeon and #by.T_icon_compass_dungeon or 0 end
    local M=load(settings())
    check(M.layout(settings()).dungeons==nil and M.layout(settings({minimapDungeons='off'})).dungeons==nil and M.layout(settings({minimapDungeons='all'})).dungeons=='all' and M.layout(settings({minimapDungeons='open'})).dungeons=='open','the layout takes the word')
    check(M.BOSS_DEAD==1,'Dead is 1 in the game\'s list')
    -- two dungeons near (one cleared, the other a sealed realm), one far, and a fast travel point; a search by the base class
    -- returns the sealed realms too
    local function scene()
        E.all.PalLocationPointFastTravel={point(-70,0)}
        local m1,m2=model(60,0,1),model(0,80,0)
        E.all.PalDungeonInstanceModel={m1,m2,model(9000,9000,1)}
        return m1,m2
    end
    -- "off": none drawn, the models not looked for
    load(settings());local m1,m2=scene();local hud=world();local before=E.searches;step(100)
    local by,n=shown(hud)
    check(n==1 and count(by)==0 and by.T_icon_compass_FTtower and E.searches==before,'off: no dungeon drawn, none looked for')
    -- "all": both near ones, the cleared one a little grey with the game's check at its bottom right; the fast travel point plain
    load(settings({minimapDungeons='all'}));m1,m2=scene();hud=world();before=E.searches;step(100)
    by,n=shown(hud)
    local g,p;for _,i in ipairs(by.T_icon_compass_dungeon or {}) do if grey(i) then g=i else p=i end end
    check(n==3 and count(by)==2 and g and p and grey(g) and plain(p) and plain(by.T_icon_compass_FTtower[1]),'all: both near dungeons, the cleared one a little grey; the far one left out')
    check(E.searches==before+1,'the dungeons looked for once ('..(E.searches-before)..')')
    check(g.Slot.size.X==24 and p.Slot.size.X==24 and by.T_icon_compass_FTtower[1].Slot.size.X==30,'a little smaller than a place: 24 of 30')
    local cs=checks(hud)
    check(#cs==1 and cs[1].texture.path:find('T_icon_compass_ClearCheck',1,true) and cs[1].Slot.size.X==12 and math.abs(cs[1].Slot.position.X-(g.Slot.position.X+12+7.2-6))<1e-6,'the game\'s check at its bottom right')
    -- the boss is back: plain again; beaten: grey again; the other beaten: grey too
    m1.BossState=0;step(31);by=shown(hud)
    check(count(by)==2 and plain(by.T_icon_compass_dungeon[1]) and plain(by.T_icon_compass_dungeon[2]) and #checks(hud)==0,'the boss is back: plain, no check')
    m1.BossState=1;m2.BossState=1;step(31);by=shown(hud)
    check(grey(by.T_icon_compass_dungeon[1]) and grey(by.T_icon_compass_dungeon[2]) and #checks(hud)==2,'both beaten: both grey')
    -- the game removed a dungeon and made a new one (announced, its entrance known a moment later)
    m1.alive=false;step(31);check(count((shown(hud)))==1,'a dungeon the game removed: gone')
    local m3=obj({BossState=0,RepFieldWarpPointLocation={X=0,Y=0,Z=0},FieldWarpPointTransform={Translation={X=0,Y=0,Z=0}}})
    E.notify['/Script/Pal.PalDungeonInstanceModel'](m3);step(31);check(count((shown(hud)))==1,'a new dungeon with no entrance yet: not drawn')
    m3.RepFieldWarpPointLocation={X=-4000,Y=3000,Z=0};step(31);by=shown(hud)
    check(count(by)==2 and #checks(hud)==1,'its entrance known: drawn, in its colours')
    local sealed=model(20,-40,1);E.notify['/Script/Pal.PalDungeonInstanceModelFixedDungeon'](sealed);E.notify['/Script/Pal.PalDungeonInstanceModel'](sealed);step(31)
    check(count((shown(hud)))==3 and #checks(hud)==2,'a sealed realm announced, even twice: drawn once')
    -- a state that cannot be read: the dungeon is not drawn, nothing said as an error
    setmetatable(m3,{__index=function(_,k) if k=='BossState' then error('gone') end end});m3.BossState=nil;step(31)
    check(count((shown(hud)))==2 and logged('ERROR')==0,'a state that cannot be read: left out, no error')
    -- a dungeon's place, if the game makes one, is not drawn a second time
    load(settings({minimapDungeons='all'}));m1,m2=scene();E.all.PalLocationPointDungeonPortal={point(60,0)};hud=world();step()
    check(count((shown(hud)))==2,'a dungeon with a place of the game: drawn once')
    load(settings());scene();E.all.PalLocationPointDungeonPortal={point(60,0)};hud=world();step()
    check(count((shown(hud)))==1,'off: the game\'s own place is still drawn, as before')
    -- "open": the cleared one is not drawn, until its boss is back
    load(settings({minimapDungeons='open'}));m1,m2=scene();hud=world();step()
    by,n=shown(hud)
    check(n==2 and count(by)==1 and plain(by.T_icon_compass_dungeon[1]) and by.T_icon_compass_FTtower and #checks(hud)==0,'open: the cleared dungeon left out')
    m1.BossState=0;step(31);by,n=shown(hud);check(n==3 and count(by)==2,'its boss is back: drawn')
    m2.BossState=1;step(31);check(count((shown(hud)))==1,'the other beaten: left out')
    -- an object that is no dungeon any more at a far dungeon's address (its state reads as nothing), and the new dungeon
    -- announced at the same entrance: one icon, the new one's
    load(settings({minimapDungeons='all'}));E.all.PalDungeonInstanceModel={model(3000,0,1)};local old=E.all.PalDungeonInstanceModel[1]
    hud=world();step(31);old.BossState=nil;E.notify['/Script/Pal.PalDungeonInstanceModel'](model(3000,0,1))
    E.pc.Pawn.at.X=3000*100-5000;step(31)
    by=shown(hud);check(count(by)==1 and grey(by.T_icon_compass_dungeon[1]) and #checks(hud)==1,'an address taken by another object: forgotten, the new dungeon drawn once ('..count(by)..')')
    -- no look at the dungeons for more than 30 s (the big map open): they are looked for afresh, not read from old handles
    load(settings({minimapDungeons='all'}));m1,m2=scene();hud=world();step(31);before=E.searches
    local screen=obj({visible=true});function screen:IsVisible() return self.visible end;E.notify[MAP](screen)
    step(950);m1.alive=false;E.all.PalDungeonInstanceModel={m2};screen.visible=false;step(35)
    check(E.searches==before+1 and count((shown(hud)))==1,'after 30 s unseen: looked for afresh ('..(E.searches-before)..' searches)')
    -- a map load forgets the dungeons; the next world's are looked for again
    load(settings({minimapDungeons='all'}));m1,m2=scene();hud=world();step();check(#checks(hud)==1,'a world')
    E.preload();E.all.PalDungeonInstanceModel={model(10,10,0)};local hud2=world();before=E.searches;step(31)
    by=shown(hud2);check(count(by)==1 and #checks(hud2)==0 and E.searches==before+1,'the next world: its own dungeons, looked for once')
end
-- 6g. the bosses (PK, 20 Dec 2026: "field bosses and towers on the minimap, like the dungeons ... a beaten one greyed with the
-- game's check; a third word leaves the beaten ones out ... the game's own boss and tower pictures, at the size other places
-- have"). The field bosses are the map's list, each drawn with the map's own boss icon (it shows the portrait, a "?" or a
-- poster, and knows from the player's record whether they beat it); the towers' and the lone bosses' places (the World
-- Tree's and the whale) ask their boss tower. "off" (default): the towers as before, nothing else, nothing read; "all": a
-- beaten one grey with the game's check; "unbeaten": only the others.
do
    local TOWER,KEY,GATE='T_icon_compass_tower','T_icon_compass_KeyBoss','T_icon_compass_BossGate'
    local function tower(x,y,beaten,kind)
        local p=point(x,y);p.BossTower=obj({BossType=kind or 1,beaten=beaten,asks=0})
        function p.BossTower:IsLocalBossDefeated() self.asks=self.asks+1;if self.broken then error('gone') end return self.beaten end
        function p:IsA(path) return path=='/Script/Pal.PalLocationPoint_StandaloneBoss' and not self.other end -- other: another object at its address
        return p
    end
    local function places(hud) -- the place icons shown, by picture
        local by,n={},0
        for _,i in ipairs(all(hud.root.children[1],'Icon')) do if i.visibility==3 then n=n+1;local k=i.texture.path:match('T_icon_compass_[%w]+');by[k]=by[k] or {};by[k][#by[k]+1]=i end end
        return by,n
    end
    local function count(by,k) return by[k] and #by[k] or 0 end
    local function checks(hud) local t={};for _,c in ipairs(all(hud.root.children[1],'Check')) do if c.visibility==3 then t[#t+1]=c end end return t end
    local function grey(i) return i.tint and i.tint.R==0.5 and i.tint.G==0.5 and i.tint.B==0.5 and i.tint.A==0.92 end
    local function plain(i) return i.tint==nil or i.tint.R==1 and i.tint.A==1 end
    local function bosses() local t={};for _,w in ipairs(E.created) do if w.visibility==3 and not w.removed then t[w.args[3]]=w end end return t end
    local function n(t) local c=0;for _ in pairs(t) do c=c+1 end return c end
    local M=load(settings())
    check(M.layout(settings()).bosses==nil and M.layout(settings({minimapBosses='off'})).bosses==nil and M.layout(settings({minimapBosses='open'})).bosses==nil
        and M.layout(settings({minimapBosses='all'})).bosses=='all' and M.layout(settings({minimapBosses='unbeaten'})).bosses=='unbeaten','the layout takes the word')
    -- near the player: two towers (one beaten), two lone bosses (the gate's beaten), one far; the map's list: a Pal boss (the
    -- nearest), a beaten one, a person (twice in the list; the farthest), an oil rig, one far, one on the World Tree's map; a
    -- fast travel point
    local t1,t2,l1,l2,l3
    local function scene()
        t1,t2=tower(50,0,true,3),tower(-50,0,false,1)
        l1,l2,l3=tower(0,60,false,10),tower(0,-60,true,13),tower(9000,0,false,11)
        E.all.PalLocationPoint_BossTower={t1,t2}
        E.all.PalLocationPoint_StandaloneBoss={l1,l2,l3}
        E.all.PalLocationPointFastTravel={point(-70,0)}
        E.bossRows={{'81_1_grass_FBOSS_1','BOSS_GrassPanda',30,20,20},{'81_1_forest_FBOSS_2','BOSS_FoxMage',28,-30,30},
            {'BOSS_Male_Ninja','None',28,30,-40},{'BOSS_Male_Ninja','None',28,30,-40},{'REGION_Oilrig_2','None',30,-30,-30},
            {'81_6_Ocean_FBOSS_1','BOSS_Umihebi',55,9000,9000},{'tree_FBOSS_1','BOSS_Tree',60,20,-20}}
        E.mapOf=function(at) if at.X==2000 and at.Y==-2000 then return 'Tree' end end
        E.defeated={['81_1_forest_FBOSS_2']=true}
    end
    -- "off": the towers as before (plain, the beaten one too), nothing else; the list and the lone bosses not looked for
    load(settings());scene();local hud=world();local before,reads=E.searches,E.listReads;step(100)
    local by,k=places(hud)
    check(k==3 and count(by,TOWER)==2 and plain(by[TOWER][1]) and plain(by[TOWER][2]) and #checks(hud)==0,'off: the towers as before, no check ('..k..' icons)')
    check(count(by,KEY)==0 and count(by,GATE)==0 and #E.created==0 and E.searches==before and E.listReads==reads and t1.BossTower.asks==0,'off: no boss drawn, read nor asked')
    check(E.notify['/Script/Pal.PalLocationPoint_StandaloneBoss']==nil,'off: the lone places\' announcement not even asked for')
    -- "all"
    load(settings({minimapBosses='all'}));scene();hud=world();before=E.searches;step(100)
    by,k=places(hud)
    local beatenTower=grey(by[TOWER][1]) and by[TOWER][1] or by[TOWER][2]
    local openTower=beatenTower==by[TOWER][1] and by[TOWER][2] or by[TOWER][1]
    check(k==5 and count(by,TOWER)==2 and grey(beatenTower) and plain(openTower) and beatenTower.Slot.size.X==38,'all: the beaten tower grey, the other plain, both their size')
    check(count(by,KEY)==1 and count(by,GATE)==1 and plain(by[KEY][1]) and grey(by[GATE][1]) and by[KEY][1].Slot.size.X==30 and by[GATE][1].Slot.size.X==30,'the lone bosses: a key, the last boss\'s gate beaten grey, at a place\'s size; the far one left out')
    check(E.searches==before+1,'the lone bosses looked for once ('..(E.searches-before)..')')
    local b=bosses()
    check(n(b)==3 and b['81_1_grass_FBOSS_1'] and b['81_1_forest_FBOSS_2'] and b['BOSS_Male_Ninja'],'the field bosses near: three icons (the person once, no oil rig, the far one and the World Tree\'s left out)')
    check(logged('Minimap: 5 field bosses read from the map\'s list')==1 and E.listReads==1,'the list read once: '..tostring(E.listReads))
    local pal,done,person=b['81_1_grass_FBOSS_1'],b['81_1_forest_FBOSS_2'],b['BOSS_Male_Ninja']
    check(table.concat({pal.args[1],pal.args[2],pal.args[3],pal.args[4],pal.args[5],pal.args[7]},',')=='BOSS_GrassPanda,30,81_1_grass_FBOSS_1,BOSS_GrassPanda,81_1_grass_FBOSS_1,MainMap' and pal.args[6].X==2000,'set to its boss, as the map sets its own')
    check(pal.Slot.size.X==64 and math.abs(pal.scale.X-30/42)<1e-9 and math.abs(person.scale.X-30/42)<1e-9,'the boss frame as large as a place, the poster at the map\'s size beside it')
    check(plain(pal) and grey(done) and plain(person) and done.Image_ClearMark.visibility==1,'the beaten boss grey, its own check taken out')
    local cs=checks(hud)
    check(#cs==3,'three checks: the tower, the gate, the field boss ('..#cs..')')
    local mine;for _,c in ipairs(cs) do if math.abs(c.Slot.position.X-(done.Slot.position.X+32+9-7.5))<1e-6 and math.abs(c.Slot.position.Y-(done.Slot.position.Y+32+9-7.5))<1e-6 then mine=c end end
    check(mine and mine.texture.path:find('T_icon_compass_ClearCheck',1,true) and mine.Slot.size.X==15,'the game\'s check at the boss\'s bottom right, as a dungeon\'s')
    -- a look asks the state of the nearest field boss and of one more in turn among those not known beaten: here the person,
    -- the one other open, at each look; the beaten one never
    local u1,u2,u3=pal.updates,done.updates,person.updates
    step(100)
    check(pal.updates-u1>=3 and person.updates-u3==pal.updates-u1 and done.updates==u2,'the nearest asked at each look ('..(pal.updates-u1)..'), the other open one in turn ('..(person.updates-u3)..'), the beaten one not again')
    -- beaten now: the field boss and the open tower grey; a lone boss's state asked at each look, a beaten one's no more
    local asks,beatenAsks,towerAsks=l1.BossTower.asks,l2.BossTower.asks,t1.BossTower.asks
    E.defeated['81_1_grass_FBOSS_1']=true;t2.BossTower.beaten=true;step(31)
    by=places(hud)
    check(grey(pal) and grey(by[TOWER][1]) and grey(by[TOWER][2]) and #checks(hud)==5 and l1.BossTower.asks==asks+1,'beaten since: grey, with a check')
    check(l2.BossTower.asks==beatenAsks and t1.BossTower.asks==towerAsks,'a tower or a lone boss beaten before: not asked again')
    -- out of reach: hidden; back: the same icons, set again (an icon keeps no other boss), none made
    local made,sets=#E.created,pal.sets
    E.pc.Pawn.at.X=500000;step(31);check(n(bosses())==0 and #checks(hud)==0,'far: no field boss shown')
    E.pc.Pawn.at.X=0;step(31);check(n(bosses())==3 and #E.created==made and pal.sets>=sets,'back: drawn again, no icon made')
    check(grey(bosses()['81_1_forest_FBOSS_2']) and grey(bosses()['81_1_grass_FBOSS_1']),'each asked when set: the beaten ones grey at once, the nearest or not')
    E.defeated['BOSS_Male_Ninja']=true;E.pc.Pawn.at.X=500000;step(31);E.pc.Pawn.at.X=0;step(31)
    local all3=true;for _,w in pairs(bosses()) do all3=all3 and grey(w) end
    check(all3 and n(bosses())==3,'three beaten, set again: all grey at the first look, none waiting for its turn')
    -- several open farther off: one of them asked at each look, in turn
    load(settings({minimapBosses='all'}));scene()
    E.bossRows[#E.bossRows+1]={'81_1_grass_FBOSS_7','BOSS_Kitsunebi',5,60,0};E.bossRows[#E.bossRows+1]={'81_1_grass_FBOSS_8','BOSS_PinkCat',5,-60,0}
    hud=world();step(100)
    local bb=bosses();local near0=bb['81_1_grass_FBOSS_1'].updates;local far0={}
    for _,k in ipairs({'BOSS_Male_Ninja','81_1_grass_FBOSS_7','81_1_grass_FBOSS_8'}) do far0[k]=bb[k].updates end
    step(100);local looks=bb['81_1_grass_FBOSS_1'].updates-near0;local sum,most=0,0
    for k,u in pairs(far0) do local d=bb[k].updates-u;sum=sum+d;most=math.max(most,d) end
    check(looks>=3 and sum==looks and most<looks and bb['81_1_forest_FBOSS_2'].updates==1,'three open farther off: one asked a look ('..sum..' in '..looks..' looks), the beaten one once')
    -- a randomizer world whose manager is not made yet: the list's boss, asked again when the icon is next set
    load(settings({minimapBosses='all'}));scene();hud=world();step(100)
    check(bosses()['81_1_grass_FBOSS_1'] and logged('randomizer cannot be read')==0,'no randomizer manager yet: the list\'s boss, nothing said')
    E.randomizer=obj({});function E.randomizer:GetBossRemap(n) if n:ToString()=='81_1_grass_FBOSS_1' then return name('81_6_Ocean_FBOSS_1') end return n end
    E.pc.Pawn.at.X=500000;step(31);E.pc.Pawn.at.X=0;step(31)
    check(bosses()['81_6_Ocean_FBOSS_1'],'the manager made: the boss the world moved here, once the icon is set again')
    E.randomizer=nil
    -- a randomizer world: the boss the world moved here, the spawner's own kept as the original
    load(settings({minimapBosses='all'}));scene()
    E.randomizer=obj({});function E.randomizer:GetBossRemap(n) if n:ToString()=='81_1_grass_FBOSS_1' then return name('81_6_Ocean_FBOSS_1') end return n end
    hud=world();step(100);pal=bosses()['81_6_Ocean_FBOSS_1']
    check(pal and pal.args[1]=='BOSS_Umihebi' and pal.args[2]==30 and pal.args[4]=='BOSS_GrassPanda' and pal.args[5]=='81_1_grass_FBOSS_1' and pal.args[6].X==2000,'randomizer: the world\'s boss at the spot, at the spot\'s level')
    E.randomizer=nil
    -- "unbeaten": the beaten ones left out; one beaten later goes, none comes back grey
    load(settings({minimapBosses='unbeaten'}));scene();E.bossRows[#E.bossRows+1]={'81_1_grass_FBOSS_9','BOSS_Kitsunebi',5,250,0};hud=world();step(100)
    by,k=places(hud);b=bosses()
    check(k==3 and count(by,TOWER)==1 and plain(by[TOWER][1]) and count(by,KEY)==1 and count(by,GATE)==0,'unbeaten: the beaten tower and gate left out')
    check(n(b)==2 and b['81_1_grass_FBOSS_1'] and b['BOSS_Male_Ninja'] and #checks(hud)==0,'unbeaten: the beaten field boss left out, no check')
    E.defeated['BOSS_Male_Ninja']=true;l1.BossTower.beaten=true;step(31)
    by,k=places(hud);check(k==2 and count(by,KEY)==0 and #checks(hud)==0,'beaten since: the lone boss left out at the next look')
    step(100);check(n(bosses())==1 and bosses()['81_1_grass_FBOSS_1'] and #checks(hud)==0,'the field boss farther off: left out within as many looks as bosses near')
    -- the beaten ones known give their icons back: one coming into reach takes one of them, none made
    local made=#E.created;E.pc.Pawn.at.X=3000;step(31)
    check(bosses()['81_1_grass_FBOSS_9'] and #E.created==made,'one coming near: drawn with an icon a beaten one gave back ('..(#E.created-made)..' made)')
    -- a tower or a lone boss that cannot be asked: drawn plain and asked again, no error; another object at a lone place's
    -- address is no lone boss: forgotten
    load(settings({minimapBosses='all'}));scene();t1.BossTower.broken=true;l1.BossTower.broken=true;hud=world();step(100)
    by=places(hud);check(count(by,TOWER)==2 and plain(by[TOWER][1]) and plain(by[TOWER][2]) and count(by,KEY)==1 and plain(by[KEY][1]) and logged('ERROR')==0,'a boss that cannot be asked: the tower and the lone boss plain')
    local asked=l1.BossTower.asks;step(31);check(l1.BossTower.asks==asked+1,'asked again at the next look')
    l1.BossTower.broken=false;l1.BossTower.beaten=true;step(31);by=places(hud)
    check(count(by,KEY)==1 and grey(by[KEY][1]),'answering again: its state shown')
    local l5=tower(0,50,false,11);l5.BossTower.broken=true;l5.other=true;E.notify['/Script/Pal.PalLocationPoint_StandaloneBoss'](l5);step(31)
    check(count((places(hud)),KEY)==1,'another object at a lone place\'s address: left out')
    l5.BossTower.broken=false;l5.other=false;step(31);check(count((places(hud)),KEY)==1,'forgotten: not asked again until looked for afresh')
    -- the lone bosses: a new one announced is drawn; after 30 s unseen (the big map open) they are looked for afresh
    load(settings({minimapBosses='all'}));scene();hud=world();step(31);before=E.searches
    local l4=tower(-40,40,false,12);E.notify['/Script/Pal.PalLocationPoint_StandaloneBoss'](l4);step(31)
    check(count((places(hud)),KEY)==2,'a lone boss announced: drawn')
    local screen=obj({visible=true});function screen:IsVisible() return self.visible end;E.notify[MAP](screen)
    step(950);l1.alive=false;E.all.PalLocationPoint_StandaloneBoss={l2};screen.visible=false;step(35)
    by=places(hud);check(E.searches==before+1 and count(by,KEY)==0 and count(by,GATE)==1,'after 30 s unseen: looked for afresh ('..(E.searches-before)..' searches)')
    -- the list or the icon missing (a later game): the field bosses off for this panel, said once; the rest of the minimap stays
    load(settings({minimapBosses='all'}));scene();E.missing={WBP_Map_IconBoss_C=true};hud=world();step(100)
    by,k=places(hud);check(k==5 and #E.created==0 and logged('ERROR Minimap, the field bosses off until the next world or settings change: ')==1,'no boss icon: the places stay, said once')
    E.missing=nil;step(31);check(#E.created==0 and logged('ERROR')==1,'not tried again on this panel')
    E.api.apply();step(31);check(n(bosses())==3,'the next panel tries again')
    -- the view turns: a boss icon stays upright, as the others
    load(settings({minimapBosses='all',minimapTurn='turn'}));scene();E.bossRows[#E.bossRows+1]={'81_1_grass_FBOSS_9','BOSS_Kitsunebi',5,250,0}
    hud=world();E.pc.ControlRotation.Yaw=40;step(31)
    local up=true;for _,w in pairs(bosses()) do up=up and w.angle==40 end
    check(up and n(bosses())==3,'turned: the boss icons upright')
    E.pc.Pawn.at.X=3000;step(31);local late=bosses()['81_1_grass_FBOSS_9'] -- 220 m: in reach, the others too
    check(late and late.angle==40 and #E.created==4,'one made while the view is turned: upright too')
    -- a zoom moves the boss icons with the rest
    load(settings({minimapBosses='all'}));scene();hud=world();step(31)
    local w=bosses()['81_1_grass_FBOSS_1'];local x0=w.Slot.position.X
    E.keys[Key.OEM_PLUS]();step();check(w.Slot.position.X~=x0,'+: the boss icon placed again on the layer ('..x0..' then '..w.Slot.position.X..')')
    -- in a dungeon: none of the land above
    load(settings({minimapBosses='all',minimapUnderground='view'}));scene()
    E.all.PalDungeonAreaVolume={volume(0,0,-70000,34000,22000,14000)};hud=world();E.rt=obj({});step(31)
    check(n(bosses())==3,'above: the field bosses')
    E.pc.Pawn.at.Z=-72000;step(60);check(n(bosses())==0,'in a dungeon: none')
    E.pc.Pawn.at.Z=0;step(60);check(n(bosses())==3,'out: back')
    -- twenty near: the sixteen nearest
    load(settings({minimapBosses='all'}));scene();for i=1,17 do E.bossRows[#E.bossRows+1]={'81_2_FBOSS_'..i,'BOSS_Kitsunebi',5,50+i*5,0} end
    hud=world();step(31);local b20=bosses()
    check(n(b20)==16 and b20['81_2_FBOSS_13'] and not b20['81_2_FBOSS_14'],'twenty near: the sixteen nearest ('..n(b20)..')')
    -- one boss coming near and one going at each look: each look still asks one of those already there, in turn, never only
    -- the new one (asked anyway); over twelve looks the turn goes round them all
    load(settings({minimapBosses='all'}));scene()
    for i=1,12 do
        E.bossRows[#E.bossRows+1]={'81_3_FBOSS_'..i,'BOSS_Kitsunebi',5,0,225+i} -- comes in at the i-th look
        E.bossRows[#E.bossRows+1]={'81_4_FBOSS_'..i,'BOSS_PinkCat',5,0,i-225.5} -- goes out at the i-th look
    end
    hud=world();step(31)
    local steady,sums=true,''
    for i=1,12 do
        local there,was=bosses(),{} -- those there before this look, the nearest and the beaten one aside
        there['81_1_grass_FBOSS_1'],there['81_1_forest_FBOSS_2']=nil,nil
        for k,w in pairs(there) do was[k]=w.updates end
        E.pc.Pawn.at.Y=i*100;step(31) -- the Pal boss stays the nearest
        local now,sum=bosses(),0 -- the one gone gave its icon to the new one: not counted
        for k,u in pairs(was) do if now[k]==there[k] then sum=sum+there[k].updates-u end end
        sums=sums..sum
        steady=steady and sum==1 and now['81_3_FBOSS_'..i]~=nil and now['81_4_FBOSS_'..i]==nil and n(now)==15
    end
    check(steady,'one coming near and one going at each look: one of those there asked at each look too ('..sums..')')
    -- an error once some are drawn: those taken away too, said once
    load(settings({minimapBosses='all'}));scene();E.bossRows[#E.bossRows+1]={'81_1_grass_FBOSS_9','BOSS_Kitsunebi',5,250,0};hud=world();step(31)
    check(n(bosses())==3,'three drawn')
    E.setBossError=true;E.pc.Pawn.at.X=3000;step(31)
    check(n(bosses())==0 and logged('ERROR Minimap, the field bosses off until the next world or settings change: ')==1,'a boss icon that cannot be set: all taken away, said once')
    E.setBossError=nil
    -- a map load forgets them: the next world's list and lone bosses are read again
    load(settings({minimapBosses='all'}));scene();hud=world();step(31);reads=E.listReads or 0
    E.preload();local hud2=world();before=E.searches;step(31)
    check((E.listReads or 0)==reads+1 and E.searches==before+1 and n(bosses())==3,'the next world: its own list and lone bosses')
end
-- 7. the view that turns with you: the layer turns, the icons stay upright, the N where north is, the arrow from the view
do
    load(settings({minimap='square',minimapTurn='turn',minimapSize='small',minimapPlace='right',minimapOpacity='80',minimapInfo='coordinates'}))
    E.all.PalLocationPointFastTravel={point(50,0)}
    E.pc.ControlRotation.Yaw=90;E.pc.Pawn.yaw=120
    local hud=world();step()
    local holder=hud.root.children[1]
    check(holder.Slot.anchors.Minimum.X==1 and holder.Slot.align.X==1 and holder.Slot.size.X==210 and holder.opacity==0.8,'right, small, 80 %')
    check(find(holder,'Box').effect.params.Mask.file=='minimap-square.png' and find(holder,'Frame').texture.file=='minimap-square-frame.png','the square mask and frame')
    check(find(holder,'World').angle==-90,'the layer turned: your view up')
    local icon;for _,i in ipairs(all(holder,'Icon')) do if i.visibility==3 then icon=i end end
    check(icon and icon.angle==90,'the icon upright')
    check(find(holder,'Arrow').angle==30,'the arrow: the character against the view')
    local n=find(holder,'North').Slot.position;check(math.abs(n.X-4.2)<1e-6 and math.abs(n.Y-95)<1e-6,'N inside the left frame: north, facing east')
    local turns=find(holder,'World').turns;step(5);check(find(holder,'World').turns==turns,'the same view: nothing written')
    check(find(holder,'Coords').text:match('^%-?%d+, %-?%d+$') and not find(holder,'Region'),'coordinates alone')
end

-- Off-axis bearings distinguish a square rim from the inscribed circle.
do
    local s=settings({minimap='square',minimapTurn='turn',minimapSize='360'})
    load(s)
    local hud=world()
    local function north(yaw,x,y)
        E.pc.ControlRotation.Yaw=yaw;step()
        local n=find(hud.root,'North').Slot.position
        check(math.abs(n.X-x)<1e-6 and math.abs(n.Y-y)<1e-6,s.minimap..' north at '..yaw..' degrees')
    end
    local near,far,radius=7.2,332.8,162.8 -- frame clearance on a 360-unit square
    north(45,near,near)
    north(135,near,far)
    north(-135,far,far)
    north(-45,far,near)
    north(30,170-radius/math.sqrt(3),near)
    north(-120,far,170+radius/math.sqrt(3))
    north(180,170,far)
    local label=find(hud.root,'North')
    local y=label.Slot.position.Y+label.translation.Y
    check(y+20<360 and y>=find(hud.root,'Coords').Slot.position.Y+18,'bottom N clears the frame and coordinates')
    s.minimap='round';E.api.apply()
    local diag=170/math.sqrt(2)
    north(45,170-diag,170-diag)
    s.minimap='square';s.minimapTurn='north';E.api.apply()
    north(45,170,0)
end

-- Notes use the journal row, including punctuation, independently of the effigy filters.
do
    load(settings({minimapNotes='missing'}))
    local function note(x,key)
        local o=relic(x,0,0,false,1)
        o.NoteRowName={Key=name(key)}
        return o
    end
    local a,b=note(25,'Day1-1'),note(40,'Day2')
    E.all.PalLevelObjectNote={a,b,note(800,'Day3')}
    E.record={Notes={'Day2'}}
    local hud=world();step(60)
    local function visibleNotes()
        local n,grey=0,0
        for _,i in ipairs(all(hud.root,'Icon')) do
            if i.visibility==3 and i.texture.file=='collection-note.png' then
                if i.tint.R>0 then
                    check(i.tint.A==0.78 and i.tint.B<1,"collected page partly grey and faded")
                    grey=grey+1
                else
                    check(i.tint.A==1 and i.tint.G==0.584 and i.tint.B==1,"same blue page as the inventory")
                end
                n=n+1
            end
        end
        return n,grey
    end
    check(visibleNotes()==1,'only nearby missing note by row key')
    a.bPickedInClient=true
    local changed=assert(E.pickups['/Game/Pal/Blueprint/MapObject/Object/LevelObject/BP_LevelObject_Note.BP_LevelObject_Note_C:OnUpdatePickupStatus'])
    changed();check(visibleNotes()==1,'no widget writes in a pickup hook')
    step()
    check(visibleNotes()==0,'fresh pickup removes the note')
    E.settings.minimapNotes='shown';E.api.apply();step(61)
    local n,grey=visibleNotes()
    check(n==2 and grey==2,'both journal and fresh pickup greyed')
    E.settings.minimapNotes='off';E.api.apply();step(61)
    check(visibleNotes()==0,'disable notes while playing')

    load(settings({minimapNotes='missing'}))
    local attempts=0
    RegisterHook=function() attempts=attempts+1;error('unavailable event') end
    local c=note(25,'Day3')
    E.all.PalLevelObjectNote={c}
    hud=world();step()
    check(visibleNotes()==1,'a loader without the pickup event still shows notes')
    c.bPickedInClient=true;step(61)
    check(visibleNotes()==0 and attempts==1,'periodic fallback without retrying registration')
end

-- Changing either effect preserves the checks and the uncollected colours.
do
    load(settings({minimapEffigies='shown',minimapNotes='shown'}))
    local note=relic(20,0,0,true,1)
    note.NoteRowName={Key=name('Day2')}
    E.all.PalLevelObjectNote={note}
    E.all.PalLevelObjectRelic={relic(30,0,0,true,2),relic(40,0,1,false,3)}
    local hud=world();step()
    for grey,saturation in pairs({off=0,light=0.45,medium=0.7,strong=1}) do
        for fade,alpha in pairs({off=1,light=0.78,medium=0.6,strong=0.4}) do
            E.settings.minimapCollectedGrey,E.settings.minimapCollectedFade=grey,fade
            E.api.apply();step(61)
            local icons,badges=0,0
            for _,i in ipairs(all(hud.root,'Icon')) do
                if i.visibility==3 then
                    icons=icons+1
                    if i.texture.path and i.texture.path:find('Relic_01') then
                        check(i.tint.A==1 and i.tint.R==1 and not i.material,'uncollected stays unchanged')
                    elseif i.texture.file=='collection-note.png' then
                        local t=i.tint
                        check(t.A==alpha and not i.material,'journal fade independent of tint')
                        if grey=='off' then check(t.R==0 and t.G==0.584 and t.B==1,'inventory blue preserved')
                        elseif grey=='strong' then check(t.R==t.G and t.G==t.B,'full grey')
                        else check(t.R>0 and t.R<t.G and t.G<t.B and math.abs(t.B-t.R-0.88*(1-saturation))<0.001,'partial grey') end
                    else
                        check(i.tint.A==alpha and i.tint.R==(grey=='off' and 1 or 0.88)
                            and (i.material and i.material.params.Saturation or 0)==saturation,grey..' / '..fade)
                    end
                end
            end
            for _,b in ipairs(all(hud.root,'Check')) do if b.visibility==3 then badges=badges+1 end end
            check(icons==3 and badges==2,'checks stay visible for both pickups')
        end
    end
end

-- 7b. effigies: the effigy's shape, grey and dark, until picked up, then the kind's picture a little grey with a check (by its own flag, or the record for one
-- picked up before); one picked up while you look; the check at the icon's bottom right on the screen when the view turns;
-- off by default
do
    local function relics() return {relic(20,0,0,false,1),relic(0,30,3,true,2),relic(-25,0,1,false,3),relic(500,0,0,false,4)} end
    load(settings());E.all.PalLevelObjectRelic=relics()
    local hud=world();step()
    check(#all(hud.root.children[1],'Icon')==0,'off by default: no effigy')
    load(settings({minimapEffigies='secret'}));local rs=relics();E.all.PalLevelObjectRelic=rs
    E.record={HungerReduction={string.format('%08X%08X%08X%08X',3,0,0xffffffff,255)}}
    hud=world();step()
    local holder=hud.root.children[1]
    check(logged('Loaded: minimap (round, north up, 260 wide, 150 m, effigies secret; + and - zoom)')==1,'said in the load line')
    local function shown()
        local by={}
        for _,i in ipairs(all(holder,'Icon')) do if i.visibility==3 then by[i.texture.file or i.texture.path:match('T_itemicon_Relic[_%d]*')]=i end end
        return by
    end
    local by=shown()
    local n=0;for _ in pairs(by) do n=n+1 end
    check(n==3 and by.T_itemicon_Relic and by.T_itemicon_Relic_03 and by.T_itemicon_Relic_01,'the one not picked up, the kinds\' pictures for those picked up, by flag or by record; the far one left out')
    local secret=by.T_itemicon_Relic
    check(secret.material and secret.material.params.Saturation==1 and secret.material.params.Texture.path:find('T_itemicon_Relic.',1,true),'not picked up: the first kind\'s shape, all grey')
    check(secret.tint.R==0.25 and secret.tint.G==0.25 and secret.tint.B==0.25 and secret.Slot.size.X==20,'darkened, no colour, full size')
    local rings=0;for _,r in ipairs(all(holder,'Ring')) do if r.visibility==3 then rings=rings+1 end end
    check(rings==0,'alone: no medallion')
    local picked=by.T_itemicon_Relic_03
    check(picked.material and picked.material.parent:find('M_UI_ColorSaturation',1,true) and picked.material.params.Saturation==0.45 and picked.material.params.Texture.path:find('T_itemicon_Relic_03',1,true),'picked up: its picture a little grey')
    check(picked.tint.R==0.88 and picked.tint.A==0.78 and by.T_itemicon_Relic_01.material,'a little dimmer; by record too')
    local checks={};for _,c in ipairs(all(holder,'Check')) do if c.visibility==3 then checks[#checks+1]=c end end
    check(#checks==2 and checks[1].texture.path:find('T_icon_compass_ClearCheck',1,true),'the game\'s own check on each one picked up')
    local icon=by.T_itemicon_Relic_03;local c
    for _,k in ipairs(checks) do if math.abs(k.Slot.position.Y-(icon.Slot.position.Y+10+6-5))<1e-6 and math.abs(k.Slot.position.X-(icon.Slot.position.X+10+6-5))<1e-6 then c=k end end
    check(c,'the check at its bottom right')
    rs[1].bPickedInClient=true;step(30)
    by=shown()
    check(by.T_itemicon_Relic and by.T_itemicon_Relic.material and by.T_itemicon_Relic.tint.R==0.88 and by.T_itemicon_Relic.Slot.size.X==20,'picked up now: its picture, a little grey, full size')
    local m=0;for _,r in ipairs(all(holder,'Ring')) do if r.visibility==3 then m=m+1 end end;check(m==0,'still alone')
    -- a game without the effigy picture: a "?", said once
    load(settings({minimapEffigies='secret'}));E.missing={T_itemicon_Relic=true}
    E.all.PalLevelObjectRelic={relic(20,0,0,false,1)};hud=world();step();step(30);E.missing=nil
    local q;for _,x in ipairs(all(hud.root.children[1],'Icon')) do if x.visibility==3 then q=x end end
    check(q.texture.file=='minimap-effigy.png' and logged('the game has no effigy picture')==1,'no effigy picture: a "?", said once')
    -- a game without the grey material: the shape in its colours, darkened
    load(settings({minimapEffigies='secret'}));E.missing={M_UI_ColorSaturation=true}
    E.all.PalLevelObjectRelic={relic(20,0,0,false,1)};hud=world();step();E.missing=nil
    for _,x in ipairs(all(hud.root.children[1],'Icon')) do if x.visibility==3 then q=x end end
    check(not q.material and q.texture.path:find('T_itemicon_Relic.',1,true) and q.tint.R==0.25,'no grey material: the shape darkened')
    -- a game without its check: ours; larger effigies, the check with them
    load(settings({minimapEffigies='secret',minimapEffigyIcons='xlarge'}));E.missing={T_icon_compass_ClearCheck=true}
    E.all.PalLevelObjectRelic={relic(0,30,3,true,2)};hud=world();step();E.missing=nil
    local k=find(hud.root.children[1],'Check');local i;for _,x in ipairs(all(hud.root.children[1],'Icon')) do if x.visibility==3 then i=x end end
    check(k.texture.file=='minimap-check.png','no game check: ours')
    check(i.Slot.size.X==30 and k.Slot.size.X==15 and math.abs(k.Slot.position.X-(i.Slot.position.X+15+9-7.5))<1e-6,'extra large: 30 wide, its check half as wide, at its bottom right')
    -- the view that turns: the check stays at the bottom right on the screen, upright
    load(settings({minimapEffigies='secret',minimapTurn='turn'}));E.all.PalLevelObjectRelic={relic(0,30,3,true,2)}
    E.pc.ControlRotation.Yaw=90;hud=world();step()
    holder=hud.root.children[1]
    local i;for _,x in ipairs(all(holder,'Icon')) do if x.visibility==3 then i=x end end
    local k=find(holder,'Check')
    check(math.abs(k.Slot.position.X-(i.Slot.position.X+10-6-5))<1e-6 and math.abs(k.Slot.position.Y-(i.Slot.position.Y+10+6-5))<1e-6,'turned back on the layer')
    check(k.angle==90 and i.angle==90,'upright')
    E.pc.ControlRotation.Yaw=0;step()
    check(math.abs(k.Slot.position.X-(i.Slot.position.X+10+6-5))<1e-6 and k.angle==0,'the view turned back')
end

-- 7b2. effigies shown (PK, 2026-12-20: "Shown + kind row", for a player who could not tell them apart): each in its kind's
-- picture and colours until picked up, then a little grey with the check; one kind alone, chosen by its Pal, the others
-- left out before the nearest are counted; each effigy's kind read once, and not at all while every kind is shown
do
    local M=load(settings())
    check(M.layout(settings({minimapEffigies='shown'})).effigies=='shown' and M.layout(settings({minimapEffigies='secret'})).effigies=='secret'
        and M.layout(settings()).effigies==nil and M.layout(settings({minimapEffigies='on'})).effigies==nil,'the layout takes the effigies\' word')
    check(M.layout(settings()).effigyKind==nil and M.layout(settings({minimapEffigyKind='all'})).effigyKind==nil
        and M.layout(settings({minimapEffigyKind='mimog'})).effigyKind==nil and M.layout(settings({minimapEffigyKind='lifmunk'})).effigyKind==0
        and M.layout(settings({minimapEffigyKind='yakumo'})).effigyKind==11,'the kind: all, or one by its Pal (Mimog\'s has none in the world)')
    local words=require("config_file").CHOICES.minimapEffigyKind
    local same=#words==13 and words[1]=='all'
    for i=2,#words do same=same and M.EFFIGY_KINDS[words[i]]==i-2 end
    check(same,'the settings\' words are the kinds, in RelicType order: '..table.concat(words,','))
    local function counted(r) -- its kind read through a counter
        local k=r.RelicType;r.RelicType=nil
        return setmetatable(r,{__index=function(t,key) if key=='RelicType' then E.kindReads=(E.kindReads or 0)+1;return k end end})
    end
    local function relics() return {counted(relic(20,0,0,false,1)),counted(relic(0,30,3,true,2)),counted(relic(-25,0,1,false,3)),counted(relic(500,0,0,false,4))} end
    local function shown(holder)
        local by,n={},0
        for _,i in ipairs(all(holder,'Icon')) do if i.visibility==3 then by[i.texture.path:match('T_itemicon_Relic[_%d]*')]=i;n=n+1 end end
        return by,n
    end
    local function checks(holder) local c=0;for _,k in ipairs(all(holder,'Check')) do if k.visibility==3 then c=c+1 end end return c end
    -- shown, every kind: each its own picture, in colour until picked up
    local s=settings({minimapEffigies='shown'});load(s);E.all.PalLevelObjectRelic=relics()
    E.record={HungerReduction={string.format('%08X%08X%08X%08X',3,0,0xffffffff,255)}}
    local hud=world();step()
    local holder=hud.root.children[1];local by,n=shown(holder)
    check(n==3 and by.T_itemicon_Relic and by.T_itemicon_Relic_03 and by.T_itemicon_Relic_01,'shown: the three near, each its own kind\'s picture; the far one left out')
    local open=by.T_itemicon_Relic
    check(open.brush=='texture' and open.tint.R==1 and open.tint.G==1 and open.tint.A==1 and open.Slot.size.X==20,'not picked up: its kind\'s picture in its colours, full size')
    check(by.T_itemicon_Relic_03.material and by.T_itemicon_Relic_03.material.params.Saturation==0.45 and by.T_itemicon_Relic_03.tint.R==0.88
        and by.T_itemicon_Relic_01.material and checks(holder)==2,'picked up, by flag or by record: a little grey, with the check')
    -- picked up now: grey with its check
    E.all.PalLevelObjectRelic[1].bPickedInClient=true;step(30)
    by=shown(holder);check(by.T_itemicon_Relic.brush=='material' and by.T_itemicon_Relic.tint.R==0.88 and checks(holder)==3,'picked up now: grey, with the check')
    -- an image that showed a grey one shows one not picked up: its picture back, in colour (a new one near, or a world reset)
    E.all.PalLevelObjectRelic[1].bPickedInClient=false;step(30)
    by=shown(holder);check(by.T_itemicon_Relic.brush=='texture' and by.T_itemicon_Relic.tint.R==1 and checks(holder)==2,'not picked up again: in colour, its check gone')
    -- one kind: the others left out; set at once from the tab
    s.minimapEffigyKind='munchill';E.api.apply();step()
    holder=hud.root.children[1];by,n=shown(holder)
    check(n==1 and by.T_itemicon_Relic_03,'Munchill alone: only its effigy')
    check(logged('effigies shown (kind 3)')==1,'the load line says the kind')
    s.minimapEffigies='secret';s.minimapEffigyKind='lifmunk';E.api.apply();step()
    holder=hud.root.children[1];by,n=shown(holder)
    check(n==1 and by.T_itemicon_Relic and by.T_itemicon_Relic.material and by.T_itemicon_Relic.material.params.Saturation==1 and by.T_itemicon_Relic.tint.R==0.25,
        'Lifmunk alone, kept secret: its dark shape alone')
    s.minimapEffigyKind='yakumo';E.api.apply();step();check(select(2,shown(hud.root.children[1]))==0,'a kind with none near: none')
    -- the kind before the nearest: 33 of one kind nearer, one of the other farther
    local function crowd() local rs={};for i=1,33 do rs[i]=counted(relic(i,0,1,false,100+i)) end;rs[34]=counted(relic(0,60,0,false,200));return rs end
    load(settings({minimapEffigies='shown'}));E.all.PalLevelObjectRelic=crowd();E.kindReads=0
    hud=world();step();by,n=shown(hud.root.children[1])
    check(n==32 and not by.T_itemicon_Relic,'every kind: the 32 nearest, the farther Lifmunk left out')
    check(E.kindReads==32,'every kind: only the drawn ones\' kind read, once each: '..E.kindReads)
    step(30);check(E.kindReads==32,'and not read again')
    load(settings({minimapEffigies='shown',minimapEffigyKind='lifmunk'}));E.all.PalLevelObjectRelic=crowd();E.kindReads=0
    hud=world();step();by,n=shown(hud.root.children[1])
    check(n==1 and by.T_itemicon_Relic,'Lifmunk alone: the farther one shown, the 33 nearer Lambs left out before the count')
    check(E.kindReads==34,'each near effigy\'s kind read once: '..E.kindReads)
    step(30);check(E.kindReads==34,'and never again')
    -- an effigy whose kind reads nothing: read once all the same; drawn with the first kind's picture, left out of any kind
    local blank=counted(relic(10,0,nil,false,300))
    load(settings({minimapEffigies='shown'}));E.all.PalLevelObjectRelic={blank};E.kindReads=0
    hud=world();step();step(90);by,n=shown(hud.root.children[1])
    check(n==1 and by.T_itemicon_Relic and E.kindReads==1,'no kind: the first kind\'s picture, read once: '..E.kindReads)
    load(settings({minimapEffigies='shown',minimapEffigyKind='lifmunk'}));E.all.PalLevelObjectRelic={blank};blank.alive=true;E.kindReads=0
    hud=world();step();step(90);check(select(2,shown(hud.root.children[1]))==0 and E.kindReads==1,'no kind: in no kind\'s list, read once: '..E.kindReads)
    -- a game without a kind's picture: a "?" for that kind alone, said once; the minimap stays
    load(settings({minimapEffigies='shown'}));E.missing={T_itemicon_Relic_05=true}
    E.all.PalLevelObjectRelic={relic(20,0,5,false,1),relic(0,30,5,true,2),relic(-25,0,1,false,3)};hud=world();step();step(30);E.missing=nil
    local q,pics={},{};for _,x in ipairs(all(hud.root.children[1],'Icon')) do if x.visibility==3 then if x.texture.file=='minimap-effigy.png' then q[#q+1]=x else pics[#pics+1]=x end end end
    check(#q==2 and #pics==1 and pics[1].texture.path:find('T_itemicon_Relic_01',1,true) and logged('no picture for the effigies of kind 5')==1
        and logged('ERROR')==0,'no Herbil picture: a "?" for both Herbils, picked or not, said once; the Lamball its own; no error')
end

-- 7c. wild Pals: their portraits on a ring, an alpha's larger with the red ring; a party or base Pal left out, a far one
-- too; one with no portrait has its ring alone (said once); they follow the Pal at each step; a Pal gone, hidden; a Pal
-- the game makes later, and one whose id comes later
do
    load(settings({minimapPals='wild'}))
    local lamb,alpha,mine,ghost=pal(20,0,'SheepBall'),pal(-20,0,'BOSS_Anubis'),pal(5,5,'Anubis',false),pal(0,-20,'Ghost')
    local reads, locate = 0, lamb.K2_GetActorLocation
    function lamb:K2_GetActorLocation()
        reads = reads + 1
        return locate(self)
    end
    E.all.PalMonsterCharacter={lamb,alpha,mine,ghost,pal(900,0,'SheepBall')}
    local hud=world();step()
    check(reads == 1, 'drawing reuses the Pal position read by the scan')
    local holder=hud.root.children[1]
    local by={};for _,i in ipairs(all(holder,'Icon')) do if i.visibility==3 then by[i.texture.file or i.texture.path:match('T_[%w_]+_icon_normal')]=i end end
    check(by.T_SheepBall_icon_normal and by.T_Anubis_icon_normal and by['minimap-pal.png'],'the wild ones: their portraits, the alpha\'s without BOSS_, a ring for one with none')
    local n=0;for _ in pairs(by) do n=n+1 end;check(n==3,'yours and the far one left out ('..n..')')
    check(by.T_SheepBall_icon_normal.Slot.size.X==18 and by.T_Anubis_icon_normal.Slot.size.X==22,'an alpha larger')
    check(logged('Minimap: no portrait for Ghost, its ring alone')==1,'said')
    local rings={};for _,r in ipairs(all(holder,'Ring')) do if r.visibility==3 then rings[r.texture.file]=(rings[r.texture.file] or 0)+1 end end
    check(rings['minimap-pal.png']==2 and rings['minimap-alpha.png']==1,'a ring each, red for the alpha')
    local marks={};for _,c in ipairs(all(holder,'Check')) do if c.visibility==3 then marks[#marks+1]=c end end
    local a=by.T_Anubis_icon_normal
    check(#marks==1 and marks[1].texture.path:find('T_icon_enemy_strong',1,true) and marks[1].Slot.size.X==12,'the alpha alone has a mark: the game\'s strong-enemy one')
    check(math.abs(marks[1].Slot.position.X-(a.Slot.position.X+11+6.6-6))<1e-6 and math.abs(marks[1].Slot.position.Y-(a.Slot.position.Y+11+6.6-6))<1e-6,'at its bottom right')
    local icon=by.T_SheepBall_icon_normal;local x=icon.Slot.position.X
    lamb.at.Y=lamb.at.Y+1000;step()
    check(icon.Slot.position.X>x and reads==2,'one position read on a movement frame')
    local ring;for _,r in ipairs(all(holder,'Ring')) do if r.visibility==3 and math.abs(r.Slot.position.X-(icon.Slot.position.X-2))<1e-6 then ring=r end end
    check(ring,'its ring too')
    lamb.alive=false;step();check(icon.visibility==1,'gone: hidden')
    local late=pal(0,25,'PinkCat');late.CharacterParameterComponent.IndividualParameter.SaveParameter.CharacterID=name('None')
    E.notify['/Script/Pal.PalMonsterCharacter'](late);step(30)
    local seen=false;for _,i in ipairs(all(holder,'Icon')) do if i.visibility==3 and i.texture.path and i.texture.path:find('PinkCat',1,true) then seen=true end end
    check(not seen,'no id yet: not shown')
    local comp=late.CharacterParameterComponent;late.CharacterParameterComponent=nil;step(30)
    check(logged('a Pal left out')==0,'its parameters not there yet: no word, asked again')
    late.CharacterParameterComponent=comp
    late.CharacterParameterComponent.IndividualParameter.SaveParameter.CharacterID=name('PinkCat');step(30)
    for _,i in ipairs(all(holder,'Icon')) do if i.visibility==3 and i.texture.path and i.texture.path:find('T_PinkCat_icon_normal',1,true) then seen=true end end
    check(seen,'made later by the game, its id there: shown')
end

-- The optional tracker releases actors even if no other world is loaded.
do
    local s=settings({minimapPals='off'})
    local calls=0
    local M=load(s,{kindAt=function() calls=calls+1 end,files={}})
    E.all.PalLocationPoint_Supply={point(40,0),point(800,0)}
    local h=world();step()
    check(calls==1,'only the nearby supply point asks for a picture')
    local uv,n=M.uv,0
    M.uv=function(...) n=n+1;return uv(...) end
    step(60);M.uv=uv
    check(n==0,'stationary icons reuse their layer coordinates')
    local weak=setmetatable({},{__mode='v'})
    local function spawn()
        local p=pal(25,0,'PinkCat')
        E.notify['/Script/Pal.PalMonsterCharacter'](p)
        weak[1]=p
    end
    spawn();collectgarbage()
    check(not weak[1],'disabled tracking retains no actors')
    E.all.PalMonsterCharacter={pal(30,0,'PinkCat')}
    s.minimapPals='wild';E.api.apply();step(2)
    check(#all(h.root,'Icon')==2,'enable finds existing Pals')
    spawn();collectgarbage();check(weak[1]~=nil,'new actor tracked')
    s.minimap='off';E.api.apply();collectgarbage()
    check(not weak[1],'switching off releases tracked actors')
    spawn();collectgarbage();check(not weak[1],'off ignores more spawns')
    s.minimap='round';E.api.apply();step(2)
    spawn();s.minimapPals='off';E.api.apply();collectgarbage()
    check(not weak[1],'disabling only the tracker releases actors too')
end

do
    local s=settings({minimapEffigies='missing',minimapNotes='shown'})
    local m=load(s);world();step()
    local original,calls=m.layout,0
    m.layout=function(...) calls=calls+1;return original(...) end
    local weak=setmetatable({},{__mode='v'})
    local function announce(kind)
        local o=obj()
        weak[kind]=o
        E.notify['/Script/Pal.PalLevelObject'..kind](o)
    end
    s.minimapEffigies='off';E.api.apply()
    check(calls==1,'one layout per Apply')
    announce('Relic');announce('Note');collectgarbage()
    check(not weak.Relic and weak.Note,'only enabled categories retain actors')
    s.minimap='off';E.api.apply();announce('Note');collectgarbage()
    check(not weak.Note,'turning the map off stops pickup tracking')
    s.minimap='round';s.minimapEffigies='missing';E.api.apply();step()
    announce('Relic');collectgarbage()
    check(weak.Relic,'tracking resumes without duplicate listeners')
end

do
    load(settings())
    local underground=require('minimap_underground')
    for _,under in ipairs({false,true}) do
        for mask=0,31 do
            E.mask=mask
            local hits=0
            for i=0,4 do hits=hits+((mask>>i)&1) end
            local cave,dungeon=underground.detect({pc=E.pc,under=under},{X=0,Y=0,Z=0})
            check(cave==(hits>=(under and 4 or 5)) and not dungeon,'five-ray cave decision')
        end
    end
end

-- 7d. underground: off unless chosen (no ray cast); in a cave (five rays on rock, two looks in a row) the view from above in place of the
-- picture and the fog, at its own zoom, placed where it was taken, copied onto black; taken again only once far enough;
-- four hits keep it, three leave it; + and - step its own zoom; a lower roof brings the camera under it; in a dungeon's
-- volume (read once), whatever the rays, without the coordinates, places nor effigies of the land above; taken away
-- with the panel
do
    load(settings())
    E.hits=5;local hud=world();step(61)
    check(E.traces==nil and E.spawns==nil and logged('underground')==0,'off: no ray, no capture')
    load(settings({minimapUnderground='view'}))
    check(logged('Loaded: minimap (round, north up, 260 wide, 150 m, underground view; + and - zoom)')==1,'load line')
    E.all.PalLocationPointFastTravel={point(30,0)}
    hud=world();E.rt=obj({});step()
    local holder=hud.root.children[1];local image,fog,layer=find(holder,'Picture'),find(holder,'Fog'),find(holder,'Layer')
    check(E.traces==1 and E.spawns==nil and fog.visibility==3,'open sky needs one trace')
    E.hits=5;step(30);check(find(holder,'Underground')==nil and image.visibility~=1,'one look: not yet')
    step(29)
    local d=find(holder,'Underground');local M=E.module;local map=M.MAPS.MainMap
    local base=(map.maxX-map.minX)*260/30000
    check(d and d.visibility==1 and image.visibility~=1 and layer.Slot.size.X==base,'entry starts at the displayed scale')
    step(5)
    check(layer.Slot.size.X>base and layer.Slot.size.X<base*5 and d.opacity>0 and d.opacity<1 and image.visibility~=1 and fog.visibility==3,'floor fades in over the moving map')
    check(d.Slot.size.X>=260*math.sqrt(2),'the capture covers the rotating mask throughout the fade')
    step(5)
    check(d.opacity==1 and image.visibility==1 and layer.Slot.size.X<base*5,'the illustrated map is gone before the closest part of the zoom')
    step(5)
    check(d and d.visibility==3 and image.visibility==1 and fog.visibility==1,'in a cave: the view from above in place of the picture and the fog')
    check(logged('Minimap: underground (a cave), the view from above')==1,'said')
    check(E.cap.finished and E.cap.CaptureComponent2D.ProjectionType==1 and E.cap.CaptureComponent2D.CaptureSource==7 and E.cap.CaptureComponent2D.bCaptureEveryFrame==false,'a capture looking down, orthographic, the base colour, on demand')
    check(E.shot and E.shot.at.Z==200 and E.shot.width==9600 and E.cap.CaptureComponent2D.captures==2,'one wider shot then the detailed 96 m shot, 2 m above the player')
    check(E.drawn.tex==E.shot.into and E.drawn.into==d.resource and E.drawn.blend==3 and d.resource.cleared==1 and E.drawing==nil and E.drawn.size==512,'copied, added onto opaque black, into what the image shows')
    local scale=260/6000;local side=(map.maxX-map.minX)*scale
    check(math.abs(layer.Slot.size.X-side)<1e-6 and d.opacity==1,'its own zoom: 30 m')
    local u,v=M.uv(map,0,0)
    check(math.abs(d.Slot.size.X-9600*scale)<1e-6 and math.abs(d.Slot.position.X-(u*side-9600*scale/2))<1e-6 and math.abs(d.Slot.position.Y-(v*side-9600*scale/2))<1e-6,'on the layer where it was taken')
    check(find(holder,'Coords').visibility==3,'a cave: the coordinates kept')
    E.pc.Pawn.at.X=700;step(10);check(E.cap.CaptureComponent2D.captures==2,'7 m away: not taken again')
    E.pc.Pawn.at.X=800;step();check(E.cap.CaptureComponent2D.captures==3 and E.shot.at.X==800,'8 m away: taken again, at the player')
    E.pc.Pawn.at.Z=350;step(2);check(E.cap.CaptureComponent2D.captures==3,'not before 6 steps')
    step(5);check(E.cap.CaptureComponent2D.captures==4 and E.shot.at.Z==550,'a floor up: taken again')
    E.hits=4;step(30);check(d.visibility==3,'four hits: still underground')
    E.keys[Key.OEM_PLUS]();step(4)
    check(layer.Slot.size.X>side and layer.Slot.size.X<base*6 and E.cap.CaptureComponent2D.captures==4,'manual zoom smoothly scales the cached floor')
    step(4)
    check(math.abs(layer.Slot.size.X-(map.maxX-map.minX)*260/5000)<1e-6 and E.shot.width==3.2*2500,'+ underground: 25 m, taken again narrower')
    E.hits=3;step(60-E.n%30);step(10)
    check(layer.Slot.size.X>base and layer.Slot.size.X<base*6 and image.visibility==3 and d.opacity>0 and d.opacity<1,'the reverse fade restores the surface before losing the floor')
    step(5)
    check(d.visibility==1 and image.visibility==3 and fog.visibility==3 and math.abs(layer.Slot.size.X-(map.maxX-map.minX)*260/30000)<1e-6,'three hits: above ground, the map at its own zoom')
    check(logged('Minimap: above ground, the map')==1,'said')
    E.hits=5;E.roof=350+100;local shots=E.cap.CaptureComponent2D.captures;step(60)
    check(E.cap.CaptureComponent2D.captures==shots+2 and E.shot.at.Z==420 and math.abs(layer.Slot.size.X-(map.maxX-map.minX)*260/5000)<1e-6,'back: its zoom kept; under a lower roof, the camera 30 cm under it')
    E.roof=nil;E.hits=0
    -- a dungeon: its volume, whatever the rays; no coordinates, places nor effigies of the land above
    E.all.PalDungeonAreaVolume={volume(0,0,-70000,34000,22000,14000),volume(0,0,-30000,100,100,100)}
    local searches=E.searches;E.pc.Pawn.at.Z=-72000;step(60)
    check(d.visibility==3 and logged('Minimap: underground (a dungeon), the view from above')==1 and logged('Minimap: 2 dungeons known')==1,'in a dungeon')
    check(find(holder,'Coords').visibility==1,'no coordinates there')
    local n=0;for _,i in ipairs(all(holder,'Icon')) do if i.visibility==3 then n=n+1 end end
    check(n==0,'nor the places above')
    step(60);check(E.searches==searches+1,'the volumes read once')
    E.pc.Pawn.at.Z=0;step(60);check(d.visibility==1 and find(holder,'Coords').visibility==3,'out: the map, the coordinates')
    n=0;for _,i in ipairs(all(holder,'Icon')) do if i.visibility==3 then n=n+1 end end
    check(n==1,'the place again')
    local cap=E.cap;E.api.apply();check(not cap.alive,'the capture taken away with the panel')
end

-- Retarget a moving zoom, then depart while mounted. Check the actual drawn
-- layer, including coverage of the corners of a rotated square.
do
    load(settings({minimap='square',minimapSize='xlarge',minimapTurn='turn',minimapFlyZoom='450',minimapUnderground='view'}))
    E.pc.ControlRotation.Yaw=45
    E.hits=5
    local hud=world();step()
    local layer=find(hud.root,'Layer')
    local base=layer.Slot.size.X
    step(29)
    local d=find(hud.root,'Underground')
    local function covered()
        if d.visibility==3 then check(d.Slot.size.X>=360*math.sqrt(2),'no gaps at the corners of the rotating square') end
    end
    for i=1,15 do step();covered() end
    check(E.drawn.size==768 and d.resource.w==768 and E.shot.into.h==768,'the extra large panel renders more than 360 visible pixels')
    E.keys[Key.SUBTRACT]();step(4)
    local middle=layer.Slot.size.X
    check(middle<base*5 and middle>base*3.75,'minus eases back towards the old 40 m step')
    E.keys[Key.ADD]();step()
    check(layer.Slot.size.X==middle,'a quick reversal starts at the last frame')
    step(7)
    check(math.abs(layer.Slot.size.X-base*5)<0.01 and E.shot.width==9600,'reversal lands at 30 m')
    E.rider=E.pc.Pawn
    E.mount=pawn(0,0);E.mount.CharacterMovement=obj({MovementMode=5})
    E.pc.Pawn=E.mount;step(10)
    check(math.abs(layer.Slot.size.X-base*5)<0.01,'flying underground keeps the cave zoom')
    E.hits=0;step(60-E.n%30)
    for i=1,16 do step();covered() end
    check(d.visibility==1 and math.abs(layer.Slot.size.X-base/3)<0.01,'leaving by air restores 450 m')
    E.mount.CharacterMovement.MovementMode=1;step(20)
    check(math.abs(layer.Slot.size.X-base)<0.01,'landing restores 150 m')
    E.settings.minimapSize='540';E.api.apply();E.hits=5;step(60)
    check(E.drawn.size==1024 and E.shot.into.w==1024,'largest panel keeps the floor sharp')
end

-- 7d2. raiders: a raid's people and their Pals (its incident's AI controllers), and whoever fights the player (its battle
-- list), on a red ring: a person with the game's picture of one, a Pal with its portrait, no alpha mark; a wild Pal that
-- fights you keeps its look; a raider gone, hidden; a map load forgets the raids
do
    local function list(t) return {ForEach=function(_,fn) for i,x in ipairs(t) do fn(i,{get=function() return x end}) end end} end
    load(settings({minimapPals='wild'}))
    local lamb=pal(20,0,'SheepBall')
    E.all.PalMonsterCharacter={lamb}
    local hud=world();step()
    local goon,boss,dog=pawn(-20,0),pawn(-30,0),pal(0,20,'Kitsunebi',false)
    E.notify['/Script/Pal.PalMonsterCharacter'](dog)
    E.notify['/Script/Pal.PalInvaderIncidentBase'](obj({MemberController=list({obj({Pawn=goon}),obj({Pawn=boss})}),OtomoController=list({obj({Pawn=dog}),obj({Pawn=nil})})}))
    local thug=pawn(0,-20)
    E.pc.Pawn.PlayerBattleSituation=obj({CurrentMaxRank=4,BattleEnemyList={ForEach=function(_,fn)
        for _,a in ipairs({thug,lamb}) do fn(nil,{get=function() return {WeakActor={Get=function() return a end}} end}) end end}})
    step(30)
    local holder=hud.root.children[1]
    local by={};for _,i in ipairs(all(holder,'Icon')) do if i.visibility==3 then local k=i.texture.path:match('T_[%w_]+');by[k]=(by[k] or 0)+1 end end
    check(by.T_character_common_human_00==3 and by.T_Kitsunebi_icon_normal==1 and by.T_SheepBall_icon_normal==1,'the raid\'s person and Pal, the one fighting you, the wild one')
    local rings={};for _,r in ipairs(all(holder,'Ring')) do if r.visibility==3 then rings[r.texture.file]=(rings[r.texture.file] or 0)+1 end end
    check(rings['minimap-alpha.png']==4 and rings['minimap-pal.png']==1,'the foes on a red ring; the wild one fighting you keeps its own')
    local n=0;for _,c in ipairs(all(holder,'Check')) do if c.visibility==3 then n=n+1 end end
    check(n==0,'no alpha mark on a foe')
    goon.alive=false;step(30)
    by={};for _,i in ipairs(all(holder,'Icon')) do if i.visibility==3 then local k=i.texture.path:match('T_[%w_]+');by[k]=(by[k] or 0)+1 end end
    check(by.T_character_common_human_00==2,'a raider gone: hidden')
    local function people(h) local n=0;for _,i in ipairs(all(h.root.children[1],'Icon')) do if i.visibility==3 and i.texture.path:find('human',1,true) then n=n+1 end end return n end
    E.pc.Pawn.PlayerBattleSituation=nil;E.preload();hud=world();step(30)
    check(people(hud)==0,'a map load forgets the raids')
end

-- 7e. the look: supply drops with the supply pictures' crate or meteorite (the game's while nothing is known there, or with
-- those pictures off); each kind of icon's size, places as large as a Pal's portrait by default; the frame and text's
-- colour, the picture's tint; the alpha's mark missing in the game: its ring alone, said once
do
    local fell={['3000,0']='crate',['-3000,0']='meteor'}
    local sup={kindAt=function(at) return fell[at.X..','..at.Y] end,files={crate='supply-crate.png',meteor='supply-meteorite.png'}}
    local function supplies(hud)
        local by={};for _,i in ipairs(all(hud.root.children[1],'Icon')) do if i.visibility==3 then by[i.texture.file or i.texture.path:match('T_icon_compass_%w+')]=i end end
        return by
    end
    load(settings(),sup);E.all.PalLocationPoint_Supply={point(30,0),point(-30,0),point(0,40)}
    local hud=world();step()
    local by=supplies(hud)
    check(by['supply-crate.png'] and by['supply-meteorite.png'] and by.T_icon_compass_16,'the crate, the meteorite, the game\'s where nothing is known')
    check(by['supply-crate.png'].Slot.size.X==30,'a place\'s icon as large as a Pal\'s portrait on its ring')
    fell['0,4000']='crate';step(30);by=supplies(hud)
    check(not by.T_icon_compass_16,'known later: its picture at the next look')
    load(settings());E.all.PalLocationPoint_Supply={point(30,0)}
    hud=world();step();by=supplies(hud)
    check(by.T_icon_compass_16 and not by['supply-crate.png'],'the supply pictures off: the game\'s')
    -- sizes
    load(settings({minimapPlaceIcons='small',minimapPals='wild',minimapPalIcons='large'}));E.all.PalLocationPoint_Supply={point(30,0)}
    E.all.PalLocationPoint_BossTower={point(0,40)}
    E.all.PalMonsterCharacter={pal(20,0,'SheepBall'),pal(-20,0,'BOSS_Anubis')}
    hud=world();step()
    local sizes={};for _,i in ipairs(all(hud.root.children[1],'Icon')) do if i.visibility==3 then sizes[i.texture.path:match('T_[%w_]+')]=i.Slot.size.X end end
    check(sizes.T_icon_compass_tower==28,'a boss tower a quarter larger, small too ('..tostring(sizes.T_icon_compass_tower)..')')
    E.all.PalLocationPoint_BossTower=nil
    check(sizes.T_icon_compass_16==23 and sizes.T_SheepBall_icon_normal==23 and sizes.T_Anubis_icon_normal==28,'small places, large Pals ('..tostring(sizes.T_icon_compass_16)..')')
    local ring=0;for _,r in ipairs(all(hud.root.children[1],'Ring')) do if r.visibility==3 then ring=math.max(ring,r.Slot.size.X) end end
    check(ring==33,'their rings with them')
    -- colours
    load(settings({minimapFrameColor='gold',minimapTint='darker'}))
    hud=world();step()
    local holder=hud.root.children[1]
    check(find(holder,'Frame').tint.G==0.78 and find(holder,'Coords').tint.SpecifiedColor.G==0.78 and find(holder,'North').tint.SpecifiedColor.R==1,'the frame and its text gold')
    check(find(holder,'Picture').tint.R==0.35 and find(holder,'Picture').texture and not find(holder,'Picture').material,'the picture darker, its own')
    load(settings({minimapTint='grey'}));hud=world();step()
    local m=find(hud.root.children[1],'Picture').material
    check(m and m.parent:find('M_UI_ColorSaturation',1,true) and m.params.Saturation==1 and m.params.Texture.path:find('T_WorldMap',1,true),'grey: the map through the game\'s saturation material, all its colour out')
    load(settings({minimapTint='vivid'}));hud=world();step()
    m=find(hud.root.children[1],'Picture').material
    check(m and m.params.Saturation==-1 and find(hud.root.children[1],'Picture').tint.R==1,'vivid: through it, some colour added')
    load(settings({minimapTint='brighter'}));hud=world();step()
    check(find(hud.root.children[1],'Picture').tint.R==1 and not find(hud.root.children[1],'Picture').material,'an old or unknown word: normal')
    load(settings({minimapTint='grey'}));E.missing={M_UI_ColorSaturation=true};hud=world();step();E.missing=nil
    check(find(hud.root.children[1],'Picture').texture and logged('no grey picture material')==1,'no such material: the map in its colours, said')
    load(settings());hud=world();step()
    check(find(hud.root.children[1],'Frame').tint.R==1 and find(hud.root.children[1],'Picture').tint.R==1,'white and normal by default')
    -- the alpha's mark missing
    load(settings({minimapPals='wild'}));E.missing={T_icon_enemy_strong=true}
    E.all.PalMonsterCharacter={pal(-20,0,'BOSS_Anubis'),pal(-25,0,'BOSS_Anubis')}
    hud=world();step();step(30);E.missing=nil
    local n=0;for _,c in ipairs(all(hud.root.children[1],'Check')) do if c.visibility==3 then n=n+1 end end
    check(n==0 and logged('alphas keep their red ring alone')==1,'no mark in the game: the ring alone, said once')
end

-- 7f. Combat lighting is opt-in. Round rotates the whole group, Square follows the rounded corners.
do
    load(settings())
    local hud=world();E.pc.Pawn.PlayerBattleSituation=obj({CurrentMaxRank=12});step(10)
    check(not find(hud.root,'Combat'),'no combat layer by default')
    for _,shape in ipairs({'round','square'}) do
        load(settings({minimap=shape,minimapBattle=true,minimapBattleColor=shape=='square' and 'blue' or 'red'}))
        hud=world();local me=E.pc.Pawn;me.PlayerBattleSituation=obj({CurrentMaxRank=0});step()
        local layer=find(hud.root,'Combat')
        local lights=all(layer,'Light')
        local head,tail=lights[#lights],lights[1]
        check(layer.visibility==1 and head.texture.file=='minimap-spark.png' and tail.tint.A<0.2,'hidden glow, white spark, fading tail')
        me.PlayerBattleSituation.CurrentMaxRank=17;step(10)
        check(layer.visibility==3 and tail.tint[shape=='round' and 'R' or 'B']==1,'visible in combat in selected colour')
        if shape=='round' then
            local angle=layer.angle
            step();check(layer.angle>angle and math.abs(head.translation.Y-3)<0.1 and head.translation.X==130,'round light rotates on rim')
        else
            local sides={}
            for i=1,90 do
                step()
                local x,y=head.translation.X-130,head.translation.Y-130
                local d=math.max(math.abs(x),math.abs(y))
                check(d>122 and d<128,'square stays on the rim including corners')
                sides[(d==math.abs(x) and (x>0 and 'right' or 'left') or y>0 and 'bottom' or 'top')]=true
            end
            check(sides.left and sides.right and sides.top and sides.bottom,'visits all four sides')
        end
        me.PlayerBattleSituation.CurrentMaxRank=0;step(10);check(layer.visibility==1,'hidden again after combat')
        me.PlayerBattleSituation=nil;step(10);check(layer.visibility==1,'no battle state: hidden')
    end
end

-- 7g. smoothness: a step every frame by default, 30 or 15 a second as chosen (the test's frames: 30 a second)
do
    local function writes(word)
        load(settings({minimapSmooth=word}));local hud=world();step()
        local layer=find(hud.root.children[1],'Layer');local w=layer.Slot.writes
        for _=1,30 do E.pc.Pawn.at.X=E.pc.Pawn.at.X+200;step() end
        return layer.Slot.writes-w
    end
    check(writes(nil)==30 and writes('30')==30,'every frame, and 30 a second')
    local n=writes('15');check(n==15,'15 a second: every other frame ('..n..')')
end

-- 8. the settings: turned off at once, on again at once
do
    local s=settings();load(s)
    local hud=world();step()
    local holder=hud.root.children[1]
    s.minimap='off';E.api.apply();check(holder.removed and #hud.root.children==0,'off: taken away')
    step(5);check(#hud.root.children==0,'and stays away')
    s.minimap='square';E.api.apply();check(#hud.root.children==1 and find(hud.root.children[1],'Box').effect.params.Mask.file=='minimap-square.png','on again: drawn at once')
end

-- 9. started in the middle of a game (the tab turned it on): what is there found once, then drawn
do
    E=nil
    local s=settings()
    local hud=newHud();local pt=point(30,0)
    -- the game's objects exist before the module: FindAllOf finds them
    local preset={WBP_PlayerUI_C={hud},PalLocationPointFastTravel={pt}}
    load(s);for k,v in pairs(preset) do E.all[k]=v end
    jobs();step()
    check(#hud.root.children==1,'drawn on the HUD found')
    local n=0;for _,i in ipairs(all(hud.root.children[1],'Icon')) do if i.visibility==3 then n=n+1 end end
    check(n==1,'the place found shown')
end

-- 10. a map load forgets all; the next world's HUD gets its panel
do
    load(settings())
    local hud=world();step()
    E.preload();step(5)
    check(hud.root.children[1].visibility==3,'the old world\'s panel is left to go with it')
    local hud2=world();step()
    check(#hud2.root.children==1 and hud2.root.children[1].visibility==3,'the new world\'s HUD: its panel')
end

-- 11. errors: said once, the panel taken away; a panel that failed half made leaves nothing
do
    load(settings())
    local hud=world();step()
    E.mapError='broken';step(30)
    check(#hud.root.children==0 and logged('ERROR Minimap, off until the next world or settings change')==1,'a step error: said, taken away')
    E.mapError=nil;E.api.apply();step();E.mapError='broken';step(30)
    check(logged('ERROR Minimap, off until')==1,'the same error not said again')
    os.remove(dir..'/Icons/minimap-round-frame.png')
    load(settings());local hud2=world()
    check(#hud2.root.children==0 and logged('ERROR Minimap: minimap-round-frame.png not found next to the scripts')==1,'a picture missing: said, no half panel left')
    touch('minimap-round-frame.png')
end

print=realprint
os.execute('rm -rf "'..dir..'"')
print('PASS: minimap: '..checks..' checks; off draws nothing; the panel in the live HUD at its place, masked round or square with its frame; the map\'s picture on one layer around the player, the fog once the game has it; near places, markers, other players; effigies secret on a medallion until picked up, or shown in their kind\'s picture, then a little grey with the game\'s check, all kinds or one; the bosses near with the game\'s pictures, a beaten one grey with its check or left out, asked no more; wild Pals\' portraits, alphas ringed red with the game\'s strong-enemy mark, following them; raiders and foes on a red ring; supply drops with the supply pictures; each kind of icon\'s size; the frame, text and picture colours; the battle lines while the fight music plays; the smoothness; underground (a cave by its rays, a dungeon by its volume) the view from above at its own zoom, taken again only when far enough; a move writes the layer alone; hidden with the world map open or no map; + and - within the steps; the turning view; settings applied at once; a map load; errors said once, nothing left behind')
