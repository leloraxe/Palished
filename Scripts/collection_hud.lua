-- Optional views of the same collectibles tracked on the minimap. The game
-- moves our compass holders and pans the map canvas, even between updates.
local P, Layout = require("palished"), require("minimap_layout")
local Compass, View = require("compass_slot"), require("collection_view")
local Collections = require("collections")
local valid, V = P.valid, P.Visibility
local BODY = "/Game/Pal/Blueprint/UI/UserInterface/Map/WBP_Map_Body.WBP_Map_Body_C"
local UTILITY = "/Script/Pal.Default__PalUtility"
local WIDGETS = "/Script/UMG.Default__WidgetBlueprintLibrary"
local WHITE = {R=1,G=1,B=1,A=1}
local GREY = {R=0.45,G=0.45,B=0.45,A=1}
local serial = 0

local function make(tree, class)
    serial = serial + 1
    return StaticConstructObject(StaticFindObject("/Script/UMG."..class), tree, FName("PalishedCollectible"..serial))
end
local function place(canvas, widget)
    widget:SetVisibility(V.HitTestInvisible)
    local slot = canvas:AddChildToCanvas(widget)
    slot:SetAnchors({Minimum={X=0,Y=0},Maximum={X=0,Y=0}})
    return slot
end

-- Only create images for visible points. Reuse the same slots when panning.
local function paint(entry, f, art, tracker)
    local image = entry.image
    local key = f.note and Collections.noteIcon or f.secret and "silhouette" or tracker.kind(f.source)
    if entry.key ~= key then
        local relic = not f.note and Collections.relics[(f.secret and 0 or key or 0)+1]
        local path = f.note and Collections.noteIcon or (relic or Collections.relics[1]).texture
        if f.secret then image:SetBrushFromMaterial(art(path, true))
        else image:SetBrushFromTexture(art(path), false) end
        image:SetColorAndOpacity(f.note and Layout.NOTE_BLUE or f.secret and GREY or WHITE)
        entry.key = key
    end
    if f.state ~= entry.picked then
        image:SetRenderOpacity(f.state and 0.55 or 1)
        if f.state and not entry.check then
            local check = make(image:GetOuter(), "Image")
            check:SetBrushFromTexture(art("minimap-check.png"), false)
            local slot = place(image:GetParent(), check)
            slot:SetZOrder(2)
            entry.check, entry.badge = check, slot
        end
        if entry.check then entry.check:SetVisibility(f.state and V.HitTestInvisible or V.Collapsed) end
        entry.picked = f.state
    end
    if f.state then
        local size, pos = image.Slot:GetSize(), image.Slot:GetPosition()
        entry.badge:SetPosition({X=pos.X+size.X*0.55,Y=pos.Y+size.Y*0.55})
        entry.badge:SetSize({X=size.X*0.5,Y=size.Y*0.5})
    end
end

local function window(body)
    local panel = body:GetParent():GetParent()
    local size = panel:GetParent().Slot:GetSize()
    local margins = panel.Slot:GetOffsets()
    return (size.X - margins.Left - margins.Right)/2, (size.Y - margins.Top - margins.Bottom)/2
