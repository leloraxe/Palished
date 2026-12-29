-- Move the native quest and base panels together and restore their original transforms.
local Palished = require("palished")
local Layout = require("minimap_layout")
local valid, live, Visibility = Palished.valid, Palished.live, Palished.Visibility
local UMG = "/Script/UMG."
local BLOCK_EVERY = 100

-- Keep the bottom-anchored worker card outside both transforms. Each target
-- keeps its own native values so a resize or a settings change cannot compound.
local function part(widget, parent)
    local t, pivot = widget.RenderTransform, widget.RenderTransformPivot
    return {widget = widget, parent = parent, x = t.Translation.X, y = t.Translation.Y,
        sx = t.Scale.X, sy = t.Scale.Y, px = pivot.X, py = pivot.Y, dx = 0, dy = 0, scale = 1}
end
local function findPanels(hud, canvasOf)
    local _, root = canvasOf(hud)
    for i = 0, root:GetChildrenCount() - 1 do
        local c = root:GetChildAt(i)
        if valid(c) and c:GetClass():GetFName():ToString() == Layout.QUEST then
            local main = c.WidgetTree.RootWidget
            local stack = Palished.child(main, "VerticalBox")
            if valid(stack) and stack:IsA(UMG .. "VerticalBox") then
                local quest = Palished.child(stack, "Overlay_QuestInfo")
                if valid(quest) then
                    return {hud = hud, stack = part(stack, main), quest = part(quest, stack)}
                end
            end
        end
    end
end

local function attached(t)
    return valid(t.widget) and Palished.same(t.parent, t.widget:GetParent())
end
local function placePart(t, dx, dy, scale)
    local w = t.widget
    if scale ~= t.scale then
        if scale == 1 then w:SetRenderTransformPivot({X = t.px, Y = t.py})
        elseif t.scale == 1 then w:SetRenderTransformPivot({X = 1, Y = 0}) end
        w:SetRenderScale({X = t.sx * scale, Y = t.sy * scale})
        t.scale = scale
    end
    if dx ~= t.dx or dy ~= t.dy then
        w:SetRenderTranslation({X = t.x + dx, Y = t.y + dy})
        t.dx, t.dy = dx, dy
    end
end
-- Keep only the native containers. A card may replace its rows in place.
local function baseParts(stack)
    local child = Palished.child
    local panel = child(stack, "WBP_IngameMenu_Task_Simple")
    if not valid(panel) then return end
    local tree = panel.WidgetTree
    if not valid(tree) or not valid(tree.RootWidget) then return end
    local outer = child(tree.RootWidget, "VerticalBox_0")
    local info = outer and child(outer, "CanvasPanel_BaseInfo")
    local all = info and child(info, "VerticalBox_All")
    local header = all and child(all, "CampName")
    local work = all and child(all, "VerticalBox_SimpleInfoToggle_01")
    local blur = info and child(info, "BackgroundBlur_54")
    local line = child(stack, "HorizontalBox_Border_Top")
    if not (header and work and blur and line) then return end
    return {panel = panel, header = part(header, all), line = part(line, stack), blur = part(blur, info),
        work = work}
end

-- A replacement card can opt in by naming one collapsed VerticalBox
-- OPK_BaseSplit_v1_<hex>. Only a direct child on this live card counts.
-- The provider owns every row. We only offset the native CampName and line.
local function canSplit(work)
    local order, workers, marker
    for i = 0, work:GetChildrenCount() - 1 do
        local w = work:GetChildAt(i)
        if not valid(w) then return false end
        local name = w:GetFName():ToString()
        if name == "CanvasPanel_Order" then order = w
        elseif name == "CanvasPanel_WorkerInfo" then workers = w
        elseif name:match("^OPK_BaseSplit_") then
            if marker or not name:match("^OPK_BaseSplit_v1_%x+$") then return false end
            marker = w
        end
    end
    if marker then
        return not order and not workers and marker:IsA(UMG .. "VerticalBox")
            and marker:GetVisibility() == Visibility.Collapsed and Palished.same(marker:GetParent(), work)
    end
    return order and workers and order:IsVisible() and workers:IsVisible()
        and Palished.same(order:GetParent(), work) and Palished.same(workers:GetParent(), work)
end

local function placeBase(b, dx, dy)
    local r = b.base
    if not r or not dy and not r.split then return end
    r.split = dy ~= nil
    local factor = dy and 1 - b.header / r.cardHeight or 1
    local blur = r.blur
    if attached(blur) and blur.scale ~= factor then
        -- Anchor the shared blur at the bottom so the vacated header
        -- doesn't leave a translucent strip in front of the quest.
        if factor == 1 then blur.widget:SetRenderTransformPivot({X=blur.px, Y=blur.py})
        elseif blur.scale == 1 then blur.widget:SetRenderTransformPivot({X=1, Y=1}) end
        blur.widget:SetRenderScale({X=blur.sx, Y=blur.sy * factor})
        blur.scale = factor
    end
    if attached(r.header) then placePart(r.header, dx or 0, dy or 0, 1) end
    if attached(r.line) then placePart(r.line, dx or 0, dy or 0, 1) end
