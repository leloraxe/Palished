-- One selection per Settings window. Older configs intersected an optional
-- single species with twelve switches. Keep that encoding until the set changes.
local P = require("palished")
local relics = require("collections").relics
local V = P.Visibility
local CHECK = "/Game/Pal/Texture/UI/IngameMenu/T_prt_CheckMark.T_prt_CheckMark"
local M = {}
local _, once = P.logger()

local function key(r) return "minimapShow" .. r.name end
local function selected(values, r)
    local kind = values.minimapEffigyKind
    return (not kind or kind == "all" or kind == r.name:lower()) and values[key(r)] ~= false
end

function M.create(owner, holder, widgets, pc, make, say, later, current, changed)
    local picker, buttons, tiles, chosen, checks = {}, {}, {}, {}, {}
    local original
    local enabled, open, grid = false, false, nil
    local class = owner.WBP_OptionSettings_Tab.Tabs[1]:GetClass()
    local function box(parent, kind)
        local b = make(owner, StaticFindObject("/Script/UMG." .. kind))
        parent:AddChildToVerticalBox(b)
        return b
    end
    local function button(parent, index, name, action)
        local b = widgets:Create(owner, class, pc)
        local slot = parent:AddChildToHorizontalBox(b)
        slot:SetSize({SizeRule=1, Value=1})
        slot:SetPadding({Left=2, Right=2, Top=2, Bottom=2})
        -- Stretch the native tab's fixed-width canvas within this cell.
        b.WidgetTree.RootWidget:GetChildAt(0).Slot:SetLayout({
            Anchors={Minimum={X=0,Y=0}, Maximum={X=1,Y=0}},
            Offsets={Left=0,Top=0,Right=0,Bottom=42}, Alignment={X=0,Y=0}})
        b:SetVisibility(V.SelfHitTestInvisible)
        b:SetName(FText(name), index)
        buttons[b:GetAddress()] = {widget=b, action=action}
        return b
    end
    local container = box(holder, "VerticalBox")
    local headerRow = box(container, "HorizontalBox")
    local header
    local function refresh()
        local n, single = 0
        for i, r in ipairs(relics) do
            if chosen[i] then n, single = n + 1, r.name end
            if tiles[i] then tiles[i]:SetTabActive(chosen[i]) end
            if P.valid(checks[i]) then checks[i]:SetVisibility(chosen[i] and V.HitTestInvisible or V.Collapsed) end
        end
        local label = n == 0 and say("None") or n == 1 and say("%s only"):format(say(single))
            or n == #relics and say("All %d"):format(n) or say("%d of %d"):format(n, #relics)
        header:SetName(FText((open and "-   " or "+   ") .. say("Effigy species") .. "     " .. label), 0)
        header:SetTabActive(open)
        container:SetVisibility(enabled and V.SelfHitTestInvisible or V.Collapsed)
        if grid then grid:SetVisibility(open and V.SelfHitTestInvisible or V.Collapsed) end
    end
    local function all(value)
        local any = false
        for i in ipairs(relics) do
            if chosen[i] ~= value then chosen[i], any = value, true end
        end
        if any then changed(owner); refresh() end
    end
    local function icon(b, texture, right)
        if not P.valid(texture) then return end
        local image = make(owner, StaticFindObject("/Script/UMG.Image"))
        local slot = b.WidgetTree.RootWidget:AddChildToCanvas(image)
        local x, size = right and 1 or 0, right and 22 or 36
        slot:SetLayout({Anchors={Minimum={X=x,Y=0.5}, Maximum={X=x,Y=0.5}},
            Offsets={Left=right and -12 or 12, Top=0, Right=size, Bottom=size}, Alignment={X=x,Y=0.5}})
        slot:SetZOrder(1)
        image:SetVisibility(V.HitTestInvisible)
        image:SetBrushFromTexture(texture, false)
        return image
    end
    local function expand()
        local layout = P.find("/Script/UMG.Default__WidgetLayoutLibrary")
        local width = layout and layout:GetViewportSize(owner).X / layout:GetViewportScale(owner) or 1920
        local columns = width >= 1480 and 4 or width >= 1240 and 3 or 2
        local loaded, tick = pcall(LoadAsset, CHECK)
        grid = box(container, "VerticalBox")
        local row = box(grid, "HorizontalBox")
        button(row, 0, say("Select all"), function() all(true) end)
        button(row, 0, say("Clear"), function() all(false) end)
        for i, r in ipairs(relics) do
            if (i-1) % columns == 0 then row = box(grid, "HorizontalBox") end
            tiles[i] = button(row, i, say(r.name), function()
                chosen[i] = not chosen[i]
                changed(owner)
                refresh()
            end)
            local ok, err = pcall(function()
                if loaded then checks[i] = icon(tiles[i], tick, true) end
                -- LoadAsset can also return a status flag. Never pass it as the anchor.
                local texture = LoadAsset(r.texture)
                icon(tiles[i], texture, false)
            end)
            if not ok then once("Effigy icon: " .. tostring(err)) end
        end
    end
    header = button(headerRow, 0, say("Effigy species"), function()
        open = not open
        if open and not grid then
            -- Construct widgets and resolve game textures outside the click hook.
            later(1, function()
                if not current() or not open or grid or not P.valid(container) then return end
                expand()
                refresh()
            end)
        end
        refresh()
    end)
    function picker.click(b)
        local entry = buttons[b:GetAddress()]
        if not entry or not enabled or not current() or not P.same(entry.widget, b) then return end
        if P.same(b, header) or open then entry.action() end
    end
    function picker.show(show)
        enabled = show
        if not show then open = false end
        refresh()
    end
    function picker.fill(values)
        original = values
        for i, r in ipairs(relics) do chosen[i] = selected(values, r) end
        picker.show(values.minimapEffigies ~= "off")
    end
    function picker.write(values)
        local edited = false
        for i, r in ipairs(relics) do
            if chosen[i] ~= selected(original, r) then edited = true; break end
        end
        values.minimapEffigyKind = edited and "all" or original.minimapEffigyKind
        for i, r in ipairs(relics) do
            if edited then values[key(r)] = chosen[i] else values[key(r)] = original[key(r)] end
        end
    end
    return picker
end
return M
