-- Base panel: the Pal bed count leaves out the Pals that never sleep.
-- The game's panel (WBP_IngameMenu_Task_Simple, "Set Camp Pal and Bed Num") writes "beds/Pals" for every Pal of the
-- base, in red with "Pals without Pal beds will get stressed!" when the Pals outnumber the beds. Two kinds of Pal never
-- sleep, so they need no bed: an Insomnia Pal (the game's IsNocturnal(), true for that passive only, seen in game on
-- 2026-11-28; its text: "Does not sleep and continues to work even at night"), and a Dark Pal (its species carries the
-- Nocturnal flag, read with the game's GetNocturnal; in DT_PalMonsterParameter that flag is on every Dark Pal and on
-- no other; PK, 2026-11-28: "dark = No sleep"). After the game's "Set Pal Slots", this writes "beds/Pals that sleep",
-- and takes the red and the warning away when the beds are enough.
-- The write is the game's own function, "Set Camp Pal and Bed Num" (nowPalNum, maxPalNum, BedNum: three integers), called
-- with the Pals that sleep: it picks the text, the font material and the warning by the game's own rule, so no material
-- is looked up here. It also writes the panel's Pals count, which is put back.
-- Only when the base has a Pal that never sleeps.
local PATH = "/Game/Pal/Blueprint/UI/UserInterface/IngameMenu/Task/WBP_IngameMenu_Task_Simple.WBP_IngameMenu_Task_Simple_C"
local HOOK = PATH .. ":Set Pal Slots"
local UTILITY = "/Script/Pal.Default__PalUtility"
local SET = "Set Camp Pal and Bed Num"

local hooked, failure, last, database = false, nil, nil
local told = {} -- character id -> true once its line is in the log
local night = {} -- character id -> its species' Nocturnal flag
local function valid(o) return o and o:IsValid() end
local function log(s) print("[Palished] " .. tostring(s) .. "\n") end

local function species(id, context)
    if night[id] == nil then
        if not valid(database) then database = StaticFindObject(UTILITY):GetDatabaseCharacterParameter(context) end
        night[id] = database:GetNocturnal(FName(id)) == true
    end
    return night[id]
end

-- Pals in the slots, and how many of them never sleep. The log names each kind of Pal once, with both answers, so a
-- game session shows which Pals were left out.
local function count(slots, context)
    local all, awake = 0, 0
    slots:ForEach(function(_, element)
        local slot = element:get()
        if not valid(slot) or slot:IsEmpty() then return end
        local handle = slot:GetHandle()
        local pal = valid(handle) and handle:TryGetIndividualParameter() or nil
        if not valid(pal) then return end
        all = all + 1
        local id = pal:GetCharacterID():ToString()
        local insomnia, dark = pal:IsNocturnal() == true, species(id, context)
        if insomnia or dark then awake = awake + 1 end
        if not told[id] then
            told[id] = true
            log("Beds: " .. id .. ((insomnia or dark) and " never sleeps" or " sleeps") .. " (Insomnia "
                .. tostring(insomnia) .. ", night species " .. tostring(dark) .. ")")
        end
    end)
    return all, awake
end

local function rewrite(panel, slots, max, beds)
    local all, awake = count(slots, panel)
    if awake == 0 then return end -- the game's count is already right
    local sleepers = all - awake
    -- The game's function counts the Pals shown in the top line too: that text is kept and put back.
    local pals = panel.Text_PalNum:GetText()
    local ok, err = pcall(function() panel[SET](panel, sleepers, max, beds) end)
    panel.Text_PalNum:SetText(pals)
    if not ok then error(err, 0) end
    local line = beds .. "/" .. sleepers .. " (" .. awake .. " of " .. all .. " Pals never sleep)"
    if line ~= last then last = line; log("Beds: " .. line) end
end

local function after(context, slots, max, beds)
    local ok, err = pcall(function()
        local panel = context:get()
        if not valid(panel) then return end
        rewrite(panel, slots:get(), max:get(), beds:get())
    end)
    if not ok and failure ~= tostring(err) then
        failure = tostring(err)
        log("ERROR bed count: " .. failure)
    end
end

return function(later)
    RegisterLoadMapPreHook(function() database = nil end) -- the handle of the world being left (JEU.md)
    local tries = 0
    local function hook()
        -- RegisterHook looks the function up itself (a Blueprint function exists only after its package has loaded) and
        -- throws when it is missing, so one lookup of the /Game path (about 17 ms, JEU.md), not two. A try that fails
        -- leaves the loader a reference to the callback, hence a few tries only.
        if hooked or tries >= 6 then return end
        tries = tries + 1
        hooked = pcall(RegisterHook, HOOK, after)
    end
    NotifyOnNewObject(PATH, function()
        -- The class exists once its first object does: the hook goes in now, before that object's first call, so that
        -- the first panel of a session is drawn in the game's frame too (PK, 2026-12-10: "load up" against the
        -- vanilla's instant). Tried only until hooked (RegisterHook looks up the /Game path: about 17 ms, JEU.md).
        pcall(hook)
        if not hooked then later(100, hook) end
    end)
    -- A mod loaded in the middle of a game finds the function already there (one second after load: see main.lua).
    later(1000, hook)
    log("Loaded: base bed count leaves out the Pals that never sleep (Insomnia, Dark Pals)")
end
