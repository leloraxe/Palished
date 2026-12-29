-- Behavioral harness: config.lua and the feature switches.
-- settings.lua reads config.lua from the mod folder (found from its own path): false turns a feature off; a missing
-- file, a missing line, a broken file or a value other than true/false keeps it on and says so. main.lua starts only
-- the features that are on. The minimap starts round and is logged separately. collectionCount is a display:
-- "all", "compact" or "off" (true is "all", false "off"); anything else keeps "all". equipmentLayout is "normal",
-- "compact" (true and false, as 1.5.0-beta wrote it, are "normal"); main.lua always starts the layout and gives it the word.
local root=arg[1] or './'
local realprint=print
package.path=root..'Scripts/?.lua;'..package.path -- palished.lua, which main.lua and settings.lua share
local SRC=assert(io.open(root..'Scripts/settings.lua')):read('a')
local CONFIG=assert(io.open(root..'Scripts/config_file.lua')):read('a')
local NAMES={'repairKeys','durabilityBar','unarmedTile','equipmentLayout','ammoSlot','craftRing','craftTime','compassSupplyDrops',
    'compassBosses','collectionCount','settingsTab'}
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
    assert(allOn(s) and logged('[Palished] Config: all other features on; effigies all')==1,'shipped: all on')
    assert(s.minimap=='round' and logged('[Palished] Config: all other features on; effigies all; minimap round')==1,'the minimap round as shipped, said apart from the features')
end

-- 2. no file: all on, one line
do config(nil);local s=read();assert(allOn(s) and logged('config.lua not found')==1,'missing file') end

-- 3. one feature off; a missing line stays on; a wrong value stays on and is named; an unknown name is named
do
    config('return { compassBosses = false, craftTime = "no", craftRing = false, shiny = true }')
    local s=read()
    assert(s.compassBosses==false and s.craftRing==false,'false turns off')
    assert(s.craftTime==true and s.repairKeys==true,'wrong value and missing line stay on')
    assert(logged('Config: craftTime must be true or false; kept on')==1 and logged('unknown setting shiny')==1)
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
    assert(s.equipmentLayout=='compact' and logged('Config: all other features on; effigies all; equipment compact')==1,'compact, said')
    config('return { equipmentLayout = "normal" }');s=read()
    assert(s.equipmentLayout=='normal' and logged('Config: all other features on; effigies all')==1 and logged('equipment')==0,'normal is not said')
    config('return { equipmentLayout = false }');s=read()
    assert(s.equipmentLayout=='normal' and logged('Config: all other features on; effigies all')==1,'false, as 1.5.0-beta wrote it: normal, not off')
    config('return { equipmentLayout = "wide" }');s=read()
    assert(s.equipmentLayout=='normal' and logged('equipmentLayout must be "normal" or "compact"; kept "normal"')==1,'a wrong word')
end

do
    config('return {repairKeys=false}')
    local s=read();assert(s.responsiveness=='snappier' and not s.repairKeys,'legacy configs get the requested default')
    for _,choice in ipairs({'disabled','snappier','instant'}) do
        config('return {responsiveness="'..choice..'"}')
        assert(read().responsiveness==choice)
    end
    config('return {responsiveness="bogus"}')
    assert(read().responsiveness=='snappier' and logged('kept "snappier"')==1)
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
    s.equipmentLayout=off.layout or 'normal'
    s.minimap=off.mapShape or 'round'
    s.towerBosses=off.towers or 'leader'
    package.loaded.settings=nil;package.preload.settings=function() return s end
    package.preload.UEHelpers=function() return {} end
    for _,m in ipairs({'durability','equipment_layout','craft_ring','craft_time','supply_markers','boss_markers','tower_markers','bed_count','hold_repair','collection_count','settings_tab','hardwood'}) do
        package.loaded[m]=nil
        package.preload[m]=function() started[m]=true;return function(...) given[m]={...} end end
    end
    package.loaded.minimap=nil
    package.preload.minimap=function()
        return function(_,settings)
            started.minimap=(started.minimap or 0)+1
            given.shape=settings.minimap
            return {apply=function() given.shape=settings.minimap end}
        end
    end
    -- the ammo slot module gets the link and answers with the module the layout is given
    package.loaded.palatable_link=nil;package.preload.palatable_link=function() started.palatable_link=true;return {start=function() return 'link' end} end
    package.loaded.ammo_slot=nil
    package.preload.ammo_slot=function() started.ammo_slot=true;return function(...) given.ammo_slot={...};return 'ammo module' end end
    ExecuteInGameThreadWithDelay=function() end;LoopInGameThreadWithDelay=function() end
    NotifyOnNewObject=function() notices=notices+1 end
    RegisterLoadMapPreHook=function(fn) assert(type(fn)=='function') end
    RegisterKeyBind=function() keys=keys+1 end
    Key={R=82};ModifierKey={CONTROL=17}
    assert(load(MAIN,'@main.lua'))()
    return started,keys,notices
