-- Behavioral harness: hold the repair key on a structure, driven through the real hold_repair.lua on a fake engine.
-- The game's own press and release of the Repair indicator (0x34) bracket the hold: after the game's first repair, the
-- module sends RequestRepair_ToServer every 450 ms until the release, a full piece, a gone model, another piece, a map
-- load or the call cap. The option "toggle interact" turns the release into a key poll. Only the repair indicator ever
-- makes a server call; no key is bound; one log line at each start and stop; each event named once.
local root=arg[1] or './'
package.path=root..'Scripts/?.lua;'..package.path -- palished.lua, which the module shares
local realprint=print
local SRC=assert(io.open(root..'Scripts/hold_repair.lua')):read('a')
local CLASS='/Script/Pal.PalMapObjectModel'
local OPTIONS='/Script/Pal.Default__PalUtility'
local EVENTS={'OnStartTriggerInteract','OnTriggerInteract','OnTriggeringInteract','OnEndTriggerInteract'}
local checks=0
local function check(c,msg) checks=checks+1;if not c then error('FAIL: '..msg,2) end end

local E
local function obj(t) t=t or {};t.alive=true;function t:IsValid() return self.alive end return t end
local function param(v) return {get=function() E.reads=E.reads+1;return v end} end
local function name(s) return {ToString=function() return s end} end
local function keyPair(main,second) return {MainKey={KeyName=name(main)},SecondaryKey={KeyName=name(second or 'None')}} end
local function tmap(entries)
    return {ForEach=function(_,fn) for _,e in ipairs(entries) do fn(param(name(e[1])),param(e[2])) end end}
end
local serial=0
-- a piece: HP, instance id and build object id; touching its HP is counted
local function piece(opts)
    opts=opts or {};serial=serial+1
    local m=obj({addr=1000+serial,id=opts.id or {A=serial,B=2,C=3,D=4}})
    function m:GetAddress() return self.addr end
    local hp={CurrentValue=opts.hp or 40,MaxValue=opts.max or 100}
    m.Hp=setmetatable({},{__index=function(_,k) E.touched=E.touched+1;return hp[k] end,__newindex=function(_,k,v) hp[k]=v end})
    m.InstanceId=m.id
    m.BuildObjectId=name(opts.piece or 'Wall_Wood')
    E.models[m.id.A]=m
    return m
end
local function hpOf(m) return m.Hp.CurrentValue end

