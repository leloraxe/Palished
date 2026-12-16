-- Inventory: the effigies of each kind and the notes the player has picked up, out of all the world holds.
-- Picked up: the player's own record, read as the game's Statue of Power menu reads it (PalUtility:GetLocalRecordData).
-- It keeps one flag per effigy picked up, in one list per kind of effigy (RelicObtainForInstanceFlag_<kind>), and one
-- per note (NoteObtainForInstanceFlag). Spending effigies at the statue does not take a flag away.
-- Totals: the effigies and notes placed on the world map, counted in the game's files (see EFFIGIES and NOTES below).
-- Mimog effigies are not picked up in the world but given for the Pals caught, so they have no flag and no total:
-- their box shows how many were obtained, the ones kept plus the ones spent at the statue (see obtained below).
-- Boxes above the money, made from the game's own money row (WBP_MainMenu_Money) so they look the same: the effigy's
-- own item picture where the coin is, "picked/total" where the money is. Three displays, collectionCount in
-- config.lua (the Palished tab of Game Settings writes it), read at each opening of the inventory:
-- "all": top line the notes, then Lifmunk over two thirds (its "155/155" needs them); under it Mimog and the eleven
--        other kinds, three to a line.
-- "compact": the same top line, and under it one box that cross-fades from kind to kind by itself. Two lines fit
--        above the money without moving the stats.
-- "off": nothing; the inventory as the game makes it.
-- The notes have no picture in the game (they are terminals): theirs is Icons/collection-note.png, in the coin's blue.
-- To make room for "all", the stats box moves up into the space under the gauge and loses the empty bottom under its last row;
-- the stats' Confirm and Cancel buttons (shown while spending points) move up with it. The money is stretched to the
-- grid's width. The boxes hide and show with the money (Easy Bulk Storage hides it). Writes its boxes, those places,
-- the money's width, and the depth of the screen's two hover boxes (see above()); the money's own content is left as it is.
local Palished = require("palished")
local valid, live, child, Visibility = Palished.valid, Palished.live, Palished.child, Palished.Visibility
local log, once = Palished.logger()
local INVENTORY = "/Game/Pal/Blueprint/UI/UserInterface/MainMenu/InventoryEquipment/WBP_InventoryEquipment.WBP_InventoryEquipment_C"
local MONEY = "/Game/Pal/Blueprint/UI/UserInterface/MainMenu/WBP_MainMenu_Money.WBP_MainMenu_Money_C"
-- The money row writes the money in its text by two ways: UpdateMoney (when built), and its own auto-generated function
-- bound to the money data's UpdatedMoneyDelegate (each change of money, as when Easy Bulk Storage stows).
local WRITES = {MONEY .. ":UpdateMoney", MONEY .. ":WBP_MainMenu_Money_AutoGenFunc"}
-- Easy Bulk Storage: this hides the money and the stats one by one, and shows them back.
local TOGGLE = INVENTORY .. ":ToggleQuickStackPanel"
local UTILITY = "/Script/Pal.Default__PalUtility"
local WIDGETS = "/Script/UMG.Default__WidgetBlueprintLibrary"
local OPERATION = "/Script/Pal.Default__PalCharacterStatusOperation"
local RANKS = "/Game/Pal/DataTable/Player/DT_PlayerStatusRankMasterDataTable.DT_PlayerStatusRankMasterDataTable"
local PICTURES = "/Game/Others/InventoryItemIcon/Texture/"
-- EPalRelicType (its value is the place in this list, from 0), its item's picture (the item list's rows Relic,
-- Relic_01 ... follow the kinds' order), and how many the world holds: every effigy actor of the world map's cells
-- and of every other map (build 25246127, Pal-Windows.pak of 2026-09-16).
local EFFIGIES = {
    {"CapturePower", "T_itemicon_Relic", 155}, -- Lifmunk
    {"HungerReduction", "T_itemicon_Relic_01", 30},
    {"SwimSpeed", "T_itemicon_Relic_02", 30},
    {"FoodDecayReduction", "T_itemicon_Relic_03", 30},
    {"JumpPower", "T_itemicon_Relic_04", 30},
    {"GliderSpeed", "T_itemicon_Relic_05", 30},
    {"ClimbSpeed", "T_itemicon_Relic_06", 30},
    {"StatusAilmentResist", "T_itemicon_Relic_07", 30},
    {"StaminaReduction", "T_itemicon_Relic_08", 30},
    {"SphereHoming", "T_itemicon_Relic_09", 4},
    {"ExpBonus", "T_itemicon_Relic_10", 4},
    {"RainbowPassiveRate", "T_itemicon_Relic_11", 4},
}
local MIMOG = {"MoveSpeed", "T_itemicon_Relic_12", nil, kind = 12} -- none in the world
-- The pictures of the grid's twelve items after the notes and Lifmunk, in the order of the boxes: Mimog, then the other kinds.
local ORDER = {MIMOG[2]}
for i = 2, #EFFIGIES do ORDER[#ORDER + 1] = EFFIGIES[i][2] end
local NOTES = 64 -- one for each row of the game's note list (DT_NoteMasterDataTable), all placed in the world
-- A game update that places more leaves these numbers behind.