end
local function drawMap(panel, tracker, at, art)
    local body = panel.body
    local map = Layout.MAPS[body.MapName:ToString()]
    if not map then return end
    local canvas = body.Canvas_MapBody
    local transform, slot = canvas.RenderTransform, canvas.Slot
    local size, pos = slot:GetSize(), slot:GetPosition()
    local scale = transform.Scale.X
    if size.X <= 0 or size.Y <= 0 or scale <= 0 then return end
    local x, y = pos.X + transform.Translation.X, pos.Y + transform.Translation.Y
    local last = panel.view
    if last and last.x == x and last.y == y and last.scale == scale and last.width == size.X
        and last.height == size.Y and last.revision == tracker.revision and last.map == map and panel.now < last.next then return end
    local hx, hy = window(body)
    local view = {x=x,y=y,width=size.X,height=size.Y,scale=scale,halfX=hx,halfY=hy,map=map,
        revision=tracker.revision,next=panel.now+1000}
    panel.view = view
    local found = View.visible(tracker, panel, at, view)
    for i,f in ipairs(found) do
        local e = panel.pool[i]
        if not e then
            e = {image=make(body.WidgetTree, "Image")}
            panel.pool[i] = e
        end
        local parent = not f.note and panel.layout.effigies == "shown" and body.Canvas_ForIcon_NoMask or body.Canvas_ForIcon_Mask
        if not P.same(e.parent, parent) then
            if e.parent then e.image:RemoveFromParent(); e.side=nil end
            if e.check then e.check:RemoveFromParent(); e.check, e.picked = nil, nil end
            e.slot, e.parent = place(parent, e.image), parent
        end
        if e.hidden then e.image:SetVisibility(V.HitTestInvisible); e.hidden, e.picked = nil, nil end
        if e.x ~= f.left or e.y ~= f.top or e.side ~= f.side then
            e.slot:SetPosition({X=f.left,Y=f.top})
            e.slot:SetSize({X=f.side,Y=f.side})
            e.x, e.y, e.side = f.left, f.top, f.side
        end
        paint(e, f, art, tracker)
    end
    for i=#found+1,#panel.pool do
        local e = panel.pool[i]
        if not e.hidden then
            e.image:SetVisibility(V.Collapsed)
            if e.check then e.check:SetVisibility(V.Collapsed) end
            e.hidden = true
        end
    end
end

local function compassVisible(e, show)
    if e.visible == show then return end
    e.holder:SetRenderOpacity(show and 1 or 0)
    e.visible = show
end

local function drawCompass(panel, tracker, at, art)
    local radius = (panel.range*100)^2
    local function inside(r,d) return d+(r.z-at.Z)^2 <= radius end
    local found = View.select(tracker, panel, at, inside, panel.limit)
    local wanted, used = {}, {}
    for _,f in ipairs(found) do wanted[f.key] = true end
    for k,e in pairs(panel.pool) do
        if not wanted[k] or not valid(e.holder) then
            Compass.remove(panel.body, e.holder, e.id)
            panel.pool[k] = nil
        end
    end
    for _,f in ipairs(found) do
        local e = panel.pool[f.key]
        if not e then
            local holder = StaticFindObject(WIDGETS):Create(panel.body, art(Compass.holder), panel.pc)
            assert(valid(holder), "missing compass marker")
            serial = serial + 1
            e = {holder=holder, image=holder.Image_Icon, id={A=0x50616C69,B=0x73686564,C=0x46696E64,D=serial}}
            panel.pool[f.key] = e
            -- One native row is 67 HUD units. Keep game markers in the first row.
            Compass.attach(panel.body, holder, e.id, {X=f.x,Y=f.y,Z=f.source.z}, panel.range, 68)
            e.image:SetVisibility(V.HitTestInvisible)
        end
        paint(e, f, art, tracker)
        compassVisible(e, View.reserve(used, e.holder.RenderTransform.Translation.X))
    end
end

local function clear(panel)
    for _,e in pairs(panel.pool) do
        if e.holder then Compass.remove(panel.body,e.holder,e.id)
        else
            if valid(e.image) then e.image:RemoveFromParent() end
            if valid(e.check) then e.check:RemoveFromParent() end
        end
    end
    panel.pool, panel.view = {}, nil
end

