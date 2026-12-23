-- A single draft per settings window. Only Palworld's Apply writes it to
-- config.lua. The preview and the live HUD share the same layout calculations.
local P = require("palished")
local Map = require("minimap_layout")
local Config = require("config_file")
local V, places = P.Visibility, Config.CHOICES.minimapPlace
local fields = {"minimapPlace","minimapSize","minimapOffsetX","minimapOffsetY",
    "minimapPanels","minimapPanelsX","minimapPanelsY"}
local sizes = {{"xsmall","Extra small"},{"small","Small"},{"medium","Medium"},{"large","Large"},{"xlarge","Extra large"}}
local arrow = "/Game/Pal/Texture/UI/InGame/T_icon_map_player.T_icon_map_player"
local _, once = P.logger()
local function rect(x,y,w,h)
    return {Anchors={Minimum={X=0,Y=0},Maximum={X=0,Y=0}},
        Offsets={Left=x,Top=y,Right=w,Bottom=h},Alignment={X=0,Y=0}}
end
local function viewport(owner, lib)
    local view, scale = lib:GetViewportSize(owner), lib:GetViewportScale(owner)
    local c = {X=view.X/scale,Y=view.Y/scale}
    if Map.known(c) then return c end
end
local function round(n,limit)
    return math.max(0,math.min(limit,math.floor(n+0.5)))
end
local function indexOf(place)
    for i,key in ipairs(places) do if place == key then return i end end
end
-- The live column varies with the quest and number of workers. Use a
-- representative height in the editor and measure the actual list in play.
local W, Q, H = Map.QUEST_WIDE, 120, 380
local function panels(d,c,at,side)
    local x,y = c.X - W - Map.QUEST_RIGHT, Map.QUEST_TOP
    if d.minimapPanels == "custom" then
        local dx,dy = Map.panelShift(c,tonumber(d.minimapPanelsX),tonumber(d.minimapPanelsY),W,H)
        return x+dx,y+dy,x+dx,y+dy+Q,1
    end
    if d.minimapPanels == "below" and d.minimapPlace == "topright" and Map.inColumn(at,c) then
        local dy,qx,qy,k = Map.panels(at,side,c,H,W,Q)
        return x+qx*k,y+dy+qy*k,x+W*(1-k),y+dy+Q*k,k
    end
    return x,y,x,y+Q,1