end
do
    local started,keys,notices=boot({})
    assert(keys==2 and notices==1,'repair keys on')
    for _,m in ipairs({'durability','equipment_layout','craft_ring','craft_time','supply_markers','boss_markers','collection_count','settings_tab','ammo_slot','palatable_link'}) do
        assert(started[m],m..' started')
    end
    assert(given.ammo_slot[2]=='link' and given.equipment_layout[3]==given.ammo_slot[3],'ammo gets the link and shares a lifecycle with layout')
    assert(not started.hardwood,'the hardwood help: hidden since 1.5.1, never started')
    assert(not started.hold_repair,'hold repair: retired since Palworld 1.1, never started')
    assert(not started.bed_count,'the bed count: moved to Growing Grounds 0.2.9-beta, never started')
    assert(started.tower_markers and given.tower_markers[2]=='leader','tower portraits on by default')
    local settings,apply=given.settings_tab[2],given.settings_tab[4]
    assert(started.minimap==1 and given.shape=='round','fresh installs start the minimap')
    for _,shape in ipairs({'round','square','off'}) do
        settings.minimap=shape;apply()
        assert(started.minimap==1 and given.shape==shape,'the tab updates the same minimap: '..shape)
    end
    started=boot({mapShape='square'})
    assert(started.minimap==1 and given.shape=='square','a saved map starts with the game')
    local off={};for _,n in ipairs(NAMES) do off[n]=true end
    off.towers='off';off.mapShape='off'
    started,keys,notices=boot(off)
    local only={};for m in pairs(started) do only[#only+1]=m end
    assert(keys==0 and notices==0 and #only==1 and started.equipment_layout,'everything off: no key, no notice, no module but the layout (Normal or Compact, never off)')
    started=boot({durabilityBar=true});assert(started.durability,'the HUD timer still runs for the Unarmed tile alone')
    started=boot({durabilityBar=true,unarmedTile=true});assert(not started.durability,'no HUD timer when both are off')
    -- the ammo slot is its own switch: off, nothing of it starts and the layout gets no ammo module
    started=boot({ammoSlot=true});assert(not started.ammo_slot and not started.palatable_link and started.equipment_layout and given.equipment_layout[2]=='normal','ammo slot off: the layout alone, no link (the hardwood help that used it too is hidden)')
    started=boot({});assert(started.equipment_layout,'the layout always runs: Normal or Compact')
    -- the layout's module gets the word: normal or compact
    boot({});assert(given.equipment_layout[2]=='normal','normal by default')
    started=boot({layout='compact'});assert(started.equipment_layout and given.equipment_layout[2]=='compact','compact given')
    started=boot({compassBosses=true});assert(not started.boss_markers and started.craft_time,'one module off, the rest on')
    started=boot({collectionCount=true});assert(not started.collection_count and started.craft_time,'effigies off: their module not started')
    -- Palished's section of the Mod Settings tab turns the effigies on: their module starts then, once; off again starts nothing
    local turnOn=given.settings_tab[3];assert(type(turnOn)=='function','the tab gets the way to start the effigies')
    turnOn('off');assert(not started.collection_count,'off: still nothing')
    turnOn('compact');assert(started.collection_count and given.collection_count[2].collectionCount=='off','started with the shared settings')
    started.collection_count=nil;turnOn('all');assert(not started.collection_count,'started once')
end

os.execute('rm -rf "'..dir..'"')
print=realprint
print('PASS: feature defaults and overrides, tower portraits, minimap startup and live changes, collection display and equipment layouts.')
