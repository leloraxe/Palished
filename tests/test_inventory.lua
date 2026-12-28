-- Shared equipment-window lifecycle, with no engine or assets required.
local root = arg[1] or './'
package.path = root .. 'Scripts/?.lua;' .. package.path
local factory = require('inventory')
local PATH = '/Game/Pal/Blueprint/UI/UserInterface/MainMenu/InventoryEquipment/WBP_InventoryEquipment.WBP_InventoryEquipment_C'
local function environment()
    local e = {jobs = {}, hooks = {}, tries = {}, callbacks = {}, notices = 0, scans = 0, windows = {}, logs = {}}
    print = function(s) e.logs[#e.logs + 1] = s end
    RegisterLoadMapPreHook = function(fn) assert(not e.travel); e.travel = fn end
    NotifyOnNewObject = function(path, fn)
        assert(path == PATH); e.notices = e.notices + 1; e.notify = fn
    end
    RegisterHook = function(path, fn)
        assert(path == PATH .. ':Construct' or path == PATH .. ':Setup')
        e.tries[path] = (e.tries[path] or 0) + 1
        assert(not e.callbacks[path] or e.callbacks[path] == fn, 'stable callback on retry')
        e.callbacks[path] = fn
        if e.missing then error('not loaded') end
        assert(not e.hooks[path], 'one successful hook'); e.hooks[path] = fn
    end
    FindAllOf = function(class)
        assert(class == 'WBP_InventoryEquipment_C'); e.scans = e.scans + 1; return e.windows
    end
    e.service = factory(function(ms, fn) e.jobs[#e.jobs + 1] = {ms = ms, fn = fn} end)
    function e.run(ms)
        local jobs = e.jobs; e.jobs = {}
        for _, job in ipairs(jobs) do
            if job.ms == ms then job.fn() else e.jobs[#e.jobs + 1] = job end
        end
    end
    return e
end
-- Disabled consumers create no subscriptions. Starting an empty lifecycle does nothing.
local e = environment(); e.service.start()
assert(e.notices == 0 and #e.jobs == 0)
-- Every enabled combination preserves registration order, one scan and both hooks.
for mask = 1, 7 do
    e = environment()
    local seen, order = {}, {}
    for i, name in ipairs({'ammo', 'layout', 'collection'}) do
        if mask & (1 << (i - 1)) ~= 0 then
            order[#order + 1] = name
            local subscriber = {name = name}
            for _, event in ipairs({'notice', 'Construct', 'Setup', 'pass100', 'pass600', 'initial', 'scan'}) do
                subscriber[event] = function(window)
                    assert(e.service.inHook == (event == 'Construct' or event == 'Setup'))
                    assert(window ~= nil)
                    seen[#seen + 1] = name .. ':' .. event
                end
            end
            e.service.subscribe(subscriber)
        end
    end
    e.service.start(); e.service.start()
    assert(e.notices == 1 and #e.jobs == 1 and e.jobs[1].ms == 1000)
    local window = {}; e.windows = {window}
    local function expect(event)
        assert(#seen == #order)
        for i, name in ipairs(order) do assert(seen[i] == name .. ':' .. event) end
        seen = {}
    end
    e.notify(window); expect('notice')
    for _, event in ipairs({'Construct', 'Setup'}) do
        e.hooks[PATH .. ':' .. event]({get = function() return window end}); expect(event)
        assert(not e.service.inHook)
    end
    e.run(100); expect('pass100'); e.run(600); expect('pass600')
    e.run(1000)
    assert(#seen == #order * 2)
    for i, name in ipairs(order) do
        assert(seen[i] == name .. ':initial' and seen[i + #order] == name .. ':scan')
    end
    assert(e.scans == 1 and e.tries[PATH .. ':Construct'] == 1 and e.tries[PATH .. ':Setup'] == 1)
    e.service.subscribe({name = 'late', Setup = function() seen = {'late'} end})
    e.service.start(); e.hooks[PATH .. ':Setup']({get = function() return window end})
    assert(seen[1] == 'late' and e.notices == 1 and #e.jobs == 2, 'reused Setup schedules just the two shared passes')
end
-- Old objects may still be valid. A reset drops old passes, including a nested
-- next-frame callback, without dropping the startup scan or the new window.
do
    local env = environment()
    local calls = {}
    local function record(w) calls[#calls+1] = w end
    env.service.subscribe({name='travel', pass100=record, pass600=record, scan=record,
        forget=function() record('reset') end})
    env.service.start()
    env.notify('old')
    env.service.later(0,function() env.service.later(0,function() record('old nested') end) end)
    env.run(0)
    env.travel()
    env.windows={'new'}
    env.notify('new')
    env.run(0);env.run(100);env.run(600);env.run(1000)
    assert(table.concat(calls,',')=='reset,new,new,new' and env.scans==1)
end

-- Failure in one subscriber never prevents later subscribers, on hooks or timers.
e = environment()
local reached = {}
local broken, healthy = {name = 'broken'}, {name = 'healthy'}
for _, event in ipairs({'notice', 'Construct', 'Setup', 'pass100', 'pass600', 'initial', 'scan'}) do
    broken[event] = function() error('expected failure') end
    healthy[event] = function() reached[event] = (reached[event] or 0) + 1 end
end
e.service.subscribe(broken); e.service.subscribe(healthy); e.service.start()
e.windows = {{}, {}}
e.notify(e.windows[1]); e.run(100); e.run(600); e.run(1000)
for _, event in ipairs({'Construct', 'Setup'}) do
    e.hooks[PATH .. ':' .. event]({get = function() return e.windows[1] end})
end
for event in pairs(healthy) do
    if event ~= 'name' then assert(reached[event] == (event == 'scan' and 2 or 1)) end
end
assert(not e.service.inHook and #e.logs == 8)
-- A newly allocated window can reuse the last one's address before 100 ms.
do
    local env, calls = environment(), {}
    local function record(w) calls[#calls+1]=w end
    env.service.subscribe({name='reuse',pass100=record,pass600=record})
    env.service.start()
    local function address() return 12 end
    local old, fresh = {GetAddress=address}, {GetAddress=address}
    env.notify(old);env.notify(fresh)
    env.hooks[PATH..':Setup']({get=function() return fresh end})
    env.run(100);env.run(600)
    assert(#calls==2 and calls[1]==fresh and calls[2]==fresh,'only the new window owns retries')
end
-- Missing functions get six attempts at most; late arrival uses the same callbacks.
e = environment(); e.missing = true; e.service.subscribe({name = 'one'}); e.service.start()
for _ = 1, 10 do e.notify({}); e.run(100); e.run(600) end
e.run(1000)
assert(e.tries[PATH .. ':Construct'] == 6 and e.tries[PATH .. ':Setup'] == 6)
e = environment(); e.missing = true; e.service.subscribe({name = 'one'}); e.service.start()
e.run(1000); e.missing = false; e.notify({}); e.run(100)
assert(e.tries[PATH .. ':Construct'] == 2 and e.tries[PATH .. ':Setup'] == 2)
io.stdout:write('inventory: all checks pass\n')
