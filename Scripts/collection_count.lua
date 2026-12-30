-- Pickup flags survive statue spending. Mimog has no world flags, so add spent
-- rewards to the current balance. The counters follow the native money row.
local Palished = require("palished")
local valid, live, child, Visibility = Palished.valid, Palished.live, Palished.child, Palished.Visibility
local log, once = Palished.logger()
local INVENTORY = "/Game/Pal/Blueprint/UI/UserInterface/MainMenu/InventoryEquipment/WBP_InventoryEquipment.WBP_InventoryEquipment_C"
local MONEY = "/Game/Pal/Blueprint/UI/UserInterface/MainMenu/WBP_MainMenu_Money.WBP_MainMenu_Money_C"
-- Both UpdateMoney and its delegate overwrite cloned labels.
local WRITES = {MONEY .. ":UpdateMoney", MONEY .. ":WBP_MainMenu_Money_AutoGenFunc"}
-- Easy Bulk Storage: this hides the money and the stats one by one, and shows them back.
local TOGGLE = INVENTORY .. ":ToggleQuickStackPanel"
local UTILITY = "/Script/Pal.Default__PalUtility"
local WIDGETS = "/Script/UMG.Default__WidgetBlueprintLibrary"
local OPERATION = "/Script/Pal.Default__PalCharacterStatusOperation"
local RANKS = "/Game/Pal/DataTable/Player/DT_PlayerStatusRankMasterDataTable.DT_PlayerStatusRankMasterDataTable"
local Collections = require("collections")
local EFFIGIES, MIMOG, NOTES = Collections.relics, Collections.mimog, Collections.notes
local ORDER = {MIMOG.texture}
for i = 2, #EFFIGIES do ORDER[i] = EFFIGIES[i].texture end

-- Align the grid between the stats and money edges.
local WIDTH, COLUMNS = 290, 3
local LINES = {all = 5, compact = 2}
local ROW, GAP = 27, 6 -- GAP between boxes and between the grid and the money
local CELL = (WIDTH - (COLUMNS - 1) * GAP) / COLUMNS
local ICON, FONT = 25, 14 -- the money's are 30 and 16: "30/30" then fits beside its picture in a third
-- Cap the font so 30/30 fits beside the icon.
local FONT_MOST, COUNT_X = 16, -4
-- Raise stats just enough to clear the counters without obscuring buff timers.
local STATS_TOP, STATS_HEIGHT, RAISE = 288, 380, 40
-- Remove the button padding to keep Cancel aligned with Enhance Stats.
local PANEL = 40
local WHITE = {R=1, G=1, B=1, A=1}
-- Only animate the compact row during fades.
local HOLD, FADE, TICK, AWAY = 3.0, 0.25, 50, 500
local turn = 1 -- the kind the compact box shows, kept from one opening to the next
local later -- inventory work scoped to the current world
local font = FONT -- the counts' size for the window being made
local settings = {} -- main.lua's settings (collectionCount: "all", "compact" or "off")

local current = {} -- Current window and its counter widgets.
local utility, widgets, failure
local costs -- Statue costs by kind and rank.
-- Cache pictures per world to avoid repeating asset lookups on every inventory open.
local pictures = {}
local missing = {} -- Missing textures stay skipped until world travel.
local note -- False means unavailable. Nil means the picture has yet to load.
local operation
-- Prepare assets and hooks outside Setup to avoid freezing the game thread.
local inHook = false
local loads = 0 -- effigy pictures the engine had let go and that were loaded again, for the timing line
local clock = os.clock -- wall time in seconds in the game's runtime, for the timing line
local function ms(seconds) return math.floor(seconds * 1000 + 0.5) end
local function asset(path)
    local o = StaticFindObject(path)
    if not valid(o) then o = LoadAsset(path) end
    if valid(o) then return o end
end

local function picked(flags)
    local n = 0
    flags.Items:ForEach(function(_, element)
        if element:get().Value == true then n = n + 1 end
    end)
    return n
end

-- Spent effigies come from the cost of each completed statue rank.
local unread -- why the rank table could not be read, when it could not
local function readCosts()
    local ranks = asset(RANKS)
    assert(ranks, "Unavailable: " .. RANKS)
    local read = {}
    ranks:ForEachRow(function(_, row)
        local k = row.RelicType
        read[k] = read[k] or {}
        read[k][row.Rank] = row.RequiredRelicNum
    end)
    costs = read
