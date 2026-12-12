-- Align both equipment columns using their native widget dimensions.
-- Keep each section's title, cases, dimensions and item-slot behavior intact.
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

local function stack(window, slots, ammo)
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
    local changed, anchor = false, frames[1].anchor
    for i = 2, #frames do
        local previous, current = frames[i - 1], frames[i]
        changed = place(current, previous.top + previous.height + gap, anchor, height) or changed
    end

    -- Distribute the right column between Head's top and the last Accessory case's bottom (Modifier is the Sphere Module
    -- slot). With the ammo section as a sixth box it runs down to the bottom of Food instead.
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
    local last = ammo and frames[3] or frames[2]
    if last.contentHeight <= 0 then return changed, false end
    local bottom = last.top + last.contentHeight
    local spacing = (bottom - right[1].top - occupied) / (#right - 1)
    if spacing < 0 then return changed, false end
    for i = 2, #right do
        local previous = right[i - 1]
        changed = place(right[i], previous.top + previous.contentHeight + spacing,
            right[1].anchor, height) or changed
    end
    return changed, true, prepass
end

-- The five food slots sit in the game's grid at places it gives them (two, then three: PK's player screenshot of
-- 2026-12-11). foodLayout moves them in that grid: "row", the five in one row; "columns", rows of two like Weapon and
-- Accessory (2, 2, 1). "game" leaves them. The slots keep their buttons and what they do; only their row and column change.
local FOOD = {row = {{0, 0}, {0, 1}, {0, 2}, {0, 3}, {0, 4}}, columns = {{0, 0}, {0, 1}, {1, 0}, {1, 1}, {2, 0}}}
local GRID, PANEL = "/Script/UMG.GridSlot", "/Script/UMG.GridPanel"
local _, once = Palished.logger()
-- The five buttons' places in the Food grid. A button may sit in a box inside its cell (PK's game, 2026-12-12: the first
-- button's parent is not the grid), so the grid is the first GridPanel above the first button, and each cell is known by
-- the button named in it, itself or up to three boxes down. Returns the cells' grid slots, or nil and why.
local function className(o)
    local ok, n = pcall(function() return o:GetClass():GetFName():ToString() end)
    return ok and n or "?"
end
local function named(node, depth)
    local n = tonumber(node:GetFName():ToString():match("^WBP_ItemSlotButton_Food_0(%d)$"))
    if n or depth == 0 or not node:IsA("/Script/UMG.PanelWidget") then return n end
    for i = 0, node:GetChildrenCount() - 1 do
        local c = node:GetChildAt(i)
        local found = valid(c) and named(c, depth - 1)
        if found then return found end
    end