-- In the inventory's units. The grid and the money run from the stats rows' left edge to the money's right edge
-- (490 to 780).
local WIDTH, COLUMNS = 290, 3
local LINES = {all = 5, compact = 2}
local ROW, GAP = 27, 6 -- GAP between boxes and between the grid and the money
local CELL = (WIDTH - (COLUMNS - 1) * GAP) / COLUMNS
local ICON, FONT = 25, 14 -- the money's are 30 and 16: "30/30" then fits beside its picture in a third
-- The game's minimum font size (Settings, Common: 0, 12, 16 or 18) raises the counts up to FONT_MOST, past which
-- "30/30" no longer fits beside its picture (as the game's own texts stop at a size of their own: the money at 17);
-- above FONT the count's X is COUNT_X, 4 from the box's right edge, 6 nearer than the money row's -10. Read at each
-- opening of the inventory.
local FONT_MOST, COUNT_X = 16, -4
-- The stats box (Canvas_StatusPoint) as the game places it, and how far it moves up. Its last row ends
-- about 296 down; the Enhance Stats button hangs under its bottom edge, its "Use points" hint up to 32 above it. Up 40,
-- the box's edge is 4 above the bottom of the buff timers under the gauge (36 above its place in the game), and its
-- title, which starts 8 down, stays clear of them.
local STATS_TOP, STATS_HEIGHT, RAISE = 288, 380, 40
-- The Confirm and Cancel buttons sit under the last stat row, PANEL below it (CanvasPanel_62 in the stats' list). The
-- box loses exactly that padding (the padding goes to 0), so Cancel keeps the place of Enhance Stats, as in the game.
local PANEL = 40
local WHITE = {R=1, G=1, B=1, A=1}
-- The compact box: each kind HOLD seconds, then FADE out and FADE in; the fade is looked at every TICK ms.
local HOLD, FADE, TICK, AWAY = 3.0, 0.25, 50, 500
local turn = 1 -- the kind the compact box shows, kept from one opening to the next
local later -- the game-thread timer of main.lua
local font = FONT -- the counts' size for the window being made
local settings = {} -- main.lua's settings (collectionCount: "all", "compact" or "off")

local current = {} -- the inventory window that has our boxes: its address, and each box with the count it shows
local hooked, toggled, utility, widgets, failure = false, false, nil, nil, nil
local costs -- kind -> rank -> effigies that rank asks at the statue, read once from the game's rank table
-- Effigy pictures by path, kept between windows: finding one by its path (StaticFindObject) took about 27 ms in the
-- game, 350 ms for the thirteen at each opening (measured 2026-12-02). Forgotten when a map loads, since a handle from
-- another world can pass IsValid (JEU.md).
local pictures = {}
local missing = {} -- effigy pictures the game would not give: path -> true, not asked again until a map loads
local note -- the notes' picture: its texture, false when absent or refused, nil when not imported yet
local operation
-- Nothing is loaded, imported or hooked while a hook of the game's own call runs (inHook): PK's game froze at the first
-- opening of the inventory on 10 Dec 2026, the game thread at 100 % in the inventory's Setup, the hook's drawing
-- stopped after its RegisterHook calls and before its first LoadAsset was done (UE4SS.log). The timer passes prepare
-- (prepare) what the hook then only uses; a picture the engine let go in between is put on the next tick (dress).
local inHook = false
local loads = 0 -- effigy pictures the engine had let go and that were loaded again, for the timing line
local clock = os.clock -- wall time in seconds in the game's runtime, for the timing line
local function ms(seconds) return math.floor(seconds * 1000 + 0.5) end
-- A handle kept from an earlier moment is asked whether it is still its object (same class) before it is used: a
-- destroyed screen's widgets can be given to other objects while IsValid still says yes (JEU.md; still of ammo_slot.lua).
local function still(object, class)
    if not (class and valid(object)) then return false end
    local ok, now = pcall(function() return object:GetClass():GetAddress() end)
    return ok and now == class
end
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

-- Effigies of one kind obtained, as the game's own stats menu reads them (WBP_Buildup_Player_StatusContent): the
-- ones kept (PalPlayerRecordData:GetRelicPossessNumByType) plus the ones spent at the statue, which are what the
-- kind's current rank cost (PalCharacterStatusOperation:GetCurrentStatusRankByRelicTypeForLocalPlayer, and each
-- rank's RequiredRelicNum in DT_PlayerStatusRankMasterDataTable). Also the parts, for the log.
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

-- Each world kind's effigies picked up (in EFFIGIES' order), the notes, and Mimog's count (nil when the game would
-- not give it, with a line for the log); nil while the record has not reached this client. A note's flag is named
-- after its row of the note list (the player's save, 2026-12-01), so a note counts once.
local function counts(context)
    local record = utility:GetLocalRecordData(context)
    if not valid(record) then return end
    local effigies = {}
    for i, e in ipairs(EFFIGIES) do effigies[i] = picked(record["RelicObtainForInstanceFlag_" .. e[1]]) end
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

-- One of our boxes, never the game's own money row: same address as one we made, and not the window's own name.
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

-- After the game's money row wrote the money in its text (see WRITES): ours get their count back.
local function after(context)
    guard(function()
        local r = ours(context:get())
        if r then r.widget.Text_Money:SetText(FText(r.shown)) end
    end)
end

-- After Easy Bulk Storage opened or closed: our boxes hidden or shown as the window's money.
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

-- An effigy's item picture: the one kept while it is still there, else loaded (LoadAsset gives the one in memory, or
-- reads it again once the engine let it go: the compass skull crashes of 2026-11-28 came from using it then, JEU.md).
-- The box's image holds it while it is shown.
-- A kept picture is asked its name and class too: once the engine let it go, its handle can pass IsValid while its memory
-- is another object's (PK's game, 2026-12-12: the notes and effigy pictures drawn as plain squares, no picture loaded again).
local function keep(tex)
    local ok, name, class = pcall(function() return tex:GetFName():ToString(), tex:GetClass():GetAddress() end)
    if ok then return {tex = tex, name = name, class = class} end