end
local function obtained(context, record, kind)
    assert(costs, unread or "the rank table is not read yet")
    local kept = record:GetRelicPossessNumByType(kind)
    operation = valid(operation) and operation or StaticFindObject(OPERATION)
    local rank = operation:GetCurrentStatusRankByRelicTypeForLocalPlayer(context, kind)
    local spent = 0
    for r = 1, rank do
        local cost = costs[kind] and costs[kind][r]
        assert(cost, "No cost for rank " .. r .. " of effigy kind " .. kind)
        spent = spent + cost
    end
    return kept + spent, kept, spent, rank
end

-- Wait for the record to replicate. A missing Mimog count is distinct from zero.
local function counts(context)
    local record = utility:GetLocalRecordData(context)
    if not valid(record) then return end
    local effigies = {}
    for i, e in ipairs(EFFIGIES) do effigies[i] = picked(record[e.flag]) end
    local mimog, detail
    local ok, err = pcall(function()
        local n, kept, spent, rank = obtained(context, record, MIMOG.kind)
        local all, lkept, lspent = obtained(context, record, 0)
        mimog = n
        detail = "Mimog " .. kept .. " kept + " .. spent .. " spent (rank " .. rank .. ") = " .. n
            .. "; Lifmunk the same way: " .. lkept .. " kept + " .. lspent .. " spent = " .. all
            .. ", picked up " .. effigies[1]
    end)
    if not ok then once("Collection: Mimog count unavailable, its box shows ?: " .. tostring(err)) end
    return effigies, picked(record.NoteObtainForInstanceFlag), mimog, detail
end

-- Exclude the native money row even if an address was reused.
local function ours(widget)
    if not valid(widget) or widget:GetFName():ToString() == "WBP_MainMenu_Money" then return end
    local address = widget:GetAddress()
    for _, r in ipairs(current) do
        if valid(r.widget) and r.widget:GetAddress() == address then return r end
    end
end

local function guard(fn)
    local ok, err = pcall(fn)
    if not ok and failure ~= tostring(err) then
        failure = tostring(err)
        log("ERROR collection count: " .. failure)
    end
end

-- Restore counts after a native money update.
local function after(context)
    guard(function()
        local r = ours(context:get())
        if r then r.widget.Text_Money:SetText(FText(r.shown)) end
    end)
end

-- Follow the money row during bulk storage.
local function follow(context)
    guard(function()
        local window = context:get()
        if not valid(window) or window:GetAddress() ~= current.window then return end
        local money = window.WBP_MainMenu_Money
        if not valid(money) then return end
        local seen = money:GetVisibility()
        for _, r in ipairs(current) do
            if valid(r.widget) then r.widget:SetVisibility(seen) end
        end
    end)
end

-- A reclaimed texture may pass IsValid. Check its name and class.
local function keep(tex)
    local ok, name, class = pcall(function() return tex:GetFName():ToString(), tex:GetClass():GetAddress() end)
    if ok then return {tex = tex, name = name, class = class} end
end
local function kept(k)
    if not (k and valid(k.tex)) then return end
    local ok, same = pcall(function() return k.tex:GetFName():ToString() == k.name and k.tex:GetClass():GetAddress() == k.class end)
    if ok and same then return k.tex end
end
local function effigyPicture(path)
    local tex = kept(pictures[path])
    if tex then return tex end
    if inHook or missing[path] then return end
    loads = loads + 1
    tex = LoadAsset(path)
    pictures[path] = valid(tex) and keep(tex) or nil
    if pictures[path] then return tex end
    missing[path] = true
    once("Collection: picture not found, its box shows the count alone: " .. path)
end

-- Reimport the note icon if the engine released it.
local function notePicture(context)
    if note then
        local tex = kept(note)
        if tex then return tex end
    end
    if inHook or note == false then return end
    note = false
    local file = Palished.modFile("Icons", Collections.noteIcon)
    local tex, why = Palished.importPicture(context, file)
    if tex then note = keep(tex) or false; return note and tex or nil end
    once(why == "absent" and "Collection: collection-note.png not found next to the scripts (" .. tostring(file) .. ")"
        or "Collection: the engine refused " .. file)
end