local function load(opts)
    opts=opts or {}
    E={now=0,jobs={},logs={},hooks={},unhooked={},models={},calls={},reads=0,touched=0,controllerAsks=0,down={},
        found=opts.found~=false,pc=nil,loadmap=nil,gets=0}
    local function mkpc(tag,isLocal)
        local pc=obj({tag=tag})
        pc.Transmitter={MapObject={RequestRepair_ToServer=function(_,id)
            if E.failCall then error('network gone') end
            E.calls[#E.calls+1]={id=id,at=E.now,by=tag}
            local m=E.models[id.A];if m and E.heal then local v=m.Hp.CurrentValue+E.heal;m.Hp.CurrentValue=math.min(v,m.Hp.MaxValue) end
        end}}
        function pc:IsInputKeyDown(key) return E.down[key.KeyName:ToString()]==true end
        function pc:IsLocalController() return isLocal end
        return pc
    end
    E.mkpc=mkpc
    E.pc=mkpc('local',true)
    E.all={E.pc};E.findAllAsks=0
    -- the option subsystem: toggle flags and the key config's two maps
    E.toggle={keyboard=false,pad=false}
    E.keyboardMap={{'Reload',keyPair('R')},{'Jump',keyPair('SpaceBar')}}
    E.padMap={{'Reload',keyPair('Gamepad_FaceButton_Left')}}
    local sub=obj({})
    sub.KeyboardSettings=setmetatable({},{__index=function(_,k) return E.toggle.keyboard end})
    sub.PadSettings=setmetatable({},{__index=function(_,k) return E.toggle.pad end})
    sub.KeyConfigSettings={}
    setmetatable(sub.KeyConfigSettings,{__index=function(_,k)
        if k=='MouseAndKeyboardActionMappings' then return tmap(E.keyboardMap) end
        if k=='GamePadActionMappings' then return tmap(E.padMap) end
    end})
    local utility={GetOptionSubsystem=function(_,ctx) assert(ctx and ctx.alive);if E.noOptions then error('no subsystem') end return sub end}
    print=function(s) E.logs[#E.logs+1]=tostring(s):gsub('\n$','') end
    package.preload.UEHelpers=function() return {GetPlayerController=function() E.controllerAsks=E.controllerAsks+1;return E.pc end} end
    package.loaded.UEHelpers=nil
    FindAllOf=function(cls) E.findAllAsks=E.findAllAsks+1;assert(cls=='PlayerController');return E.all end
    StaticFindObject=function(path)
        if path==OPTIONS then return utility end
        for _,e in ipairs(EVENTS) do if path==CLASS..':'..e then return E.found and obj({}) or nil end end
        error('unexpected find '..path)
    end
    RegisterHook=function(path,fn)
        if E.hookError or (E.hookFail and E.hookFail[path]) then error('cannot hook') end
        E.hooks[path]=fn;E.hookCount=(E.hookCount or 0)+1
        return 11,12
    end
    UnregisterHook=function(path,pre,post) E.unhooked[#E.unhooked+1]={path,pre,post};E.hooks[path]=nil end
    RegisterLoadMapPreHook=function(fn) E.loadmap=fn end
    RegisterKeyBind=function() error('a key bind') end
    local later=function(ms,fn) E.jobs[#E.jobs+1]={at=E.now+ms,fn=fn} end
    assert(_G.load(SRC,'@hold_repair.lua'))()(later)
    return E
end
-- the clock: run every job due within ms, in time order
local function advance(ms)
    local target=E.now+ms
    while true do
        local best
        for i,j in ipairs(E.jobs) do if j.at<=target and (not best or j.at<E.jobs[best].at) then best=i end end
        if not best then break end
        local j=table.remove(E.jobs,best);E.now=j.at;j.fn()
    end
    E.now=target
end
local function fire(event,model,kind,source)
    local handler=E.hooks[CLASS..':'..event];if not handler then return false end
    handler({get=function() E.gets=E.gets+1;return model end},param(source or {}),param(kind))
    return true
end
local function count(text) local n=0 for _,l in ipairs(E.logs) do if l:find(text,1,true) then n=n+1 end end return n end
local function ready() load();advance(1000);assert(#E.jobs==0);E.now=0 end
local REPAIR=0x34

-- 1. load: nothing hooked while the scripts load; the four events hooked one second after; no key bind
do
    load();check(count('[Palished] Hold repair: Loaded: hold the repair key on a structure to repeat the repair every 450 ms')==1,'load line')
    check(E.hookCount==nil and E.loadmap,'no hook yet, the map-load forget in')
    advance(1000)
    check(E.hookCount==4,'four hooks');for _,e in ipairs(EVENTS) do check(E.hooks[CLASS..':'..e],'hook on '..e) end
    check(count('hooked 4 interaction events')==1,'hooked line')
    advance(60000);check(E.hookCount==4 and #E.jobs==0,'nothing left running, nothing hooked again')
end

-- 2. the model's functions not there yet: asked again at 5 s and 20 s, then given up with a line; found late: hooked then
do
    load({found=false});advance(1000);check(E.hookCount==nil,'not found: no hook')
    advance(4000);advance(15000);check(E.hookCount==nil and count('gave up: 4 of the model')==1,'given up once')
    advance(60000);check(count('gave up')==1 and #E.jobs==0,'no further asking')
    load({found=false});advance(1000);E.found=true;advance(4000)
    check(E.hookCount==4 and count('hooked 4 interaction events')==1 and count('gave up')==0,'found at the second asking')
    load();E.hookError=true;advance(1000)
    check(count('no hook on OnStartTriggerInteract: ')==1 and E.hookCount==nil,'a hook that fails is said')
    check(count('hooked 4')==0,'no "hooked 4" when none is in')
    advance(4000);advance(15000);check(count('no hook on OnStartTriggerInteract: ')==3 and count('gave up: 4 of the model')==1,'a refused hook is asked again, then given up')
    -- a hook that fails among the others: the summary does not claim all four, the failed one is asked again and lands
    load();E.hookFail={[CLASS..':OnEndTriggerInteract']=true};advance(1000)
    check(E.hookCount==3 and count('no hook on OnEndTriggerInteract: ')==1 and count('hooked 4 interaction events')==0,'one refused: no "hooked 4" line')
    E.hookFail=nil;advance(4000);check(E.hookCount==4 and count('hooked 4 interaction events')==1 and count('gave up')==0,'asked again, then all four')
    advance(60000);check(E.hookCount==4,'the three that were in are not hooked twice')
end

-- 3. press, hold, release: one request every 450 ms after the game's own, the loop ends on the release
do
    ready();local m=piece({hp=40})
    check(fire('OnStartTriggerInteract',m,REPAIR),'start event')
    check(count('started on Wall_Wood, HP 40/100, the game\'s press and release decide')==1,'start line: piece, HP')
    check(fire('OnTriggerInteract',m,REPAIR),'the game\'s own press');check(#E.calls==0,'none of ours before the period')
    advance(449);check(#E.calls==0,'not before 450 ms')
    advance(1);check(#E.calls==1 and E.calls[1].at==450,'the first one at 450 ms')
    local id=E.calls[1].id;check(id.A==m.id.A and id.B==2 and id.C==3 and id.D==4,'the piece\'s own instance id')
    advance(1800-450);check(#E.calls==4,'450 ms apart: 450, 900, 1350, 1800')
    for i=2,4 do check(E.calls[i].at-E.calls[i-1].at==450,'the rate') end
    check(count('Hold repair: started')==1,'the second press of the same piece starts nothing again')
    fire('OnEndTriggerInteract',m,0)
    check(count('stopped (released) piece Wall_Wood, HP 40/100, 4 calls')==1,'stop line: why, HP, calls')
    advance(5000);check(#E.calls==4,'no call after the release')
    -- a release that comes first: no call at all
    local n=#E.calls;fire('OnStartTriggerInteract',m,REPAIR);advance(300);fire('OnEndTriggerInteract',m,REPAIR);advance(2000)
    check(#E.calls==n and count('0 calls')==1,'a tap makes no call of ours')
    -- then a new hold: the old loop's pending tick does nothing, the rate is one per period
    fire('OnStartTriggerInteract',m,REPAIR);advance(900);check(#E.calls==n+2,'a new hold, a clean rate')
    fire('OnEndTriggerInteract',m,0)
end

-- 4. each event named once, with the repair indicator; the release with another type is told too; Triggering's hook goes
do
    ready();local m=piece()
    fire('OnStartTriggerInteract',m,REPAIR);fire('OnTriggerInteract',m,REPAIR)
    check(fire('OnTriggeringInteract',m,REPAIR,{}),'triggering event');fire('OnTriggeringInteract',m,REPAIR)
    check(count('OnTriggeringInteract seen with the repair indicator, piece Wall_Wood')==1,'triggering said once')
    check(#E.unhooked==0,'its hook goes later, not inside its own callback');advance(100)
    check(#E.unhooked==1 and E.unhooked[1][1]==CLASS..':OnTriggeringInteract' and E.unhooked[1][2]==11 and E.unhooked[1][3]==12,'unhooked with its two ids')
    check(not fire('OnTriggeringInteract',m,REPAIR),'and it no longer fires')
    fire('OnEndTriggerInteract',m,0)
    check(count('OnEndTriggerInteract seen with indicator 0x0, piece Wall_Wood')==1,'end with type 0 said')
    fire('OnStartTriggerInteract',m,REPAIR);fire('OnEndTriggerInteract',m,REPAIR);fire('OnStartTriggerInteract',m,REPAIR);fire('OnEndTriggerInteract',m,0)
    check(count('OnEndTriggerInteract seen with the repair indicator, piece Wall_Wood')==1,'end with the repair type said, once')
    check(count('OnStartTriggerInteract seen with the repair indicator, piece Wall_Wood')==1,'start said once')
    check(count('OnTriggerInteract seen with the repair indicator, piece Wall_Wood')==1,'trigger said once')
    -- no UnregisterHook in this loader: the hook stays, and costs one early return
    ready();UnregisterHook=nil;fire('OnStartTriggerInteract',piece(),REPAIR);fire('OnTriggeringInteract',piece(),REPAIR);advance(200)
    check(count('OnTriggeringInteract seen')==1,'said without it as well')
end

-- 5. only the repair indicator: nothing else starts a hold, says an event or calls the server
do
    ready();local m=piece()
    for _,kind in ipairs({0,1,0x3d,0x33,0x35,255}) do
        fire('OnStartTriggerInteract',m,kind);fire('OnTriggerInteract',m,kind);fire('OnTriggeringInteract',m,kind)
    end
    advance(5000);check(#E.calls==0 and count('Hold repair: started')==0 and count('seen')==0,'no call, no line for other indicators')
    check(E.touched==0,'the piece was not even read')
    -- an unreadable indicator is not a repair
    E.hooks[CLASS..':OnStartTriggerInteract']({get=function() return m end},param({}),{get=function() error('bad param') end})
    advance(2000);check(#E.calls==0 and count('Hold repair: started')==0,'unreadable: not a repair')
    -- an end with nothing held: the kind is read only until both release lines were said; the context is read for the late-Trigger guard
    fire('OnEndTriggerInteract',m,0);fire('OnEndTriggerInteract',m,REPAIR)
    check(count('OnEndTriggerInteract seen with indicator 0x0, piece Wall_Wood (no hold of it running)')==1
        and count('OnEndTriggerInteract seen with the repair indicator, piece Wall_Wood (no hold of it running)')==1,'idle ends said, once each kind')
    E.reads,E.gets=0,0;fire('OnEndTriggerInteract',m,0);check(E.reads==0 and E.gets==1,'both said: an idle end reads only its context')
    check(#E.calls==0 and count('Hold repair: started')==0,'and calls nothing')
    -- a Triggering of another indicator is not told
    check(count('OnTriggeringInteract seen')==0,'triggering with another indicator: unsaid')
end

-- 6. full HP: at the start, nothing; while held, the loop ends before another call; the server's own pace fills it
do
    ready();local full=piece({hp=100})
    fire('OnStartTriggerInteract',full,REPAIR);advance(2000)
    check(#E.calls==0 and count('not started: the piece is at full HP')==1 and count('Hold repair: started')==0,'full at the start')
    fire('OnStartTriggerInteract',full,REPAIR);check(count('at full HP')==1,'said once')
    ready();E.heal=20;local m=piece({hp=40});fire('OnStartTriggerInteract',m,REPAIR);advance(10000)
    check(#E.calls==3 and hpOf(m)==100,'40 to 100 in three requests')
    check(count('stopped (full HP) piece Wall_Wood, HP 100/100, 3 calls')==1,'stop line at full')
    -- full at the tick: no request made
    ready();E.heal=nil;m=piece({hp=40});fire('OnStartTriggerInteract',m,REPAIR);advance(450);m.Hp.CurrentValue=100;advance(450)
    check(#E.calls==1 and count('stopped (full HP)')==1,'full before the second request: no second request')
    -- HP that cannot be read: the loop runs on the events, up to the cap
    ready();m=piece();m.Hp=nil;fire('OnStartTriggerInteract',m,REPAIR);check(count('started on Wall_Wood, HP ?')==1,'started with HP unknown')
    advance(450*3);check(#E.calls==3,'runs on the events');fire('OnEndTriggerInteract',m,0)
end

-- 7. another piece ends the first one's loop, at one rate
do
    ready();local a,b=piece({piece='Wall_A'}),piece({piece='Floor_B',hp=10})
    fire('OnStartTriggerInteract',a,REPAIR);advance(900);check(#E.calls==2,'two for A')
    fire('OnTriggerInteract',b,REPAIR)
    check(count('stopped (another piece) piece Wall_A, HP 40/100, 2 calls')==1 and count('started on Floor_B, HP 10/100')==1,'A stopped, B started')
    advance(450*4);check(#E.calls==6,'B: four more, one rate')
    for i=3,6 do check(E.calls[i].id.A==b.id.A,'all of them for B') end
    -- the end of another piece changes nothing
    fire('OnEndTriggerInteract',a,0);advance(450);check(#E.calls==7 and count('stopped')==1,'the end of A does not stop B')
    fire('OnEndTriggerInteract',b,0);check(count('stopped (released) piece Floor_B')==1,'B released')
end

-- 8. a model that is gone, a controller that is gone, a request that fails
do
    ready();local m=piece();fire('OnStartTriggerInteract',m,REPAIR);advance(450);m.alive=false;advance(450)
    check(#E.calls==1 and count('stopped (model gone) piece Wall_Wood, HP ?, 1 calls')==1,'model gone: no call, no read')
    ready();m=piece();fire('OnStartTriggerInteract',m,REPAIR);advance(450);E.pc.alive=false;E.pc=nil;advance(450)
    check(#E.calls==1 and count('stopped (no player controller)')==1,'no controller')
    ready();m=piece();fire('OnStartTriggerInteract',m,REPAIR);E.failCall=true;advance(450)
    check(#E.calls==0 and count('stopped (request failed: ')==1,'a failing request stops the hold');advance(5000);check(count('stopped')==1,'once')
    ready();m=piece();m.InstanceId={A=0,B=0,C=0,D=0};m.id=m.InstanceId;fire('OnStartTriggerInteract',m,REPAIR);advance(900)
    check(#E.calls==0 and count('not started: the piece\'s instance id is unreadable or zero')==1,'a zero id is no piece')
    ready();m=piece({piece='None'});fire('OnStartTriggerInteract',m,REPAIR);advance(900)
    check(#E.calls==0 and count('not started: not a player-built piece')==1,'no build object id: not ours')
    ready();m=piece();fire('OnStartTriggerInteract',m,REPAIR);m.InstanceId={A=0,B=0,C=0,D=0};advance(450)
    check(#E.calls==0 and count('stopped (instance id unreadable)')==1,'an id lost while held stops it')
    -- a controller asked again once it is gone
    ready();m=piece();fire('OnStartTriggerInteract',m,REPAIR);advance(450);local first=E.pc;first.alive=false
    E.pc=obj({Transmitter=first.Transmitter});advance(450);check(#E.calls==2,'a new controller is taken');fire('OnEndTriggerInteract',m,0)
end

-- 9. the cap: a hold that never ends and never fills the HP
do
    ready();local m=piece();fire('OnStartTriggerInteract',m,REPAIR);advance(450*150)
    check(#E.calls==100 and count('stopped (call cap 100) piece Wall_Wood, HP 40/100, 100 calls')==1,'100 calls at most')
    advance(5000);check(#E.calls==100,'and no more')
end

-- 10. a map load: stop at once, without touching the piece; the controller is asked again
do
    ready();local m=piece();fire('OnStartTriggerInteract',m,REPAIR);advance(900);local asks=E.controllerAsks;local touched=E.touched
    E.loadmap()
    check(count('stopped (map load) piece Wall_Wood, HP ?, 2 calls')==1,'stop line without HP')
    check(E.touched==touched,'the old world\'s piece is not read');advance(5000);check(#E.calls==2,'no call after it')
    fire('OnStartTriggerInteract',piece(),REPAIR);advance(450);check(E.controllerAsks>asks and #E.calls==3,'the new world: a fresh hold, the controller asked again')
    ready();E.loadmap();check(count('stopped')==0,'a map load with nothing held says nothing')
end

-- 11. toggle interact: the key decides; the release is ignored; the key not read: no loop
do
    ready();E.toggle.keyboard=true;E.down.R=true;local m=piece()
    fire('OnStartTriggerInteract',m,REPAIR)
    check(count('started on Wall_Wood, HP 40/100, toggle-interact is on (keyboard): the Reload key is polled, 2 key(s)')==1,'toggle start line: both devices\' keys')
    advance(900);check(#E.calls==2,'key down: the loop runs')
    fire('OnEndTriggerInteract',m,0);check(count('stopped')==0 and count('release ignored: toggle-interact is on, the key decides')==1,'a release does not stop it')
    advance(450);check(#E.calls==3,'still running')
    E.down.R=false;advance(450);check(#E.calls==3 and count('stopped (key released) piece Wall_Wood, HP 40/100, 3 calls')==1,'key up: stop')
    -- the option does not say which device the player is on: the keyboard's and the pad's keys are both polled
    ready();E.toggle.pad=true;E.down.Gamepad_FaceButton_Left=true;m=piece();fire('OnStartTriggerInteract',m,REPAIR)
    check(count('toggle-interact is on (pad)')==1,'pad');advance(450);check(#E.calls==1,'pad key polled');E.down.Gamepad_FaceButton_Left=false;advance(450);check(count('key released')==1,'pad key up')
    -- pad option on, player on the keyboard: R holds it (before: the pad's button alone was polled, the loop ended at once)
    ready();E.toggle.pad=true;E.down.R=true;m=piece();fire('OnStartTriggerInteract',m,REPAIR)
    advance(1350);check(#E.calls==3 and count('stopped')==0,'pad option, R held: the loop runs');E.down.R=false;advance(450)
    check(#E.calls==3 and count('stopped (key released) piece Wall_Wood, HP 40/100, 3 calls')==1,'R up: stop')
    -- both options on, player on the pad: the pad's button holds it (before: R alone was polled)
    ready();E.toggle.pad=true;E.toggle.keyboard=true;E.down.Gamepad_FaceButton_Left=true;m=piece();fire('OnStartTriggerInteract',m,REPAIR)
    check(count('toggle-interact is on (keyboard+pad)')==1,'both');advance(900);check(#E.calls==2,'both options, pad button held: the loop runs')
    fire('OnEndTriggerInteract',m,0);E.down.Gamepad_FaceButton_Left=false;advance(450);check(#E.calls==2 and count('key released')==1,'pad button up: stop')
    -- both on, player on the keyboard
    ready();E.toggle.pad=true;E.toggle.keyboard=true;E.down.R=true;m=piece();fire('OnStartTriggerInteract',m,REPAIR)
    advance(450);check(#E.calls==1,'both options, R held: the loop runs');fire('OnEndTriggerInteract',m,0);E.down.R=false;advance(450);check(count('key released')==1,'R up')
    -- one map that cannot be read does not hide the other
    ready();E.toggle.keyboard=true;E.down.Gamepad_FaceButton_Left=true;E.keyboardMap=setmetatable({},{__index=function() error('unreadable') end})
    local brokenMap=E.keyboardMap;m=piece();fire('OnStartTriggerInteract',m,REPAIR);advance(450);check(#E.calls==1 and count('1 key(s)')==1,'the pad\'s key alone when the keyboard\'s map fails');fire('OnEndTriggerInteract',m,0);E.down.Gamepad_FaceButton_Left=false;advance(450)
    -- the secondary key counts
    ready();E.toggle.keyboard=true;E.keyboardMap={{'Reload',keyPair('R','Q')}};E.down.Q=true;m=piece();fire('OnStartTriggerInteract',m,REPAIR)
    check(count('3 key(s)')==1,'three keys: R, Q and the pad\'s');advance(900);check(#E.calls==2,'the secondary key holds it');E.down.Q=false;advance(450);check(count('key released')==1,'both up: stop')
    -- the key cannot be read: no loop, the game's single repair stays
    ready();E.toggle.keyboard=true;E.keyboardMap={{'Jump',keyPair('SpaceBar')}};E.padMap={{'Jump',keyPair('Gamepad_FaceButton_Bottom')}};m=piece();fire('OnStartTriggerInteract',m,REPAIR);advance(2000)
    check(#E.calls==0 and count('not started: toggle-interact is on (keyboard) and the Reload key cannot be read; the game\'s single repair per press stays')==1,'no key: no loop')
    check(count('Hold repair: started')==0,'and no start line')
    ready();E.toggle.keyboard=true;E.keyboardMap={{'Reload',keyPair('None')}};E.padMap={{'Reload',keyPair('None')}};fire('OnStartTriggerInteract',piece(),REPAIR);advance(900);check(#E.calls==0,'a key bound to nothing: no loop')
    -- the option cannot be read: taken as off, said once
    ready();E.noOptions=true;m=piece();fire('OnStartTriggerInteract',m,REPAIR);check(count('toggle-interact option unreadable, taken as off')==1,'said')
    advance(450);check(#E.calls==1,'the events decide');fire('OnEndTriggerInteract',m,0);fire('OnStartTriggerInteract',m,REPAIR);fire('OnEndTriggerInteract',m,0)
    check(count('option unreadable')==1,'once')
end

-- 13. a Trigger after the End of the same press (if the game sends one on release) starts no hold; a new Start does
do
    ready();local m=piece({hp=40})
    fire('OnStartTriggerInteract',m,REPAIR);fire('OnEndTriggerInteract',m,REPAIR);check(count('stopped (released)')==1,'released')
    fire('OnTriggerInteract',m,REPAIR);advance(5000)
    check(#E.calls==0 and count('Hold repair: started')==1,'a Trigger after the End: no second hold, no call (tap = no loop)')
    check(count('OnTriggerInteract came after the release with no new start, piece Wall_Wood: no hold started')==1,'said')
    fire('OnTriggerInteract',m,REPAIR);check(count('came after the release')==1,'said once')
    fire('OnStartTriggerInteract',m,REPAIR);advance(450);check(#E.calls==1 and count('Hold repair: started')==2,'the next press starts it again')
    fire('OnTriggerInteract',m,REPAIR);fire('OnEndTriggerInteract',m,0)
    -- the End of a piece with no hold running is remembered as well (idle End, then a Trigger)
    ready();m=piece({hp=40});fire('OnStartTriggerInteract',m,REPAIR);fire('OnEndTriggerInteract',m,REPAIR)
    local other=piece();fire('OnEndTriggerInteract',other,REPAIR);fire('OnTriggerInteract',other,REPAIR);advance(2000)
    check(#E.calls==0 and count('stopped (released)')==1,'an idle End then a Trigger: nothing starts')
    -- a Start that never fires: the Trigger decides (nothing proves a late one)
    ready();m=piece();fire('OnTriggerInteract',m,REPAIR);advance(450);check(#E.calls==1,'no Start seen yet: Trigger starts a hold')
    fire('OnEndTriggerInteract',m,0);fire('OnTriggerInteract',m,REPAIR);advance(450);check(count('Hold repair: started')==2,'and still does after an End')
    fire('OnEndTriggerInteract',m,0)
    -- a map load forgets the Ends
    ready();m=piece();fire('OnStartTriggerInteract',m,REPAIR);fire('OnEndTriggerInteract',m,0);E.loadmap()
    fire('OnTriggerInteract',m,REPAIR);advance(450);check(#E.calls==1,'after a map load, a Trigger starts again')
    fire('OnEndTriggerInteract',m,0)
end

-- 14. the release hook not in: no hold outside toggle mode, said once; the toggle mode does not need it
do
    ready();E.hooks[CLASS..':OnEndTriggerInteract']=nil
    load();E.hookFail={[CLASS..':OnEndTriggerInteract']=true};advance(1000)
    local m=piece();fire('OnStartTriggerInteract',m,REPAIR);advance(3000)
    check(#E.calls==0 and count('not started: the release hook (OnEndTriggerInteract) is not in')==1 and count('Hold repair: started')==0,'no release hook: no hold, said')
    fire('OnStartTriggerInteract',m,REPAIR);check(count('release hook')==1,'once')
    load();E.hookFail={[CLASS..':OnEndTriggerInteract']=true};advance(1000);E.toggle.keyboard=true;E.down.R=true
    m=piece();fire('OnStartTriggerInteract',m,REPAIR);advance(900);check(#E.calls==2,'toggle mode: the key decides, no release hook needed')
    E.down.R=false;advance(450);check(count('key released')==1,'stops on the key')
end

-- 15. the release is told even when no hold starts (the first try must show which events fire)
do
    ready();local m=piece({piece='None'})
    fire('OnStartTriggerInteract',m,REPAIR);check(count('not started: not a player-built piece')==1,'refused')
    fire('OnEndTriggerInteract',m,REPAIR)
    check(count('OnEndTriggerInteract seen with the repair indicator, piece None (no hold of it running)')==1,'End said though the hold was refused')
    fire('OnEndTriggerInteract',m,REPAIR);fire('OnEndTriggerInteract',m,0)
    check(count('OnEndTriggerInteract seen')==2,'one line per kind of release')
    -- an unreadable instance id and a full piece: the same
    ready();m=piece({hp=100});fire('OnStartTriggerInteract',m,REPAIR);fire('OnEndTriggerInteract',m,0)
    check(count('OnEndTriggerInteract seen with indicator 0x0, piece Wall_Wood (no hold of it running)')==1,'a full piece: End said')
    -- a dead model or an unreadable kind makes no line and no error
    ready();m=piece();m.alive=false;fire('OnEndTriggerInteract',m,REPAIR);check(count('OnEndTriggerInteract seen')==0,'dead model: nothing')
end

-- 16. the player controller is the local one, not another player's
do
    ready();local remote=E.mkpc('remote',false);local mine=E.mkpc('mine',true)
    E.pc=remote;E.all={remote,mine}
    local m=piece();fire('OnStartTriggerInteract',m,REPAIR);advance(900)
    check(#E.calls==2 and E.calls[1].by=='mine' and E.calls[2].by=='mine','the request goes through the local controller')
    check(E.findAllAsks==1,'the list is looked at once, then the controller is kept')
    fire('OnEndTriggerInteract',m,0)
    -- the helper's own pick is local: no list
    ready();m=piece();fire('OnStartTriggerInteract',m,REPAIR);advance(450);check(#E.calls==1 and E.calls[1].by=='local' and E.findAllAsks==0,'a local pick needs no list')
    fire('OnEndTriggerInteract',m,0)
    -- no local one anywhere (or the question cannot be answered): the helper's pick stays
    ready();remote=E.mkpc('remote',false);E.pc=remote;E.all={remote};m=piece();fire('OnStartTriggerInteract',m,REPAIR);advance(450)
    check(#E.calls==1 and E.calls[1].by=='remote','fallback: the helper\'s controller');fire('OnEndTriggerInteract',m,0)
    ready();remote=E.mkpc('unknown',false);remote.IsLocalController=nil;E.pc=remote;E.all={remote};m=piece();fire('OnStartTriggerInteract',m,REPAIR);advance(450)
    check(#E.calls==1 and E.calls[1].by=='unknown','IsLocalController missing: the helper\'s controller');fire('OnEndTriggerInteract',m,0)
    -- the controller is chosen again after a map load
    ready();remote=E.mkpc('remote',false);mine=E.mkpc('mine',true);E.pc=remote;E.all={remote,mine};m=piece();fire('OnStartTriggerInteract',m,REPAIR);advance(450)
    E.loadmap();m=piece();fire('OnStartTriggerInteract',m,REPAIR);advance(450);check(E.findAllAsks==2 and E.calls[2].by=='mine','asked again in the new world')
    fire('OnEndTriggerInteract',m,0)
end

-- 12. no key bind, errors in the hooks reach no one but the log of the caller (the caller guards: main.lua's later)
do
    ready();check(E.loadmap~=nil,'still no RegisterKeyBind called (it would have raised)')
end

print=realprint
print('PASS: hold repair: '..checks..' checks: four events hooked late with retries; request every 450 ms after the game\'s own press; stops on release, full HP, '
    ..'model gone, another piece, map load (piece unread), call cap, failing request; only the repair indicator calls the server; toggle-interact polls the key; '
    ..'start and stop lines, each event named once.')
