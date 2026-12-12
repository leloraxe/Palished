-- Behavioral harness: config.lua and the feature switches.
-- settings.lua reads config.lua from the mod folder (found from its own path): false turns a feature off; a missing
-- file, a missing line, a broken file or a value other than true/false keeps it on and says so. main.lua starts only
-- the features that are on. The shipped config.lua names every feature, all on. collectionCount is a display:
-- "all", "compact" or "off" (true is "all", false "off"); anything else keeps "all". equipmentLayout is "normal",
-- "compact" or "game" (true is "normal", false "game"); main.lua starts the layout for normal and compact, and gives it the word.
local root=arg[1] or './'
local realprint=print
package.path=root..'Scripts/?.lua;'..package.path -- palished.lua, which main.lua and settings.lua share
local SRC=assert(io.open(root..'Scripts/settings.lua')):read('a')
local CONFIG=assert(io.open(root..'Scripts/config_file.lua')):read('a')
local NAMES={'repairKeys','holdRepair','durabilityBar','unarmedTile','equipmentLayout','ammoSlot','hardwoodForWood','craftRing','craftTime','compassSupplyDrops',
    'compassBosses','bedCount','collectionCount','settingsTab'}
local logs
local given
local function capture() logs={};print=function(s) logs[#logs+1]=tostring(s):gsub('\n$','') end end
local function logged(text) local n=0 for _,l in ipairs(logs) do if l:find(text,1,true) then n=n+1 end end return n end
local dir=os.tmpname();os.remove(dir);assert(os.execute('mkdir -p "'..dir..'/Scripts"'))
local function config(text)
    os.remove(dir..'/config.lua')
    if text then local f=assert(io.open(dir..'/config.lua','w'));f:write(text);f:close() end
end
-- config_file.lua from the same folder, as the game's require finds it beside settings.lua
local function read()
    capture()
    package.loaded.config_file=nil
    package.preload.config_file=function() return assert(load(CONFIG,'@'..dir..'/Scripts/config_file.lua'))() end
    return assert(load(SRC,'@'..dir..'/Scripts/settings.lua'))()
end
local function allOn(s)
    for _,n in ipairs(NAMES) do if s[n]~=(n=='collectionCount' and 'all' or n=='equipmentLayout' and 'normal' or true) then return false end end
    return true
end

-- 1. the shipped config.lua: every feature named, every one on
do
    local shipped=assert(io.open(root..'config.lua')):read('a')
    for _,n in ipairs(NAMES) do
        assert(shipped:find('\n    '..n..(n=='collectionCount' and ' = "all",' or n=='equipmentLayout' and ' = "normal",' or ' = true,'),1,true),'shipped config names '..n)
    end
    config(shipped);local s=read()
    assert(allOn(s) and logged('[Palished] Config: every feature on; effigies all')==1,'shipped: all on')
end

-- 2. no file: all on, one line
do config(nil);local s=read();assert(allOn(s) and logged('config.lua not found')==1,'missing file') end

-- 3. one feature off; a missing line stays on; a wrong value stays on and is named; an unknown name is named
do
    config('return { compassBosses = false, bedCount = "no", craftRing = false, shiny = true }')
    local s=read()
    assert(s.compassBosses==false and s.craftRing==false,'false turns off')
    assert(s.bedCount==true and s.repairKeys==true,'wrong value and missing line stay on')
    assert(logged('Config: bedCount must be true or false; kept on')==1 and logged('unknown setting shiny')==1)
    assert(logged('Config: off: craftRing, compassBosses')==1,'the off list, in feature order')
end

-- 3b. the effigy display: true is all, false off, the three words as they are, anything else all
do
    for value,want in pairs({['true']='all',['false']='off',['"all"']='all',['"compact"']='compact',['"off"']='off'}) do
        config('return { collectionCount = '..value..' }');local s=read()
        assert(s.collectionCount==want,'collectionCount = '..value..' gives '..want)
    end
    config('return { collectionCount = "off" }');read();assert(logged('Config: off: collectionCount; effigies off')==1,'off is in the off list')
    config('return { collectionCount = "most" }');local s=read()
    assert(s.collectionCount=='all' and logged('collectionCount must be "all", "compact" or "off"; kept "all"')==1,'a wrong word')
end

-- 3c. the equipment layout: normal unless a word says otherwise; compact is in the Config line, the game's is off
do
    config('return { equipmentLayout = "compact" }');local s=read()
    assert(s.equipmentLayout=='compact' and logged('Config: every feature on; effigies all; equipment compact')==1,'compact, said')
    config('return { equipmentLayout = "normal" }');s=read()
    assert(s.equipmentLayout=='normal' and logged('Config: every feature on; effigies all')==1 and logged('equipment')==0,'normal is not said')
    config('return { equipmentLayout = "game" }');s=read()
    assert(s.equipmentLayout=='game' and logged('Config: off: equipmentLayout; effigies all')==1,'the game\'s is in the off list')
    config('return { equipmentLayout = false }');s=read()
    assert(s.equipmentLayout=='game' and logged('Config: off: equipmentLayout')==1,'false, as 1.5.0-beta wrote it: the game\'s')
    config('return { equipmentLayout = "wide" }');s=read()
    assert(s.equipmentLayout=='normal' and logged('equipmentLayout must be "normal", "compact" or "game"; kept "normal"')==1,'a wrong word')
end

-- 4. a broken file or a file that is not a table: all on, one line
do
    config('return {');local s=read();assert(allOn(s) and logged('could not be read')==1,'syntax error')
    config('return 5');s=read();assert(allOn(s) and logged('could not be read (not a table)')==1,'not a table')
end

-- 5. main.lua starts only what is on
local MAIN=assert(io.open(root..'Scripts/main.lua')):read('a')
local function boot(off)
    capture()
    local started,keys,notices={},0,0;given={}
    local s={};for _,n in ipairs(NAMES) do s[n]=not off[n] end
    s.collectionCount=off.collectionCount and 'off' or 'all'
    s.equipmentLayout=off.equipmentLayout and 'game' or off.layout or 'normal'
    package.loaded.settings=nil;package.preload.settings=function() return s end
    package.preload.UEHelpers=function() return {} end
    for _,m in ipairs({'durability','equipment_layout','craft_ring','craft_time','supply_markers','boss_markers','bed_count','hold_repair','collection_count','settings_tab','hardwood'}) do
        package.loaded[m]=nil
        package.preload[m]=function() started[m]=true;return function(...) given[m]={...} end end
    end
    -- the ammo slot module gets the link and answers with the module the layout is given
    package.loaded.palatable_link=nil;package.preload.palatable_link=function() started.palatable_link=true;return {start=function() return 'link' end} end
    package.loaded.ammo_slot=nil
    package.preload.ammo_slot=function() started.ammo_slot=true;return function(...) given.ammo_slot={...};return 'ammo module' end end
    ExecuteInGameThreadWithDelay=function() end;LoopInGameThreadWithDelay=function() end
    NotifyOnNewObject=function() notices=notices+1 end
    RegisterKeyBind=function() keys=keys+1 end
    Key={R=82};ModifierKey={CONTROL=17}
    assert(load(MAIN,'@main.lua'))()
    return started,keys,notices
end
do
    local started,keys,notices=boot({})
    assert(keys==2 and notices==1,'repair keys on')
    for _,m in ipairs({'durability','equipment_layout','craft_ring','craft_time','supply_markers','boss_markers','bed_count','hold_repair','collection_count','settings_tab','hardwood','ammo_slot','palatable_link'}) do
        assert(started[m],m..' started')
    end
    assert(given.ammo_slot[2]=='link' and given.equipment_layout[2]=='ammo module','the ammo slot gets the link, the layout gets the ammo slot')
    assert(given.hardwood[2]=='link','hardwood gets the link')
    local off={};for _,n in ipairs(NAMES) do off[n]=true end
    started,keys,notices=boot(off)
    assert(keys==0 and notices==0 and next(started)==nil,'everything off: no key, no notice, no module')
    started=boot({durabilityBar=true});assert(started.durability,'the HUD timer still runs for the Unarmed tile alone')
    started=boot({durabilityBar=true,unarmedTile=true});assert(not started.durability,'no HUD timer when both are off')
    -- the ammo slot is its own switch: off, nothing of it starts and the layout gets no ammo module
    started=boot({ammoSlot=true});assert(not started.ammo_slot and started.palatable_link and started.equipment_layout and given.equipment_layout[2]==nil,'ammo slot off: the layout alone, the link kept for the hardwood help')
    started=boot({ammoSlot=true,hardwoodForWood=true});assert(not started.palatable_link,'both Palatable features off: no link')
    -- the hardwood help is its own switch too, and it gets the link
    started=boot({hardwoodForWood=true});assert(not started.hardwood and started.ammo_slot,'hardwood off: only it is left out')
    started=boot({equipmentLayout=true});assert(started.ammo_slot and started.equipment_layout and given.equipment_layout[3]=='game' and given.equipment_layout[2]=='ammo module','the game\'s layout: the ammo slot runs, the layout too, only to make room for it')
    started=boot({equipmentLayout=true,ammoSlot=true});assert(not started.ammo_slot and not started.equipment_layout,'the game\'s layout and no ammo slot: no layout at all')
    -- the layout's module gets the word: normal or compact
    boot({});assert(given.equipment_layout[3]=='normal','normal by default')
    started=boot({layout='compact'});assert(started.equipment_layout and given.equipment_layout[3]=='compact','compact given')
    started=boot({compassBosses=true});assert(not started.boss_markers and started.bed_count,'one module off, the rest on')
    started=boot({holdRepair=true});assert(not started.hold_repair and started.bed_count and started.durability,'hold repair is its own switch')
    assert(given.hold_repair==nil,'not given a thing when off')
    started=boot({collectionCount=true});assert(not started.collection_count and started.bed_count,'effigies off: their module not started')
    -- Palished's section of the Mod Settings tab turns the effigies on: their module starts then, once; off again starts nothing
    local turnOn=given.settings_tab[3];assert(type(turnOn)=='function','the tab gets the way to start the effigies')
    turnOn('off');assert(not started.collection_count,'off: still nothing')
    turnOn('compact');assert(started.collection_count and given.collection_count[2].collectionCount=='off','started with the shared settings')
    started.collection_count=nil;turnOn('all');assert(not started.collection_count,'started once')
end

os.execute('rm -rf "'..dir..'"')
print=realprint
print('PASS: shipped config names all thirteen settings, all on; false turns off; the effigy display all/compact/off; the equipment layout normal/compact/game, its word given to the layout; missing file or line, broken file and wrong'
    ..' values keep features on and are logged; main.lua starts only what is on (HUD timer kept for the Unarmed tile).')