end
local function kept(k)
    if not (k and valid(k.tex)) then return end
    local ok, same = pcall(function() return k.tex:GetFName():ToString() == k.name and k.tex:GetClass():GetAddress() == k.class end)
    if ok and same then return k.tex end
end
local function effigyPicture(name)
    local path = PICTURES .. name .. "." .. name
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

-- The notes' picture, from the mod's folder (.../Palished/Icons), found from this script's own path; imported again
-- once the engine let it go. nil when absent or refused.
local function notePicture(context)
    if note then
        local tex = kept(note)
        if tex then return tex end
    end
    if inHook or note == false then return end
    note = false
    local file = Palished.modFile("Icons", "collection-note.png")
    local tex, why = Palished.importPicture(context, file)
    if tex then note = keep(tex) or false; return note and tex or nil end
    once(why == "absent" and "Collection: collection-note.png not found next to the scripts (" .. tostring(file) .. ")"
        or "Collection: the engine refused " .. file)
end

-- One box: column and line counted from the grid's top left, `span` columns wide. `white` shows the picture in its
-- own colours instead of the coin's blue.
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

-- The compact box: shows items[turn] (picture name and count) and cross-fades to the next one every HOLD seconds.
-- It sleeps through the hold (one timer) and looks every TICK ms only while it fades. Stops with its window: the
-- game destroys the inventory at each closing and gives the memory of its widgets to other objects, so the window
-- is asked whether it is still that screen (its class kept beside its handle) before anything else is touched; the
-- next opening starts a new cycle. Stops too when another window has the boxes. While the window is hidden it only
-- asks it every AWAY ms, touching none of its widgets, and starts the box again whole if that same screen is shown
-- again (nothing proves the game never keeps it). While the box is not on screen (Easy Bulk Storage open) it only
-- looks every AWAY ms whether it is back. It takes no click (PK,
-- 2026-12-05: a hook on the game's UserWidget:OnMouseButtonDown never reached it in game, and the box changing by
-- itself is enough).
local function cycle(window, r, coin, items)
    local token = {}
    current.cycle = token
    local class = window:GetClass():GetAddress()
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
    -- Until the fade starts, the time left in the hold (rounded up, so the first look lands at HOLD, not before).
    local function sleep(t) return t < HOLD and math.max(TICK, math.ceil((HOLD - t) * 1000 - 0.001)) or TICK end
    tick = function()
        if current.cycle ~= token then return end
        if not still(window, class) then current.cycle = nil; return end -- destroyed, its memory another object's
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

