-- Behavioral harness: inventory equipment columns, driven through the real
-- equipment_layout.lua on a fake widget tree. Native numbers come from the live
-- inventory (gap 16.98499; Accessory 406 -> 393.98999; Food 624 -> 611.98999;
-- content bottom 585.98999; right gaps 16.4974975).
local root=arg[1] or './'
package.path=root..'Scripts/?.lua;'..package.path -- palished.lua, which the module shares
local realprint=print
local EPS=1e-6
local H=1000 -- height of Canvas_EquipmentSlots
local NAMES={'Weapon_00','Accessory_01','Food_00','Head','Body','Shield','Glider','Modifier'}

local function copy(t) local c={} for k,v in pairs(t) do c[k]=type(v)=='table' and copy(v) or v end return c end
local function isnum(n) return type(n)=='number' and n==n end
local function vec(v) assert(type(v)=='table' and isnum(v.X) and isnum(v.Y),'bad vector') end
local function near(a,b,what) assert(math.abs(a-b)<=EPS,(what or 'value')..': '..tostring(a)..' ~= '..tostring(b)) end

local writes,logs,jobs,notify,now={},{},{},{},0
local nextId=0
local clockNow,PREPASS=0,0.0042 -- seconds on the fake clock; each canvas prepass takes PREPASS
os.clock=function() return clockNow end
local function stubobj(name,t)
    t=t or {};nextId=nextId+1
    t.name=name;t.id=nextId;t.alive=true;t.flags=t.flags or 0
    function t:IsValid() return self.alive end
    function t:HasAnyFlags(mask) assert(math.type(mask)=='integer') return self.flags&mask~=0 end
    function t:GetParent() return self.parent end
    function t:IsVisible() return self.visible~=false end
    function t:GetDesiredSize()
        -- the engine reports nothing until the layout has been prepared
        if not self.window.prepared then return {X=0,Y=0} end
        return copy(self.desired)
    end
    return t
end
local SlotMT={}
SlotMT.__index=function(s,k)
    if k=='Padding' then return copy(s._padding) end
    return SlotMT[k]
