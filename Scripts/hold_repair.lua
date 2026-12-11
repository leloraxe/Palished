-- Hold the repair key to repair a structure, instead of pressing it again and again.
-- The game sends one RequestRepair_ToServer (20 % of the piece's HP, free, no cooldown) for each press of the repair
-- interaction, from OnTriggerInteract of the piece's PalMapObjectModel (indicator type 0x34, Repair). This module rides
-- the game's own press and release for that indicator: when a repair interaction starts on a piece, it remembers the
-- piece; after the game's own first repair it sends the same request, through the same network component, every
-- 450 ms while the interaction is held. It stops on the release (OnEndTriggerInteract of that piece, whatever its
-- indicator type), when the piece is at full HP, when its model is gone, when another piece starts, after 100 calls,
-- and when a map loads. Never a key bind: reload and the bench's R and Ctrl+R (main.lua) are not touched, and only
-- the repair indicator ever makes a server call.
-- The option "toggle interact" (keyboard or pad) makes the game keep an interaction on until the next press, so
-- the release is not the end of the hold: then the loop polls whether the game's key is still down (the "Reload"
-- action of the key config, main and secondary key, in the keyboard's map and the pad's map together, because the
-- option does not tell which device the player is on; IsInputKeyDown on the player controller) and ends when all of
-- them are up; when that key cannot be read, no loop starts and the game's own single repair stays as it is. The log says
-- which of the two is at work.
-- The server needs nothing: it accepts any rate and refuses a repair at full HP. Written from the exe and the
-- Blueprints, not yet seen in game: the log names each event the first time it fires with the repair indicator.
local helpers = require("UEHelpers")
local Palished = require("palished")
local CLASS = "/Script/Pal.PalMapObjectModel"
local EVENTS = {"OnStartTriggerInteract", "OnTriggerInteract", "OnTriggeringInteract", "OnEndTriggerInteract"}
local OPTIONS = "/Script/Pal.Default__PalUtility"
local REPAIR = 0x34   -- EPalInteractiveObjectIndicatorType::Repair
local PERIOD = 450    -- ms between two requests of a held repair
local MAX_CALLS = 100 -- a hold that never ends and never fills the HP stops here (45 s)
local ACTION = "Reload" -- the key config's action for the repair key (PK: R); a wrong name only means no loop in toggle mode
local RETRY = {1000, 5000, 20000} -- ms after load: when the model's functions are looked for

local held = nil          -- {model, address, name, calls, toggle, keys}: the piece being repaired
local generation = 0      -- a pending tick of an older loop sees another number and does nothing
local told = {}           -- log lines that are said once
local controller = nil    -- the player controller, asked again when it is gone
local hooks = {}          -- event name -> true once its hook is in
local ended = {}          -- model address -> true after an End and until the next Start (a Trigger after its End is no press)
local startSeen = false   -- OnStartTriggerInteract has fired with the repair indicator: only then is "Trigger after End" refused
local valid = Palished.valid
local function log(s) Palished.log("Hold repair: " .. tostring(s)) end
local function once(key, s) if not told[key] then told[key] = true; log(s) end end
local function read(fn)
    local ok, value = pcall(fn)
    if ok then return value end
end
local function hex(n) return string.format("0x%x", n) end
local function round(n) return string.format("%d", math.floor(n + 0.5)) end

local function health(model)
    local current, max = read(function() return model.Hp.CurrentValue end), read(function() return model.Hp.MaxValue end)
    if type(current) == "number" and type(max) == "number" and current == current and max == max then return current, max end
end
local function hpText(model)
    if not valid(model) then return "HP ?" end
    local current, max = health(model)
    return current and "HP " .. round(current) .. "/" .. round(max) or "HP ?"
end
local function pieceName(model)
    local name = read(function() return model.BuildObjectId:ToString() end)
    return type(name) == "string" and name or "?"
end
-- the piece's instance id as the plain record the request takes; nil when it is unreadable or zero
local function instance(model)
    local id = read(function() return {A = model.InstanceId.A, B = model.InstanceId.B, C = model.InstanceId.C, D = model.InstanceId.D} end)
    if id and type(id.A) == "number" and (id.A ~= 0 or id.B ~= 0 or id.C ~= 0 or id.D ~= 0) then return id end
