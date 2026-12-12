-- Behavioral harness: config_file.lua, which the Palished tab of the Mod Settings menu uses to read and write config.lua.
-- Reading gives every feature its value (defaults for a missing file, line or wrong value; true/false for the effigy
-- display mean all/off). Writing changes only the values, keeps each comment in its column and the lines it does not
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

-- 1. the shipped file: every value as shipped, and its path found from the script's place
do
    put(shipped);local C=module()
    assert(C.path()==dir..'/config.lua','config.lua beside the Scripts folder')
    local v=C.read()
    for _,n in ipairs(C.NAMES) do assert(v[n]==C.default(n),n..' as shipped') end
    assert(v.collectionCount=='all' and v.foodLayout=='game' and v.craftTime==true,'the defaults: all, the game\'s food shape, on')
end

-- 2. no file, a broken file, wrong values: defaults; true/false for the effigy display
do
    local C=module()
    put(nil);assert(C.read().craftTime==true and C.read().holdRepair==true and C.read().collectionCount=='all','no file: defaults')
    put('return {');assert(C.read().bedCount==true,'broken file: defaults')
    put('return { bedCount = "no", craftRing = false, collectionCount = false }')
    local v=C.read();assert(v.bedCount==true and v.craftRing==false and v.collectionCount=='off','wrong word on, false off')
    put('return { collectionCount = "compact" }');assert(C.read().collectionCount=='compact','a display word')
    put('return { collectionCount = "most" }');assert(C.read().collectionCount=='all','a wrong word: all')
    put('return { foodLayout = "compact" }');assert(C.read().foodLayout=='compact','the food word')
    put('return { foodLayout = "columns" }');assert(C.read().foodLayout=='game','an older food word: the game\'s row')
    put('return { foodLayout = true }');assert(C.read().foodLayout=='game','food takes words only: the game\'s shape')
    put(nil);assert(C.save({foodLayout='compact'}));assert(C.read().foodLayout=='compact' and get():find('foodLayout = "compact",',1,true),'a food word written and read back')
end

-- 3. writing into the shipped file: only the values change, comments stay in their column, other lines stay
do
    put(shipped);local C=module()
    assert(C.save({craftRing=false,collectionCount='compact',bedCount=true}))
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
    local v=C.read();assert(v.craftRing==false and v.collectionCount=='compact' and v.bedCount==true and v.repairKeys==true,'reads back')
    -- a value longer than the room before the comment: one space, never glued
    put('return {\n    a = true, -- c\n    collectionCount = true, -- d\n}\n')
    assert(C.save({collectionCount='compact'}));assert(get():find('collectionCount = "compact", %-%- d'),'one space before the comment')
end

-- 4. a line missing from the file is added before the closing brace; no file: a whole file
do
    local C=module()
    put('-- mine\nreturn {\n    craftRing = true,\n}\n')
    assert(C.save({craftRing=false,bedCount=false}))
    local text=get();assert(text:find('-- mine',1,true) and text:find('craftRing = false,',1,true),'kept and changed')
    assert(text:find('    bedCount = false,\n}',1,true),'missing line added before the brace')
    assert(C.read().bedCount==false,'reads back')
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
    assert(C.save({bedCount=false}))
    text=get();assert(text:find('settingsTab = true,\n    bedCount = false,\n}',1,true),'the line before gets its comma: '..text)
    local ok,v=pcall(function() return assert(loadfile(dir..'/config.lua'))() end)
    assert(ok and v.settingsTab==true and v.bedCount==false and v.craftRing==false,'the file still reads')
end

os.execute('rm -rf "'..dir..'"')
print('PASS: config_file reads every value with its default, true/false for the effigy display; writes only values, comments in their column, other lines kept, missing lines added, a missing file written whole.')