-- Makes the room, once per window: the stats box up and shorter, its Confirm/Cancel panel up as much, the money as
-- wide as the grid. False, touching nothing, when the stats are not where this build of the game puts them.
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

-- The screen's hover boxes (WBP_MainMenu_PalSkillInfo: a locked slot's requirement, a stat's text, the same-accessory
-- notice) are the last children of its root canvas, where the money is, at depth 0: the game draws them over all the
-- rest. Our boxes, added after them at the money's depth, were drawn over them (PK, 2026-12-10: a locked food slot's
-- text hidden under the effigy counts). They go one step above our boxes, as the game has them above the money.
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

-- The pictures a box drawn in the game's own call could not have (the engine had let them go): put on the next tick.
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

-- What the boxes need beyond the screen itself, made ready from the timer passes only (see inHook): the money row's
-- and Easy Bulk Storage's hooks (the money class is loaded with the inventory's), the rank table, the pictures.
local written = {}
local spent = 0 -- the last preparing's time, for the timing line
local function prepare(window)
    local mode = settings.collectionCount
    if failure or (mode ~= "all" and mode ~= "compact") then return end
    for _, path in ipairs(WRITES) do written[path] = written[path] or pcall(RegisterHook, path, after) end
    hooked = written[WRITES[1]] and written[WRITES[2]] or false
    toggled = toggled or pcall(RegisterHook, TOGGLE, follow)
    if costs == nil and not unread then
        local ok, err = pcall(readCosts)
        if not ok then unread = tostring(err) end
    end
    if valid(window) then notePicture(window) end
    if mode == "all" then
        for _, e in ipairs(EFFIGIES) do effigyPicture(e[2]) end
        effigyPicture(MIMOG[2])
    else -- compact shows Lifmunk and one kind at a time: the cycle's step loads each next one
        -- (after a switch to "all" in the settings, the first opening dresses the other boxes on the next tick, as after a free)
        effigyPicture(EFFIGIES[1][2])
        effigyPicture(ORDER[turn] or ORDER[1])
    end
end
local function timedPrepare(window)
    local t = clock()
    loads = 0
    prepare(window)
    spent = clock() - t