end
local function isLocal(pc) return valid(pc) and read(function() return pc:IsLocalController() end) == true end
-- the local player's controller: the helper's first one when it is local (UEHelpers also hands back a remote player's on a
-- host or co-op world), else the local one among all of them (looked for once per world), else the helper's
local function player()
    if not valid(controller) then
        local found = read(helpers.GetPlayerController)
        found = valid(found) and found or nil
        if found and not isLocal(found) then
            local all = read(function() return FindAllOf("PlayerController") end)
            for _, pc in ipairs(type(all) == "table" and all or {}) do
                if isLocal(pc) then found = pc; break end
            end
        end
        controller = found
    end
    return controller
end

local function stop(why, mapLoad)
    local h = held
    if not h then return end
    held = nil
    log("stopped (" .. why .. ") piece " .. h.name .. ", " .. (mapLoad and "HP ?" or hpText(h.model)) .. ", " .. h.calls .. " calls")
end

-- Which option makes the game keep an interaction on: "keyboard", "pad", both or nil (also nil when it cannot be read).
local function toggleOption(model)
    local sub = read(function() return StaticFindObject(OPTIONS):GetOptionSubsystem(model) end)
    if not valid(sub) then once("option", "toggle-interact option unreadable, taken as off"); return nil, nil end
    local keyboard = read(function() return sub.KeyboardSettings.bIsToggleInteract end) == true
    local pad = read(function() return sub.PadSettings.bIsToggleInteract end) == true
    if keyboard and pad then return "keyboard+pad", sub end
    return (keyboard and "keyboard") or (pad and "pad") or nil, sub