end
return function(owner,holder,ui,say,later,labels,changed,shape,visible)
    local picker,d,tiles,presets = {},{},{},{}
    local open,editingStack,generation = false,false,0
    local header,screen,slider,mapTab,stackTab,mapTools,stackTools,game,below
    local draw,canvas,drag,layout,slate,scroll
    local left,top,side,qx,qy,bx,by,k
    local heading = ui.box(holder,"HorizontalBox")
    local preview = ui.box(holder,"VerticalBox")
    local function activePlace()
        if not editingStack then
            if d.minimapOffsetX=="0" and d.minimapOffsetY=="0" then return indexOf(d.minimapPlace) end
        elseif d.minimapPanels=="custom" then
            local x,y = tonumber(d.minimapPanelsX),tonumber(d.minimapPanelsY)
            if (x==0 or x==1000) and y%500==0 then return (x==0 and 1 or 2)+(y==0 and 0 or y==500 and 4 or 2) end
        end
    end
    function picker.refresh()
        side = Map.size(d.minimapSize)
        if open then
            header:SetName(FText("-   "..say("Click or drag to move")),0)
            if draw then draw() end
        else
            header:SetName(FText("+   "..say("Place on the screen")),0)
        end
        header:SetTabActive(open)
    end
    local function update(values)
        if not open or not ui.current() then return end
        local dirty = false
        for key,v in pairs(values) do
            if d[key]~=v then d[key],dirty=v,true end
        end
        if dirty then
            changed(owner)
            side=Map.size(d.minimapSize)
            draw()
        end
    end
    local function stack(x,y)
        update({minimapPanels="custom",minimapPanelsX=tostring(x),minimapPanelsY=tostring(y)})
    end
    local function jump(i)
        if editingStack then
            local a=Map.PLACES[places[i]].anchor
            stack(math.floor(1000*a.X),math.floor(1000*a.Y))
        else
            update({minimapPlace=places[i],minimapOffsetX="0",minimapOffsetY="0"})
        end
    end
    -- UE4SS builds that omit FGeometry's native fields return (0,0) even
    -- for a visible button. Derive its rectangle from the actual Settings
    -- slots and the distance to the bottom of the scrollable content.
    local function bounds(widget)
        local list=owner.WBP_PalCommonScrollList
        local frame=owner.CanvasPanel_Settings.Slot:GetLayout()
        local margins=list.Slot:GetLayout().Offsets
        local pad=list:GetParent().Slot.Padding
        local gutter=scroll:GetDesiredSize().X-holder:GetParent():GetDesiredSize().X
        local x=frame.Offsets.Left+pad.Left+margins.Left
        local width=canvas.X-x-frame.Offsets.Right-pad.Right-margins.Right-gutter
        local bottom=canvas.Y*frame.Anchors.Maximum.Y+frame.Offsets.Bottom*(1-frame.Alignment.Y)
            -pad.Bottom-margins.Bottom+scroll:GetScrollOffsetOfEnd()-scroll:GetScrollOffset()
        for i=holder:GetChildrenCount()-1,0,-1 do
            local child=holder:GetChildAt(i)
            if child:GetVisibility()~=V.Collapsed then
                local p=child.Slot.Padding
                bottom=bottom-p.Bottom
                if P.same(child,preview) then break end
                bottom=bottom-child:GetDesiredSize().Y-p.Top
            end
        end
        local r=widget:GetDesiredSize()
        if widget==slider then return x+2,bottom-2-r.Y,width-4,r.Y end
        local tools=editingStack and stackTools or mapTools
        return x+(width-r.X)/2,bottom-tools:GetDesiredSize().Y-9-r.Y,r.X,r.Y
    end
    local function pointer(widget)
        if slate then
            local g=widget:GetCachedGeometry()
            local r=slate:GetLocalSize(g)
            if r.X>0 and r.Y>0 then
                local p=slate:AbsoluteToLocal(g,layout:GetMousePositionOnPlatform())
                return p.X/r.X,p.Y/r.Y
            end
        end
        local p=layout:GetMousePositionOnViewport(owner)
        -- Measure once per grab. Scrolling still moves the editor under the pointer.
        local box=drag and drag.box
        local offset=scroll:GetScrollOffset()
        if not box then
            local x,y,w,h=bounds(widget)
            if w<=0 or h<=0 then return end
            box={x=x,y=y+offset,w=w,h=h}
        end
        return (p.X-box.x)/box.w,(p.Y+offset-box.y)/box.h,box
    end
    local function inside(x,y,l,t,w,h)
        return x>=l and x<=l+w and y>=t and y<=t+h
    end
    local function move(widget,held)
        local u,v,box=pointer(widget)
        if not u then return end
        if not drag and not inside(u,v,0,0,1,1) then return end
        if widget==slider then
            if held and not drag then drag={widget=slider,box=box} end
            local n=Map.MIN_SIZE+round((u-0.02)/0.96*(Map.MAX_SIZE-Map.MIN_SIZE),Map.MAX_SIZE-Map.MIN_SIZE)
            update({minimapSize=tostring(n)})
            return
        end
        local x,y=u*canvas.X,v*canvas.Y
        if not drag then
            local dx,dy,grab=0,0,false
            if editingStack then
                dx,dy=-W/2,-H/2
                if inside(x,y,qx,qy,W,Q) then dx,dy,grab=qx-x,qy-y,true
                elseif inside(x,y,bx,by,W*k,(H-Q)*k) then dx,dy,grab=(bx-x)/k,(by-y)/k-Q,true end
            elseif inside(x,y,left,top,side,side) then
                dx,dy,grab=left+side/2-x,top+side/2-y,true
            end
            drag={widget=screen,box=box,dx=dx,dy=dy,x=x,y=y}
            if grab then return end
        elseif x==drag.x and y==drag.y then return end
        drag.x,drag.y=x,y
        x,y=x+drag.dx,y+drag.dy
        if editingStack then
            local w,h=Map.panelRoom(canvas,W,H)
            stack(round(x/math.max(1,w)*1000,1000),round(y/math.max(1,h)*1000,1000))
        else
            local key,ox,oy=Map.placeAt(x,y,side,canvas)
            update({minimapPlace=key,minimapOffsetX=tostring(ox),minimapOffsetY=tostring(oy)})
        end
    end
    local function click(widget)
        if open and layout and (not drag or drag.widget==widget) then
            move(widget,false)
            drag=nil
        end
    end
    local function track()
        local widget
        if screen.WBP_PalCommonButton:IsPressed() then widget=screen
        elseif not editingStack and slider.WBP_PalCommonButton:IsPressed() then widget=slider end
        if drag and widget~=drag.widget then drag=nil end
        if widget then move(widget,true) end
    end
    local function poll(token)
        if token~=generation or not open or not ui.current() or not P.valid(screen) then return end
        if visible() then
            local ok,err=pcall(track)
            if not ok then drag=nil;once("Placement preview: "..tostring(err));return end
        else drag=nil end
        later(drag and 16 or 40,function() poll(token) end)
    end
    local function build()
        layout=P.find("/Script/UMG.Default__WidgetLayoutLibrary")
        slate=P.find("/Script/UMG.Default__SlateBlueprintLibrary")
        scroll=owner.GameSettings:GetParent()
        local ok,c=pcall(viewport,owner,layout)
        canvas=ok and c or {X=1920,Y=1080}
        local scale=math.min(0.30,320/canvas.Y,620/canvas.X)
        local width,height=canvas.X*scale,canvas.Y*scale
        local function row(parent) return ui.box(parent,"HorizontalBox") end
        local function target(b)
            editingStack,drag=b,nil
            mapTab:SetTabActive(not b)
            stackTab:SetTabActive(b)
            stackTools:SetVisibility(b and V.SelfHitTestInvisible or V.Collapsed)
            mapTools:SetVisibility(b and V.Collapsed or V.SelfHitTestInvisible)
            draw()
        end
        local tabs=row(preview)
        mapTab=ui.button(tabs,0,say("Minimap"),function() target(false) end)
        stackTab=ui.button(tabs,1,say("Quest and base panels"),function() target(true) end)
        local line=row(preview)
        local function column(order)
            local col=ui.widget("VerticalBox")
            line:AddChildToHorizontalBox(col):SetSize({SizeRule=1,Value=1})
            for _,i in ipairs(order) do
                local r=row(col)
                r.Slot:SetSize({SizeRule=1,Value=1})
                r.Slot:SetVerticalAlignment(2)
                tiles[i]=ui.button(r,i,say(labels[i]),function() jump(i) end)
            end
        end
        column({1,5,3})
        local size=ui.widget("SizeBox")
        line:AddChildToHorizontalBox(size):SetPadding({Left=14,Top=7,Right=14,Bottom=7})
        size:SetWidthOverride(width+4)
        size:SetHeightOverride(height+4)
        local area=ui.widget("HorizontalBox")
        size:AddChild(area)
        screen=ui.button(area,0,"",click)
        column({2,6,4})
        local root=screen.WidgetTree.RootWidget
        root:GetChildAt(0).Slot:SetLayout({Anchors={Minimum={X=0,Y=0},Maximum={X=1,Y=1}},
            Offsets={Left=0,Top=0,Right=0,Bottom=0},Alignment={X=0,Y=0}})
        mapTools=ui.box(preview,"VerticalBox")
        local choices=row(mapTools)
        for i,pair in ipairs(sizes) do
            presets[i]=ui.button(choices,i,say(pair[2]),function() update({minimapSize=pair[1]}) end)
        end
        slider=ui.button(row(mapTools),0,"",click)
        stackTools=row(preview)
        game=ui.button(stackTools,0,say("Game's place"),function() update({minimapPanels="game"}) end)
        below=ui.button(stackTools,1,say("Left and below"),function() update({minimapPanels="below"}) end)

        local ink={R=0.012,G=0.028,B=0.043,A=1}
        local edge={R=0.13,G=0.25,B=0.31,A=1}
        local light={R=0.30,G=0.54,B=0.61,A=1}
        local cyan={R=0.015,G=0.59,B=0.92,A=1}
        local gold={R=1,G=0.64,B=0.18,A=1}
        local function image(color,z,parent)
            local w=ui.widget("Image")
            local slot=(parent or root):AddChildToCanvas(w)
            slot:SetZOrder(z or 2)
            w:SetVisibility(V.HitTestInvisible)
            w:SetColorAndOpacity(color)
            return slot,w
        end
        local function block(x,y,w,h,color,z)
            local slot=image(color,z)
            slot:SetLayout(rect(x*width,y*height,w*width,h*height))
        end
        block(0,0,1,1,edge,1)
        block(0.004,0.007,0.992,0.986,ink)
        block(0.37,0.067,0.26,0.006,light,3)
        for i=-2,2 do block(0.498+i*0.057,0.045,0.004,i==0 and 0.05 or 0.027,light,3) end
        block(0.035,0.87,0.172,0.018,light,3)
        block(0.035,0.90,0.135,0.012,edge,3)
        block(0.808,0.84,0.069,0.085,edge,3)
        block(0.885,0.84,0.076,0.085,edge,3)
        local function panel(lines)
            local body=image(edge)
            local stripe=image(gold)
            local rows={}
            for i=1,lines do rows[i]=image(i==1 and gold or light) end
            return function(x,y,w,h,z)
                x,y,w,h=x*scale,y*scale,w*scale,h*scale-3
                body:SetZOrder(z);body:SetLayout(rect(x,y,w,h))
                stripe:SetZOrder(z+1);stripe:SetLayout(rect(x,y,3,h))
                for i,r in ipairs(rows) do
                    r:SetZOrder(z+1)
                    r:SetLayout(rect(x+w*0.08,y+h*(i-0.6)/lines,w*(i==1 and 0.52 or 0.8),3))
                end
            end
        end
        local quest,base=panel(2),panel(5)
        local pin,pinImage=image(cyan)
        local glyph,icon=image({R=1,G=1,B=1,A=1})
        local loaded,texture=pcall(LoadAsset,arrow)
        if loaded and P.valid(texture) then icon:SetBrushFromTexture(texture,false) end
        local shapes,current={},nil
        for _,s in ipairs({"round","square"}) do
            shapes[s]=P.importPicture(owner,P.modFile("Icons","minimap-"..s..".png"))
        end
        local trackRoot=slider.WidgetTree.RootWidget
        local rail=image(edge,2,trackRoot)
        local fill=image(cyan,3,trackRoot)
        local thumb=image(light,4,trackRoot)
        local function bar(slot,a,b,w,h)
            slot:SetLayout({Anchors={Minimum={X=a,Y=1},Maximum={X=b,Y=1}},
                Offsets={Left=-w/2,Top=-h/2-5,Right=w,Bottom=h},Alignment={X=0,Y=0}})
        end
        bar(rail,0.02,0.98,0,3)
        draw=function()
            local s=shape()=="round" and "round" or "square"
            if current~=s and P.valid(shapes[s]) then pinImage:SetBrushFromTexture(shapes[s],false);current=s end
            local place=Map.PLACES[d.minimapPlace]
            local at=Map.fit(place,side,d.minimapOffsetX,d.minimapOffsetY,0,canvas)
            left=place.anchor.X*canvas.X+at.X-place.align.X*side
            top=place.anchor.Y*canvas.Y+at.Y-place.align.Y*side
            local x,y,n=left*scale,top*scale,side*scale
            pin:SetLayout(rect(x,y,n,n))
            glyph:SetLayout(rect(x+n*0.27,y+n*0.27,n*0.46,n*0.46))
            pin:SetZOrder(editingStack and 4 or 8)
            glyph:SetZOrder(editingStack and 5 or 9)
            qx,qy,bx,by,k=panels(d,canvas,at,side)
            quest(qx,qy,W,Q,6)
            base(bx,by,W*k,(H-Q)*k,6)
            local which=activePlace()
            for i,b in ipairs(tiles) do b:SetTabActive(i==which) end
            for i,b in ipairs(presets) do b:SetTabActive(side==Map.SIZES[sizes[i][1]]) end
            game:SetTabActive(d.minimapPanels=="game")
            below:SetTabActive(d.minimapPanels=="below")
            slider:SetName(FText(side.."     "..say("Drag to resize")),0)
            local t=0.02+0.96*(side-Map.MIN_SIZE)/(Map.MAX_SIZE-Map.MIN_SIZE)
            bar(fill,0.02,t,0,3)
            bar(thumb,t,t,12,10)
        end
        target(editingStack)
    end
    header=ui.button(heading,0,say("Place on the screen"),function()
        open,generation,drag=not open,generation+1,nil
        preview:SetVisibility(open and V.SelfHitTestInvisible or V.Collapsed)
        picker.refresh()
        if not open then return end
        local token=generation
        later(1,function()
            if token~=generation or not ui.current() or not open then return end
            local ok,err=pcall(function()
                if not draw then build() end
                if layout then poll(token) end
            end)
            if not ok then once("Placement preview: "..tostring(err)) end
        end)
    end)
    preview:SetVisibility(V.Collapsed)
    function picker.fill(values)
        for _,key in ipairs(fields) do d[key]=values[key] or Config.default(key) end
        picker.refresh()
    end
    function picker.write(values)
        for _,key in ipairs(fields) do values[key]=d[key] end
    end
    return picker
end