end

local function measureBase(b)
    if not b.base then b.base = baseParts(b.stack.widget) end
    local r = b.base
    if not r then return end
    if not valid(r.panel) or not Palished.same(b.stack.widget, r.panel:GetParent()) or
            not attached(r.header) or not attached(r.line) or not attached(r.blur) or
            not valid(r.work) or not Palished.same(r.work:GetParent(), r.header.parent) then
        placeBase(b)
        b.base = nil
        return
    end
    if not r.panel:IsVisible() or not r.work:IsVisible() or not r.header.widget:IsVisible()
            or not canSplit(r.work) or r.work:GetDesiredSize().Y <= 0 then return end
    -- The card can include missions between the header and the work rows.
    local h, total = r.header.widget:GetDesiredSize().Y, r.header.parent:GetDesiredSize().Y
    if h > 0 and total > h then r.cardHeight = total; return h end
end

local function resetParts(b)
    placeBase(b)
    if not attached(b.stack) then return end
    placePart(b.stack, 0, 0, 1)
    if attached(b.quest) then placePart(b.quest, 0, 0, 1) end
end
local function measurePanels(b)
    local desired = b.stack.widget:GetDesiredSize()
    local q = b.quest.widget
    local quest = q:IsVisible() and q:GetDesiredSize().Y or 0
    if desired.Y > 0 and desired.X > 0 and quest >= 0 and quest <= desired.Y then
        b.wide, b.high, b.qh = desired.X, desired.Y, quest
        b.header = nil
        if desired.Y > quest + 12 then b.header = measureBase(b) end
    end
end

local function positionPanels(b)
    pcall(measurePanels, b) -- retain the last dimensions during a rebuild
    local x, y, qx, qy, scale, baseY = Layout.panelTransforms(b.drawn, b.size, b.canvas, b.high, b.wide, b.qh, b.custom, b.header)
    placeBase(b, baseY and -x, baseY)
    placePart(b.stack, x, y, scale)
    placePart(b.quest, qx, qy, 1 / scale)
end

return function(canvasOf, retryDelay, once)
    local pushed
    local function restorePanels()
        local b = pushed
        pushed = nil
        if b and b.stack then
            local ok, err = pcall(resetParts, b)
            if not ok then once("Minimap: could not put the quest and base panels back (" .. tostring(err) .. ")") end
        end
    end

    -- The editor gets dimensions, never HUD objects. When the automatic
    -- split is active, reuse its last measurement even if Settings hides the HUD.
    local function panelMetrics(panel)
        if not panel or not live(panel.hud) then return end
        local b = pushed
        if not b or b.hud ~= panel.hud or not b.stack or not attached(b.stack) or not attached(b.quest) then
            b = findPanels(panel.hud, canvasOf)
        end
        if not b then return end
        if not b.high then measurePanels(b) end
        return b.wide, b.high, b.qh, b.header
    end

    -- The list grows in steps. Recheck its size at most every 100 ms while
    -- stationary, and immediately when the minimap moves or changes size.
    local function settle(panel, now)
        local l = panel.layout
        if not l.stack and (not l.panels or l.place ~= Layout.PLACES.topright or not Layout.inColumn(panel.drawn, panel.canvas)) then
            return restorePanels()
        end
        local size = panel.size * (panel.factor or 1)
        if pushed and pushed.hud ~= panel.hud then restorePanels() end
        local b = pushed
        if b and now < b.nextCheck and (not b.stack or b.drawn == panel.drawn and b.size == size and b.canvas == panel.canvas) then return end
        if not b or not b.stack or not attached(b.stack) or not attached(b.quest) then
            restorePanels()
            local ok, found = pcall(findPanels, panel.hud, canvasOf)
            if not ok or not found then
                pushed = {hud = panel.hud, nextCheck = now + retryDelay}
                once("Minimap: the game's quest and base panels were not found, left where they are")
                return
            end
            b, pushed = found, found
        end
        b.custom = l.stack
        b.drawn, b.size, b.canvas, b.nextCheck = panel.drawn, size, panel.canvas, now + BLOCK_EVERY
        local moved, err = pcall(positionPanels, b)
        if not moved then once("Minimap: could not move the quest and base panels (" .. tostring(err) .. ")") end
    end

    return {restore = restorePanels, metrics = panelMetrics, settle = settle, forget = function() pushed = nil end}
end