end
-- Whether a hook can draw now: the hooks and the rank table are there (a picture can follow on the next tick).
local function prepared() return hooked and toggled and (costs ~= nil or unread ~= nil) end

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
        sum, world = sum + effigies[i], world + e[3]
        kinds[#kinds + 1] = e[1] .. " " .. effigies[i] .. "/" .. e[3]
    end
    local tr = clock()
    local notePic, found = notePicture(window), {}
    local t2 = clock()
    for i, e in ipairs(EFFIGIES) do
        if i == 1 or mode == "all" then found[i] = effigyPicture(e[2]) end
    end
    local mimogPicture = mode == "all" and effigyPicture(MIMOG[2])
    local t3 = clock()
    local lines = LINES[mode]
    -- top line: the notes, then Lifmunk over the two other thirds
    box(window, money, lines, 0, 0, 1, notePic, false, notes .. "/" .. NOTES, NOTE)
    box(window, money, lines, 1, 0, COLUMNS - 1, found[1], true, effigies[1] .. "/" .. EFFIGIES[1][3], EFFIGIES[1][2])
    -- Mimog, then the other kinds in the game's order
    local items = {{picture=ORDER[1], text=mimog and tostring(mimog) or "?"}}
    for i = 2, #EFFIGIES do items[#items + 1] = {picture=ORDER[i], text=effigies[i] .. "/" .. EFFIGIES[i][3]} end
    if mode == "compact" then -- one box under the top line, the whole width, from kind to kind
        local r, coin = box(window, money, lines, 0, 1, COLUMNS, nil, true, items[1].text)
        cycle(window, r, coin, items)
    else -- three to a line
        local pictureOf = {[MIMOG[2]] = mimogPicture}
        for i = 2, #EFFIGIES do pictureOf[EFFIGIES[i][2]] = found[i] end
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

return function(timer, shared)
    later, settings = timer, shared or {collectionCount = "all"}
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
    -- The boxes are drawn in the frame the game fills the inventory (PK, 2026-12-10: Palished's parts "load up" where
    -- the vanilla renders instantly; the game makes this screen anew at each opening). A hook on a Blueprint function
    -- runs after its body: Construct runs once the screen's widgets are built, Setup at each opening. The first of the
    -- two draws the boxes, the other finds them made. The passes 100 and 600 ms after the creation notice stay.
    local born = {} -- screen address -> when its creation notice came, for the timing line
    local hooks = {}
    local function opened(context)
        local window = context:get()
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
    local tries = {}
    local function installHooks()
        -- RegisterHook looks the function up itself (a Blueprint function exists only after its package has loaded) and
        -- throws when it is missing, so one lookup of the /Game path (about 17 ms, JEU.md), not two. A try that fails
        -- leaves the loader a reference to the callback, hence a few tries only.
        for _, name in ipairs({"Construct", "Setup"}) do
            local path = INVENTORY .. ":" .. name
            if not hooks[path] and (tries[path] or 0) < 6 then
                tries[path] = (tries[path] or 0) + 1
                hooks[path] = pcall(RegisterHook, path, opened) or nil
            end
        end
    end
    RegisterLoadMapPreHook(function()
        -- handles of the world being left (JEU.md); stops the compact box
        pictures, missing, note, current, operation, born = {}, {}, nil, {}, nil, {}
    end)
    NotifyOnNewObject(INVENTORY, function(window)
        -- The class exists once its first screen does: the hooks go in now, before that screen's first call.
        pcall(installHooks)
        local since = clock()
        pcall(function() born[window:GetAddress()] = since end)
        -- The notice can come before the widget tree is built (see equipment_layout.lua).
        later(100, function() installHooks(); guarded(window, since) end)
        later(600, function() guarded(window, since) end)
    end)
    local world = 0
    for _, e in ipairs(EFFIGIES) do world = world + e[3] end
    log("Loaded: effigies of each kind and notes picked up, out of the world's " .. world .. " and " .. NOTES
        .. ", and Mimog effigies obtained, above the money in the inventory (" .. tostring(settings.collectionCount) .. ")")
end