-- Column and line start at the top left. Span is measured in columns.
local NOTE = {} -- a box's picture is the notes' one
local function box(window, money, lines, column, line, span, tex, white, shown, picture)
    local copy = widgets:Create(window, money:GetClass(), utility:GetLocalPlayerController(window))
    assert(valid(copy) and valid(copy.Text_Money), "Could not create a collection box")
    local inner = copy.Text_Money:GetParent()
    local coin = valid(inner) and child(inner, "IconMoney")
    assert(coin, "No coin in the money row")
    local r = {widget=copy, shown=shown, coin=coin, picture=picture, white=white, dressed=tex ~= nil or picture == nil}
    current[#current + 1] = r
    local place, slot = money.Slot, money:GetParent():AddChildToCanvas(copy)
    local _, top, right = Palished.edges(place) -- the money's right edge and top
    local align = place:GetAlignment()
    local width = span * CELL + (span - 1) * GAP
    local left = right - WIDTH + column * (CELL + GAP)
    local y = top - (lines - line) * (ROW + GAP)
    slot:SetAnchors(place:GetAnchors())
    slot:SetAlignment(align)
    slot:SetSize({X=width, Y=ROW})
    slot:SetPosition({X=left + align.X * width, Y=y + align.Y * ROW})
    slot:SetZOrder(place:GetZOrder())
    copy:SetVisibility(money:GetVisibility())
    local text = copy.Text_Money
    text.Font.Size = font
    text:SetFont(text.Font)
    if font > FONT then text.Slot:SetPosition({X=COUNT_X, Y=0}) end
    text:SetText(FText(shown))
    coin.Slot:SetSize({X=ICON, Y=ICON})
    if not tex then
        coin:SetVisibility(Visibility.Collapsed)
        return r, coin
    end
    coin:SetBrushFromTexture(tex, false)
    if white then coin:SetColorAndOpacity(WHITE) end
    return r, coin
end

-- Pause hidden rows. Stop if another inventory replaces this window.
local function cycle(window, r, coin, items)
    local token = {}
    current.cycle = token
    local class = Palished.classOf(window)
    local text = r.widget.Text_Money
    local function paint(alpha) coin:SetRenderOpacity(alpha); text:SetRenderOpacity(alpha) end
    local function put()
        local it = items[turn]
        r.shown = it.text
        text:SetText(FText(it.text))
        local tex = effigyPicture(it.picture)
        r.picture, r.dressed = it.picture, tex ~= nil
        if not tex then coin:SetVisibility(Visibility.Collapsed); return end
        coin:SetBrushFromTexture(tex, false)
        coin:SetColorAndOpacity(WHITE)
        coin:SetVisibility(Visibility.SelfHitTestInvisible)
    end
    local function step() turn = turn % #items + 1; put() end
    local since, swapped, away = clock(), false, false
    local tick
    local function after(delay) later(delay, function() guard(tick) end) end
    -- Round up so the hold lasts its full duration.
    local function sleep(t) return t < HOLD and math.max(TICK, math.ceil((HOLD - t) * 1000 - 0.001)) or TICK end
    tick = function()
        if current.cycle ~= token then return end
        if not Palished.hasClass(window, class) then current.cycle = nil; return end -- destroyed, its memory another object's
        if not window:IsVisible() then away = true; after(AWAY); return end -- closed or put aside: no widget touched
        if not valid(r.widget) or not valid(coin) then return end
        if away then away = false; since, swapped = clock(), false; paint(1) end -- the same screen shown again
        if not r.widget:IsVisible() then
            since, swapped = clock(), false
            paint(1)
            after(AWAY)
            return
        end
        local t = clock() - since
        if t >= HOLD then -- the opacity falls to 0 at the swap, HOLD + FADE, then rises back to 1
            local over = t >= HOLD + 2 * FADE
            if not over and t >= HOLD + FADE and not swapped then step(); swapped = true end
            paint(math.min(1, math.abs(t - HOLD - FADE) / FADE))
            if over then since, swapped, t = clock(), false, 0 end
        end
        after(sleep(t))
    end
    if turn > #items then turn = 1 end
    put(); paint(1)
    after(sleep(0))
end

-- Move the stats and their buttons together.
local function room(window, money, mode)
    local wide = money.Slot:GetSize()
    if mode == "compact" then
        if wide.X ~= WIDTH then money.Slot:SetSize({X=WIDTH, Y=wide.Y}) end
        return true
    end
    local stats = window.Canvas_StatusPoint
    local slot = valid(stats) and stats.Slot
    local list = window.VerticalBox_StatusPointButton
    local panel = valid(list) and child(list, "CanvasPanel_62")
    local pad = panel and panel.Slot
    if not valid(slot) or not valid(pad) then return false end
    local at, size, gap = slot:GetPosition(), slot:GetSize(), pad.Padding.Top
    local moved = at.Y == STATS_TOP - RAISE and size.Y == STATS_HEIGHT - PANEL and gap == 0
    if not moved and (at.Y ~= STATS_TOP or size.Y ~= STATS_HEIGHT or gap ~= PANEL) then return false end
    if not moved then
        slot:SetPosition({X=at.X, Y=at.Y - RAISE})
        slot:SetSize({X=size.X, Y=size.Y - PANEL})
        local p = pad.Padding
        pad:SetPadding({Left=p.Left, Top=0, Right=p.Right, Bottom=p.Bottom})
    end
    if wide.X ~= WIDTH then money.Slot:SetSize({X=WIDTH, Y=wide.Y}) end
    return true
end

-- Keep native tooltips above the new rows.
local HOVERS = {"WBP_MainMenu_PalSkillInfo", "WBP_MainMenu_PalSkillInfo_SameAccessoryNotice"}
local function above(window, money)
    local canvas, depth = money:GetParent(), money.Slot:GetZOrder()
    for _, name in ipairs(HOVERS) do
        local hover = window[name]
        local parent = valid(hover) and hover:GetParent()
        if valid(parent) and parent:GetAddress() == canvas:GetAddress() and hover.Slot:GetZOrder() <= depth then
            hover.Slot:SetZOrder(depth + 1)
        end
    end
end

-- Restore missing pictures on the next tick, outside the hook.
local function dress(window)
    for _, r in ipairs(current) do
        if not r.dressed and valid(r.coin) then
            local tex
            if r.picture == NOTE then tex = notePicture(window) else tex = effigyPicture(r.picture) end
            r.dressed = true
            if tex then
                r.coin:SetBrushFromTexture(tex, false)
                if r.white then r.coin:SetColorAndOpacity(WHITE) end
                r.coin:SetVisibility(Visibility.SelfHitTestInvisible)
            end
        end
    end
end
local function undressed()
    for _, r in ipairs(current) do if not r.dressed then return true end end
    return false
end

-- Prepare dependencies on a timer before Setup needs them.
local hooks = Palished.hooks()
local spent = 0 -- the last preparing's time, for the timing line
local function prepare(window)
    local mode = settings.collectionCount
    if failure or (mode ~= "all" and mode ~= "compact") then return end
    for _, path in ipairs(WRITES) do hooks.bind(path, after) end
    hooks.bind(TOGGLE, follow)
    if costs == nil and not unread then
        local ok, err = pcall(readCosts)
        if not ok then unread = tostring(err) end
    end
    if valid(window) then notePicture(window) end
    if mode == "all" then
        for _, e in ipairs(EFFIGIES) do effigyPicture(e.texture) end
        effigyPicture(MIMOG.texture)
    else -- compact shows Lifmunk and one kind at a time: the cycle's step loads each next one
        effigyPicture(EFFIGIES[1].texture)
        effigyPicture(ORDER[turn] or ORDER[1])
    end
end
local function timedPrepare(window)
    local t = clock()
    loads = 0
    prepare(window)
    spent = clock() - t
end
-- Pictures can arrive one tick later.
local function prepared()
    return hooks[WRITES[1]] and hooks[WRITES[2]] and hooks[TOGGLE] and (costs ~= nil or unread ~= nil)
end

local function show(window, since)
    if failure or not live(window) then return end
    local mode = settings.collectionCount
    if mode ~= "all" and mode ~= "compact" then -- "off": the inventory as the game makes it
        current = {} -- an earlier window's boxes let go, and its compact box's timer with them
        return
    end
    utility = utility or StaticFindObject(UTILITY)
    widgets = widgets or StaticFindObject(WIDGETS)
    local money = window.WBP_MainMenu_Money
    if not valid(money) or not valid(money.Slot) then return end
    -- already done for this window (the 600 ms pass after the 100 ms one)
    local canvas = money:GetParent()
    if current.window == window:GetAddress() and valid(current[1] and current[1].widget)
        and current[1].widget:GetParent():GetAddress() == canvas:GetAddress() then
        if not inHook then dress(window) end
        return
    end
    local t0 = clock()
    font = math.min(math.max(FONT, Palished.minFontSize(window)), FONT_MOST)
    local effigies, notes, mimog, detail = counts(window)
    if not effigies then return end
    local t1 = clock()
    if not room(window, money, mode) then
        once("Collection: the stats box is not where this build of the game puts it; no room, nothing shown")
        return
    end
    current = {window=window:GetAddress()}
    local sum, world, kinds = 0, 0, {}
    for i, e in ipairs(EFFIGIES) do
        sum, world = sum + effigies[i], world + e.total
        kinds[#kinds + 1] = e.stat .. " " .. effigies[i] .. "/" .. e.total
    end
    local tr = clock()
    local notePic, found = notePicture(window), {}
    local t2 = clock()
    for i, e in ipairs(EFFIGIES) do
        if i == 1 or mode == "all" then found[i] = effigyPicture(e.texture) end
    end
    local mimogPicture = mode == "all" and effigyPicture(MIMOG.texture)
    local t3 = clock()
    local lines = LINES[mode]
    -- top line: the notes, then Lifmunk over the two other thirds
    box(window, money, lines, 0, 0, 1, notePic, false, notes .. "/" .. NOTES, NOTE)
    box(window, money, lines, 1, 0, COLUMNS - 1, found[1], true, effigies[1] .. "/" .. EFFIGIES[1].total, EFFIGIES[1].texture)
    -- Mimog, then the other kinds in the game's order
    local items = {{picture=ORDER[1], text=mimog and tostring(mimog) or "?"}}
    for i = 2, #EFFIGIES do items[#items + 1] = {picture=ORDER[i], text=effigies[i] .. "/" .. EFFIGIES[i].total} end
    if mode == "compact" then -- one box under the top line, the whole width, from kind to kind
        local r, coin = box(window, money, lines, 0, 1, COLUMNS, nil, true, items[1].text)
        cycle(window, r, coin, items)
    else -- three to a line
        local pictureOf = {[MIMOG.texture] = mimogPicture}
        for i = 2, #EFFIGIES do pictureOf[EFFIGIES[i].texture] = found[i] end
        for n, it in ipairs(items) do
            box(window, money, lines, (n - 1) % COLUMNS, 1 + (n - 1) // COLUMNS, 1, pictureOf[it.picture], true, it.text,
                it.picture)
        end
    end
    above(window, money)
    local t4 = clock()
    log("Collection (" .. mode .. "): effigies " .. sum .. "/" .. world .. ", notes " .. notes .. "/" .. NOTES .. ", Mimog "
        .. (mimog or "?") .. " (" .. table.concat(kinds, ", ") .. ")")
    if detail then log("Collection: " .. detail) end
    log("Collection: built in " .. ms(t4 - t0) .. " ms, " .. ms(t0 - since) .. " ms after the window was made"
        .. " (record " .. ms(t1 - t0) .. ", room " .. ms(tr - t1) .. ", notes picture " .. ms(t2 - tr)
        .. ", effigy pictures " .. ms(t3 - t2) .. ", boxes " .. ms(t4 - t3) .. ")"
        .. (inHook and "; in the game's own call" or "; on a timer pass, after preparing " .. ms(spent) .. " ms with "
            .. loads .. " pictures loaded again"))
end

return function(timer, shared, lifecycle)
    local inventory = lifecycle or require("inventory")(timer)
    later, settings = inventory.later, shared or {collectionCount = "all"}
    local function guarded(window, since)
        local ok, err = pcall(function()
            if not inHook then timedPrepare(window) end
            show(window, since)
        end)
        if not ok and failure ~= tostring(err) then
            failure = tostring(err)
            log("ERROR collection count, off until the game restarts: " .. failure)
        end
    end
    -- Retry late records and pictures after Setup.
    local born = {} -- screen address -> when its creation notice came, for the timing line
    local function opened(window)
        if not valid(window) then return end
        local since = born[window:GetAddress()] or clock()
        if not prepared() then -- not ready yet (no timer pass since the game started): the next tick, outside the call
            later(0, function() guarded(window, since) end)
            return
        end
        inHook = true
        guarded(window, since)
        inHook = false
        if undressed() then later(0, function() guarded(window, since) end) end
    end
    local function draw(window)
        guarded(window, born[window:GetAddress()] or clock())
    end
    inventory.subscribe({
        name = "collection count", Construct = opened, Setup = opened,
        forget = function()
            pictures, missing, note, current, operation, born = {}, {}, nil, {}, nil, {}
        end,
        notice = function(window) born[window:GetAddress()] = clock() end,
        pass100 = draw, pass600 = draw, scan = draw,
    })
    if not lifecycle then inventory.start() end
    local world = 0
    for _, e in ipairs(EFFIGIES) do world = world + e.total end
    log("Loaded: effigies of each kind and notes picked up, out of the world's " .. world .. " and " .. NOTES
        .. ", and Mimog effigies obtained, above the money in the inventory (" .. tostring(settings.collectionCount) .. ")")
end
