-- Use the native work rate for a countdown. When only sampled progress is
-- available, display a rounded estimate to avoid false precision.
assert(type(CancelDelayedAction) == "function", "the craft time needs a UE4SS loader with CancelDelayedAction")
assert(type(os) == "table" and type(os.time) == "function", "the craft time needs os.time from the loader's Lua")
local helpers = require("UEHelpers")
local Palished = require("palished")
local UI = "/Game/Pal/Blueprint/UI/"
local INDICATOR = UI .. "CovertItemMenu/StatusIndicator/WBP_ConvertItemStatusIndicator.WBP_ConvertItemStatusIndicator_C"
local INFO = UI .. "UserInterface/InGame/CampInfo/WBP_PalCraftInfo.WBP_PalCraftInfo_C"
local PROGRESS = INDICATOR .. ":OnReflectWorkProgress"
local COUNT = INFO .. ":SetProductNum"
local EVERY = 250   -- Poll in ms to catch whole-second transitions.
local MIN = 6       -- Minimum sample span in seconds.
local WINDOW = 45   -- Rolling history in seconds.
local STALL = 10    -- Expire silent panels.
local STILL = 6     -- Hide stalled progress.
local DOUBT = 3     -- Ignore brief queue mismatches.
local COAST = 4     -- Allow a short gap in samples.
local SLIP = 1.5    -- Ignore small clock corrections.
local TRUST = 0.2   -- Relative error allowed for the native rate.
local WAIT = 10     -- Seconds of disagreement before switching rates.
local JUMP = 0.5    -- Queue change in crafts.
local LOOSE = 3     -- Timing tolerance for uneven work strokes.
local LONGEST = 360000 -- Hide estimates over 100 hours.
local GAP = "  "
local told = false
local valid, log = Palished.valid, Palished.log

