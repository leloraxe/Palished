-- server.lua: when Palished's server part starts, beside Palatable or not, on a dedicated server or not, with a fake engine.
-- Run: lua tests/test_server.lua ./
local root = assert(arg[1], "usage: lua tests/test_server.lua <mod folder>/")
package.path = root .. "Scripts/?.lua;" .. package.path
local checks = 0
local function check(ok, what) checks = checks + 1; if not ok then error("FAILED: " .. what, 2) end end

local logs, jobs, loops, hooks = {}, {}, {}, {}
print = function(s) logs[#logs + 1] = tostring(s):gsub("\n$", "") end
ExecuteInGameThreadWithDelay = function(ms, fn) jobs[#jobs + 1] = { ms = ms, fn = fn } end
LoopInGameThreadWithDelay = function(ms, fn) loops[#loops + 1] = { ms = ms, fn = fn } end
RegisterLoadMapPreHook = function(fn) hooks[#hooks + 1] = fn end
local function logged(pattern) local n = 0 for _, l in ipairs(logs) do if l:find(pattern) then n = n + 1 end end return n end
local function run() local list = jobs; jobs = {}; for _, j in ipairs(list) do j.fn() end end

local S = dofile(root .. "Scripts/server.lua")

-- A fake file system: a set of paths that open.
local function fs(paths, texts)
    return function(path)
        if paths[path] or (texts and texts[path]) then
            local text = texts and texts[path] or ""
            return { close = function() end, read = function() return text end }
        end
    end
end

-- 1. Palatable beside: its enabled.txt, or an enabled line in mods.txt; a disabled or commented line is not it
do
    local mods = "C:/game/Pal/Binaries/Win64/ue4ss/Mods/"
    check(S.palatableBeside(mods, fs({ [mods .. "Palatable/enabled.txt"] = true })), "enabled.txt")
    check(S.palatableBeside(mods, fs({}, { [mods .. "mods.txt"] = "Keybinds : 1\r\nPalatable : 1\r\n" })), "mods.txt line")
    check(not S.palatableBeside(mods, fs({}, { [mods .. "mods.txt"] = "Palatable : 0\n; Palatable : 1\n" })), "off or commented")
    check(not S.palatableBeside(mods, fs({})), "nothing")
    local win = "C:\\game\\Mods\\"
    check(S.palatableBeside(win, fs({ [win .. "Palatable\\enabled.txt"] = true })), "Windows separators")
end

-- 2. A dedicated server: the server's executable a few folders above the mod; the client's is not it
do
    local root_ = "Z:/srv/Pal/Binaries/Win64/ue4ss/Mods/Palished"
    check(S.dedicated(root_, fs({ ["Z:/srv/Pal/Binaries/Win64/PalServer-Win64-Shipping-Cmd.exe"] = true })), "server exe found")
    check(not S.dedicated(root_, fs({ ["Z:/srv/Pal/Binaries/Win64/Palworld-Win64-Shipping.exe"] = true })), "client exe: not a server")
    local deep = "Z:/srv/Pal/Binaries/Win64/ue4ss/Mods/NativeMods/UE4SS/Mods/Palished"
    check(S.dedicated(deep, fs({ ["Z:/srv/Pal/Binaries/Win64/PalServer-Win64-Shipping.exe"] = true })), "deeper mod folder")
    check(not S.dedicated(nil, fs({})), "no root")
    local win = "Z:\\srv\\Pal\\Binaries\\Win64\\ue4ss\\Mods\\Palished"
    check(S.dedicated(win, fs({ ["Z:\\srv\\Pal\\Binaries\\Win64\\PalServer-Win64-Shipping.exe"] = true })), "Windows separators")
end

-- 3. Settings: Palished's switches to the modules' tables
do
    local s = S.settings({ missedSpheres = true, ammoSlot = true, ammoExtraSlot = false })
    check(s.spheres.enabled and not s.spheres.roll and s.spheres.waitMs == 100 and s.ammoSlot.enabled and not s.ammoSlot.extraSlot, "mapped")
end

-- 4. Start: off when both are off; off beside Palatable; else the three modules, the ammo slot offered before the link starts
do
    check(select(2, S.start({ missedSpheres = false, ammoSlot = false }, "/x/Mods/Palished")):find("off in config", 1, true), "both off")
    local mods = "/tmp/palished-test-mods-" .. tostring(os.time()) .. "/"
    os.execute("mkdir -p '" .. mods .. "Palatable'")
    local f = io.open(mods .. "Palatable/enabled.txt", "w"); f:close()
    local on, why = S.start({ missedSpheres = true, ammoSlot = true }, mods .. "Palished")
    check(on == false and why:find("Palatable is enabled", 1, true), "stands down beside Palatable")
    check(#jobs == 0 and #loops == 0 and #hooks == 0, "and starts nothing")
    -- Palatable's spheres turned off in its config.lua: Palished runs the spheres alone, never the ammo slot or the link
    f = io.open(mods .. "Palatable/config.lua", "w"); f:write("return { spheres = { enabled = false, roll = false } }"); f:close()
    local seen = {}
    package.loaded["server_spheres"] = function() return { start = function() seen[#seen + 1] = "spheres" return true end } end
    package.loaded["server_ammo"] = function() return { start = function() seen[#seen + 1] = "ammo" return false end } end
    package.loaded["server_link"] = function() return { offer = function() end, start = function() seen[#seen + 1] = "link" return true end } end
    on = S.start({ missedSpheres = true, ammoSlot = true, ammoExtraSlot = true }, mods .. "Palished")
    check(on == true and logged("keeps the ammo slot and its link; its config.lua turns off missed spheres, so Palished runs them") == 1, "spheres taken over")
    run()
    check(table.concat(seen, ",") == "spheres,ammo", "spheres on, the ammo module told off, no link: " .. table.concat(seen, ","))
    check(logged("Server part loaded: missed spheres on, ammo slot off, Pal beds off, Pal rescue off %(") == 1, "loaded line, the beds and the rescue Palatable's")
    -- Palatable's beds turned off too: Palished runs both; with Palished's own beds off, only the spheres
    f = io.open(mods .. "Palatable/config.lua", "w"); f:write("return { spheres = { enabled = false }, bedSnap = { enabled = false, distance = 150 } }"); f:close()
    package.loaded["server_beds"] = function(E) check(E.settings.beds.enabled and E.settings.beds.confirmSweeps == 2, "the beds get their settings")
        return { start = function() seen[#seen + 1] = "beds" return true end } end
    seen = {}
    on = S.start({ missedSpheres = true, ammoSlot = true, bedSnap = true }, mods .. "Palished")
    check(on == true and logged("its config.lua turns off missed spheres and Pal beds, so Palished runs them") == 1, "both taken over")
    run()
    check(table.concat(seen, ",") == "spheres,ammo,beds", "spheres and beds: " .. table.concat(seen, ","))
    f = io.open(mods .. "Palatable/config.lua", "w"); f:write("return { spheres = { enabled = true }, bedSnap = { enabled = false } }"); f:close()
    on = S.start({ missedSpheres = true, ammoSlot = true, bedSnap = true }, mods .. "Palished")
    check(on == true and logged("its config.lua turns off Pal beds, so Palished runs them") == 1, "the beds alone taken over")
    run()
    on, why = S.start({ missedSpheres = true, ammoSlot = true, bedSnap = false }, mods .. "Palished")
    check(on == false and why:find("Palatable is enabled", 1, true), "Palished's beds off, Palatable's spheres on: nothing for Palished")
    -- the rescue: Palatable keeps it unless its config.lua turns its rescue off; then Palished runs it, with Palatable's numbers
    package.loaded["server_rescue"] = function(E) local r = E.settings.rescue
        check(r.enabled and r.sweepSeconds == 5 and r.stuckSeconds == 45 and r.buriedSeconds == 10 and r.cooldownSeconds == 120
            and r.maxPerWindow == 3 and r.windowSeconds == 600 and r.restSeconds == 3600 and r.spawnRadius == 250
            and r.spreadRadius == 600 and r.remoteDistance == 1500 and r.moveTolerance == 100, "the rescue gets Palatable's numbers")
        return { start = function() seen[#seen + 1] = "rescue" return true end } end
    on, why = S.start({ missedSpheres = true, ammoSlot = true, bedSnap = true, stuckPals = true }, mods .. "Palished")
    check(on == true and logged("its config.lua turns off Pal beds, so Palished runs them") == 2, "Palatable's rescue on: Palished takes only the beds")
    run()
    f = io.open(mods .. "Palatable/config.lua", "w"); f:write("return { spheres = { enabled = false }, bedSnap = { enabled = false }, rescue = { enabled = false } }"); f:close()
    seen = {}
    on = S.start({ missedSpheres = true, ammoSlot = true, bedSnap = true, stuckPals = true }, mods .. "Palished")
    check(on == true and logged("its config.lua turns off missed spheres, Pal beds and Pal rescue, so Palished runs them") == 1, "all three taken over")
    run()
    check(table.concat(seen, ",") == "spheres,ammo,beds,rescue", "spheres, beds and rescue: " .. table.concat(seen, ","))
    f = io.open(mods .. "Palatable/config.lua", "w"); f:write("return { rescue = { enabled = false } }"); f:close()
    on = S.start({ missedSpheres = true, ammoSlot = true, bedSnap = true, stuckPals = true }, mods .. "Palished")
    check(on == true and logged("its config.lua turns off Pal rescue, so Palished runs them") == 1, "the rescue alone taken over")
    run()
    on, why = S.start({ missedSpheres = true, ammoSlot = true, bedSnap = true, stuckPals = false }, mods .. "Palished")
    check(on == false and why:find("Palatable is enabled", 1, true), "Palished's rescue off, the rest Palatable's: nothing for Palished")
    package.loaded["server_beds"], package.loaded["server_rescue"] = nil, nil
    -- a Palatable config without the off switch, or unreadable: Palatable keeps the spheres
    f = io.open(mods .. "Palatable/config.lua", "w"); f:write("return { spheres = { roll = true } }"); f:close()
    check(S.palatableRuns(mods, "spheres") == true, "no enabled = false: Palatable runs them")
    check(S.palatableRuns(mods, "bedSnap") == true, "no bedSnap table: Palatable runs its beds, as its default")
    check(S.palatableRuns(mods, "rescue") == true, "no rescue table: Palatable runs its rescue, as its default")
    f = io.open(mods .. "Palatable/config.lua", "w"); f:write("return {"); f:close()
    check(S.palatableRuns(mods, "spheres") == true, "unreadable: Palatable runs them")
    check(S.palatableRuns(mods, "spheres", function() return function() return { spheres = { enabled = false } } end end) == false, "read off")
    os.remove(mods .. "Palatable/config.lua")
    os.remove(mods .. "Palatable/enabled.txt"); os.remove(mods .. "Palatable"); os.remove(mods)
    hooks, jobs = {}, {}

    local order = {}
    package.loaded["server_spheres"] = function(E) check(E.settings.spheres.enabled and E.version[1] == 0, "spheres get settings and the link version")
        return { start = function() order[#order + 1] = "spheres" return true end } end
    package.loaded["server_link"] = function(E) return { offers = {}, start = function() order[#order + 1] = "link" return true end,
        offer = function() end } end
    package.loaded["server_beds"] = function(E) return { start = function() order[#order + 1] = "beds" return true end } end
    package.loaded["server_rescue"] = function(E) check(E.settings.rescue.enabled, "the rescue gets its switch")
        return { start = function() order[#order + 1] = "rescue" return true end } end
    package.loaded["server_ammo"] = function(E) check(E.link and E.link.offer, "the ammo slot gets the link")
        check(E.settings.ammoSlot.extraSlot == true, "and the extra slot")
        return { start = function() order[#order + 1] = "ammo" return true end } end
    on = S.start({ missedSpheres = true, ammoSlot = true, ammoExtraSlot = true, bedSnap = true, stuckPals = true }, "/nowhere/Mods/Palished")
    check(on == true and #hooks == 1, "started, map hook in")
    check(#order == 0, "nothing before the game thread")
    run()
    check(table.concat(order, ",") == "spheres,ammo,link,beds,rescue", "spheres, ammo, link, beds, then the rescue")
    check(logged("^%[Palished%] Server part loaded: missed spheres on, ammo slot on, link on, Pal beds on, Pal rescue on %(") == 1, "the loaded line")
    -- the beds alone keep the part on; the rescue alone too
    check(S.start({ missedSpheres = false, ammoSlot = false, bedSnap = true }, "/nowhere/Mods/Palished") == true, "the beds alone: on")
    run()
    check(S.start({ missedSpheres = false, ammoSlot = false, stuckPals = true }, "/nowhere/Mods/Palished") == true, "the rescue alone: on")
    run()
    local off, why = S.start({}, "/nowhere/Mods/Palished")
    check(off == false and why == "missed spheres, ammo slot, Pal beds and Pal rescue are off in config.lua", "all off: said")
    package.loaded["server_beds"], package.loaded["server_rescue"] = nil, nil

    -- the ammo slot off: no link; a module that fails to start is said, the others run
    order = {}
    package.loaded["server_spheres"] = function() return { start = function() error("boom") end } end
    package.loaded["server_ammo"] = function() return { start = function() order[#order + 1] = "ammo" return true end } end
    S.start({ missedSpheres = true, ammoSlot = false }, "/nowhere/Mods/Palished")
    run()
    check(table.concat(order, ",") == "ammo", "the ammo module is asked (it says off itself), no link")
    check(logged("missed spheres could not start: .*boom") == 1 and logged("Server part loaded: missed spheres FAILED, ammo slot on, Pal beds off, Pal rescue off %(each") == 1, "failure said")
end

-- 5. main.lua on a dedicated server: the server part only, and no UEHelpers (a server's loader often has no shared folder)
do
    for _, name in ipairs({ "server", "server_spheres", "server_ammo", "server_link", "server_ammo_extra", "server_beds", "server_rescue", "settings" }) do package.loaded[name] = nil end
    package.preload["UEHelpers"] = function() error("UEHelpers asked for on a dedicated server") end
    local realOpen = io.open
    io.open = function(path, mode)
        if path:find("PalServer%-Win64%-Shipping%-Cmd%.exe$") then return { close = function() end } end
        return realOpen(path, mode)
    end
    local keys = 0
    RegisterKeyBind = function() keys = keys + 1 end
    NotifyOnNewObject = function() error("a screen watched on a dedicated server") end
    RegisterHook = function() error("a hook on a dedicated server") end
    FindAllOf = function() return {} end
    logs, jobs = {}, {}
    local abs = root:sub(1, 1) == "/" and root or (os.getenv("PWD") .. "/" .. root:gsub("^%./", ""))
    local ok, err = pcall(dofile, abs .. "Scripts/main.lua")
    io.open = realOpen
    check(ok, "main.lua loads: " .. tostring(err))
    check(logged("Dedicated server: only the server part runs here") == 1 and keys == 0, "only the server part")
    run()
    check(logged("Server part loaded: missed spheres on, ammo slot on, link on, Pal beds on, Pal rescue on") == 1, "its five modules start")
end

print = io.write
io.write(checks .. " checks passed\n")
