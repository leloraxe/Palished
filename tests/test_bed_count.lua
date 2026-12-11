-- Behavioral harness: the base bed count, driven through the real bed_count.lua on a fake engine.
-- After the game's "Set Pal Slots", the panel reads "beds/Pals that sleep": a Pal whose IsNocturnal() is true
-- (Insomnia) or whose species carries the Nocturnal flag (Dark Pals, the game's GetNocturnal) is left out. When the beds are enough for the Pals that sleep, the red goes and the warning line is hidden. A base without
-- such a Pal is never written. The hook waits for the panel's class; each kind of Pal is logged once.
local root=arg[1] or './'
package.path=root..'Scripts/?.lua;'..package.path -- palished.lua, which the module shares
local realprint=print
local SRC=assert(io.open(root..'Scripts/bed_count.lua')):read('a')
local PATH='/Game/Pal/Blueprint/UI/UserInterface/IngameMenu/Task/WBP_IngameMenu_Task_Simple.WBP_IngameMenu_Task_Simple_C'
local HOOK=PATH..':Set Pal Slots'
local LOADED='[Palished] Loaded: base bed count leaves out the Pals that never sleep (Insomnia, Dark Pals)'
local UTILITY='/Script/Pal.Default__PalUtility'

local E
local function obj(t) t=t or {};t.alive=true;function t:IsValid() return self.alive end return t end
local function param(v) return {get=function() return v end} end
-- a Pal: its Insomnia answer; its species' night flag lives in the fake database (E.dark)
local function pal(id,insomnia)
    local p=obj({})
    function p:IsNocturnal() return insomnia end
    function p:GetCharacterID() return {ToString=function() return id end} end
    local h=obj({});function h:TryGetIndividualParameter() return p end
    local s=obj({});function s:IsEmpty() return false end;function s:GetHandle() return h end
    return s
end
local function empty() local s=obj({});function s:IsEmpty() return true end return s end
local function slots(list)
    return {ForEach=function(self,fn) for i,s in ipairs(list) do fn(i,param(s)) end end}
end
-- the panel as the game has just left it: "Pals/22" on top, "beds/Pals" in red with the warning when Pals > beds.
-- Its method is the game's "Set Camp Pal and Bed Num" (dump of WBP_IngameMenu_Task_Simple): three integers
-- (nowPalNum, maxPalNum, BedNum); Text_PalNum = now/max, Text_BedNum = beds/now, red and warning when now > beds.
local function panel(beds,pals)
    local p=obj({})
    p.Text_PalNum={text=pals..'/22'}
    function p.Text_PalNum:GetText() return self.text end
    function p.Text_PalNum:SetText(t) E.writes=E.writes+1;self.text=t end
    p.Text_BedNum={text=beds..'/'..pals,material=pals>beds and 'red' or E.white}
    function p.Text_BedNum:SetText(t) E.writes=E.writes+1;self.text=t end
    function p.Text_BedNum:SetFontMaterial(m) E.writes=E.writes+1;self.material=m end
    p.Text_BedInsufficient={visibility=pals>beds and 4 or 1}
    function p.Text_BedInsufficient:SetVisibility(v) E.writes=E.writes+1;self.visibility=v end
    p['Set Camp Pal and Bed Num']=function(self,now,max,bedNum)
        assert(self==p,'called on the panel')
        for _,v in ipairs({now,max,bedNum}) do assert(math.type(v)=='integer','three integers') end
        E.calls[#E.calls+1]={now,max,bedNum}
        if E.breaks then error('no such function') end
        self.Text_PalNum:SetText(now..'/'..max)
        self.Text_BedNum:SetText(bedNum..'/'..now)
        self.Text_BedNum:SetFontMaterial(now>bedNum and 'red' or E.white)
        self.Text_BedInsufficient:SetVisibility(now>bedNum and 4 or 1)
    end
    return p
end

local function load(opts)
    opts=opts or {}
    E={jobs={},logs={},writes=0,white=obj({name='white'}),loaded=opts.loaded~=false,dark={},asked=0,registers=0,calls={}}
    FName=function(s) return {ToString=function() return s end} end
    E.used={}
    function E.database(tag) -- the character database of one world; E.used counts what each was asked
        local database=obj({})
        function database:GetNocturnal(name) E.asked=E.asked+1;E.used[tag]=(E.used[tag] or 0)+1;return E.dark[name:ToString()]==true end
        E.current=database
    end
    E.database('first')
    local utility=obj({})
    function utility:GetDatabaseCharacterParameter(context) assert(context.alive);return E.current end
    print=function(s) E.logs[#E.logs+1]=tostring(s):gsub('\n$','') end
    -- nothing of /Game is looked up or loaded by the script, in a hook or out of it (17-27 ms each, JEU.md)
    StaticFindObject=function(path)
        assert(path==UTILITY,'unexpected find '..path)
        return utility
    end
    LoadAsset=function(path) error('unexpected load '..path) end
    RegisterLoadMapPreHook=function(fn) assert(not E.mapHook,'one map hook');E.mapHook=fn end
    NotifyOnNewObject=function(path,fn) assert(path==PATH);E.notify=fn end
    RegisterHook=function(path,fn)
        E.registers=E.registers+1
        -- the loader refuses a function whose package is not loaded (no UFunction with the specified name)
        if not E.loaded then error('no UFunction '..path) end
        assert(path==HOOK and not E.hook,'one hook');E.hook=fn
    end
    local later=function(ms,fn) E.jobs[#E.jobs+1]=fn end
    assert(_G.load(SRC,'@bed_count.lua'))()(later)
    return E
end
local function run() local j=E.jobs;E.jobs={};for _,fn in ipairs(j) do fn() end end
local function call(p,list,beds) E.hook(param(p),param(slots(list)),param(22),param(beds)) end
local function logged(text) local n=0 for _,l in ipairs(E.logs) do if l:find(text,1,true) then n=n+1 end end return n end

-- 1. PK's base: 19 Pals, 14 beds, 5 never sleep: "14/14", white, no warning
do
    load();assert(logged(LOADED)==1,'load line');run();assert(E.hook,'hooked one second after load')
    local list={empty()}
    E.dark.NightLady=true
    for i=1,14 do list[#list+1]=pal('Sheep'..(i%3),false) end
    for i=1,3 do list[#list+1]=pal('Bee'..(i%2),true) end
    for i=1,2 do list[#list+1]=pal('NightLady',false) end
    local p=panel(14,19);call(p,list,14)
    assert(p.Text_BedNum.text=='14/14','beds over the Pals that sleep')
    assert(p.Text_BedNum.material==E.white and p.Text_BedInsufficient.visibility==1,'no red, no warning')
    assert(#E.calls==1 and E.calls[1][1]==14 and E.calls[1][2]==22 and E.calls[1][3]==14,'the game\'s function: sleepers, max, beds')
    assert(p.Text_PalNum.text=='19/22','the Pals count of the top line put back')
    assert(logged('Beds: 14/14 (5 of 19 Pals never sleep)')==1,'result line')
    assert(logged('Beds: Bee1 never sleeps (Insomnia true, night species false)')==1,'each kind once')
    assert(logged('Beds: NightLady never sleeps (Insomnia false, night species true)')==1,'a Dark Pal left out')
    assert(logged('Beds: Sheep1 sleeps (Insomnia false, night species false)')==1)
    assert(E.asked==6,'the species flag asked once per kind (six kinds)')
    local lines=#E.logs;call(p,list,14);assert(#E.logs==lines,'nothing logged again for the same count')
end

-- 2. still short of beds for the Pals that sleep: the number changes, the red and the warning stay
do
    load();run()
    local list={pal('A',false),pal('B',false),pal('C',false),pal('D',true)}
    local p=panel(2,4);call(p,list,2)
    assert(p.Text_BedNum.text=='2/3' and p.Text_BedNum.material=='red' and p.Text_BedInsufficient.visibility==4,'still warned')
    assert(p.Text_PalNum.text=='4/22','top line as the game wrote it')
end

-- 3. no Pal that never sleeps: not one write
do
    load();run()
    local p=panel(1,3);call(p,{pal('A',false),pal('B',false),pal('C',false)},1)
    assert(E.writes==0 and #E.calls==0 and p.Text_BedNum.text=='1/3','the game\'s panel left as it is')
end

-- 4. the panel's class not loaded yet: hooked when it appears; an error is logged once and never thrown
do
    load({loaded=false});run();assert(not E.hook,'no hook before the class')
    -- hooked at the panel's creation notice, before its first "Set Pal Slots" (PK, 2026-12-10: "load up" against the
    -- vanilla's instant): the first panel of a session is drawn in the game's frame too
    assert(E.registers==1,'one try at the one-second pass')
    E.loaded=true;E.notify();assert(E.hook,'hook put in at the creation notice')
    local tries=E.registers
    E.notify();E.notify();assert(E.registers==tries,'no try once hooked')
    local bad=obj({});call(bad,{pal('A',true)},0);call(bad,{pal('A',true)},0)
    assert(logged('ERROR bed count: ')==1,'one error line')
end

-- 5. a map load: the character database of the world being left is forgotten, though it still answers IsValid true
-- (JEU.md); the next world's is asked for again
do
    load();run();assert(E.mapHook,'the map-load reset is registered')
    E.dark.Night1=true;E.dark.Night2=true
    local p=panel(2,3);call(p,{pal('A',false),pal('B',false),pal('Night1',false)},2)
    assert(p.Text_BedNum.material==E.white and E.used.first==3,'the first world\'s database is used')
    E.mapHook()
    E.database('second')
    p=panel(2,3);call(p,{pal('A',false),pal('B',false),pal('Night2',false)},2)
    assert(E.used.second==1 and E.used.first==3,'the old world\'s database was asked after the map load')
end

-- 6. the game's function fails (renamed by an update): one error line, the game's own texts stay as they were
do
    load();run();E.breaks=true
    local p=panel(2,3);call(p,{pal('A',false),pal('B',false),pal('C',true)},2);call(p,{pal('A',false),pal('B',false),pal('C',true)},2)
    assert(logged('ERROR bed count: ')==1,'one error line')
    assert(p.Text_BedNum.text=='2/3' and p.Text_PalNum.text=='3/22' and p.Text_BedNum.material=='red','the game\'s own texts')
end

-- 7. too few beds, enough beds: the shown texts, colour and warning are the game's rule (what the copied branch gave)
do
    load();run()
    local p=panel(3,5);call(p,{pal('A',false),pal('B',false),pal('C',false),pal('D',true),pal('E',true)},3)
    assert(p.Text_BedNum.text=='3/3' and p.Text_BedNum.material==E.white and p.Text_BedInsufficient.visibility==1,'enough')
    p=panel(1,5);call(p,{pal('A',false),pal('B',false),pal('C',false),pal('D',true),pal('E',true)},1)
    assert(p.Text_BedNum.text=='1/3' and p.Text_BedNum.material=='red' and p.Text_BedInsufficient.visibility==4,'too few')
end

print=realprint
print('PASS: beds over the Pals that sleep (Insomnia and Dark species left out); red and warning only while still short;'
    ..' untouched without such a Pal; each kind logged and its species asked once; hook waits for the class; one error line; database forgotten at a map load; the game\'s own function writes the texts, colour and warning, with no /Game lookup or load; its failure is one log line.')

-- 4b. a path that never comes: tried a few times only (each failed try leaves the loader a reference and a thread)
do
    load({loaded=false});run()
    for _=1,20 do E.notify();run() end
    assert(not E.hook and E.registers<=6,'bounded tries, got '..E.registers)
end
realprint('PASS: a hook path that never comes is tried 6 times at most')
