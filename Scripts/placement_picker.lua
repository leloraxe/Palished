-- A single draft per settings window. Only Palworld's Apply writes it to
-- config.lua. The preview and the live HUD share the same layout calculations.
local P = require("palished")
local Map = require("minimap_layout")
local Config = require("config_file")
local V, places = P.Visibility, Config.CHOICES.minimapPlace
local shapeLabels = {off="Off", round="Round", square="Square"}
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
-- There is no player HUD at the title. Use a measured full base there.
local function panels(d,c,at,side,width,height,quest,header)
    local x,y,tx,ty,k,baseY=0,0,0,0,1,nil
    local custom=d.minimapPanels=="custom" and {x=tonumber(d.minimapPanelsX),y=tonumber(d.minimapPanelsY)}
    if custom or d.minimapPanels=="below" and d.minimapPlace=="topright" and Map.inColumn(at,c) then
        x,y,tx,ty,k,baseY=Map.panelTransforms(at,side,c,height,width,quest,custom,header)
    end
    local right=c.X-Map.QUEST_RIGHT+x
    local top=Map.QUEST_TOP+y
    local split=baseY and {x=c.X-Map.QUEST_RIGHT-Map.BASE_WIDE,y=top+quest+baseY,h=header}
    return right+tx*k-Map.QUEST_WIDE,top+ty*k,right-Map.BASE_WIDE*k,top+(quest+(split and header or 0))*k,k,split
