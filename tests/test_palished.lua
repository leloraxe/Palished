-- Behavioral harness: palished.lua, the helpers every module shares, on fake objects.
local root = arg[1] or "./"
package.path = root .. "Scripts/?.lua;" .. package.path
local realprint = print
local P = require("palished")
local checks = 0
local function check(c, what) checks = checks + 1; assert(c, what) end

local printed = {}
function print(s) printed[#printed + 1] = s end
local function object(t) t = t or {}; t.alive = t.alive ~= false; function t:IsValid() return self.alive end; return t end

-- the numbers of ESlateVisibility
local V = P.Visibility
check(V.Visible == 0 and V.Collapsed == 1 and V.Hidden == 2 and V.HitTestInvisible == 3 and V.SelfHitTestInvisible == 4,
    "the engine's numbers of ESlateVisibility")

-- valid, live and same
check(not P.valid(nil) and not P.valid(object{alive = false}) and P.valid(object()), "valid")
local function flagged(mask, address)
    local o = object({address = address or 1})
    function o:HasAnyFlags(m) return mask & m ~= 0 end
    function o:GetAddress() return self.address end
    return o
end
check(P.live(flagged(0)), "an ordinary object is live")
check(not P.live(flagged(0x10)), "a class default object is not live")
check(not P.live(flagged(0x20)), "an archetype is not live")
check(not P.live(nil), "nothing is not live")
local dead = flagged(0); dead.alive = false
check(not P.live(dead), "a destroyed object is not live")
check(P.same(flagged(0, 7), flagged(0, 7)) and not P.same(flagged(0, 7), flagged(0, 8)), "same, by address")
check(not P.same(flagged(0, 7), nil) and not P.same(dead, flagged(0, 1)), "same asks both to be valid")

do
    local widget = flagged(0, 42)
    local class = flagged(0, 7)
    function widget:GetClass() return class end
    check(P.hasClass(widget, 7), "live widget still belongs to its class")
    class.address = 9
    check(not P.hasClass(widget, 7), "another class reused the same address")
    function widget:GetClass() error("unloaded") end
    check(not P.hasClass(widget, 7), "failed class lookup is stale")
end

-- the log and the once-only log of a module
P.log("one"); P.log(2)
check(printed[1] == "[Palished] one\n" and printed[2] == "[Palished] 2\n", "the log line: prefix, text, newline")
printed = {}
local log, once = P.logger()
check(log == P.log, "a module's log is the shared one")
once("a"); once("a"); once("b")
local _, again = P.logger()
again("a")
check(#printed == 3 and printed[1] == "[Palished] a\n" and printed[2] == "[Palished] b\n" and printed[3] == "[Palished] a\n",
    "each module keeps the lines it said")

-- the guarded call and the guarded timer
printed = {}
local ran = 0
P.safe(function() ran = ran + 1 end)
check(ran == 1 and #printed == 0, "a call that works says nothing")
P.safe(function() error("boom", 0) end)
check(#printed == 1 and printed[1] == "[Palished] ERROR boom\n", "a failing call is logged, not thrown")
local timers = {}
function ExecuteInGameThreadWithDelay(ms, fn) timers[#timers + 1] = {ms = ms, fn = fn} end
printed = {}
P.later(250, function() ran = ran + 1 end)
P.later(5, function() error("late", 0) end)
check(#timers == 2 and timers[1].ms == 250 and timers[2].ms == 5 and ran == 1, "the timer is the game thread's, delay kept")
timers[1].fn(); timers[2].fn()
check(ran == 2 and #printed == 1 and printed[1] == "[Palished] ERROR late\n", "a timer callback runs guarded")
ExecuteInGameThreadWithDelay = nil

-- the creation watch: one try at the notice, a repeat 100 ms later only when not hooked, one try a second after load
local noticed, delayed, tried = {}, {}, 0
function NotifyOnNewObject(path, fn) noticed[#noticed + 1] = {path = path, fn = fn} end
local function pass(ms, fn) delayed[#delayed + 1] = {ms = ms, fn = fn} end
local answer = false
P.watch("/Game/X.X_C", pass, function() tried = tried + 1; return answer end)
check(#noticed == 1 and noticed[1].path == "/Game/X.X_C" and tried == 0, "one notice on the class, no try before it")
check(#delayed == 1 and delayed[1].ms == 1000, "one try a second after load")
noticed[1].fn()
check(tried == 1 and #delayed == 2 and delayed[2].ms == 100, "not hooked at the notice: tried again 100 ms later")
answer = true
noticed[1].fn()
check(tried == 2 and #delayed == 2, "hooked at the notice: no repeat")
delayed[1].fn();delayed[2].fn();noticed[1].fn()
check(tried == 2, "no startup, pending or new attempts after success")
answer = false
local boom = true
P.watch("/Game/Y.Y_C", pass, function() if boom then error("no", 0) end end)
noticed[2].fn()
check(#delayed == 4 and delayed[4].ms == 100, "a try that throws is repeated, not thrown into the game")
for _=1,50 do noticed[2].fn() end
check(#delayed==4,"only one retry for a burst of failed notices")
NotifyOnNewObject = nil

-- Each path gets the original callback, even if the caller supplied a
-- new closure on retry. Success and exhaustion both stop registration.
do
    local h, first, missing = P.hooks(), {}, true
    function RegisterHook(path, fn)
        first[path] = first[path] or fn
        check(first[path] == fn, "stable callback on retry")
        if missing then error("not loaded") end
    end
    for _=1,50 do check(not h.bind("a",function() end),"unavailable path") end
    check(h.attempts==6 and not h.a,"bounded even for a burst")
    check(not h.bind("b",function() end),"independent first attempt")
    missing=false
    check(h.bind("b",function() end) and h.bind("b",function() end) and h.attempts==8,"one success")
    RegisterHook=nil
end

-- child
local function panel(names)
    local p = object()
    function p:GetChildrenCount() return #names end
    function p:GetChildAt(i)
        local c = object({alive = names[i + 1] ~= "gone"})
        function c:GetFName() return {ToString = function() return names[i + 1] end} end
        return c
    end
    return p
end
check(P.child(panel{"a", "gone", "b"}, "b") ~= nil, "child found by name")
check(P.child(panel{"a", "gone"}, "gone") == nil and P.child(panel{}, "a") == nil, "child absent or destroyed")

-- a canvas slot's edges, from its position, size and alignment (the dumped weapon icon and money row)
local function slotAt(x, y, w, h, ax, ay)
    return {GetPosition = function() return {X = x, Y = y} end, GetSize = function() return {X = w, Y = h} end,
        GetAlignment = function() return {X = ax, Y = ay} end}
end
local function edges(...) local l, t, r, b = P.edges(slotAt(...)); return {l, t, r, b} end
local function same4(got, want) for i = 1, 4 do if got[i] ~= want[i] then return false end end return true end
check(same4(edges(10, 20, 60, 40, 0, 0), {10, 20, 70, 60}), "alignment 0,0: the position is the top left")
check(same4(edges(10, 20, 60, 40, 0, 0.5), {10, 0, 70, 40}), "the weapon icon: alignment 0,0.5, bottom at position + half the height")
check(same4(edges(780, 415, 240, 32, 1, 1), {540, 383, 780, 415}), "the money row: alignment 1,1, the position is the bottom right")

-- the minimum font size
local size, UTIL = 16, {}
function StaticFindObject(path)
    if path == "/Script/Pal.Default__PalUtility" then return UTIL end
end
function UTIL:GetOptionSubsystem(context)
    assert(context == "ctx", "the asking widget goes to the game")
    return {GetUISettings = function() return {MinFontSize = size} end}
end
check(P.minFontSize("ctx") == 16, "the minimum font size is read")
size = "x"; check(P.minFontSize("ctx") == 0, "not a number: 0")
function UTIL:GetOptionSubsystem() error("no subsystem") end
check(P.minFontSize("ctx") == 0, "unreadable: 0")

-- the mod's folder, from the chunk that asks
local function ask(chunk, ...)
    local fn = assert(load("local P = ...; local a, b = P.modFile('Icons', 'x.png'); local c = P.modFile('config.lua'); return a, b, c", chunk))
    return fn(P)
end
check(ask("@/games/Palished/Scripts/ammo.lua") == "/games/Palished/Icons/x.png", "folder, forward slashes")
check(select(3, ask("@/games/Palished/Scripts/ammo.lua")) == "/games/Palished/config.lua", "the file at the folder's root")
check(ask("@C:\\games\\Palished\\scripts\\ammo.lua") == "C:\\games\\Palished\\Icons\\x.png", "folder, backslashes")
check(ask("@/nowhere/ammo.lua") == nil and ask("=?") == nil, "a script outside a Scripts folder has none")

-- the import of a picture
local file = os.tmpname()
local texture = object()
local lib = object({ImportFileAsTexture2D = function(_, context, path) assert(context == "ctx" and path == file); return texture end})
function StaticFindObject(path)
    if path == "/Script/Engine.Default__KismetRenderingLibrary" then return lib end
end
check(P.importPicture("ctx", file) == texture, "the engine's texture")
local t, why = P.importPicture("ctx", nil); check(t == nil and why == "absent", "no file")
t, why = P.importPicture("ctx", file .. ".missing"); check(t == nil and why == "absent", "a file that cannot be opened")
texture.alive = false
t, why = P.importPicture("ctx", file); check(t == nil and why == "refused", "the engine gives a destroyed texture")
lib = nil
t, why = P.importPicture("ctx", file); check(t == nil and why == "refused", "no rendering library")
os.remove(file)

-- a box slot's look given to another: Size only when asked (an overlay slot has none), from a slot or a plain table
local function boxSlot()
    local s = {calls = {}}
    for _, f in ipairs({"Padding", "HorizontalAlignment", "VerticalAlignment", "Size"}) do
        s["Set" .. f] = function(self, v) self.calls[#self.calls + 1] = f; self[f] = v end
    end
    return s
end
local look = {Padding = {Left = 1, Top = 2, Right = 3, Bottom = 4}, HorizontalAlignment = 2, VerticalAlignment = 3, Size = {Value = 1, SizeRule = 1}}
local to = boxSlot()
P.copySlot(look, to)
check(table.concat(to.calls, ",") == "Padding,HorizontalAlignment,VerticalAlignment" and to.Padding == look.Padding
    and to.HorizontalAlignment == 2 and to.VerticalAlignment == 3 and to.Size == nil, "copySlot: padding and alignment, no size")
to = boxSlot()
P.copySlot(look, to, true)
check(table.concat(to.calls, ",") == "Padding,HorizontalAlignment,VerticalAlignment,Size" and to.Size == look.Size, "copySlot: the size too when asked")

-- the version is written once, here; the packaging script reads it from this file for the zip's name
check(type(P.VERSION) == "string" and P.VERSION:match("^%d+%.%d+%.%d+") ~= nil, "VERSION: a version number")
local package = assert(io.open(root .. "tools/package.py")):read("a")
check(package:find("M\\.VERSION", 1, true) and not package:find("Palished-%d"), "package.py reads VERSION, no version of its own")

print = realprint
print("test_palished: " .. checks .. " checks passed")
