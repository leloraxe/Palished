-- Exercise all three views against the same local actors and a temporary history.
package.path = (arg[1] or "./") .. "Scripts/?.lua;" .. package.path
local P, Layout, View = require("palished"), require("minimap_layout"), require("collection_view")
local files, lists, scans, subscribers, hooks = {}, {}, {}, {}, {}
P.modFile = function(name)
    if not files[name] then files[name] = os.tmpname() end
    return files[name]
end
function FindAllOf(class)
    scans[class] = (scans[class] or 0) + 1
    return lists[class]
end
function NotifyOnNewObject(class, handler)
    assert(not subscribers[class])
    subscribers[class] = handler
end
function RegisterHook(name, handler)
    assert(not hooks[name])
    hooks[name] = handler
end
local function valid() return true end
local function noFlags() return false end
local function actor(id, x, kind)
    return {IsValid=valid, HasAnyFlags=noFlags, GetAddress=function() return id end,
        K2_GetActorLocation=function() return {X=x, Y=0, Z=0} end,
        LevelObjectInstanceId={A=id,B=0,C=0,D=0}, RelicType=kind,
        NoteRowName={Key={ToString=function() return "Day"..id end}}}
end
local container = {ID={A=1,B=0,C=0,D=0}}
local data = {IsValid=valid, MyInventoryInfo={CommonContainerId=container}}
local record = setmetatable({}, {__index=function() return {Items={ForEach=function() end}} end})
function StaticFindObject()
    return {GetLocalInventoryData=function() return data end, GetLocalRecordData=function() return record end}
end
local a, b = actor(1,15000,1), actor(2,15001,2)
lists.PalLevelObjectRelic = {a,b}
lists.PalLevelObjectNote = {actor(3,2000)}
local tracker = require("minimap_markers")(error)
local at = {X=0,Y=0,Z=0}
local panel = {now=1000,pc={},layout=Layout.collectibles({}, "secret", "off")}
local function all() return true end
local function selectAll() return View.select(tracker,panel,at,all) end
local visible = selectAll()
assert(#visible == 1 and visible[1].key == 1 and visible[1].secret, "150 m, inclusive")
assert(not scans.PalLevelObjectNote, "effigies must not enable notes")
at.X, panel.now = -20000, 2000
assert(#selectAll() == 1, "keep visits after leaving")
tracker.travel()
assert(#selectAll() == 1, "read visits on return")
container.ID.A = 2
tracker.travel()
assert(#selectAll() == 0, "visits isolated per character")
tracker.discover = true
at.X, panel.now = 35000, 3000
tracker.visit(panel.pc, panel.now, at)
at.X, panel.now = 0, 4000
tracker.visit(panel.pc, panel.now, at)
at.X, panel.now = -20000, 5000
assert(#selectAll() == 1, "discover with map closed")
b.bPickedInClient = true
assert(#selectAll() == 2 and selectAll()[2].state and not selectAll()[2].secret, "pickup shows species")
panel.layout.hidePicked = true
assert(#selectAll() == 1)
panel.layout = Layout.collectibles({}, "off", "shown")
assert(#selectAll() == 1 and selectAll()[1].note)
panel.layout = Layout.collectibles({}, "shown", "shown")
assert(#selectAll() == 3 and selectAll()[1].note)
local list = View.select(tracker,panel,at,function(_, d) return d <= 35000^2 end,1)
assert(#list == 1 and list[1].key == 3, "closest across both groups")
assert(scans.PalLevelObjectRelic == 3 and scans.PalLevelObjectNote == 1, "one scan per type per world")
-- Discovery should not depend on the icon filter or the viewport.
container.ID.A = 3
tracker.travel()
panel.layout = Layout.collectibles({minimapShowLamball=false}, "secret", "off")
b.bPickedInClient = false
at.X, panel.now = 1, 6000
local revision = tracker.revision
assert(#tracker.query(panel,at,false,function() return false end) == 0)
assert(tracker.revision==revision+1, "one refresh for a group of new visits")
at.X, panel.now = -20000, 7000
assert(#selectAll()==1, "species filter applies when drawing")
panel.layout.excluded = nil
assert(#selectAll()==2, "the visit was remembered while hidden")
for _, file in pairs(files) do os.remove(file) end

local used = {}
assert(View.reserve(used,-400) and not View.reserve(used,-400), "clamped compass edge")
assert(View.reserve(used,50) and not View.reserve(used,90) and View.reserve(used,100))

-- A dense map must keep the far corner, even at the image limit.
local points = {}
for i=1,1000,30 do for j=1,1000,30 do points[#points+1]={x=i,y=j} end end
local fake = {query=function(_,_,note,inside)
    local out = {}
    if not note then
        for i,p in ipairs(points) do
            if inside(p) then out[#out+1]={source=p,d=i,key=i} end
        end
    end
    return out
end}
local v = {map={minX=0,minY=0,maxX=1000,maxY=1000},width=1000,height=1000,scale=1,x=0,y=0,halfX=500,halfY=500}
list = View.visible(fake,panel,at,v)
assert(#list <= 96 and list[#list].source.x > 800 and list[#list].source.y > 800)
v.x, v.y, v.scale, v.halfX, v.halfY = -800,800,2,40,40
list = View.visible(fake,panel,at,v)
assert(#list == 1 and list[1].source.x == 901 and list[1].source.y == 901 and list[1].side == 10)
print("Discovery, pickup, independent display filters, compass cap and map viewport passed")
