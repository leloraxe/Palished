-- Replicated work samples arrive at uneven intervals. Interpolate only the
-- display up to the latest sample, finishing a turn before starting the next.
assert(type(CancelDelayedAction) == "function", "the craft ring needs a UE4SS loader with CancelDelayedAction")
local Palished = require("palished")
local INFO = "/Game/Pal/Blueprint/UI/UserInterface/InGame/CampInfo/WBP_PalCraftInfo.WBP_PalCraftInfo_C"
local HOOK = INFO .. ":SetWorkProgressRate"
local TICK = 33     -- ms
local FIRST = 8     -- Initial sample interval in ticks.
local SLACK = 1.25  -- Allow for late packets.
local LONG = 120    -- Idle timeout in ticks.
local FAST = 2      -- Treat samples this close as one refresh.
local CLOSE = 3     -- Leave sustained fast updates to native easing.
local REACH = 1.5   -- Rises from completion that count as a lap.
local SAME = 0.0005 -- Ignore subpixel changes.

local now, pace = 0, nil
local valid, log = Palished.valid, Palished.log

local function position(ring)
    local done = (now - ring.start) / ring.span
    if done >= 1 then return ring.to end
    return ring.from + (ring.to - ring.from) * done
end

local function draw(ring, again)
    local x = position(ring)
    local value = ring.lap and x >= 1 and x - 1 or x
    if again or value ~= ring.drawn then
        -- Set both endpoints to bypass native interpolation.
        local calculator = ring.widget.GaugeInterpolationCalculator
        calculator.CurrentValue = value
        calculator.TargetValue = value
        ring.drawn = value
    end
end

local function retarget(ring, rate)
    local x, lap = position(ring), false
    if ring.lap then
        if x >= 1 then x = x - 1 else lap = true end
    end
    local rise = rate - ring.sample
    if rise > 0 then ring.rise = rise
    elseif ring.sample + ring.rise * REACH >= 1 then lap = true end
    ring.sample = rate
    ring.free = ring.gap ~= nil and ring.gap <= FAST
    if ring.free then x, lap = rate, false
    elseif not lap and rate < x then x = rate end -- started over with no item finished: no turn to complete
    ring.from, ring.to, ring.lap = x, lap and 1 + rate or rate, lap
    ring.start, ring.span = now, math.min(LONG, math.max(1, (ring.gap or pace or FIRST) * SLACK))
    if not ring.free then draw(ring, true) end
end

local function nextTick()
    now = now + 1
    return now
end

local function update(ring, tick)
    if tick - ring.at > LONG then return false end
    if not ring.free then draw(ring) end
    return true
end

local function newRing(info, rate)
    local gauge = info.CircularGauge_Progress
    if not valid(gauge) then return end
    local shown = gauge.GaugeInterpolationCalculator.CurrentValue
    if math.abs(rate - shown) < SAME then return end
    return {widget = gauge, sample = shown, rise = 0, close = 0,
        from = shown, to = shown, lap = false, start = now, span = 1}
end

local loop = require("craft_loop")("ring", TICK, nextTick, update)
local sample = loop.guard(function(context, rate)
    local info = context:get()
    if type(rate) ~= "number" then rate = rate:get() end
    if not valid(info) or type(rate) ~= "number" or rate ~= rate then return end
    rate = math.max(0, math.min(1, rate))
    local ring = loop.get(info, newRing, rate)
    if not ring then return end
    if rate == ring.sample then
        if not ring.free then draw(ring, true) end
        return
    end
    if ring.at then
        local gap = now - ring.at
        if gap > FAST then
            ring.gap, ring.close = ring.gap and ring.gap > FAST and (ring.gap + gap) / 2 or gap, 0
            pace = ring.gap
        else
            ring.close = ring.close + 1
            if ring.close >= CLOSE then ring.gap = gap end
        end
    end
    ring.at = now
    retarget(ring, rate)
end)

return function(later)
    RegisterLoadMapPreHook(loop.reset)
    local hooks = Palished.hooks()
    Palished.watch(INFO, later, function() return hooks.bind(HOOK, sample) end)
    log("Loaded: smooth craft ring; follows the game's own progress and writes the ring only")
end