end
return function(owner,holder,ui,say,later,measure,changed,visible)
    local picker,d,tiles,presets = {},{},{},{}
    local open,editingStack,generation = false,false,0
    local header,screen,slider,mapTab,stackTab,mapTools,stackTools,game,below
    local draw,canvas,drag,layout,slate,scroll
    local left,top,side,qx,qy,bx,by,k,split
    local W,H,Q,head=518,609,73.3,70
    local resize,frames=nil,0
    local function sample()
        if not measure then return false end
        local ok,w,h,q,info=pcall(measure)
        if not ok or not w or not h or not q or w<=0 or h<=0 or q<0 or q>h then return false end
        if w==W and h==H and q==Q and head==info then return false end
        W,H,Q,head=w,h,q,info
        return true
    end
    -- Keep the shape in the same draft as size and position. Never infer it
    -- from a native selector index when the player applies another setting.
    local shapeRow = ui.box(holder,"HorizontalBox")
    local shapeButtons,originalShape = {},nil
    local function selectShape(shape)
        d.minimap=shape
        for key,b in pairs(shapeButtons) do b:SetTabActive(key==shape) end
    end
    for i,key in ipairs(Config.CHOICES.minimap) do
        shapeButtons[key]=ui.button(shapeRow,i-1,say(shapeLabels[key]),function()
            if key==d.minimap or not visible() then return end
            selectShape(key)
            changed(owner)
            if open and draw then draw() end
        end)
    end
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
    local function refresh()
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
    local function hit(u,v)
        for i,t in ipairs(tiles) do
            if inside(u,v,t.x,t.y,t.w,t.h) then return i end
        end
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
        if drag and drag.target then return end
        if not drag then
            local i=hit(u,v)
            if i then
                if held then drag={widget=screen,box=box,target=i} end
                jump(i)
                return
            end
        end
        local x,y=u*canvas.X,v*canvas.Y
        if not drag then
            local dx,dy,grab=0,0,false
            if editingStack then
                dx,dy=-W/2,-H/2
                if Q>0 and inside(x,y,qx,qy,Map.QUEST_WIDE,Q) then dx,dy,grab=qx-x,qy-y,true
                elseif split and inside(x,y,split.x,split.y,Map.BASE_WIDE,split.h) then
                    dx,dy,grab=split.x-x+Map.BASE_WIDE-Map.QUEST_WIDE,split.y-y-Q,true
                elseif H-Q>5 and inside(x,y,bx,by,Map.BASE_WIDE*k,(H-Q-(split and split.h or 0))*k) then
                    dx,dy,grab=(bx-x)/k+Map.BASE_WIDE-Map.QUEST_WIDE,(by-y)/k-Q-(split and split.h or 0),true
                end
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
        if widget then move(widget,true);return end
        frames=frames+1
        if frames>=12 then
            frames=0
            local ok,c=pcall(viewport,owner,layout)
            local changed=sample()
            if ok and c and (c.X~=canvas.X or c.Y~=canvas.Y) then
                canvas=c
                resize()
                changed=true
            end
            if changed then draw() end
        end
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
        local scale,width,height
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
        local size=ui.widget("SizeBox")
        local holderSlot=preview:AddChildToVerticalBox(size)
        holderSlot:SetHorizontalAlignment(2)
        holderSlot:SetPadding({Left=0,Top=7,Right=0,Bottom=7})
        local area=ui.widget("HorizontalBox")
        size:AddChild(area)
        screen=ui.button(area,0,"",click)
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
        -- Keep the landmarks in HUD units, even on a wider screen.
        local background=image(edge,1)
        local field=image(ink,2)
        local marks={}
        local function mark(color)
            marks[#marks+1]=image(color,3)
        end
        mark(light)
        for i=1,5 do mark(light) end
        mark(light);mark(edge)
        for i=1,3 do mark(edge) end
        mark(edge);mark(edge)
        local function panel(lines)
            local body=image(edge,6)
            local stripe=image(gold,7)
            local rows={}
            for i=1,lines do rows[i]=image(i==1 and gold or light,7) end
            return function(x,y,w,h)
                x,y,w,h=x*scale,y*scale,w*scale,h*scale
                if h<3 then
                    body:SetLayout(rect(0,0,0,0))
                    stripe:SetLayout(rect(0,0,0,0))
                    for _,r in ipairs(rows) do r:SetLayout(rect(0,0,0,0)) end
                    return
                end
                body:SetLayout(rect(x,y,w,h))
                stripe:SetLayout(rect(x,y,3,h))
                for i,r in ipairs(rows) do
                    r:SetLayout(rect(x+w*0.08,y+h*(i-0.6)/lines,w*(i==1 and 0.52 or 0.8),math.min(3,h/lines*0.55)))
                end
            end
        end
        local quest,base,counts=panel(2),panel(7),panel(2)
        local pin,pinImage=image(cyan)
        local glyph,icon=image({R=1,G=1,B=1,A=1})
        local loaded,texture=pcall(LoadAsset,arrow)
        if loaded and P.valid(texture) then icon:SetBrushFromTexture(texture,false) end
        local shapes,current={},nil
        for _,s in ipairs({"round","square"}) do
            shapes[s]=P.importPicture(owner,P.modFile("Icons","minimap-"..s..".png"))
        end
        local pale={R=0.69,G=0.89,B=1,A=0.85}
        local selected={R=0.10,G=0.94,B=1,A=1}
        for i in ipairs(places) do
            local slot,w=image(pale,11)
            local border,b=image(ink,10)
            local function rounded(widget,r)
                local brush=widget.Brush
                brush.DrawAs=4 -- RoundedBox, fixed corner radii
                brush.OutlineSettings.RoundingType=0
                brush.OutlineSettings.CornerRadii={X=r,Y=r,Z=r,W=r}
                widget:SetBrush(brush)
            end
            if not pcall(function() rounded(w,6);rounded(b,8) end) and P.valid(shapes.square) then
                w:SetBrushFromTexture(shapes.square,false)
                b:SetBrushFromTexture(shapes.square,false)
            end
            tiles[i]={slot=slot,border=border,image=w}
        end
        resize=function()
            -- Limit both dimensions to the actual viewport and the available
            -- settings column. Keep the screen aspect ratio, including 21:9.
            local available=math.max(canvas.X*0.38,canvas.X-780)
            scale=math.min(0.38,416/canvas.Y,available/canvas.X)
            width,height=canvas.X*scale,canvas.Y*scale
            size:SetWidthOverride(width+4)
            size:SetHeightOverride(height+4)
            background:SetLayout(rect(0,0,width,height))
            field:SetLayout(rect(2,2,width-4,height-4))
            local function hud(i,x,y,w,h)
                marks[i]:SetLayout(rect(x*scale,y*scale,w*scale,h*scale))
            end
            hud(1,canvas.X/2-360,38,720,5)
            for i=-2,2 do hud(i+4,canvas.X/2+i*120-2,24,4,i==0 and 40 or 24) end
            hud(7,60,canvas.Y-115,245,13)
            hud(8,60,canvas.Y-89,220,9)
            for i=1,3 do hud(8+i,canvas.X-235,canvas.Y-278+(i-1)*37,175,28) end
            hud(12,canvas.X-384,canvas.Y-157,150,95)
            hud(13,canvas.X-220,canvas.Y-157,160,95)
            local n=math.min(27,height*0.08)
            for i,t in ipairs(tiles) do
                local a=Map.PLACES[places[i]].anchor
                local x,y=9+a.X*(width-n-18),9+a.Y*(height-n-18)
                t.slot:SetLayout(rect(x,y,n,n))
                t.border:SetLayout(rect(x-2,y-2,n+4,n+4))
                t.x,t.y,t.w,t.h=(x-3)/width,(y-3)/height,(n+6)/width,(n+6)/height
            end
        end
        resize()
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
            local s=d.minimap=="round" and "round" or "square"
            if current~=s and P.valid(shapes[s]) then pinImage:SetBrushFromTexture(shapes[s],false);current=s end
            local place=Map.PLACES[d.minimapPlace]
            local at=Map.fit(place,side,d.minimapOffsetX,d.minimapOffsetY,0,canvas)
            left=place.anchor.X*canvas.X+at.X-place.align.X*side
            top=place.anchor.Y*canvas.Y+at.Y-place.align.Y*side
            local x,y,n=left*scale,top*scale,side*scale
            pin:SetLayout(rect(x,y,n,n))
            local a=Map.ARROW_SIZE*scale
            glyph:SetLayout(rect(x+(n-a)/2,y+(n-a)/2,a,a))
            pin:SetZOrder(editingStack and 4 or 8)
            glyph:SetZOrder(editingStack and 5 or 9)
            qx,qy,bx,by,k,split=panels(d,canvas,at,side,W,H,Q,head)
            quest(qx,qy,Map.QUEST_WIDE,Q)
            base(bx,by,Map.BASE_WIDE*k,(H-Q-(split and split.h or 0))*k)
            if split then counts(split.x,split.y,Map.BASE_WIDE,split.h) else counts(0,0,0,0) end
            local which=activePlace()
            for i,t in ipairs(tiles) do t.image:SetColorAndOpacity(i==which and selected or pale) end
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
        refresh()
        if not open then return end
        local token=generation
        later(1,function()
            if token~=generation or not ui.current() or not open then return end
            local ok,err=pcall(function()
                local changed=sample()
                if not draw then build() elseif changed then draw() end
                if layout then poll(token) end
            end)
            if not ok then once("Placement preview: "..tostring(err)) end
        end)
    end)
    preview:SetVisibility(V.Collapsed)
    function picker.fill(values)
        for _,key in ipairs(fields) do d[key]=values[key] or Config.default(key) end
        originalShape=values.minimap
        selectShape(originalShape)
        refresh()
    end
    function picker.write(values,saved)
        for _,key in ipairs(fields) do values[key]=d[key] end
        -- A manual edit since the menu opened wins if the shape was untouched.
        values.minimap=d.minimap==originalShape and saved.minimap or d.minimap
    end
    return picker
end
