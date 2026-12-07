-- The Palatable -> Palished handshake ("link"), shared word for word by both mods
-- (Palatable/Scripts/link_wire.lua and Palished/Scripts/palatable_wire.lua must stay identical).
-- Carrier: one bare /Script/Engine.SceneComponent that Palatable's SERVER part adds to the game state actor and
-- marks replicated (the technique Growing Grounds uses on the Palbox, src/preview.lua). The game state already
-- owns a SceneComponent of the same class (DefaultSceneRoot): the record is told apart by its numbers only.
-- Six whole numbers, each from 0 to 2^24 - 1 (a float holds them exactly):
--   RelativeLocation.X = STAMP                         RelativeScale3D.X = ammo slot index + 4096 * revision
--   RelativeLocation.Y = major*65536 + minor*256 + patch  RelativeScale3D.Y = checksum
--   RelativeLocation.Z = feature bits                   RelativeScale3D.Z = STAMP again (hides a half-arrived update)
-- A feature bit is published only once that feature started without error on the server. The ammo slot index is
-- a slot of the player's Common inventory container (NO_SLOT when the ammo slot is off).
local W = {}
W.STAMP = 7412001              -- 7412000 + protocol 1; the grapple table uses 7411001
W.COMPONENT = "/Script/Engine.SceneComponent"
W.NO_SLOT = 4095
W.FEATURES = { ammoSlot = 1, hardwood = 2 }  -- bit values; a reader ignores bits it does not know
W.MAJOR = 0                    -- a reader refuses a record of another major version
local LIMIT = 16777216

local function whole(n) return type(n) == "number" and n == n and n % 1 == 0 end
local function int(n) return math.tointeger(n) or n end

function W.sum(version, bits, slotRev)
    return (version * 3 + bits * 5 + slotRev * 7 + W.STAMP) % 65521 + 1
end

-- version = { major, minor, patch }; features = { ammoSlot = true, ... }; slot = index or nil; rev 0..4095.
-- Returns the location and scale vectors, or nil and why.
function W.encode(version, features, slot, rev)
    local major, minor, patch = version[1], version[2], version[3]
    for _, n in ipairs({ major, minor, patch }) do
        if not whole(n) or n < 0 or n > 255 then return nil, "bad version" end
    end
    local bits = 0
    for name, on in pairs(features or {}) do
        local bit = W.FEATURES[name]
        if not bit then return nil, "unknown feature " .. tostring(name) end
        if on then bits = bits | bit end
    end
    slot = slot == nil and W.NO_SLOT or slot
    if not whole(slot) or slot < 0 or slot > W.NO_SLOT then return nil, "bad slot" end
    rev = rev or 0
    if not whole(rev) or rev < 0 or rev > 4095 then return nil, "bad revision" end
    local v = major * 65536 + minor * 256 + patch
    local sr = slot + 4096 * rev
    return { X = W.STAMP, Y = v, Z = bits }, { X = sr, Y = W.sum(v, bits, sr), Z = W.STAMP }
end

-- Returns { version = {major, minor, patch}, features = {ammoSlot = bool}, ammoSlot = index or nil,
-- revision = n }, or nil: nil means "no Palatable here, stay vanilla".
function W.decode(loc, scale)
    if type(loc) ~= "table" and type(loc) ~= "userdata" then return end
    if type(scale) ~= "table" and type(scale) ~= "userdata" then return end
    local n = { loc.X, loc.Y, loc.Z, scale.X, scale.Y, scale.Z }
    for i = 1, 6 do
        if not whole(n[i]) or n[i] < 0 or n[i] >= LIMIT then return end
        n[i] = int(n[i])
    end
    if n[1] ~= W.STAMP or n[6] ~= W.STAMP then return end
    if n[5] ~= W.sum(n[2], n[3], n[4]) then return end
    local major = n[2] // 65536
    if major ~= W.MAJOR then return end
    local slot, rev = n[4] % 4096, n[4] // 4096
    local on = n[3] & W.FEATURES.ammoSlot ~= 0
    return {
        version = { major, (n[2] // 256) % 256, n[2] % 256 },
        features = { ammoSlot = on and slot ~= W.NO_SLOT, hardwood = n[3] & W.FEATURES.hardwood ~= 0 },
        ammoSlot = (on and slot ~= W.NO_SLOT) and slot or nil,
        revision = rev,
    }
end

-- Our record among the components of an actor (the game state), or nil. `class` is the loaded SceneComponent
-- class object. K2_GetComponentsByClass returns a Lua array of RemoteUnrealParam on loader 2281fa31: item:get().
function W.read(actor, class)
    local ok, list = pcall(function() return actor:K2_GetComponentsByClass(class) end)
    if not ok or type(list) ~= "table" then return end
    for _, item in ipairs(list) do
        local c = item.get and item:get() or item
        if c ~= nil and c:IsValid() then
            local record = W.decode(c.RelativeLocation, c.RelativeScale3D)
            if record then return record, c end
        end
    end
end

return W
