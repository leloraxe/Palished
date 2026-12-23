-- Private controls for a single settings window. Both pickers share the
-- game's tab-button class and the existing Mods tab click hook.
local P = require("palished")
local V = P.Visibility
return function(owner, widgets, pc, make, current)
    local buttons = {}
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
    local function click(b)
        local entry = buttons[b:GetAddress()]
        if entry and current() and P.same(entry.widget, b) then entry.action(b) end
    end
    return {box=box, button=button, click=click, current=current,
        widget=function(kind) return make(owner, StaticFindObject("/Script/UMG." .. kind)) end}
end
