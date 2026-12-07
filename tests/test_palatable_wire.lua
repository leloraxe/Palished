-- The handshake format: round trip, and every malformed record refused (nil = stay vanilla).
local root = arg[1] or "./"
package.path = root .. "Scripts/?.lua;" .. package.path
local W = require("palatable_wire")
local n = 0
local function check(c, what) n = n + 1; assert(c, what) end
local loc, scale = W.encode({ 0, 2, 0 }, { ammoSlot = true }, 0, 3)
local r = W.decode(loc, scale)
check(r and r.ammoSlot == 0 and r.features.ammoSlot and r.revision == 3, "round trip slot 0")
check(r.version[1] == 0 and r.version[2] == 2 and r.version[3] == 0, "version")
loc, scale = W.encode({ 0, 2, 1 }, { ammoSlot = false }, nil, 0)
r = W.decode(loc, scale)
check(r and r.ammoSlot == nil and not r.features.ammoSlot, "feature off")
loc, scale = W.encode({ 0, 2, 1 }, { ammoSlot = true }, nil, 0)
r = W.decode(loc, scale)
check(r and r.ammoSlot == nil and not r.features.ammoSlot, "feature bit without a slot is off")
-- the hardwood bit, alone and with the ammo slot
loc, scale = W.encode({ 0, 3, 0 }, { hardwood = true }, nil, 0)
r = W.decode(loc, scale)
check(r and r.features.hardwood and not r.features.ammoSlot and r.ammoSlot == nil, "hardwood alone")
loc, scale = W.encode({ 0, 3, 0 }, { hardwood = true, ammoSlot = true }, 0, 1)
r = W.decode(loc, scale)
check(r and r.features.hardwood and r.features.ammoSlot and r.ammoSlot == 0, "hardwood and ammo slot")
r = W.decode(W.encode({ 0, 3, 0 }, { ammoSlot = true }, 0, 1))
check(r and not r.features.hardwood, "no hardwood bit: off")
-- a bit this reader does not know (a later Palatable) is ignored, the record still reads
do
    local l, s = W.encode({ 0, 9, 0 }, { ammoSlot = true }, 0, 0)
    l.Z = l.Z + 64; s.Y = W.sum(l.Y, l.Z, s.X)
    local rr = W.decode(l, s)
    check(rr and rr.ammoSlot == 0, "unknown bit ignored")
end
-- floats as the engine gives them
loc, scale = W.encode({ 0, 9, 9 }, { ammoSlot = true }, 41, 4095)
local f = function(v) return { X = v.X + 0.0, Y = v.Y + 0.0, Z = v.Z + 0.0 } end
r = W.decode(f(loc), f(scale))
check(r and r.ammoSlot == 41 and r.revision == 4095, "floats")
-- refusals
local function bad(mut, what)
    local l, s = W.encode({ 0, 2, 0 }, { ammoSlot = true }, 0, 1)
    mut(l, s)
    check(W.decode(l, s) == nil, what)
end
bad(function(l) l.X = l.X + 1 end, "stamp")
bad(function(_, s) s.Z = 0 end, "second stamp")
bad(function(_, s) s.Y = s.Y + 1 end, "checksum")
bad(function(l) l.Z = l.Z + 2 end, "bits change breaks the checksum")
bad(function(_, s) s.X = s.X + 0.5 end, "fraction")
bad(function(l) l.Y = 0 / 0 end, "nan")
bad(function(l) l.Y = -1 end, "negative")
bad(function(l) l.Y = 16777216 end, "too big")
check(W.decode(nil, {}) == nil and W.decode({}, nil) == nil and W.decode({}, {}) == nil, "missing")
-- another major version
local l, s = W.encode({ 1, 0, 0 }, { ammoSlot = true }, 0, 0)
check(l and W.decode(l, s) == nil, "major 1 refused")
-- the game state's own root (zero location, unit scale) is not a record
check(W.decode({ X = 0, Y = 0, Z = 0 }, { X = 1, Y = 1, Z = 1 }) == nil, "DefaultSceneRoot")
check(W.encode({ 0, 256, 0 }, {}, 0, 0) == nil, "version out of range")
check(W.encode({ 0, 1, 0 }, { grapple = true }, 0, 0) == nil, "unknown feature")
check(W.encode({ 0, 1, 0 }, {}, 4096, 0) == nil, "slot out of range")
-- read(): picks our record among several components
local function comp(lc, sc) return { IsValid = function() return true end, RelativeLocation = lc, RelativeScale3D = sc } end
local L, S = W.encode({ 0, 2, 0 }, { ammoSlot = true }, 0, 0)
local actor = { K2_GetComponentsByClass = function()
    return { { get = function() return comp({ X = 0, Y = 0, Z = 0 }, { X = 1, Y = 1, Z = 1 }) end },
             { get = function() return comp(L, S) end } }
end }
local rec, c = W.read(actor, {})
check(rec and rec.ammoSlot == 0 and c, "read finds the record after the root")
check(W.read({ K2_GetComponentsByClass = function() error("boom") end }, {}) == nil, "read survives an error")
print(string.format("test_palatable_wire: %d checks passed", n))