end
-- The FName of each key bound to the repair action, from the keyboard's mappings and the pad's together (each read on
-- its own: one that cannot be read does not hide the other).
local function boundKeys(sub)
    local keys = {}
    for _, maps in ipairs({"MouseAndKeyboardActionMappings", "GamePadActionMappings"}) do
        pcall(function()
            sub.KeyConfigSettings[maps]:ForEach(function(key, value)
                if key:get():ToString() ~= ACTION then return end
                local pair = value:get()
                for _, field in ipairs({"MainKey", "SecondaryKey"}) do
                    local name = pair[field].KeyName
                    if name:ToString() ~= "None" then keys[#keys + 1] = name end
                end
            end)
        end)
    end
    if #keys > 0 then return keys end
end
local function keyDown(pc, keys)
    for _, name in ipairs(keys) do
        if read(function() return pc:IsInputKeyDown({KeyName = name}) end) == true then return true end
    end
    return false
end

local function tick(mine, later)
    local h = held
    if mine ~= generation or not h then return end
    if not valid(h.model) then return stop("model gone") end
    local current, max = health(h.model)
    if current and current >= max then return stop("full HP") end
    local pc = player()
    if not pc then return stop("no player controller") end
    if h.toggle and not keyDown(pc, h.keys) then return stop("key released") end
    if h.calls >= MAX_CALLS then return stop("call cap " .. MAX_CALLS) end
    local id = instance(h.model)
    if not id then return stop("instance id unreadable") end
    local sent, err = pcall(function() pc.Transmitter.MapObject:RequestRepair_ToServer(id) end)
    if not sent then return stop("request failed: " .. tostring(err)) end
    h.calls = h.calls + 1
    later(PERIOD, function() tick(mine, later) end)
end

local function begin(model, later)
    if not valid(model) then return end
    local address = model:GetAddress()
    if held then
        if held.address == address then return end -- the loop of this piece is running
        stop("another piece")
    end
    local id = instance(model)
    if not id then return once("noid", "not started: the piece's instance id is unreadable or zero") end
    local current, max = health(model)
    if current and current >= max then return once("full", "not started: the piece is at full HP") end
    local name = pieceName(model)
    if name == "None" or name == "" then return once("nobuild", "not started: not a player-built piece (no build object id)") end
    local option, sub = toggleOption(model)
    local keys
    if not option and not hooks.OnEndTriggerInteract then
        return once("noend", "not started: the release hook (OnEndTriggerInteract) is not in, nothing would end the hold")
    end
    if option then
        keys = boundKeys(sub)
        if not keys then
            return once("nokey", "not started: toggle-interact is on (" .. option .. ") and the " .. ACTION
                .. " key cannot be read; the game's single repair per press stays")
        end
    end
    held = {model = model, address = address, name = name, calls = 0, toggle = option ~= nil, keys = keys}
    generation = generation + 1
    log("started on " .. name .. ", " .. hpText(model) .. ", " .. (option
        and "toggle-interact is on (" .. option .. "): the " .. ACTION .. " key is polled, " .. #keys .. " key(s)"
        or "the game's press and release decide"))
    local mine = generation
    later(PERIOD, function() tick(mine, later) end)
end

return function(later)
    assert(type(RegisterHook) == "function", "hold repair needs RegisterHook")
    local function indicator(param) return read(function() return param:get() end) end
    local function name(model) return valid(model) and pieceName(model) or "?" end
    local function install(event)
        local path = CLASS .. ":" .. event
        local ok, pre, post -- declared first: the callback hands them back to UnregisterHook
        ok, pre, post = pcall(RegisterHook, path, function(context, _, kind)
            if event == "OnEndTriggerInteract" then
                local model = read(function() return context:get() end)
                if not valid(model) then return end
                local address = read(function() return model:GetAddress() end)
                if not address then return end
                ended[address] = true
                local mine = held and held.address == address
                -- until both kinds of release were said, even one with no hold running is read: the try shows what fires
                if mine or not (told[event] and told[event .. "/other"]) then
                    local type_ = indicator(kind)
                    local line = event .. " seen with " .. (type_ == REPAIR and "the repair indicator" or "indicator " .. tostring(type_ and hex(type_)))
                    once(event .. (type_ == REPAIR and "" or "/other"), line .. ", piece " .. name(model) .. (mine and "" or " (no hold of it running)"))
                end
                if not mine then return end
                if held.toggle then return once("toggle-end", "release ignored: toggle-interact is on, the key decides") end
                return stop("released")
            end
            if event == "OnTriggeringInteract" and told[event] then return end
            if indicator(kind) ~= REPAIR then return end
            local model = read(function() return context:get() end)
            if not valid(model) then return end
            once(event, event .. " seen with the repair indicator, piece " .. name(model))
            local address = read(function() return model:GetAddress() end)
            if event == "OnStartTriggerInteract" then
                startSeen = true
                if address then ended[address] = nil end
            elseif event == "OnTriggerInteract" and startSeen and address and ended[address] then
                -- a Trigger after the End of the same press (if the game sends one on release) is no new press
                return once("late-trigger", "OnTriggerInteract came after the release with no new start, piece " .. name(model) .. ": no hold started")
            end
            if event == "OnTriggeringInteract" then -- it fires on every frame of a hold: its line is said, its hook goes
                if type(UnregisterHook) == "function" then
                    later(100, function() pcall(UnregisterHook, path, pre, post) end)
                end
                return
            end
            begin(model, later)
        end)
        if ok then hooks[event] = true else log("no hook on " .. event .. ": " .. tostring(pre)) end
        return ok
    end
    local function hookAll(attempt)
        local missing = 0
        for _, event in ipairs(EVENTS) do
            if not hooks[event] then
                local fn = read(function() return StaticFindObject(CLASS .. ":" .. event) end)
                if not (valid(fn) and install(event)) then missing = missing + 1 end
            end
        end
        if missing > 0 then
            if RETRY[attempt + 1] then later(RETRY[attempt + 1] - RETRY[attempt], function() hookAll(attempt + 1) end)
            else log("gave up: " .. missing .. " of the model's four interaction functions not hooked (not found, or the hook was refused)") end
        else
            log("hooked " .. #EVENTS .. " interaction events of the map object model")
        end
    end
    later(RETRY[1], function() hookAll(1) end)
    RegisterLoadMapPreHook(function() stop("map load", true); controller = nil; ended = {} end) -- handles of the world being left (JEU.md)
    log("Loaded: hold the repair key on a structure to repeat the repair every " .. PERIOD .. " ms")
end