return function(later, settings, tracker)
    local _, once = P.logger()
    local map, compass = {pool={}}, {pool={}}
    local kept, pc, active, queued, hud = {}
    local function art(path, grey)
        local key = grey and "grey" or path
        if not valid(kept[key]) then
            if grey then kept[key] = P.saturated(pc, art, path, 1)
            elseif path:sub(1,1)=="/" then kept[key] = LoadAsset(path)
            else kept[key] = P.importPicture(pc, P.modFile("Icons", path)) end
        end
        assert(valid(kept[key]), "unavailable collectible icon "..path)
        return kept[key]
    end
    local function adopt(panel,o)
        if not P.live(o) or P.same(o,panel.body) then return end
        clear(panel)
        panel.body, panel.class = o, P.liveClass(o)
        panel.failed, panel.next = nil, 0
    end
    local function watch(panel, path)
        NotifyOnNewObject(path, function(o)
            if panel.enabled and P.live(o) then panel.pending = o end
        end)
    end
    local function show(panel)
        if not panel.enabled then return false end
        if panel.pending then
            adopt(panel, panel.pending)
            panel.pending = nil
        end
        if not panel.body or P.liveClass(panel.body) ~= panel.class then
            panel.body, panel.pool, panel.view = nil, {}, nil
            return false
        end
        -- MainMap and Tree both report visible, even on the inactive tab.
        if panel == map then
            local switch = panel.body:GetParent()
            local selected = valid(switch) and switch:GetActiveWidget()
            if not P.live(selected) then return false end
            adopt(panel, selected)
        end
        if panel.body:IsVisible() then return true end
        panel.failed, panel.next = nil, 0
        return false
    end
    local function update(panel, draw, at, now)
        -- Pause drawing only. Keep watching for a new or reopened widget.
        if panel.failed or (now < panel.next and panel.revision == tracker.revision) then return end
        panel.now, panel.pc, panel.revision = now, pc, tracker.revision
        panel.next = now + (panel==map and 65 or 500)
        local ok,err = pcall(draw, panel, tracker, at, art)
        if not ok then
            panel.failed = true
            pcall(clear,panel)
            once("Collectibles: "..(panel==map and "map" or "compass").." paused until reopen: "..tostring(err))
        end
    end
    local function step()
        local onMap, onCompass = show(map), show(compass)
        if not onMap and map.view then clear(map) end
        if not onMap and not onCompass and not tracker.discover then return 400 end
        local now = os.clock()*1000
        if not valid(pc) then
            local context = onMap and map.body or onCompass and compass.body or hud
            if not valid(context) then return 400 end
            pc = StaticFindObject(UTILITY):GetLocalPlayerController(context)
        end
        if not valid(pc) or not valid(pc.Pawn) then return 400 end
        local at = pc.Pawn:K2_GetActorLocation()
        if onMap then
            if compass.next ~= 0 then
                for _,e in pairs(compass.pool) do
                    if valid(e.holder) then compassVisible(e, false) end
                end
                compass.next = 0
            end
            if map.layout.effigies or map.layout.notes then update(map, drawMap, at, now) end
        elseif onCompass then update(compass, drawCompass, at, now) end
        if tracker.discover and not onMap and not (onCompass and not compass.failed and compass.layout.effigies)
            and (settings.minimap == "off" or settings.minimapEffigies == "off") then
            tracker.visit(pc, now, at)
        end
        return onMap and 65 or 300
    end
    local function tick()
        queued = false
        if not active then return end
        local ok, delay = pcall(step)
        if not ok then once("Collectibles: "..tostring(delay)); delay=1000 end
        queued = true
        later(delay, tick)
    end
    local function configure(panel, prefix, class)
        clear(panel)
        local l = Layout.collectibles(settings, settings[prefix.."Effigies"], settings[prefix.."Notes"])
        panel.layout, panel.enabled, panel.failed, panel.next = l, l.notes or l.effigies or (panel == map and compass.enabled), nil, 0
        if panel.enabled then
            for _, o in ipairs(FindAllOf(class) or {}) do if P.live(o) and o:IsVisible() then adopt(panel,o) end end
        end
    end
    local function apply()
        configure(compass, "compass", "WBP_Ingame_Compass_C")
        configure(map, "worldMap", "WBP_Map_Body_C")
        compass.range, compass.limit = tonumber(settings.compassRange), tonumber(settings.compassLimit)
        tracker.otherNotes = compass.layout.notes or map.layout.notes
        tracker.otherEffigies = compass.layout.effigies or map.layout.effigies
        tracker.discover = compass.layout.effigies=="secret" or map.layout.effigies=="secret"
        active = map.enabled or compass.enabled
        if tracker.discover and not valid(hud) then
            for _,o in ipairs(FindAllOf("WBP_PlayerUI_C") or {}) do if P.live(o) then hud=o end end
        end
        if active and not queued then queued = true; later(1,tick) end
    end
    RegisterLoadMapPreHook(function()
        for _,p in ipairs({map,compass}) do
            p.body, p.pending, p.pool, p.view, p.failed = nil, nil, {}, nil, nil
        end
        kept, pc, hud = {}, nil, nil
    end)
    NotifyOnNewObject("/Game/Pal/Blueprint/UI/WBP_PlayerUI.WBP_PlayerUI_C", function(o)
        if P.live(o) then hud = o end
    end)
    watch(compass,Compass.class)
    watch(map,BODY)
    apply()
    return {apply=apply}
end
