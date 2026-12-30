-- Behavioral harness: config_file.lua, which the Palished tab of the Mod Settings menu uses to read and write config.lua.
-- Reading gives every feature its value (defaults for a missing file, line or wrong value; true/false for the effigy
-- display mean all/off, for the equipment layout normal/game; a test build's foodLayout line read quietly). Writing changes only the values, keeps each comment in its column and the lines it does not
-- know, adds a missing line before the closing brace, writes a whole file when there is none, and the result reads
-- back as written with the shipped config.lua. A hand-edited line without its comma is changed in place, and the file still reads.
local root=arg[1] or './'
package.path=root..'Scripts/?.lua;'..package.path -- palished.lua, which config_file.lua shares
local SRC=assert(io.open(root..'Scripts/config_file.lua')):read('a')
local dir=os.tmpname();os.remove(dir);assert(os.execute('mkdir -p "'..dir..'/Scripts"'))
local function module() return assert(load(SRC,'@'..dir..'/Scripts/config_file.lua'))() end
local function put(text) os.remove(dir..'/config.lua');if text then local f=assert(io.open(dir..'/config.lua','w'));f:write(text);f:close() end end
local function get() local f=io.open(dir..'/config.lua');if not f then return nil end local t=f:read('a');f:close();return t end
local shipped=assert(io.open(root..'config.lua')):read('a')

do
    local schema=require('settings_schema')
    local values={minimap='round',minimapZoomIn='default',compassLimit='1',minimapShowLamball=true}
    local draft={}
    for k,v in pairs(values) do draft[k]=v end
    assert(not schema.applyLive(values,draft))
    draft.minimapZoomIn='PAGE_UP'
    local updates=schema.applyLive(values,draft)
    assert(updates.keys and not updates.hud and not updates.overlay)
    draft.compassLimit='5'
    updates=schema.applyLive(values,draft)
    assert(updates.overlay and not updates.hud and not updates.keys)
    draft.minimapShowLamball=false
    updates=schema.applyLive(values,draft)
    assert(updates.hud and updates.overlay and values.minimapShowLamball==false)
end

-- 1. the shipped file: every value as shipped, and its path found from the script's place
do
    put(shipped);local C=module()
    assert(C.path()==dir..'/config.lua','config.lua beside the Scripts folder')
    local v=C.read()
    for _,n in ipairs(C.NAMES) do assert(v[n]==C.default(n),n..' as shipped') end
    assert(v.collectionCount=='all' and v.equipmentLayout=='normal' and v.craftTime==true,'the defaults: all, the normal layout, on')
    assert(v.foodLayout==nil,'no food setting of its own any more')
end

do
    local C=module()
    for _,mode in ipairs({"off", "shown", "secret", "missing"}) do
        put('return {\n    minimapEffigies = "'..mode..'",\n}\n')
        local values=C.read()
        assert(values.minimapEffigies==(mode=="missing" and "shown" or mode))
        assert(values.minimapHidePicked==(mode=="missing"))
        assert(values.worldMapEffigies=="off" and values.compassNotes=="off")
        values.minimapZoomIn="PAGE_UP"
        assert(C.save(values))
        local saved=C.read()
        assert(saved.minimapHidePicked==values.minimapHidePicked and saved.minimapZoomIn=="PAGE_UP")
    end
end

-- 2. no file, a broken file, wrong values: defaults; true/false for the effigy display
do
    local C=module()
    put(nil);assert(C.read().craftTime==true and C.read().holdRepair==nil and C.read().collectionCount=='all','no file: defaults')
    put('return {');assert(C.read().compassBosses==true,'broken file: defaults')
    put('return { compassBosses = "no", craftRing = false, collectionCount = false }')
    local v=C.read();assert(v.compassBosses==true and v.craftRing==false and v.collectionCount=='off','wrong word on, false off')
    put('return { collectionCount = "compact" }');assert(C.read().collectionCount=='compact','a display word')
    put('return { collectionCount = "most" }');assert(C.read().collectionCount=='all','a wrong word: all')
    -- the equipment layout: a word; the switch it was in 1.5.0-beta reads as Normal, ON or OFF (the game's places are
    -- no choice any more)
    local said={}
    local function read() said={};return C.read(function(r) said[#said+1]=r end) end
    put('return { equipmentLayout = "compact" }');assert(read().equipmentLayout=='compact' and #said==0,'the compact word')
    put('return { equipmentLayout = true }');assert(read().equipmentLayout=='normal' and #said==0,'true: normal, as 1.5.0-beta\'s ON')
    put('return { equipmentLayout = false }');assert(read().equipmentLayout=='normal' and #said==0,'false: normal too, nothing said')
    put('return { equipmentLayout = "tight" }');assert(read().equipmentLayout=='normal','a wrong word: normal')
    assert(said[1]=='equipmentLayout must be "normal" or "compact"; kept "normal"','said: '..tostring(said[1]))
    put('return { equipmentLayout = "game" }');assert(read().equipmentLayout=='normal' and said[1]=='equipmentLayout must be "normal" or "compact"; kept "normal"','the dropped word: normal, said')
    -- the test build's food line (never released): quiet, and "compact" with the layout on is the compact layout
    put('return { equipmentLayout = true, foodLayout = "compact" }');assert(read().equipmentLayout=='compact' and #said==0,'old compact food: compact')
    put('return { foodLayout = "compact" }');assert(read().equipmentLayout=='compact','old compact food, no layout line: compact')
    put('return { equipmentLayout = false, foodLayout = "compact" }');assert(read().equipmentLayout=='normal','1.5.0-beta\'s OFF: normal')
    put('return { equipmentLayout = "normal", foodLayout = "compact" }');assert(read().equipmentLayout=='normal','a word written since wins')
    put('return { foodLayout = "game" }');assert(read().equipmentLayout=='normal' and #said==0,'old game food: normal, nothing said')
    put('return { minimapBattle = true }');assert(C.read().minimapBattle==true,'explicit combat light on survives an upgrade')
    put('return { minimapBattle = "true" }');assert(C.read().minimapBattle==false,'invalid combat light stays off')
    put(nil);assert(C.read().minimapBattle==false and C.read().minimap=='round' and C.read().minimapZoom=='medium' and C.read().minimapPlace=='topleft','fresh minimap defaults')
    put('return { repairKeys = false }');assert(C.read().minimap=='round','upgrade without a shape')
    put('return { minimap = "off" }');assert(C.read().minimap=='off','explicit off survives an upgrade')
    put('return { minimap = "round", minimapTurn = "turn", minimapOpacity = "60", minimapInfo = "off" }')
    local mm=read();assert(mm.minimap=='round' and mm.minimapTurn=='turn' and mm.minimapOpacity=='60' and mm.minimapInfo=='off' and #said==0,'the minimap\'s words')
    for _,p in ipairs({'topleft','left','right','topright','bottomleft','bottomright'}) do
        put('return { minimapPlace = "'..p..'" }');mm=read();assert(mm.minimapPlace==p and #said==0,'minimapPlace '..p..' is a word: kept, nothing said')
    end
    put('return { minimapPlace = "middle" }');mm=read();assert(mm.minimapPlace=='topleft' and #said==1,'an unknown place: topleft again, said')
    assert(table.concat(C.CHOICES.minimapPlace,',')=='topleft,topright,bottomleft,bottomright,left,right','the six places, in this order')
    -- the quest and base panels (19 Dec 2026): "game" as shipped (nothing touched), "below" a word, a wrong one "game" again, said
    put(nil);assert(C.read().minimapPanels=='game','no file: the game\'s place')
    put('return { minimapPanels = "below" }');mm=read();assert(mm.minimapPanels=='below' and #said==0,'below: kept, nothing said')
    put('return { minimapPanels = "above" }');mm=read();assert(mm.minimapPanels=='game' and #said==1,'an unknown word: game again, said')
    assert(table.concat(C.CHOICES.minimapPanels,',')=='game,below,custom' and table.concat(C.MINIMAP,','):find('minimapOffsetY,minimapPanels,minimapOpacity',1,true),'three panel layouts apply at once')
    put(shipped);assert(C.read().minimapPanels=='game' and shipped:find('minimapPanels = "game"',1,true),'the shipped file: game')
    put('return { minimapSize=317, minimapPanels="custom", minimapPanelsX=875, minimapPanelsY="60" }')
    mm=read();assert(mm.minimapSize=='317' and mm.minimapPanels=='custom' and mm.minimapPanelsX=='875' and mm.minimapPanelsY=='60' and #said==0)
    for _,bad in ipairs({'159','541','259.5','"260px"'}) do
        put('return { minimapSize='..bad..' }');assert(read().minimapSize=='medium' and #said==1,bad)
    end
    put('return { minimapOffsetX=1760 }');mm=read();assert(mm.minimapOffsetX=='1760' and #said==0,'ultrawide')
    -- the offsets: "0" as shipped; a step, a free whole number from 0 to 1000 as a number or a string is kept as its digits
    put(nil);mm=C.read();assert(mm.minimapOffsetX=='0' and mm.minimapOffsetY=='0','no file: both offsets 0')
    put('return { minimapOffsetX = "150", minimapOffsetY = 50 }');mm=read();assert(mm.minimapOffsetX=='150' and mm.minimapOffsetY=='50' and #said==0,'a step as a word or a number')
    put('return { minimapOffsetX = 75, minimapOffsetY = "1000" }');mm=read();assert(mm.minimapOffsetX=='75' and mm.minimapOffsetY=='1000' and #said==0,'a free number is kept, not a step, nothing said')
    put('return { minimapOffsetX = 12.0 }');mm=read();assert(mm.minimapOffsetX=='12' and #said==0,'a float with a whole value')
    for _,bad in ipairs({'-1','1001','"-5"','12.5','"12.5"','"abc"','"1e2"','"0x10"','"7 px"','true','{}',"''"}) do
        put('return { minimapOffsetY = '..bad..' }');mm=read()
        assert(mm.minimapOffsetY=='0' and #said==1 and said[1]=='minimapOffsetY must be a whole number from 0 to 1000; kept "0"','a bad offset '..bad..': 0, said: '..tostring(said[1]))
    end
    assert(C.whole(7)=='7' and C.whole('007')=='7' and C.whole(1001)==nil and C.whole(nil)==nil,'whole')
    put('return { minimap = true, minimapSize = "huge" }');mm=read()
    assert(mm.minimap=='round' and mm.minimapSize=='medium' and #said==2,'true is no shape; a wrong size: medium')
    assert(table.concat(said):find('must be "off", "round" or "square"; kept "round"',1,true),'said')
    -- the dungeons (20 Dec 2026): "off" as shipped (none drawn), "all" and "open" words, a wrong one "off" again, said
    put(nil);assert(C.read().minimapCollectedGrey=="light" and C.read().minimapCollectedFade=="light")
    put('return { minimapCollectedGrey = "off", minimapCollectedFade = "strong" }')
    mm=read();assert(mm.minimapCollectedGrey=="off" and mm.minimapCollectedFade=="strong" and #said==0)
    put(nil);assert(C.read().minimapNotes=="shown")
    put('return { minimap = "square" }');assert(read().minimapNotes=="shown" and #said==0)
    put('return { minimapNotes = "off" }');assert(read().minimapNotes=="off" and #said==0)
    put('return { minimapNotes = "invalid" }');assert(read().minimapNotes=="shown" and said[1]:find('kept "shown"',1,true))
    put('return { minimapNotes = "missing" }');assert(read().minimapNotes=="missing" and #said==0)
    put(nil);assert(C.read().minimapDungeons=='off','no file: off')
    put('return { minimapDungeons = "all" }');mm=read();assert(mm.minimapDungeons=='all' and #said==0,'all: kept, nothing said')
    put('return { minimapDungeons = "open" }');mm=read();assert(mm.minimapDungeons=='open' and #said==0,'open: kept, nothing said')
    put('return { minimapDungeons = "gone" }');mm=read();assert(mm.minimapDungeons=='off' and #said==1,'an unknown word: off again, said')
    assert(table.concat(C.CHOICES.minimapDungeons,',')=='off,all,open' and table.concat(C.MINIMAP,','):find('minimapEffigies,minimapEffigyKind,minimapNotes,minimapDungeons,minimapBosses,minimapPals',1,true),'three words; the minimap applies it at once')
    put(shipped);assert(C.read().minimapDungeons=='off' and shipped:find('minimapDungeons = "off"',1,true),'the shipped file: off')
    -- the bosses (20 Dec 2026): "off" as shipped (none drawn, the towers as before), "all" and "unbeaten" words, a wrong one
    -- "off" again, said; a row of the tab, after the dungeons', applied at once by the minimap
    put(nil);assert(C.read().minimapBosses=='off','no file: off')
    put('return { minimapBosses = "all" }');mm=read();assert(mm.minimapBosses=='all' and #said==0,'all: kept, nothing said')
    put('return { minimapBosses = "unbeaten" }');mm=read();assert(mm.minimapBosses=='unbeaten' and #said==0,'unbeaten: kept, nothing said')
    put('return { minimapBosses = "open" }');mm=read();assert(mm.minimapBosses=='off' and #said==1 and said[1]:find('minimapBosses must be "off", "all" or "unbeaten"',1,true),'the dungeons\' word is not the bosses\': off again, said: '..tostring(said[1]))
    assert(table.concat(C.CHOICES.minimapBosses,',')=='off,all,unbeaten' and table.concat(C.NAMES,','):find('minimapDungeons,minimapBosses,minimapPals',1,true),'three words; its row after the dungeons\'')
    put(shipped);assert(C.read().minimapBosses=='off' and shipped:find('minimapBosses = "off"',1,true),'the shipped file: off')
    -- the effigies shown and their kind (20 Dec 2026): "shown" a third word; the kind "all" as shipped, one by its Pal, a
    -- wrong one (Mimog's, none in the world) "all" again, said; a row after the effigies', applied at once by the minimap
    put('return { minimapEffigies = "shown" }');mm=read();assert(mm.minimapEffigies=='shown' and #said==0,'shown: kept, nothing said')
    assert(table.concat(C.CHOICES.minimapEffigies,',')=='off,secret,shown','three effigy modes')
    put('return {}');mm=read();assert(mm.minimapEffigies=='secret' and mm.worldMapEffigies=='off' and mm.compassEffigies=='off')
    put('return { minimapEffigies="missing" }');mm=read();assert(mm.minimapEffigies=='shown' and mm.minimapHidePicked, 'old missing filter migrates')
    put(nil);assert(C.read().minimapEffigyKind=='all','no file: every kind')
    put('return { minimapEffigyKind = "lunaris" }');mm=read();assert(mm.minimapEffigyKind=='lunaris' and #said==0,'a kind: kept, nothing said')
    put('return { minimapEffigyKind = "mimog" }');mm=read();assert(mm.minimapEffigyKind=='all' and #said==1 and said[1]:find('minimapEffigyKind must be',1,true),'Mimog: none in the world, all again, said')
    assert(#C.CHOICES.minimapEffigyKind==13 and C.CHOICES.minimapEffigyKind[1]=='all' and C.CHOICES.minimapEffigyKind[13]=='yakumo','all, then the twelve kinds')
    assert(table.concat(C.NAMES,','):find('minimapEffigies,minimapEffigyKind,minimapNotes,minimapDungeons',1,true),'its row right after the effigies\'')
    put(shipped);assert(C.read().minimapEffigyKind=='all' and shipped:find('minimapEffigyKind = "all"',1,true),'the shipped file: every kind')
    put('return { minimapEffigies = "secret", minimapPals = "tame" }');mm=read()
    assert(mm.minimapEffigies=='secret' and mm.minimapPals=='off','effigies secret; a wrong word for the Pals: off')
    put('return { minimapUnderground = "view" }');mm=read();assert(mm.minimapUnderground=='view','underground: the view')
    put('return { minimapUnderground = "on" }');mm=read();assert(mm.minimapUnderground=='off','a wrong word for underground: off')
    put('return { minimapSize = "xlarge" }');assert(read().minimapSize=='xlarge' and #said==0,'the extra large size')
    put('return { holdRepair = true }');local hr=read();assert(hr.holdRepair==nil and #said==0,'the hold repair line: retired since Palworld 1.1, read quietly')
    put('return { researchColors = false, researchParallax = true }');local rl=read();assert(rl.researchColors==nil and rl.researchParallax==nil and #said==0,'the research lab lines: moved to Growing Grounds, read quietly')
    put('return { bedCount = true, bedSnap = false, stuckPals = true }');local bc=read();assert(bc.bedCount==nil and bc.bedSnap==nil and bc.stuckPals==nil and #said==0,'the base care lines: moved to Growing Grounds, read quietly')
    put('return { hardwoodForWood = true }');local hw=read();assert(hw.hardwoodForWood==nil and #said==0,'1.5.0-beta\'s hardwood line: hidden since 1.5.1, read quietly, no value')
    put('    return {\n    equipmentLayout = true,         -- aligned columns\n    foodLayout = "compact",\n}\n')
    assert(C.save({equipmentLayout='normal'}));local line=get():match('\n(    equipmentLayout = "normal",%s+%-%- aligned columns)\n')
    assert(line and line:find('--',1,true)==37,'a switch line takes a word, comment in its column: '..tostring(line))
    assert(read().equipmentLayout=='normal','the word written wins over the old food line')
end

-- the offsets written: a free number the player did not change is written back as it is
do
    put('return {\n    minimapOffsetX = 75, -- mine\n}\n');local C=module()
    assert(C.save({minimapOffsetX=C.read().minimapOffsetX,minimapOffsetY='100'}))
    local text=get();assert(text:find('minimapOffsetX = "75", -- mine',1,true) and text:find('    minimapOffsetY = "100",',1,true),'saved: '..text)
    local back=C.read();assert(back.minimapOffsetX=='75' and back.minimapOffsetY=='100','reads back')
    put(shipped);assert(C.read().minimapOffsetX=='0' and shipped:find('minimapOffsetX = "0"',1,true) and shipped:find('minimapOffsetY = "0"',1,true),'the shipped file: both offsets 0')
end

-- 3. writing into the shipped file: only the values change, comments stay in their column, other lines stay
do
    put(shipped);local C=module()
    assert(C.save({craftRing=false,collectionCount='compact',compassBosses=true}))
    local text=get()
    assert(not io.open(dir..'/config.lua.new'),'the temporary file is gone')
    local before,after={},{}
    for l in shipped:gmatch('[^\n]+') do before[#before+1]=l end
    for l in text:gmatch('[^\n]+') do after[#after+1]=l end
    assert(#before==#after,'same number of lines')
    for i,l in ipairs(before) do
        local name=l:match('^%s*([%a_][%w_]*)%s*=')
        if name=='craftRing' then
            assert(after[i]:match('^    craftRing = false,%s+%-%-') and after[i]:find('--',1,true)==l:find('--',1,true),'craftRing false, comment in its column')
        elseif name=='collectionCount' then
            assert(after[i]:match('^    collectionCount = "compact",%s+%-%-') and after[i]:find('--',1,true)==l:find('--',1,true),'compact, comment in its column')
        else
            assert(after[i]==l,'line kept: '..l)
        end
    end
    local v=C.read();assert(v.craftRing==false and v.collectionCount=='compact' and v.compassBosses==true and v.repairKeys==true,'reads back')
    -- a value longer than the room before the comment: one space, never glued
    put('return {\n    a = true, -- c\n    collectionCount = true, -- d\n}\n')
    assert(C.save({collectionCount='compact'}));assert(get():find('collectionCount = "compact", %-%- d'),'one space before the comment')
end

-- A manual merge can leave two shape lines. The last one is read on restart.
do
    put('return {\n    minimap = "off", -- old\n    minimap = "round", -- current\n}\n')
    local C=module()
    assert(C.read().minimap=='round')
    assert(C.save({minimap='square'}))
    assert(module().read().minimap=='square','an old duplicate line must not undo Square after a reload')
    assert(get():find('minimap = "off", -- old',1,true) and get():find('minimap = "square", -- current',1,true))
end

-- 4. a line missing from the file is added before the closing brace; no file: a whole file
do
    local C=module()
    put('-- mine\nreturn {\n    craftRing = true,\n}\n')
    assert(C.save({craftRing=false,compassBosses=false}))
    local text=get();assert(text:find('-- mine',1,true) and text:find('craftRing = false,',1,true),'kept and changed')
    assert(text:find('    compassBosses = false,\n}',1,true),'missing line added before the brace')
    assert(C.read().compassBosses==false,'reads back')
    put(nil);assert(C.save({craftTime=false,collectionCount='off'}))
    text=get();assert(text:find('Mod Settings menu',1,true) and text:find('craftTime = false,',1,true),'a whole file')
    local v=C.read();assert(v.craftTime==false and v.collectionCount=='off' and v.repairKeys==true,'reads back')
end

-- 5. a hand-edited file whose last lines have no comma: the value is changed in place, never added a second time, and
-- a line added after a line without a comma gives that line its comma; the file still reads
do
    local C=module()
    put('return {\n    craftRing = true -- mine\n}\n')
    assert(C.save({craftRing=false}))
    local text=get()
    assert(select(2,text:gsub('craftRing',''))==1,'changed in place, not added again: '..text)
    assert(text:find('craftRing = false, %-%- mine'),'comma and comment: '..text)
    assert(C.read().craftRing==false,'reads back')
    put('return {\n    craftRing = false,\n    settingsTab = true\n}\n')
    assert(C.save({compassBosses=false}))
    text=get();assert(text:find('settingsTab = true,\n    compassBosses = false,\n}',1,true),'the line before gets its comma: '..text)
    local ok,v=pcall(function() return assert(loadfile(dir..'/config.lua'))() end)
    assert(ok and v.settingsTab==true and v.compassBosses==false and v.craftRing==false,'the file still reads')
end

-- Failures leave the old bytes available, including Windows replacement and recovery.
do
    local C=module()
    local primary,backup,new=dir..'/config.lua',dir..'/config.lua.bak',dir..'/config.lua.new'
    local open,rename,remove=io.open,os.rename,os.remove
    local function reset() io.open=open;os.rename=rename;os.remove=remove;remove(backup);remove(new);put(shipped) end
    for _,mode in ipairs({'write','close','write-throw','close-throw'}) do
        reset()
        io.open=function(path,access)
            local f,err,code=open(path,access)
            if path~=new or access~='w' or not f then return f,err,code end
            return {
                write=function(_,...) if mode=='write' then return nil,'disk full' elseif mode=='write-throw' then error('write exception') end return f:write(...) end,
                close=function() local ok=f:close();if mode=='close' then return nil,'close failed' elseif mode=='close-throw' then error('close exception') end return ok end,
            }
        end
        local ok,err=C.save({craftRing=false});io.open=open
        assert(not ok and err and get()==shipped,mode..' preserves original bytes')
    end
    reset()
    io.open=function(path,access) if path==new and access=='w' then return nil,'permission denied' end return open(path,access) end
    assert(not C.save({craftRing=false}) and get()==shipped,'temporary open failure preserves original')
    for _,mode in ipairs({'windows','move-fail','install-fail','rollback-fail'}) do
        reset()
        local installs=0
        os.rename=function(from,to)
            if from==new and to==primary then
                installs=installs+1
                if installs==1 or mode=='install-fail' or mode=='rollback-fail' then return nil,'replacement denied' end
            end
            if from==primary and mode=='move-fail' then return nil,'backup denied' end
            if from==backup and mode=='rollback-fail' then return nil,'rollback denied' end
            return rename(from,to)
        end
        local ok,err=C.save({craftRing=false});os.rename=rename
        if mode=='windows' then assert(ok and C.read().craftRing==false and not open(backup),'Windows replacement succeeds')
        elseif mode=='rollback-fail' then
            assert(not ok and err:find(backup,1,true) and get()==nil,'failed rollback names retained backup')
            assert(C.read().craftRing==true,'missing primary reads backup')
            assert(C.save({craftRing=false}) and C.read().craftRing==false,'next save recovers backup before replacement')
        else assert(not ok and get()==shipped,mode..' restores original bytes') end
    end
    reset()
    local b=assert(open(backup,'w'));b:write('previous backup');b:close()
    assert(not C.save({craftRing=false}) and get()==shipped,'existing backup is never overwritten')
    reset()
    os.rename=function(from,to) if from==new and to==primary and open(primary) then return nil,'Windows destination exists' end return rename(from,to) end
    os.remove=function(path) if path==backup then return nil,'cleanup denied' end return remove(path) end
    assert(C.save({craftRing=false}) and C.read().craftRing==false,'cleanup failure keeps installed primary')
    local retained=assert(open(backup));assert(retained:read('a')==shipped,'cleanup failure retains previous bytes');retained:close()
    assert(not C.save({craftRing=true}),'leftover backup is reported on next save')
    reset();put(nil)
    os.rename=function() return nil,'rename denied' end
    assert(not C.save({craftRing=false}) and get()==nil,'first-save rename failure reported')
    reset()
end

os.execute('rm -rf "'..dir..'"')
print('PASS: config_file reads every value with its default, true/false for the effigy display and the equipment layout (normal/game), a test build food line read quietly; writes only values, comments in their column, other lines kept, missing lines added, a missing file written whole.')