end
local function foodSlots(window, count)
    local node = window.WBP_ItemSlotButton_Food_00
    if not valid(node) then return nil, "the screen has no first food slot" end
    local chain, grid = {}, nil
    for _ = 1, 4 do
        local up = node:GetParent()
        if not valid(up) then break end
        chain[#chain + 1] = className(up)
        if up:IsA(PANEL) then grid = up; break end
        node = up
    end
    if not grid then return nil, "no grid above the first food slot (" .. table.concat(chain, " < ") .. ")" end
    local slots = {}
    for i = 0, grid:GetChildrenCount() - 1 do
        local c = grid:GetChildAt(i)
        local n = valid(c) and named(c, 3)
        if n and n < count then
            if not valid(c.Slot) or not c.Slot:IsA(GRID) then return nil, "food slot " .. n .. " has no grid place" end
            slots[n + 1] = c.Slot
        end
    end
    for i = 1, count do if not slots[i] then return nil, "food slot " .. (i - 1) .. " is not in the grid" end end
    local ok, name = pcall(function() return grid:GetFName():ToString() end)
    return slots, (ok and name or "?") .. " (" .. table.concat(chain, " < ") .. ", " .. grid:GetChildrenCount() .. " children)"
end
-- Returns the game's places ("r,c r,c ...") when it moved a slot, else nil. A grid it does not know is left as it is
-- and said once.
local function arrangeFood(window, layout)
    local places = FOOD[layout]
    if not places then return end
    local slots, why = foodSlots(window, #places)
    if not slots then once("Food slots: left in the game's shape, " .. why .. "."); return end
    local before = {}
    for i, slot in ipairs(slots) do before[i] = slot.Row .. "," .. slot.Column end
    -- what was found, once (PK's game, 2026-12-12: nothing moved and nothing said)
    once("Food slots: grid " .. why .. ", places " .. table.concat(before, " ") .. ", asked " .. layout .. ".")
    local moved = false
    for i, slot in ipairs(slots) do
        local row, column = places[i][1], places[i][2]
        if slot.Row ~= row or slot.Column ~= column then
            slot:SetRow(row)
            slot:SetColumn(column)
            moved = true
        end
    end
    return moved and table.concat(before, " ") or nil
end

-- Returns true once both columns are placed; false while the right column cannot be measured yet.
-- opts.columns: the aligned columns (equipmentLayout); opts.food: foodLayout.
local function align(window, ammo, opts)
    if not live(window) then return true end
    -- the food slots first, so that the Food box is measured with its new shape
    local game = arrangeFood(window, opts.food)
    if game then log("Food slots: " .. opts.food .. " (the game's places were " .. game .. ").") end
    if not opts.columns then return true end
    -- The ammo section, when the server runs Palatable with it, is built first so that it takes part in the layout.
    local extra = ammo and ammo.build(window)
    local weapon = groupSlot(window, "WBP_ItemSlotButton_Weapon_00")
    local accessory = groupSlot(window, "WBP_ItemSlotButton_Accessory_01")
    local food = groupSlot(window, "WBP_ItemSlotButton_Food_00")
    if not weapon or not accessory or not food then return true end
    local left, changed = weapon.Padding.Left, false
    for _, slot in ipairs({accessory, food}) do
        local padding = slot.Padding
        if padding.Left ~= left then
            slot:SetPadding({Left=left, Top=padding.Top, Right=padding.Right, Bottom=padding.Bottom})
            changed = true
        end
    end
    local stacked, rightReady, prepass = stack(window, {weapon, accessory, food}, extra)
    if changed or stacked then
        log(rightReady and string.format("Equipment columns aligned; %s (prepass %.1f ms).",
            extra and "ammo slot follows Food bottom" or "Sphere Module follows Accessory bottom", prepass * 1000)
            or "Left equipment column aligned.")
    end
    return rightReady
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
local function opened(later, ammo, opts)
    return function(context)
        local window = context:get()
        local ok, ready = pcall(align, window, ammo, opts)
        if not ok then log("ERROR equipment layout: " .. tostring(ready)) end
        if ok and not ready then later(0, function() align(window, ammo, opts) end) end
    end
end
local tries, callback = {}, nil
local function installHooks(later, ammo, opts)
    -- RegisterHook looks the function up itself (a Blueprint function exists only after its package has loaded) and
    -- throws when it is missing, so one lookup of the /Game path (about 17 ms, JEU.md), not two. A try that fails
    -- leaves the loader a reference to the callback: made once, and a path is tried a few times only.
    callback = callback or opened(later, ammo, opts)
    for _, name in ipairs({"Construct", "Setup"}) do
        local path = PATH .. ":" .. name
        if not hooked[path] and (tries[path] or 0) < 6 then
            tries[path] = (tries[path] or 0) + 1
            hooked[path] = pcall(RegisterHook, path, callback) or nil
        end
    end
end

-- opts: {columns = equipmentLayout, food = foodLayout}; without it, the columns and the game's food shape. Without the
-- columns the ammo section is left to ammo_slot.lua, as before: only the food slots move.
return function(later, ammo, opts)
    opts = opts or {columns = true, food = "game"}
    if not opts.columns then ammo = nil end
    -- The section can be made after the layout's own passes (the record arrives late, or the screen is kept between
    -- openings): align again, so that it takes part in the spread.
    if ammo then ammo.afterBuild(function(window) later(0, function() align(window, ammo, opts) end) end) end
    NotifyOnNewObject(PATH, function(window)
        -- The class exists once its first screen does: the hooks go in now, before that screen's first call.
        pcall(installHooks, later, ammo, opts)
        -- Object notification can precede construction of the widget tree.
        later(100, function() installHooks(later, ammo, opts); align(window, ammo, opts) end)
        later(600, function() align(window, ammo, opts) end)
    end)
    -- A mod loaded in the middle of a game finds the screen that already exists (one second after load: see main.lua).
    later(1000, function()
        installHooks(later, ammo, opts)
        for _, window in ipairs(FindAllOf(CLASS) or {}) do align(window, ammo, opts) end
    end)
end