-- Require a margin before switching estimates to avoid flicker.
local STEPS = {{57.5, 5}, {570, 60}, {3450, 300}, {10350, 900}, {35100, 1800}, {LONGEST, 3600}}
local function tell(seconds, shown, unsure)
    if seconds >= LONGEST then return nil end
    local step
    for _, range in ipairs(STEPS) do
        if seconds < range[1] then step = range[2] break end
    end
    local value = math.max(1, math.floor(seconds / step + 0.5)) * step
    if shown then
        local middle, margin = (value + shown.value) / 2, seconds * unsure
        if value == shown.value or value > shown.value and seconds < middle + margin
            or value < shown.value and seconds > middle - margin then return shown end
    end
    local text
    if step == 5 then
        text = ("~%d s"):format(value)
    elseif value < 3600 then
        text = ("~%d min"):format(value // 60)
    else
        local minutes = value // 60 % 60
        text = minutes == 0 and ("~%d h"):format(value // 3600) or ("~%d h %02d"):format(value // 3600, minutes)
    end
    return {value = value, text = text}
end

local function clock(seconds)
    seconds = math.max(0, math.floor(seconds + 0.5))
    if seconds >= LONGEST then return nil end
    local minutes = seconds // 60 % 60
    if seconds < 3600 then return ("%d:%02d"):format(minutes, seconds % 60) end
    return ("%d:%02d:%02d"):format(seconds // 3600, minutes, seconds % 60)
end

-- Strip only the time suffix, including leftovers from a previous run.
local SHAPES = {"~%d+ s", "~%d+ min", "~%d+ h", "~%d+ h %d%d", "%d+:%d%d", "%d+:%d%d:%d%d"}
local function own(text)
    while true do
        local game
        for _, shape in ipairs(SHAPES) do
            game = text:match("^(.-)" .. GAP .. shape .. "$")
            if game then break end
        end
        if not game then return text end
        text = game
    end
end
local function paint(panel)
    local label = panel.widget.Text_MaxItemNum
    if not valid(label) then return end
    local now = label:GetText():ToString()
    local game = own(now)
    local wanted = panel.words and game ~= "" and game .. GAP .. panel.words or game
    if wanted ~= now then label:SetText(helpers.GetKismetTextLibrary():Conv_StringToText(wanted)) end
end

local function words(panel, t)
    if panel.till then return clock(panel.till - math.min(t, panel.moved + COAST)) end
    return panel.shown and panel.shown.text
end

-- Missing work data returns nil. A stopped bench returns false.
local function craft(work)
    local seconds
    pcall(function()
        local need, speed = work.RequiredWorkAmount, work.ReplicatedWorkAmountBySec
        if type(need) == "number" and type(speed) == "number" and need > 0 then seconds = speed > 0 and need / speed end
    end)
    return seconds
end

-- Only a finite queue has an ETA.
local function queue(model)
    local crafts = model:GetRemainCreateNum()
    if type(crafts) ~= "number" or crafts <= 0 or model:IsProductNumInfinite(crafts) then return nil end
    return crafts
end

-- Drop old samples until the midpoint agrees with the current work rate.
local function pace(points)
    if #points < 2 then return end
    while true do
        local first, last = points[1], points[#points]
        local span = last.t - first.t
        if span < MIN or first.left <= last.left then return nil end
        local speed = (first.left - last.left) / span
        local middle = points[(#points + 1) // 2]
        if math.abs(first.left - speed * (middle.t - first.t) - middle.left) <= speed * LOOSE then return speed, 1 / span end
        table.remove(points, 1)
    end
end

local function readPrediction(work)
    return work:GetRemainWorkPredicateTime()
end

local function predicted(work)
    local ok, seconds = pcall(readPrediction, work)
    if ok and type(seconds) == "number" then return seconds end
end

local function restart(panel, left, t)
    panel.points, panel.pace, panel.doubt = left and {{t = t, left = left, due = 0}} or {}, nil, nil
end

local function say(panel, t)
    local now = words(panel, t)
    if now ~= panel.words then
        panel.words = now
        paint(panel)
    end
end

local function update(panel, t)
    if t - panel.at > STALL or t < panel.at then
        panel.shown, panel.till = nil, nil
        say(panel, t)
        return false
    end
    if panel.till then say(panel, t) end
    return true
end

local loop = require("craft_loop")("time", EVERY, os.time, update)

-- Queue size and progress replicate separately. Wait before trusting a jump.
local function record(panel, t, left, game)
    panel.read, panel.moved = left, t
    local points = panel.points
    local last = points[#points]
    if not left or not last then
        restart(panel, left, t)
        return left
    end

    local known = game or panel.pace
    local elapsed = t - last.t
    local expected = last.left - (known or 0) * elapsed
    local slack = math.max(JUMP, (known or 0) * LOOSE)
    if left - expected > slack or (known and expected - left > slack) then
        panel.doubt = panel.doubt or t
        if t - panel.doubt < DOUBT then return math.max(0, expected) end
        restart(panel, left, t)
    else
        panel.doubt = nil
        points[#points + 1] = {t = t, left = left, due = last.due + (game or 0) * elapsed}
        while #points > 2 and t - points[2].t >= WINDOW do table.remove(points, 1) end
    end
    return left
end

-- Fall back to the sampled pace only after sustained disagreement.
local function trustedRate(panel, t, game)
    local points = panel.points
    local unsure
    panel.pace, unsure = pace(points)
    if game and panel.pace then
        local first, newest = points[1], points[#points]
        local made, due = first.left - newest.left, newest.due - first.due
        if math.abs(made - due) > made * math.max(TRUST, 2 * unsure) then
            panel.odd = panel.odd or t
            if t - panel.odd < WAIT then return game end
            return nil, unsure
        end
    end
    panel.odd = nil
    return game, unsure
end

local function measure(panel, model, work, t)
    local rate = work:GetProgressRate()
    if type(rate) ~= "number" or rate ~= rate then return end
    rate = math.max(0, math.min(1, rate))
    local crafts = queue(model)
    local left = crafts and crafts - rate
    local still = left and left == panel.read
    if still and t - panel.moved < STILL then return end

    local each = craft(work)
    local game = each and 1 / each
    if still then restart(panel, left, t)
    else left = record(panel, t, left, game) end
    local unsure
    game, unsure = trustedRate(panel, t, game)
    local report = panel.pace and not told
    local active = left and not still and each ~= false
    local own = (active and game or report) and predicted(work)
    if not active then
        panel.till, panel.shown = nil, nil
    elseif game then
        -- Accept the native estimate only when it agrees with progress.
        local after = math.max(0, math.ceil(left) - 1)
        local now = (left - after) * each
        if own and math.abs(own - now) <= math.max(2, now / 4) then now = own end
        local till = t + now + after * each
        if panel.till and math.abs(till - panel.till) < SLIP then till = panel.till end
        panel.till, panel.shown = till, nil
    else
        panel.till = nil
        panel.shown = panel.pace and tell(left / panel.pace, panel.shown, unsure) or nil
    end
    panel.words = words(panel, t)
    paint(panel)

    if report then
        told = true
        log(("Craft time: first pace measured, %.1f s per craft (the game's own fields say %s; "
            .. "for the craft in progress the game predicts %s, the measure %.0f s)")
            :format(1 / panel.pace, each and ("%.1f s"):format(each) or "nothing",
                own and ("%d s"):format(own) or "nothing", (1 - rate) / panel.pace))
    end
end

local function newPanel(info)
    return {widget = info, points = {}}
end

local sample = loop.guard(function(context, progress)
    local indicator, work = context:get(), progress and progress:get()
    if not valid(indicator) or not valid(work) then return end
    local info = indicator.WBP_PalCraftInfo
    if not valid(info) then return end
    local panel = loop.get(info, newPanel)
    if not panel then return end
    local t = os.time()
    panel.widget, panel.at = info, t
    if panel.second ~= t then
        panel.second = t
        local model = indicator.Model
        if valid(model) then
            panel.model = model
            measure(panel, model, work, t)
        end
    end
end)

-- SetProductNum overwrites the countdown with the native count.
local rewritten = loop.guard(function(context)
    local info = context:get()
    if not valid(info) then return end
    local panel = loop.get(info)
    if not panel then return end
    panel.widget = info
    if not valid(panel.model) or not queue(panel.model) then panel.shown, panel.till, panel.words = nil, nil, nil end
    paint(panel)
end)

return function(later)
    RegisterLoadMapPreHook(loop.reset)
    local hooks = Palished.hooks()
    local function hook()
        local progress = hooks.bind(PROGRESS, sample)
        return hooks.bind(COUNT, rewritten) and progress
    end
    -- The indicator loads both widget classes.
    Palished.watch(INDICATOR, later, hook)
    log("Loaded: craft time; reads the game's own progress and pace and writes one text only")
end
