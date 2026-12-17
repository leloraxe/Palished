-- Behavioral harness: the minimap, driven through the real minimap.lua on a fake engine.
-- Off: nothing drawn. On: a panel in the live HUD's root canvas at the chosen place, cut by the round or square mask, with
-- its frame; hidden until a step knows the map; the map's picture on a layer the size of the whole map at the zoom, moved so
-- that the player is at the centre; the fog added once the game has made it; the places near enough on the layer (a hidden
-- one, a far one left out), custom markers with their own picture, other players following them, not you; a move writes
-- the layer's place alone; hidden while the world map is open and where the game knows no map (said once); + and - step the
-- zoom within its steps; the view that turns with you turns the layer, keeps the icons upright and puts the N where north
-- is; the region above it and the coordinates on it; the settings applied at once (redrawn, or taken away); a map load forgets all;
-- an error said once and the panel taken away, with no widget left behind by a panel that failed half made.
local root=arg[1] or './'
package.path=root..'Scripts/?.lua;'..package.path
local SRC=assert(io.open(root..'Scripts/minimap.lua')):read('a')
local dir=os.tmpname();os.remove(dir);assert(os.execute('mkdir -p "'..dir..'/Scripts" "'..dir..'/Icons"'))
local function touch(name) local f=assert(io.open(dir..'/Icons/'..name,'w'));f:write('png');f:close() end
for _,n in ipairs({'minimap-round.png','minimap-square.png','minimap-round-frame.png','minimap-square-frame.png'}) do touch(n) end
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
    function t:SetRenderOpacity(o) self.opacity=o end
    function t:SetRenderTransformPivot(p) self.pivot=p end
    function t:SetRenderTransformAngle(a) self.angle=a;self.turns=(self.turns or 0)+1 end
    function t:RemoveFromParent() self.removed=true;if self.parent then for i,c in ipairs(self.parent.children) do if c==self then table.remove(self.parent.children,i) end end end end
    function t:AddChildToCanvas(w) assert(self.class=='CanvasPanel');self.children[#self.children+1]=w;w.parent=self;w.Slot=slot();return w.Slot end
    function t:SetBrushFromTexture(tex) self.texture=tex end
    function t:SetBrushFromMaterial(m) self.material=m end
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
local function logged(s) local n=0;for _,l in ipairs(E.logs) do if l:find(s,1,true) then n=n+1 end end return n end
local function jobs() -- the timers due, in order
    while #E.jobs>0 do local j=table.remove(E.jobs,1);j() end
end
local function step(n) for _=1,n or 1 do E.tick() end end

local function load(s)
    E={logs={},jobs={},notify={},keys={},all={},markers={},map='MainMap',rt=nil,names=0,settings=s}
    package.loaded.palished=nil;package.loaded.minimap=nil
    print=function(x) E.logs[#E.logs+1]=tostring(x):gsub('\n$','') end
    FName=function(x) assert(type(x)=='string');return name(x) end
    FText=function(x) return x end
    Key={OEM_PLUS=1,OEM_MINUS=2,ADD=3,SUBTRACT=4}
    RegisterKeyBind=function(k,fn) E.keys[k]=fn end
    LoadAsset=function(path) E.loads=(E.loads or 0)+1;return obj({path=path}) end
    NotifyOnNewObject=function(path,fn) assert(not E.notify[path]);E.notify[path]=fn end
    RegisterLoadMapPreHook=function(fn) E.preload=fn end
    LoopInGameThreadWithDelay=function(ms,fn) assert(ms==33 and not E.tick);E.tick=fn end
    FindAllOf=function(class) E.searches=(E.searches or 0)+1;return E.all[class] end
    E.pc=obj({Pawn=pawn(0,0),ControlRotation={Yaw=0}})
    local data=obj({})
    function data:GetMapNameByWorldLocation(at) assert(at.X and at.Z);if E.mapError then error(E.mapError) end return name(E.map) end
    function data:GetRenderTargetByMapName(n) return E.rt end
    local manager=obj({CustomMarkers={ForEach=function(_,fn) for _,m in ipairs(E.markers) do fn(nil,{get=function() return m end}) end end}})
    local utility=obj({})
    function utility:GetLocalPlayerController() return E.pc end
    function utility:GetLocalWorldMapData() return data end
    function utility:GetLocationManager() return manager end
    local materials=obj({})
    function materials:CreateDynamicMaterialInstance(_,parent) local m=obj({parent=parent.path,params={}});function m:SetTextureParameterValue(n,v) self.params[n:ToString()]=v end return m end
    local rendering=obj({})
    function rendering:ImportFileAsTexture2D(_,file) return obj({file=file:match('[^/]+$')}) end
    StaticFindObject=function(path)
        if path=='/Script/Pal.Default__PalUtility' then return utility end
        if path=='/Script/Engine.Default__KismetMaterialLibrary' then return materials end
        if path=='/Script/Engine.Default__KismetRenderingLibrary' then return rendering end
        local class=path:match('^/Script/UMG%.(%w+)$');if class then return {class=class} end
        error('unknown '..path)
    end
    StaticConstructObject=function(class,outer,n) assert(outer and n);E.names=E.names+1;local w=widget(class.class);w.name=n:ToString();return w end
    local M=assert(_G.load(SRC,'@'..dir..'/Scripts/minimap.lua'))()
    local later=function(ms,fn) E.jobs[#E.jobs+1]=fn end
    E.module=M
    E.api=M(later,s)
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
    local M=E.module;local map=M.MAPS.MainMap;local side=(map.maxX-map.minX)*260/30000;local u,v=M.uv(map,10000,0)
    check(math.abs(seen.T_icon_compass_FTtower.Slot.position.X-(math.floor(u*side*10+0.5)/10-10))<1e-6,'placed where the map has it')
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
    mate.alive=false;step();check(E.mateIcon.visibility==1,'gone: hidden')
    -- a place the game let go
    E.all.PalLocationPointBaseCamp[1].alive=false;step(30)
    n=0;for _,i in ipairs(all(holder,'Icon')) do if i.visibility==3 then n=n+1 end end
    check(n==3,'a place gone: its icon hidden')
end

-- 5. the world map open, then closed; where the game knows no map
do
    load(settings())
    local hud=world();step()
    local holder=hud.root.children[1];check(holder.visibility==3,'shown')
    local screen=obj({visible=false});function screen:IsVisible() return self.visible end
    E.notify[MAP](screen);screen.visible=true;step();check(holder.visibility==1,'the map open: hidden')
    screen.visible=false;step();check(holder.visibility==3,'closed: shown again')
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
    local u=M.uv(map,5000,0);check(ft and math.abs(ft.Slot.position.X-(math.floor(u*layer.Slot.size.X*10+0.5)/10-10))<1e-6,'the icon placed again for the zoom')
    E.keys[Key.ADD]();step();check(math.abs(layer.Slot.size.X-(map.maxX-map.minX)*260/20000)<1e-6,'+: 100 m')
    -- the settings applied: the setting's zoom again
    E.api.apply();step()
    local again=hud.root.children[1];check(again~=holder and holder.removed and math.abs(find(again,'Layer').Slot.size.X-(map.maxX-map.minX)*260/15000)<1e-6,'applied: redrawn, the setting\'s zoom')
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
    local n=find(holder,'North').Slot.position;check(math.abs(n.X-(105-95-10))<1e-6 and math.abs(n.Y-(105-10))<1e-6,'N on the left: north, facing east')
    local turns=find(holder,'World').turns;step(5);check(find(holder,'World').turns==turns,'the same view: nothing written')
    check(find(holder,'Coords').text:match('^%-?%d+, %-?%d+$') and not find(holder,'Region'),'coordinates alone')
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
print('PASS: minimap: '..checks..' checks; off draws nothing; the panel in the live HUD at its place, masked round or square with its frame; the map\'s picture on one layer around the player, the fog once the game has it; near places, markers, other players; a move writes the layer alone; hidden with the world map open or no map; + and - within the steps; the turning view; settings applied at once; a map load; errors said once, nothing left behind')