end
function SlotMT.IsValid(s) return s.alive end
function SlotMT.IsA(s,path) assert(type(path)=='string') return s.kind==path end
function SlotMT.GetPosition(s) return copy(s.pos) end
function SlotMT.GetSize(s) return copy(s.size) end
function SlotMT.GetAnchors(s) return copy(s.anchors) end
function SlotMT.GetAlignment(s) return copy(s.align) end
local function record(s,fn,arg) writes[#writes+1]={slot=s.name,fn=fn,arg=copy(arg)} end
function SlotMT.SetPosition(s,v) vec(v) record(s,'SetPosition',v) s.pos=copy(v) end
function SlotMT.SetAnchors(s,a)
    vec(a.Minimum) vec(a.Maximum) record(s,'SetAnchors',a) s.anchors=copy(a)
end
function SlotMT.SetSize(s,v) vec(v) record(s,'SetSize',v) s.size=copy(v) end
function SlotMT.SetPadding(s,p)
    assert(s.kind=='/Script/UMG.VerticalBoxSlot')
    for _,k in ipairs({'Left','Top','Right','Bottom'}) do assert(isnum(p[k]),'padding '..k) end
    record(s,'SetPadding',p) s._padding=copy(p)
end
local function slot(name,kind,t)
    t.name=name;t.kind=kind;t.alive=true
    return setmetatable(t,SlotMT)
end
local function topOf(s) -- where the slot's top edge really is
    return s.pos.Y+s.anchors.Minimum.Y*H-s.align.Y*s.size.Y
end

-- one inventory window. spec tops are the original native tops.
local function build(o)
    o=o or {}
    local A=o.anchor or 0
    local win=stubobj('window',{flags=o.flags,prepared=false})
    -- only the equipment canvas is prepared: the whole screen's prepass is a cost the layout does not need
    function win:ForceLayoutPrepass() error('the whole screen was prepared',2) end
    win.Canvas_EquipmentSlots=stubobj('canvas',{window=win})
    -- before its Construct the screen has no Slate widgets: the prepass then measures nothing (built=false)
    function win.Canvas_EquipmentSlots:ForceLayoutPrepass()
        clockNow=clockNow+PREPASS
        if win.built~=false then win.prepared=true end
    end
    win.Canvas_EquipmentSlots.Slot=slot('canvas','/Script/UMG.CanvasPanelSlot',{size={X=800,Y=H},pos={X=0,Y=0},
        anchors={Minimum={X=0,Y=0},Maximum={X=0,Y=0}},align={X=0,Y=0}})
    if o.bar then -- the game's file: the canvas 64 under the top of its panel, the Edit bar 0 to 32, a gauge beside
        local chara=stubobj('chara',{window=win,kids={}})
        function chara:IsA(path) return path=='/Script/UMG.PanelWidget' end
        function chara:GetChildrenCount() return #self.kids end
        function chara:GetChildAt(i) return self.kids[i+1] end
        local function child(name,y,h,t)
            local w=stubobj(name,{window=win,parent=chara,visible=t and t.visible})
            w.Slot=slot(name,'/Script/UMG.CanvasPanelSlot',{pos={X=0,Y=y},size={X=300,Y=h},
                anchors={Minimum={X=0,Y=t and t.anchor or 0},Maximum={X=1,Y=t and t.anchor or 0}},align={X=0,Y=0}})
            chara.kids[#chara.kids+1]=w
            return w
        end
        child('bar',0,o.bar.height or 32,{visible=o.bar.visible})
        child('gauge',56,204) -- starts above the canvas's top, ends below it
        child('bottom bar',-40,20,{anchor=1}) -- above the top in its own coordinates, on another anchor line
        local canvas=win.Canvas_EquipmentSlots
        canvas.parent=chara;canvas.Slot.pos={X=0,Y=64};chara.kids[#chara.kids+1]=canvas
    end
    local parts={window=win}
    -- name, original top, slot height, desired (content) height, anchor, alignment, padding.Left, levels below the vertical box
    local spec={
        Weapon_00={top=100,height=277.005,content=177,anchor=A,align=0,left=24,deep=false},
        Accessory_01={top=406,height=201.01501,content=192,anchor=0,align=0.5,left=8,deep=true,minX=0.1,maxX=0.6},
        Food_00={top=624,height=120,content=120,anchor=1,align=1,left=0,deep=false},
        Head={top=120,height=80,content=80,anchor=A,align=0},
        Body={top=230,height=90,content=80,anchor=0,align=0},
        Shield={top=330,height=100,content=80,anchor=0.5,align=0.5},
        Glider={top=440,height=90,content=80,anchor=1,align=1},
        Modifier={top=530,height=80,content=80,anchor=0,align=0},
        Ammo={top=640,height=80,content=80,anchor=0,align=0}} -- the sixth box, the ammo slot's, only when o.ammo
    for k,v in pairs(o.spec or {}) do for f,x in pairs(v) do spec[k][f]=x end end
    local names=NAMES
    if o.ammo then names={table.unpack(NAMES)};names[#names+1]='Ammo' end
    for _,name in ipairs(names) do
        local s=spec[name]
        local position=s.top-s.anchor*H+s.align*s.height
        local section=stubobj('section '..name,{window=win,desired={X=300,Y=s.content}})
        section.Slot=slot('section '..name,'/Script/UMG.CanvasPanelSlot',{pos={X=7,Y=position},size={X=300,Y=s.height},
            anchors={Minimum={X=s.minX or 0,Y=s.stretch and 0 or s.anchor},Maximum={X=s.maxX or 0,Y=s.stretch and 1 or s.anchor}},
            align={X=0,Y=s.align}})
        local wrapper=stubobj('wrapper '..name,{window=win})
        wrapper.Slot=slot('cases '..name,'/Script/UMG.VerticalBoxSlot',{parent=section,Parent=section,
            _padding={Left=s.left or 5,Top=3,Right=2,Bottom=1}})
        local item=stubobj('item '..name,{window=win})
        if s.deep then
            local row=stubobj('row '..name,{window=win,parent=wrapper})
            row.Slot=slot('row '..name,'/Script/UMG.HorizontalBoxSlot',{})
            item.parent=row
        else
            item.parent=wrapper
        end
        parts[name]={section=section,cases=wrapper.Slot,item=item,spec=s}
        if not o.missing or o.missing~=name then win['WBP_ItemSlotButton_'..name]=item end
    end
    return win,parts
end

-- `existing` fills the windows that are already in the game when the mod loads; without it the game is empty at load
local UNLOADED=false -- the screen's Blueprint functions are not loaded: the loader refuses a hook
local function load(existing,ammo,opts)
    writes,logs,jobs,notify,now={},{},{},{},0
    local windows={}
    local env={windows=windows}
    function NotifyOnNewObject(path,fn) notify[path]=fn end
    local hooks={};env.hooks=hooks
    function StaticFindObject(path) if path:find('WBP_InventoryEquipment_C:',1,true) then error('the hook path is not looked up by the script: RegisterHook does it (17 ms): '..path,2) end end
    env.registers=0
    function RegisterHook(path,fn)
        env.registers=env.registers+1
        -- the loader refuses a function whose package is not loaded (no UFunction with the specified name)
        if UNLOADED then error('no UFunction '..path) end
        assert(not hooks[path],'hooked twice: '..path);hooks[path]=fn
    end
    function FindAllOf(class)
        assert(class=='WBP_InventoryEquipment_C','unexpected class '..tostring(class))
        if #windows==0 then return nil end
        return {table.unpack(windows)}
    end
    function print(...) local s=table.concat({...},'\t');assert(s:find('^%[Palished%] '),'log tag: '..s);logs[#logs+1]=s end
    -- the loader's async-thread callbacks can be lost: the module only gets `later`
    function ExecuteWithDelay() error('ExecuteWithDelay: use ExecuteInGameThreadWithDelay',2) end
    function ExecuteInGameThread() error('ExecuteInGameThread: use ExecuteInGameThreadWithDelay',2) end
    local function later(ms,fn)
        assert(isnum(ms) and type(fn)=='function','Ref was not function')
        jobs[#jobs+1]={at=now+ms,fn=fn,seq=#jobs}
    end
    function env.advance(ms)
        local target=now+ms
        while true do
            table.sort(jobs,function(a,b)return a.at<b.at or (a.at==b.at and a.seq<b.seq)end)
            if not jobs[1] or jobs[1].at>target then break end
            local j=table.remove(jobs,1);now=j.at;j.fn()
        end
        now=target
    end
    if existing then existing(windows) end
    dofile(root..'Scripts/equipment_layout.lua')(later,ammo,opts)
    -- NotifyOnNewObject receives the class path
    env.announce=function(win) local fn
        for p,f in pairs(notify) do assert(p:find('WBP_InventoryEquipment_C',1,true));fn=f end
        fn(win)
    end
    if not existing then env.advance(1000) end -- the load pass finds an empty game
    return env
end

local FULL='Equipment columns aligned; Sphere Module follows Accessory bottom (prepass 4.2 ms).'
local LEFT='Left equipment column aligned.'
local function logTexts() local t={} for _,l in ipairs(logs) do t[#t+1]=l:gsub('^%[[^%]]*%] ',''):gsub('\n$','') end return t end
local function expectLog(text)
    local t=logTexts();assert(#t==1 and t[1]==text,'log: '..table.concat(t,' | '))
    assert(logs[1]:sub(-1)=='\n','log line ends with a newline')
end
local function expectQuiet() assert(#writes==0 and #logs==0,'wrote '..#writes..' / logged '..#logs) end
local function run(win,env)
    env=env or load()
    env.windows[1]=win
    env.announce(win);env.advance(100)
    return env
end
local function wroteTo(name,fn) for _,w in ipairs(writes) do if w.slot==name and (not fn or w.fn==fn) then return true end end return false end
-- an engine position for a slot whose top edge ends up at `top`
local function expectTop(s,top,anchor,what)
    near(topOf(s),top,what..' top')
    near(s.anchors.Minimum.Y,anchor,what..' anchor min');near(s.anchors.Maximum.Y,anchor,what..' anchor max')
end

-- 1. first pass, with the native numbers
for _,A in ipairs({0,0.5}) do
    local win,p=build{anchor=A}
    local env=load()
    run(win,env)
    -- left padding comes from Weapon; the other three sides stay
    for _,n in ipairs({'Accessory_01','Food_00'}) do
        local pad=p[n].cases.Padding
        near(pad.Left,24,n..' left padding');near(pad.Top,3,'top');near(pad.Right,2,'right');near(pad.Bottom,1,'bottom')
    end
    assert(p.Weapon_00.cases.Padding.Left==24 and not wroteTo('cases Weapon_00'),'Weapon padding is the source')
    -- left column: Weapon fixed, gap 16.98499 below it
    local w,a,f=p.Weapon_00.section.Slot,p.Accessory_01.section.Slot,p.Food_00.section.Slot
    near(topOf(w),100,'weapon top');assert(not wroteTo('section Weapon_00'))
    expectTop(a,393.98999,A,'Accessory')
    expectTop(f,611.98999,A,'Food')
    near(a.pos.Y,393.98999-A*H+0.5*201.01501,'Accessory position')
    near(f.pos.Y,611.98999-A*H+1*120,'Food position')
    near(a.pos.X,7,'x kept');near(f.pos.X,7,'x kept')
    near(a.anchors.Minimum.X,0.1,'anchor X kept');near(a.anchors.Maximum.X,0.6,'anchor X kept')
    near(a.size.Y,201.01501,'size kept');near(f.size.Y,120,'size kept');near(a.size.X,300,'size kept')
    -- right column: Head fixed, the rest spread to the Accessory content bottom (585.98999), 16.4974975 apart
    local tops={}
    for i,n in ipairs({'Head','Body','Shield','Glider','Modifier'}) do tops[i]=p[n].section.Slot end
    near(topOf(tops[1]),120,'head top');assert(not wroteTo('section Head'))
    local expected={120,216.4974975,312.994995,409.4924925,505.98999}
    for i=2,5 do expectTop(tops[i],expected[i],A,'right '..i) end
    near(topOf(tops[5])+80,585.98999,'right column bottom')
    near(tops[3].pos.Y,expected[3]-A*H+0.5*100,'Shield position (centre aligned)')
    near(tops[4].pos.Y,expected[4]-A*H+1*90,'Glider position (bottom aligned)')
    for i=2,5 do near(tops[i].pos.X,7,'x kept');near(tops[i].size.Y,({0,90,100,90,80})[i],'size kept') end
    expectLog(FULL)
    -- no section other than the six was written, and never a size
    for _,w in ipairs(writes) do
        assert(w.fn=='SetPadding' or w.fn=='SetAnchors' or w.fn=='SetPosition',w.fn)
        assert(w.slot~='section Weapon_00' and w.slot~='section Head' and w.slot~='cases Weapon_00')
    end
    -- the second pass (600 ms) and the later seconds change nothing and print nothing
    local nw,nl=#writes,#logs
    env.advance(3000)
    assert(#writes==nw and #logs==nl,'second pass wrote or logged')
end

-- 2. a window that already exists at load is found by the one load pass; nothing before it
do
    local win,p=build{}
    local env=load(function(w) w[1]=win end)
    env.advance(999)
    expectQuiet()
    env.advance(1)
    expectTop(p.Accessory_01.section.Slot,393.98999,0,'Accessory');expectLog(FULL)
    local nw=#writes;env.advance(40000);assert(#writes==nw and #logs==1)
    -- a window made later without a creation notice is not looked for
    local late,q=build{}
    env.windows[2]=late;env.advance(40000)
    assert(q.Food_00.section.Slot.anchors.Minimum.Y==1,'a later scan found a window')
end

-- 2b. a class default object existing at load is refused by the load pass
do
    local env=load(function(w) w[1]=build{flags=0x10} end)
    env.advance(1000);env.advance(40000)
    expectQuiet()
end

-- 3. the equipment canvas (not the whole screen) is prepared before sizes are read
do
    local win,p=build{}
    run(win)
    assert(win.prepared,'the canvas was not prepared')
    expectTop(p.Head.section.Slot,120,0,'Head')
end

-- 4. refusals that leave everything untouched
local function refused(what,o,mutate,line)
    local win,p=build(o)
    if mutate then mutate(p,win) end
    local before={}
    for _,n in ipairs(NAMES) do
        local s=p[n].section.Slot;before[n]={copy(s.pos),copy(s.anchors),copy(s.size),copy(p[n].cases.Padding)}
    end
    local env=run(win);env.advance(3000)
    for i,n in ipairs(NAMES) do
        if line and i<=3 then goto skip end -- the left column is expected to move
        local s=p[n].section.Slot
        local b=before[n]
        local function eq(a,c) for k,v in pairs(a) do if type(v)=='table' then eq(v,c[k]) else assert(v==c[k],what..': '..n..' changed') end end end
        eq(b[1],s.pos);eq(b[2],s.anchors);eq(b[3],s.size);eq(b[4],p[n].cases.Padding)
        ::skip::
    end
    if line then
        -- only the left column may have moved
        for _,n in ipairs({'Head','Body','Shield','Glider','Modifier'}) do assert(not wroteTo('section '..n),what..': right column written') end
        assert(wroteTo('section Accessory_01'),what..': left column should still be aligned');expectLog(line)
    else expectQuiet() end
    return p
end
-- padding already equal, so only a stack refusal could write anything
local EQ={Accessory_01={left=24},Food_00={left=24}}
refused('class default object',{flags=0x10})
refused('class default object, padding already equal',{flags=0x10,spec=EQ})
refused('stretched Accessory',{spec={Accessory_01={left=24,stretch=true},Food_00={left=24}}})
refused('stretched Weapon',{spec={Weapon_00={stretch=true},Accessory_01={left=24},Food_00={left=24}}})
refused('stretched Food',{spec={Food_00={left=24,stretch=true},Accessory_01={left=24}}})
refused('missing Weapon',{missing='Weapon_00'})
refused('missing Accessory',{missing='Accessory_01'})
refused('missing Food',{missing='Food_00'})
refused('negative gap',{spec={Accessory_01={left=24},Food_00={left=24,top=500}}})
refused('canvas invalid',{spec=EQ},function(p,win) win.Canvas_EquipmentSlots.alive=false end)
refused('canvas has no slot',{spec=EQ},function(p,win) win.Canvas_EquipmentSlots.Slot=nil end)
-- a missing slot, a stretched section or a negative gap on the left even stops the padding copy / right column
do
    local win,p=build({missing='Food_00'})
    run(win)
    assert(p.Accessory_01.cases.Padding.Left==8,'padding copied although a slot is missing')
end

-- 5. right-column refusals: the left column is still aligned, the right one untouched, the shorter line is logged
local function right(what,spec,mutate,o)
    o=o or {}
    local s={Accessory_01={left=24},Food_00={left=24}}
    for k,v in pairs(spec or {}) do s[k]=v end
    o.spec=s
    return refused('right: '..what,o,mutate,LEFT)
end
right('stretched Shield',{Shield={stretch=true}})
right('stretched Head',{Head={stretch=true}})
right('missing Modifier',nil,nil,{missing='Modifier'})
right('missing Head',nil,nil,{missing='Head'})
right('Head without content',{Head={content=0}})
right('Modifier without content',{Modifier={content=0}})
right('Accessory without content',{Accessory_01={left=24,content=0}})
right('too tall to fit (negative spacing)',{Glider={content=200}})
-- the left alignment itself must not depend on the right column
do
    local win,p=build({missing='Head'})
    run(win);expectLog(LEFT)
    expectTop(p.Accessory_01.section.Slot,393.98999,0,'Accessory');expectTop(p.Food_00.section.Slot,611.98999,0,'Food')
end

-- 6. padding only: positions already right, padding wrong -> aligned line without moving anything
do
    local win,p=build({})
    local env=run(win)
    for _,n in ipairs({'Accessory_01','Food_00'}) do p[n].cases._padding.Left=3 end
    logs={};writes={}
    env.announce(win);env.advance(100)
    assert(#writes==2 and wroteTo('cases Accessory_01') and wroteTo('cases Food_00'),'only the two paddings are written')
    expectLog(FULL)
    -- the chain follows Weapon, the one fixed section, keeping the Accessory -> Food gap
    logs={};writes={}
    p.Weapon_00.section.Slot.pos.Y=p.Weapon_00.section.Slot.pos.Y+5
    env.announce(win);env.advance(100)
    expectTop(p.Accessory_01.section.Slot,398.98999,0,'Accessory follows')
    expectTop(p.Food_00.section.Slot,616.98999,0,'Food follows')
    expectLog(FULL)
    -- a nudge below a hundredth of a unit is not worth a write
    logs={};writes={}
    p.Food_00.section.Slot.pos.Y=p.Food_00.section.Slot.pos.Y+0.005
    env.announce(win);env.advance(100)
    expectQuiet()
end

-- 7. two windows are handled independently
do
    local w1,p1=build({});local w2,p2=build({})
    local env=load();env.windows[1]=w1;env.windows[2]=w2
    env.announce(w1);env.advance(100)
    expectTop(p1.Food_00.section.Slot,611.98999,0,'first')
    assert(p2.Food_00.section.Slot.anchors.Minimum.Y==1,'second window untouched so far')
    env.announce(w2);env.advance(100)
    expectTop(p2.Food_00.section.Slot,611.98999,0,'second')
end

-- 8. the ammo slot's sixth box: the right column runs from Head's top to the bottom of Food, six boxes evenly spaced;
--    the ammo module is asked to build before anything is measured; without its button the column is the game's five
do
    local built=0
    local function module(button) return {afterBuild=function() end,build=function(w) built=built+1;return button and w.WBP_ItemSlotButton_Ammo end} end
    for _,A in ipairs({0,0.5}) do
        local win,p=build{anchor=A,ammo=true}
        local env=load(nil,module(true));built=0
        run(win,env)
        assert(built==1,'the ammo module built once before the first pass')
        local foodBottom=611.98999+120
        local gap=(foodBottom-120-6*80)/5
        local tops={}
        for i,n in ipairs({'Head','Body','Shield','Glider','Modifier','Ammo'}) do tops[i]=p[n].section.Slot end
        near(topOf(tops[1]),120,'head top');assert(not wroteTo('section Head'))
        for i=2,6 do expectTop(tops[i],120+(i-1)*(80+gap),A,'six boxes '..i) end
        near(topOf(tops[6])+80,foodBottom,'ammo box ends where Food ends')
        near(tops[3].pos.Y,topOf(tops[3])-A*H+0.5*100,'Shield position (centre aligned)')
        for i=2,6 do near(tops[i].pos.X,7,'x kept') end
        -- the left column is the same as without the ammo slot
        expectTop(p.Accessory_01.section.Slot,393.98999,A,'Accessory');expectTop(p.Food_00.section.Slot,611.98999,A,'Food')
        expectLog('Equipment columns aligned; ammo slot follows Food bottom (prepass 4.2 ms).')
        local nw,nl=#writes,#logs
        env.advance(3000);assert(#writes==nw and #logs==nl,'second pass wrote or logged')
        assert(built==2,'the ammo module is asked at each pass (it builds once itself)')
    end
    -- the ammo module has nothing to draw (no record): the game's five boxes, exactly as without a module
    local win,p=build{}
    local env=load(nil,module(false));run(win,env)
    expectTop(p.Modifier.section.Slot,505.98999,0,'Modifier');near(topOf(p.Modifier.section.Slot)+80,585.98999,'Accessory bottom')
    expectLog(FULL)
    -- a sixth box that cannot be measured (no content height): the right column is left alone, the left aligned
    local win2,p2=build{ammo=true,spec={Ammo={content=0}}}
    local before=copy(p2.Modifier.section.Slot.pos)
    env=load(nil,module(true));run(win2,env)
    assert(not wroteTo('section Modifier') and not wroteTo('section Ammo'),'right column untouched')
    expectLog(LEFT)
    near(p2.Modifier.section.Slot.pos.Y,before.Y,'Modifier kept')
    -- six boxes that do not fit between Head and Food
    local win3,p3=build{ammo=true,spec={Ammo={content=400}}}
    env=load(nil,module(true));run(win3,env)
    assert(not wroteTo('section Modifier'),'too tall: right column untouched');expectLog(LEFT)
end

-- 9. the section is made after the layout's own passes (the record arrives late, or the screen is kept between
--    openings): the ammo module tells the layout, which spreads the six boxes then
do
    local ready,onBuilt=false,nil
    local mod={afterBuild=function(fn) onBuilt=fn end,
        build=function(w) return ready and w.WBP_ItemSlotButton_Ammo or nil end}
    local win,p=build{ammo=true}
    local env=load(nil,mod);run(win,env);env.advance(3000)
    expectLog(FULL) -- the game's five boxes first
    assert(type(onBuilt)=='function','the layout registered with the ammo module')
    local foodBottom=611.98999+120
    local before=topOf(p.Modifier.section.Slot)
    near(before,505.98999,'five boxes: Modifier under the spread of five')
    logs={}
    ready=true -- the module's own Setup hook made the section now, and tells the layout
    onBuilt(win);env.advance(0)
    local gap=(foodBottom-120-6*80)/5
    for i,n in ipairs({'Head','Body','Shield','Glider','Modifier','Ammo'}) do
        if i>1 then expectTop(p[n].section.Slot,120+(i-1)*(80+gap),0,'late six boxes '..n) end
    end
    near(topOf(p.Ammo.section.Slot)+80,foodBottom,'late: ammo box ends where Food ends')
    expectLog('Equipment columns aligned; ammo slot follows Food bottom (prepass 4.2 ms).')
    local nw,nl=#writes,#logs
    env.advance(3000);assert(#writes==nw and #logs==nl,'nothing more after the late pass')
end

-- 10. the columns are placed in the frame the game fills the screen, which the game makes anew at each opening: its
--     creation notice puts the hooks in at once, and the screen's own calls place the columns, with no timer run.
--     Setup can come before the widgets are built (nothing measured: the left column is placed, the right waits),
--     Construct places what is left; or Construct comes first and places both.
do
    local PATH='/Game/Pal/Blueprint/UI/UserInterface/MainMenu/InventoryEquipment/WBP_InventoryEquipment.WBP_InventoryEquipment_C'
    local expected={120,216.4974975,312.994995,409.4924925,505.98999}
    local function rightPlaced(p,what)
        for i,n in ipairs({'Head','Body','Shield','Glider','Modifier'}) do expectTop(p[n].section.Slot,expected[i],0,what..' '..n) end
    end
    for _,order in ipairs({{'Setup','Construct'},{'Construct','Setup'}}) do
        local win,p=build{}
        local env=load()
        env.windows[1]=win
        win.built=false
        env.announce(win)
        assert(env.hooks[PATH..':Construct'] and env.hooks[PATH..':Setup'],'hooks not put in at the creation notice')
        local t=now
        local function call(name)
            if name=='Construct' then win.built=true end
            env.hooks[PATH..':'..name]({get=function() return win end})
        end
        call(order[1])
        expectTop(p.Accessory_01.section.Slot,393.98999,0,order[1]..' first: Accessory')
        expectTop(p.Food_00.section.Slot,611.98999,0,order[1]..' first: Food')
        if order[1]=='Setup' then
            near(topOf(p.Body.section.Slot),230,'Setup before the widgets: the right column is not placed unmeasured')
            expectLog(LEFT);logs={}
        else
            rightPlaced(p,'Construct first');expectLog(FULL);logs={}
        end
        call(order[2])
        rightPlaced(p,order[1]..' then '..order[2])
        if order[1]=='Setup' then expectLog(FULL) else assert(#logs==0,'second call logged') end
        assert(now==t,'a timer ran')
        local nw=#writes;env.advance(3000)
        assert(#writes==nw,'the passes after the calls wrote again')
    end
    -- Setup alone, before the widgets are built: the right column is placed on the next frame
    local win,p=build{}
    local env=load();env.windows[1]=win;win.built=false;env.announce(win)
    env.hooks[PATH..':Setup']({get=function() return win end})
    win.built=true;env.advance(0)
    rightPlaced(p,'the frame after Setup')
end

-- a function that never comes: tried 6 times at most for each path over any number of screens, and none once hooked
do
    local PATH='/Game/Pal/Blueprint/UI/UserInterface/MainMenu/InventoryEquipment/WBP_InventoryEquipment.WBP_InventoryEquipment_C'
    UNLOADED=true;local env=load()
    for i=1,10 do local win=build{};env.windows[i]=win;env.announce(win);env.advance(100) end
    assert(next(env.hooks)==nil and env.registers<=12,'bounded tries (two paths), got '..env.registers)
    UNLOADED=false
    local ok=load();local win=build{};ok.windows[1]=win;ok.announce(win);ok.advance(100)
    local tries=ok.registers;assert(ok.hooks[PATH..':Construct'] and ok.hooks[PATH..':Setup'],'hooked')
    for i=1,5 do local w=build{};ok.windows[1]=w;ok.announce(w);ok.advance(100) end
    assert(ok.registers==tries,'once hooked, no try')
end

-- 11. the compact layout (PK, 2026-12-12, after a Nexus player's screen): the food row folded two then three, both
--     columns packed from their tops with the food row's gap; the normal layout leaves the food row and spreads the right
--     column as before.
-- The food slots as the game has them: each button in a box, the boxes in one row (a HorizontalBox) whose slot is the
-- Food box's VerticalBoxSlot (the build's 'cases Food_00'). deep=true gives button < box < row.
local function foodRow(o)
    o=o or {}
    local win,p=build{spec={Food_00={deep=true,stretch=o.stretch}},ammo=o.ammo,anchor=o.anchor,bar=o.bar}
    local cell1=p.Food_00.item.parent
    local row=stubobj('food row',{window=win,desired={X=o.width or 5*72+4*11,Y=72}})
    cell1.parent=row
    row.Slot=p.Food_00.cases
    function row.IsA(_,path) return path==(o.kind or '/Script/UMG.HorizontalBox') end
    row.kids={}
    function row.GetChildrenCount(r) return #r.kids end
    function row.GetChildAt(r,i) return r.kids[i+1] end
    local cells={}
    for i=1,(o.count or 5) do
        local c=i==1 and cell1 or stubobj('food box '..i,{window=win,parent=row})
        c.name='food box '..i;c.desired={X=72,Y=72};c.RenderTransform={Translation={X=0,Y=0}}
        function c.SetRenderTranslation(x,v) vec(v);record(x,'SetRenderTranslation',v);x.RenderTransform={Translation=copy(v)} end
        row.kids[i]=c;cells[i]=c
    end
    return win,p,row,cells
end
local function moves(cells) local t={} for i,c in ipairs(cells) do local v=c.RenderTransform.Translation;t[i]=v.X..','..v.Y end return table.concat(t,' ') end
local function foodLogs() local n=0 for _,l in ipairs(logTexts()) do if l:find('^Food slots: ') then n=n+1 end end return n end
local FOLDED='0,0 0,0 -166.0,83.0 -166.0,83.0 -166.0,83.0'
local COMPACT='Equipment columns compact; 11.0 between a box and the next title, 43.5 on the right down to the last food row; tops kept (prepass 4.2 ms).'
local RIGHT={'Head','Body','Shield','Glider','Modifier'}
-- Head's top, then each box 80 high, spread down to the last food row: Food's top 100+177+11+192+11, its content 120,
-- the folded row 83 under it (694); four gaps of (694-120-5*80)/4
local SPREAD={120,243.5,367,490.5,614}
do -- compact: the food two on top, the other three drawn under them, the Food box's size kept (the game's box puts
   -- any height added above the row); each title of the left column 11 under the content above it, the right column
   -- spread down to the last food row, both tops kept when nothing is above the canvas; said once, then nothing
    for _,A in ipairs({0,0.5}) do
        local win,p,row,cells=foodRow{anchor=A}
        local env=load(nil,nil,'compact')
        run(win,env)
        assert(moves(cells)==FOLDED,'compact: '..moves(cells))
        local f=p.Food_00.section.Slot
        assert(f.size.Y==120 and not wroteTo('section Food_00','SetSize'),'the Food box keeps its size: '..f.size.Y)
        near(topOf(p.Weapon_00.section.Slot),100,'Weapon top kept')
        expectTop(p.Accessory_01.section.Slot,100+177+11,A,'Accessory under Weapon\'s content')
        expectTop(f,100+177+11+192+11,A,'Food under Accessory\'s content')
        for i,n in ipairs(RIGHT) do expectTop(p[n].section.Slot,SPREAD[i],A,'spread '..n) end
        assert(not wroteTo('section Head') and not wroteTo('section Weapon_00'),'the two tops stay')
        assert(p.Food_00.cases.Padding.Bottom==1 and p.Food_00.cases.Padding.Left==24 and p.Accessory_01.cases.Padding.Left==24,'Weapon\'s left margin, no padding added')
        local t=logTexts()
        assert(#t==2 and t[1]=='Food slots: compact, 5 boxes, 2 on top then rows of 3 (pitch 83.0, row 83.0).' and t[2]==COMPACT,'the lines: '..table.concat(t,' | '))
        writes,logs={},{}
        env.announce(win);env.advance(700)
        assert(#logs==0 and #writes==0 and f.size.Y==120,'a later pass of the same screen: nothing again')
    end
end
do -- compact with the ammo slot: six boxes spread down to the last food row, the ammo box's bottom on it
    local win,p,row,cells=foodRow{ammo=true}
    local module={afterBuild=function() end,build=function(w) return w.WBP_ItemSlotButton_Ammo end}
    run(win,load(nil,module,'compact'))
    assert(moves(cells)==FOLDED,'folded')
    local step=(694-120-6*80)/5
    for i,n in ipairs(RIGHT) do expectTop(p[n].section.Slot,120+(i-1)*(80+step),0,'six: '..n) end
    expectTop(p.Ammo.section.Slot,694-80,0,'the ammo box ends on the last food row')
end
do -- the game's with the ammo slot: the left column, its paddings and the food row stay; the right column, six boxes,
   -- spread from Head's top down to the bottom of Food (624+120); without the ammo section nothing at all
    local win,p,row,cells=foodRow{ammo=true}
    local module={afterBuild=function() end,build=function(w) return w.WBP_ItemSlotButton_Ammo end}
    local env=run(win,load(nil,module,'game'))
    assert(moves(cells)=='0,0 0,0 0,0 0,0 0,0','the food row kept')
    for _,n in ipairs({'section Weapon_00','section Accessory_01','section Food_00','cases Accessory_01','cases Food_00','section Head'}) do assert(not wroteTo(n),'kept: '..n) end
    local step=(744-120-6*80)/5
    for i,n in ipairs(RIGHT) do expectTop(p[n].section.Slot,120+(i-1)*(80+step),0,'the game\'s: '..n) end
    expectTop(p.Ammo.section.Slot,744-80,0,'the ammo box ends at the bottom of Food')
    local t=logTexts();assert(#t==1 and t[1]=="Equipment columns: the game's, the right column down to the bottom of Food for the ammo slot, 28.8 between a box and the next title (prepass 4.2 ms).",'the line: '..table.concat(t,' | '))
    writes,logs={},{};env.announce(win);env.advance(700);expectQuiet()
    local win2=foodRow{ammo=true}
    run(win2,load(nil,{afterBuild=function() end,build=function() end},'game'));expectQuiet()
end
do -- compact under the Edit bar: both tops one gap (11) under it, the left column packed from there, the right one
   -- spread down to the last food row; a later pass moves nothing; a hidden bar is not a bar
    local win,p,row,cells=foodRow{bar={}}
    local env=load(nil,nil,'compact');run(win,env)
    local roof=32+11-64
    near(topOf(p.Weapon_00.section.Slot),roof,'Weapon one gap under the bar');near(topOf(p.Head.section.Slot),roof,'Head too')
    expectTop(p.Accessory_01.section.Slot,roof+177+11,0,'Accessory under Weapon')
    local food=roof+177+11+192+11
    expectTop(p.Food_00.section.Slot,food,0,'Food under Accessory')
    local step=(food+120+83-roof-5*80)/4
    expectTop(p.Modifier.section.Slot,roof+4*(80+step),0,'the Sphere Module ends on the last food row')
    local t=logTexts()
    assert(t[2]==string.format('Equipment columns compact; 11.0 between a box and the next title, %.1f on the right down to the last food row; tops at -21.0, one gap under the bar above (prepass 4.2 ms).',step),'the line: '..tostring(t[2]))
    writes,logs={},{};env.announce(win);env.advance(700)
    assert(#writes==0 and #logs==0,'a later pass: nothing moves')
    local win2,p2=foodRow{bar={visible=false}}
    run(win2,load(nil,nil,'compact'))
    near(topOf(p2.Weapon_00.section.Slot),100,'no visible bar: Weapon kept');near(topOf(p2.Head.section.Slot),120,'Head kept')
end
do -- the normal layout does not look above the canvas
    local win,p=foodRow{bar={}}
    run(win,load(nil,nil,'normal'))
    near(topOf(p.Weapon_00.section.Slot),100,'normal: Weapon kept');near(topOf(p.Head.section.Slot),120,'normal: Head kept')
end
do -- normal: the game's food row, the columns aligned as before
    local win,p,row,cells=foodRow()
    run(win,load(nil,nil,'normal'))
    assert(moves(cells)=='0,0 0,0 0,0 0,0 0,0' and p.Food_00.section.Slot.size.Y==120 and foodLogs()==0,'normal: the food row left alone')
    expectTop(p.Accessory_01.section.Slot,393.98999,0,'Accessory');expectTop(p.Food_00.section.Slot,611.98999,0,'Food')
    expectTop(p.Modifier.section.Slot,505.98999,0,'the right column spread');expectLog(FULL)
end
do -- an unknown word is the normal layout
    local win,p,row,cells=foodRow()
    run(win,load(nil,nil,'sideways'))
    assert(moves(cells)=='0,0 0,0 0,0 0,0 0,0','not folded');expectLog(FULL)
end
do -- compact before the screen's Construct: nothing measured, nothing placed; the next frame places it all
    local PATH='/Game/Pal/Blueprint/UI/UserInterface/MainMenu/InventoryEquipment/WBP_InventoryEquipment.WBP_InventoryEquipment_C'
    local win,p,row,cells=foodRow()
    local env=load(nil,nil,'compact');env.windows[1]=win;win.built=false;env.announce(win)
    env.hooks[PATH..':Setup']({get=function() return win end})
    assert(not wroteTo('section Accessory_01') and not wroteTo('food box 3') and #logs==0,'nothing placed unmeasured, nothing said')
    win.built=true;env.advance(0)
    assert(moves(cells)==FOLDED,'folded the next frame')
    expectTop(p.Food_00.section.Slot,100+177+11+192+11,0,'Food packed the next frame')
    for i,n in ipairs(RIGHT) do expectTop(p[n].section.Slot,SPREAD[i],0,'next frame: '..n) end
    assert(logTexts()[2]==COMPACT,'said then')
end
do -- compact on a screen whose food is not the game's row: the game's gap between boxes, said once
    local win,p=build{}
    local env=load(nil,nil,'compact');run(win,env)
    expectTop(p.Accessory_01.section.Slot,100+177+16.98499,0,'Accessory one game gap under Weapon\'s content')
    local n=0 for _,l in ipairs(logTexts()) do if l=="Compact layout: no gap between food slots to measure; the game's gap kept." then n=n+1 end end
    assert(n==1,'said once: '..table.concat(logTexts(),' | '))
    logs={};env.announce(win);env.advance(700)
    for _,l in ipairs(logTexts()) do assert(not l:find('^Compact layout'),'said again') end
end
do -- not the row it was written for: nothing folds, and why is said once
    local function refused(what,line,o)
        local win,p,row,cells=foodRow(o)
        local env=load(nil,nil,'compact');run(win,env)
        assert(not moves(cells):find('[1-9]'),'left alone: '..what)
        local n=0 for _,l in ipairs(logTexts()) do if l==line then n=n+1 end end
        assert(n==1 and foodLogs()==1,what..': said once: '..table.concat(logTexts(),' | '))
        writes,logs={},{};env.announce(win);env.advance(700)
        assert(foodLogs()==0,what..': not said again')
    end
    refused('a grid',"Food slots: left in the game's row, the first food slot is not in a row of boxes.",{kind='/Script/UMG.GridPanel'})
    refused('two boxes',"Food slots: left in the game's row, the food row has 2 boxes, nothing to fold.",{count=2})
    refused('stretched',"Food slots: left in the game's row, the Food box is stretched.",{stretch=true})
end
do -- six boxes: two, three, one
    local win,p,row,cells=foodRow{count=6,width=6*72+5*11}
    run(win,load(nil,nil,'compact'))
    assert(moves(cells)=='0,0 0,0 -166.0,83.0 -166.0,83.0 -166.0,83.0 -415.0,166.0','six: '..moves(cells))
    assert(p.Food_00.section.Slot.size.Y==120,'the Food box keeps its size')
end

print=realprint
print('PASS: placed in the screen own Setup and Construct calls, the right column a frame later when not measurable; native gap/tops/content bottom on both columns for two anchors; padding copied from Weapon; X, sizes and Head untouched; second pass and late scan silent; class default object, stretched, missing, negative-gap and bad-canvas refusals; right-column refusals keep the left aligned with the shorter log line; with the ammo slot the right column is six boxes down to the bottom of Food, and the game\'s five without it; a section made late by the ammo module is spread at once; compact: the food row folded to two then three by drawing offsets, the Food box its size kept, the left column packed with the food row\'s gap, the right one spread down to the last food row (the ammo box ending on it), both tops one gap under the Edit bar (kept without a visible bar, a later pass silent; normal does not look), nothing placed before the screen is measured, the game\'s gap when there is no food row to measure, once; normal leaves the food row; a food row of another shape left alone.')
