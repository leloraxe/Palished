-- Shared native data: one traversal, independent views, recoverable lookup failures.
local root=arg[1] or './'
package.path=root..'Scripts/?.lua;'..package.path
local hook, reads, asks = nil, 0, 0
local function obj(t) t=t or {}; function t:IsValid() return true end; return t end
local function row(name, character, x)
    return {SpawnerID=name, CharacterID=character, Level=42, Location={X=x,Y=0,Z=3}}
end
local rows={row('a','A',0),row('a','Duplicate',0),row('b','B',10),row('Oilrig','Skip',1)}
local broken=false
RegisterLoadMapPreHook=function(fn) assert(not hook);hook=fn end
LoadAsset=function() return obj({ForEachRow=function(_,fn)
    reads=reads+1
    for i,r in ipairs(rows) do fn(i,r);if broken then error('partial read') end end
end}) end
FName=function(s) return s end
local B=require('bosses')
local c,m=B.view(false),B.view(true)
assert(reads==1 and #c.list==3 and #m.list==2,'one native read; view-specific deduplication')
assert(c.byName.a.character=='Duplicate' and m.byName.a.character=='A','existing name-index policies')
c.list[1].at.X=999;m.list[1].done=true
local fresh=B.view(false)
assert(fresh.list[1].at.X==0 and not fresh.list[1].done and not c.list[1].done,'state and vectors never cross views')
B.maps(m,nil);assert(not m.list[1].map)
B.maps(m,obj({GetMapNameByWorldLocation=function() return 'Main' end}));assert(m.list[1].map=='Main')
assert(not c.list[1].map,'maps belong to the consumer')
local ready,fail,target=false,false,'b'
local manager=obj({GetBossRemap=function() asks=asks+1;if fail then error('temporary') end;return target end})
local utility={GetRandomizerManager=function() if ready then return manager end end}
local errors=0
local function remap(view) return B.remap('a',{},utility,view.byName,function() errors=errors+1 end) end
assert(not remap(c) and asks==0,'missing manager not cached')
ready=true;fail=true;assert(not remap(c) and errors==1)
fail=false;local r=remap(c);assert(r.character=='B' and asks==2,'failed lookup retried')
r.character='mutated';assert(remap(m).character=='B' and asks==2,'answer copied; native mapping shared')
hook();rows={row('a','NewA',0),row('b','NewB',10)};target='None'
c=B.view(false);assert(reads==2 and c.list[1].character=='NewA','world reset reads fresh rows')
assert(not remap(c) and asks==3);assert(not remap(c) and asks==3,'unchanged answer cached')
hook();broken=true;assert(not pcall(B.view,false));broken=false
m=B.view(true);assert(reads==4 and #m.list==2,'failed traversal retried atomically')
hook();c=B.view(false);target='unknown';assert(not remap(c))
target='b';assert(remap(c).character=='NewB','unknown target can recover')
print('bosses: all shared data and recovery checks passed')
