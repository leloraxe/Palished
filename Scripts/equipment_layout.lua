-- The equipment screen's two columns, in one of two layouts (PK, 2026-12-12: "two modes, normal and compact and that's
-- pretty much it"; equipmentLayout in config.lua, "game" leaves the screen to the game and this file is not started):
--   * "normal", PK's aligned columns: Accessory and Food take Weapon's left margin and follow it with the game's own gap
--     between Accessory and Food; the right column spreads from Head's top down to the last accessory row (to the bottom
--     of Food with the ammo slot's sixth box). The food slots stay in the game's one row.
--   * "compact", the packed screen a Nexus player showed (2026-12-11; PK: "a compact mode, which really squeezes the
--     title, exactly similar to what the user on nexus sent"): the food slots fold two on top, three under them; each
--     title of the left column comes right under the box above it, one gap between two slots away (the food row's own
--     spacing). Both columns start one such gap under the bar above them (Edit and the player's name), and the right
--     column spreads from there down to the last food row (PK, 2026-12-12: "move all the UI slots and title higher and
--     spread slots on the right more, so munition reach the last row where the food is aligned").
--   * "game", the game's screen. With the ammo slot's sixth box only the right column moves: spread from Head's top down
--     to the bottom of Food, closer than the game's, so that the ammo box does not run past the panel (PK, 2026-12-12:
--     "forcer dans le vanilla le ammo slot plus haut, well, the entire columns less spread"). Without it this file
--     changes nothing (main.lua does not start it when the ammo slot is off).
-- Each section's title, cases, dimensions and item-slot behaviour stay the game's; only canvas slot places, the left
-- padding and the food boxes' drawing offsets are written.
local CLASS = "WBP_InventoryEquipment_C"
local PATH = "/Game/Pal/Blueprint/UI/UserInterface/MainMenu/InventoryEquipment/WBP_InventoryEquipment." .. CLASS
local Palished = require("palished")
local valid, live, log = Palished.valid, Palished.live, Palished.log
local clock = os.clock

local function groupOf(item)
    if not valid(item) then return end
    local node = item:GetParent()
    -- Right-hand cases sit directly in their section; left-hand cases use a grid/row.
    for _ = 1, 2 do
        if not valid(node) or not valid(node.Slot) then return end
        if node.Slot:IsA("/Script/UMG.VerticalBoxSlot") then return node.Slot end
        node = node:GetParent()
    end
end

local function groupSlot(window, name) return groupOf(window[name]) end

local function frame(contentSlot, canvasHeight)
    local section = contentSlot.Parent
    local slot = section.Slot
    if not valid(slot) or not slot:IsA("/Script/UMG.CanvasPanelSlot") then return end
    local position, size = slot:GetPosition(), slot:GetSize()
    local anchors, alignment = slot:GetAnchors(), slot:GetAlignment()
    -- Stretched sections need different sizing rules; preserve that layout.
    if anchors.Minimum.Y ~= anchors.Maximum.Y then return end
    local _, edgeTop = Palished.edges(slot) -- from the anchor point
    return {slot=slot, x=position.X, y=position.Y, height=size.Y,
        contentHeight=section:GetDesiredSize().Y,
        anchor=anchors.Minimum.Y, left=anchors.Minimum.X, right=anchors.Maximum.X,
        align=alignment.Y,
        top=edgeTop + anchors.Minimum.Y * canvasHeight}
end

local function place(current, top, anchor, canvasHeight)
    current.top = top
    local y = top - anchor * canvasHeight + current.align * current.height
    if current.anchor == anchor and math.abs(current.y - y) <= 0.01 then return false end
    current.slot:SetAnchors({Minimum={X=current.left, Y=anchor}, Maximum={X=current.right, Y=anchor}})
    current.slot:SetPosition({X=current.x, Y=y})
    return true
end

-- The food slots. In the game they are one row: each button in a SizeBox, the boxes in a HorizontalBox (PK's game,
-- 2026-12-12: SizeBox < HorizontalBox < VerticalBox < CanvasPanel). A box row has no rows, and a widget taken out and
-- put back runs the game's Construct again, so "compact" moves nothing in the tree: two boxes stay on top, the width of
-- Weapon and Accessory, and the others are drawn under them, three to a row, as a player's screenshot showed it
-- (2026-12-11, PK, 2026-12-12: "2 slots up, and three down"). SetRenderTranslation draws them and takes their clicks
-- there, the row's own layout unchanged. The Food box keeps its size: the game's box gave the height added to it above
-- the row, not under it (PK's screenshot, 2026-12-12: the row one row down, the lower boxes off the panel), and
-- nothing is placed under Food, the last box of its column. The pitch
-- is the row's width less one box, over the gaps between boxes (the last box has no gap after it: PK's screenshot of the
-- first try, the lower row 6 px to the right); a row is as high as a box plus that gap. Only the compact layout folds
-- them; the normal one leaves the game's row.
local HBOX, VSLOT, CANVAS = "/Script/UMG.HorizontalBox", "/Script/UMG.VerticalBoxSlot", "/Script/UMG.CanvasPanelSlot"
local TOP, PER_ROW = 2, 3
local _, once = Palished.logger()
-- Where box n (from 0) goes: its column and its row.
local function foodPlace(n)
    if n < TOP then return n, 0 end
    return (n - TOP) % PER_ROW, 1 + (n - TOP) // PER_ROW
end
local function foodRow(window)
    local first = window.WBP_ItemSlotButton_Food_00
    if not valid(first) then return nil, "the screen has no first food slot" end
    local cell = first:GetParent()
    local row = valid(cell) and cell:GetParent()
    if not valid(row) or not row:IsA(HBOX) then return nil, "the first food slot is not in a row of boxes" end
    if not valid(row.Slot) or not row.Slot:IsA(VSLOT) then return nil, "the food row is not in a vertical box" end
    local cells = {}
    for i = 0, row:GetChildrenCount() - 1 do
        local c = row:GetChildAt(i)
        if not valid(c) then return nil, "food box " .. i .. " is gone" end
        cells[#cells + 1] = c
    end
    if #cells <= TOP then return nil, "the food row has " .. #cells .. " boxes, nothing to fold" end
    return row, cells
end
-- How far below the row its lowest box is drawn (0 when not folded).
local function foodDrop(window)
    local row, cells = foodRow(window)
    if not row then return 0 end
    local most = 0
    for _, c in ipairs(cells) do most = math.max(most, c.RenderTransform.Translation.Y) end
    return most
end
-- The space between two food boxes, the one gap the compact layout puts between a box and the next title; false while
-- the row is not measured yet (before the screen's Construct), nil when the row is not the game's.
local function boxGap(window)
    local row, cells = foodRow(window)
    if not row then return end
    local whole, box = row:GetDesiredSize(), cells[1]:GetDesiredSize()
    if whole.X <= 0 or box.X <= 0 then return false end
    local gap = (whole.X - #cells * box.X) / (#cells - 1)
    if gap >= 0 then return gap end
end
-- Returns a line to log when it folded the row; nil when there was nothing to do (or it said why once); false when
-- the row cannot be measured yet (before the screen's Construct), to be tried again.
local function arrangeFood(window)
    local row, cells = foodRow(window)
    if not row then once("Food slots: left in the game's row, " .. cells .. "."); return end
    if foodDrop(window) ~= 0 then return end -- folded at an earlier pass of this screen
    local section = row.Slot.Parent
    local place = valid(section) and section.Slot
    if not valid(place) or not place:IsA(CANVAS) then once("Food slots: left in the game's row, the Food box is not on the canvas."); return end
    local anchors = place:GetAnchors()
    if anchors.Minimum.Y ~= anchors.Maximum.Y then once("Food slots: left in the game's row, the Food box is stretched."); return end
    local canvas = window.Canvas_EquipmentSlots
    if valid(canvas) then canvas:ForceLayoutPrepass() end
    local whole, box = row:GetDesiredSize(), cells[1]:GetDesiredSize()
    if whole.X <= 0 or box.Y <= 0 then return false end
    local pitch = (whole.X - box.X) / (#cells - 1)
    local high = box.Y + math.max(0, pitch - box.X)
    for i, c in ipairs(cells) do
        local n = i - 1
        local column, line = foodPlace(n)
        if column ~= n or line ~= 0 then c:SetRenderTranslation({X = (column - n) * pitch, Y = line * high}) end
    end
    return string.format("Food slots: compact, %d boxes, %d on top then rows of %d (pitch %.1f, row %.1f).", #cells, TOP,
        PER_ROW, pitch, high)
end

-- compact: where the two top titles go, in the canvas's coordinates: one gap under the lowest widget of the screen that
-- ends above the canvas (the bar with Edit and the player's name: 32 above the canvas in the game's file, 2026-12-12);
-- nil when nothing is above it. Only widgets on the canvas's own anchor line are compared.
local function roofOf(canvas, tight)
    local panel = canvas:GetParent()
    if not valid(panel) or not panel:IsA("/Script/UMG.PanelWidget") then return end
    local own = canvas.Slot
    local line = own:GetAnchors().Minimum.Y
    local _, top = Palished.edges(own)
    local lowest
    for i = 0, panel:GetChildrenCount() - 1 do
        local w = panel:GetChildAt(i)
        local s = valid(w) and w.Slot
        if valid(s) and s:IsA(CANVAS) and w:IsVisible() then
            local anchors = s:GetAnchors()
            if anchors.Minimum.Y == line and anchors.Maximum.Y == line then
                local _, _, _, bottom = Palished.edges(s)
                if bottom <= top + 0.01 and (not lowest or bottom > lowest) then lowest = bottom end
            end
        end
    end
    if lowest then return lowest + tight - top end
end

-- compact: the left column one food gap under the box above (its content's bottom), both columns from one gap under
-- the bar above them, the right column spread down to the last food row.
-- Returns whether a place changed, whether the right column was placed, the prepass time, the gap compact used, the
-- right column's spacing and the tops' place (nil when kept).
local function stack(window, slots, ammo, mode)
    local compact, game = mode == "compact", mode == "game"
    local canvas = window.Canvas_EquipmentSlots
    if not valid(canvas) or not valid(canvas.Slot) then return false, false end
    local height, frames = canvas.Slot:GetSize().Y, {}
    -- Only this canvas is measured below, so only it is prepared (the whole screen's prepass costs more).
    local started = clock()
    canvas:ForceLayoutPrepass()
    local prepass = clock() - started
    for i, contentSlot in ipairs(slots) do
        frames[i] = frame(contentSlot, height)
        if not frames[i] then return false, false end
    end
    -- Reuse the Accessory-to-Food gap (tops are measured independently of anchors).
    local gap = frames[3].top - (frames[2].top + frames[2].height)
    if gap < 0 then return false, false end
    local tight, roof
    if compact then
        tight = boxGap(window)
        if tight == false then return false, false end -- nothing measured yet: the next pass places both columns
        if not tight then once("Compact layout: no gap between food slots to measure; the game's gap kept."); tight = gap end
        roof = roofOf(canvas, tight) -- only ever higher: a top already there or above it stays
    end
    local changed, anchor = false, frames[1].anchor
    if roof and roof < frames[1].top then changed = place(frames[1], roof, anchor, height) end
    for i = 2, game and 1 or #frames do -- the game's: its left column stays
        local previous, current = frames[i - 1], frames[i]
        local below = compact and previous.top + previous.contentHeight + tight or previous.top + previous.height + gap
        changed = place(current, below, anchor, height) or changed
    end

    -- Normal: distribute the right column between Head's top and the last Accessory case's bottom (Modifier is the Sphere
    -- Module slot); with the ammo section as a sixth box it runs down to the bottom of Food instead (the game's: always
    -- the sixth box, down to the game's Food). Compact: from the
    -- left column's top down to the last food row (the folded row drawn under Food), never closer than the left column.
    local right, occupied = {}, 0
    for i, name in ipairs({"Head", "Body", "Shield", "Glider", "Modifier"}) do
        local slot = groupSlot(window, "WBP_ItemSlotButton_" .. name)
        right[i] = slot and frame(slot, height)
        if not right[i] or right[i].contentHeight <= 0 then return changed, false end
        occupied = occupied + right[i].contentHeight
    end
    if ammo then
        local slot = groupOf(ammo)
        right[#right + 1] = slot and frame(slot, height)
        if not right[#right] or right[#right].contentHeight <= 0 then return changed, false end
        occupied = occupied + right[#right].contentHeight
    end
    local spacing = tight
    if compact then
        if roof and roof < right[1].top then changed = place(right[1], roof, right[1].anchor, height) or changed end
        local bottom = frames[3].top + frames[3].contentHeight + foodDrop(window)
        spacing = math.max(tight, (bottom - right[1].top - occupied) / (#right - 1))
    else
        local last = ammo and frames[3] or frames[2]
        if last.contentHeight <= 0 then return changed, false end
        spacing = (last.top + last.contentHeight - right[1].top - occupied) / (#right - 1)
        if spacing < 0 then return changed, false end
    end
    for i = 2, #right do
        local previous = right[i - 1]
        changed = place(right[i], previous.top + previous.contentHeight + spacing,
            right[1].anchor, height) or changed
    end
    return changed, true, prepass, tight, spacing, roof
end

-- Returns true once both columns are placed; false while the right column (or the food row) cannot be measured yet.
-- mode: "normal", "compact" or "game".
local function align(window, ammo, mode)
    if not live(window) then return true end
    local compact, game = mode == "compact", mode == "game"
    -- the food slots first: their gap is the one compact puts between a box and the next title
    local folded = compact and arrangeFood(window)
    if folded then log(folded) end
    -- The ammo section, when the server runs Palatable with it, is built first so that it takes part in the layout.
    local extra = ammo and ammo.build(window)
    if game and not extra then return true end -- the game's five boxes: nothing to do
    local weapon = groupSlot(window, "WBP_ItemSlotButton_Weapon_00")
    local accessory = groupSlot(window, "WBP_ItemSlotButton_Accessory_01")
    local food = groupSlot(window, "WBP_ItemSlotButton_Food_00")
    if not weapon or not accessory or not food then return true end
    local left, changed = weapon.Padding.Left, false
    for _, slot in ipairs(game and {} or {accessory, food}) do
        local padding = slot.Padding
        if padding.Left ~= left then
            slot:SetPadding({Left=left, Top=padding.Top, Right=padding.Right, Bottom=padding.Bottom})
            changed = true
        end
    end
    local stacked, rightReady, prepass, tight, spacing, roof = stack(window, {weapon, accessory, food}, extra, mode)
    if changed or stacked then
        if game then
            if rightReady then log(string.format("Equipment columns: the game's, the right column down to the bottom of Food "
                .. "for the ammo slot, %.1f between a box and the next title (prepass %.1f ms).", spacing, prepass * 1000)) end
        elseif compact then -- only what was placed is said: before the screen is measured only the paddings move
            if rightReady then
                log(string.format("Equipment columns compact; %.1f between a box and the next title, %.1f on the right down to "
                    .. "the last food row; %s (prepass %.1f ms).", tight, spacing,
                    roof and string.format("tops at %.1f, one gap under the bar above", roof) or "tops kept", prepass * 1000))
            elseif stacked then log("Left equipment column compact.") end
        else
            log(rightReady and string.format("Equipment columns aligned; %s (prepass %.1f ms).",
                extra and "ammo slot follows Food bottom" or "Sphere Module follows Accessory bottom", prepass * 1000)
                or "Left equipment column aligned.")
        end
    end
    return rightReady and folded ~= false
end

-- ammo: ammo_slot.lua's module when the ammo slot is on (its build(window) draws the sixth section and gives its slot
-- button; its afterBuild(fn) calls fn(window) whenever it made a section), else nil: the layout is then the game's five boxes.
-- The columns are placed in the frame the game fills the screen (PK, 2026-12-10: Palished's parts "load up" where the
-- vanilla renders instantly; the game makes this screen anew at each opening). A hook on a Blueprint function runs
-- after its body: Construct runs once the screen's widgets are built (they can be measured), Setup at each opening
-- binds the slots and builds the item list. Whichever comes first places what it can; one that comes before the
-- widgets are built cannot measure the right column, which then waits one frame. The passes 100 and 600 ms after the
-- creation notice stay, to settle anything the game changed after them.
local hooked = {}
local function opened(later, ammo, mode)
    return function(context)
        local window = context:get()
        local ok, ready = pcall(align, window, ammo, mode)
        if not ok then log("ERROR equipment layout: " .. tostring(ready)) end
        if ok and not ready then later(0, function() align(window, ammo, mode) end) end
    end
end
local tries, callback = {}, nil
local function installHooks(later, ammo, mode)
    -- RegisterHook looks the function up itself (a Blueprint function exists only after its package has loaded) and
    -- throws when it is missing, so one lookup of the /Game path (about 17 ms, JEU.md), not two. A try that fails
    -- leaves the loader a reference to the callback: made once, and a path is tried a few times only.
    callback = callback or opened(later, ammo, mode)
    for _, name in ipairs({"Construct", "Setup"}) do
        local path = PATH .. ":" .. name
        if not hooked[path] and (tries[path] or 0) < 6 then
            tries[path] = (tries[path] or 0) + 1
            hooked[path] = pcall(RegisterHook, path, callback) or nil
        end
    end
end

-- mode: equipmentLayout, "normal" (the default), "compact" or "game" (started then only with the ammo slot).
return function(later, ammo, mode)
    mode = (mode == "compact" or mode == "game") and mode or "normal"
    -- The section can be made after the layout's own passes (the record arrives late, or the screen is kept between
    -- openings): align again, so that it takes part in the spread.
    if ammo then ammo.afterBuild(function(window) later(0, function() align(window, ammo, mode) end) end) end
    NotifyOnNewObject(PATH, function(window)
        -- The class exists once its first screen does: the hooks go in now, before that screen's first call.
        pcall(installHooks, later, ammo, mode)
        -- Object notification can precede construction of the widget tree.
        later(100, function() installHooks(later, ammo, mode); align(window, ammo, mode) end)
        later(600, function() align(window, ammo, mode) end)
    end)
    -- A mod loaded in the middle of a game finds the screen that already exists (one second after load: see main.lua).
    later(1000, function()
        installHooks(later, ammo, mode)
        for _, window in ipairs(FindAllOf(CLASS) or {}) do align(window, ammo, mode) end
    end)
end
