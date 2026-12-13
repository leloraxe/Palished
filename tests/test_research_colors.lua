-- Behavioral harness: the research lab in each work's color, driven through the real research_colors.lua on a fake engine.
-- After the tree's TreeConstruct, every band (WBP_Research_TreeLv_C) in VerticalBox_Lv takes the color of the tree's work
-- (ResearchType) and keeps its own alpha: the game's seven, and an eighth another mod adds; each band's icon takes the
-- color too, a step brighter at each level up, its alpha kept, up to the last one in the work's own color; the header row's base (the game's gold
-- made dark), the lines above and under the tree, the line under each band, the background and its outline take it too,
-- the texts (bands' labels, header) a lighter one, the scrollbar's thumb a dark one at rest and the color when hovered. A band another mod adds after this hook is painted right
-- after the hooks. Another child of the box is left alone. Each node's gold picture is redrawn in the color, once per size
-- on a render target the nodes share, with its glow and ring in the color too. The grid behind the
-- tree gets the work's research icon, four times where the pattern's "+" sit, on one render target made, drawn and set
-- in one call and reused after, tinted with the work's color at the pattern's alpha; it waits for the icon the game loads,
-- a bounded number of times, and gives up when a newer tree came. A work without a color keeps the game's gold and gets
-- its icons, header, lines and grid back. One 33 ms loop while the tree is shown takes the strip under the last band out
-- of the scroll (a negative bottom padding on the scroll box's slot, once measured) and, for the parallax, moves the
-- grid's UV region by half the scroll over the grid's height, written only when the scroll changed; stopped when the
-- tree is hidden, at a map load or on an error. The hook waits for the tree's class, its tries are bounded, nothing of /Game is looked up or loaded.
local root=arg[1] or './'
package.path=root..'Scripts/?.lua;'..package.path -- palished.lua, which the module shares
local realprint=print
local SRC=assert(io.open(root..'Scripts/research_colors.lua')):read('a')
local PATH='/Game/Pal/Blueprint/UI/UserInterface/IngameMenu/Research/WBP_Research_Tree.WBP_Research_Tree_C'
local HOOK=PATH..':TreeConstruct'
local RENDERING='/Script/Engine.Default__KismetRenderingLibrary'
local LOADED="[Palished] Loaded: research lab in each work's color, its grid drifts and follows the scroll"
-- the game's band tint (WBP_Research_TreeLv, SetLevelHeight): gold, alpha rising with the level
local GOLD={R=1,G=0.862745,B=0.2}
local ALPHAS={0.121569,0.180392,0.239216,0.301961,0.360784,0.435294,0.498}
-- the band icon's own color (WBP_ResearchEffectIcon) and the grid's (WBP_ResearchMenu's Image_Base_GridTile)
local ICON_GOLD={R=1,G=0.863,B=0.202,A=1}
local GRID_GOLD={R=1,G=0.907,B=0.2,A=0.07}
local LINE_GOLD={R=1,G=0.863,B=0.202,A=1}                -- Image_Frame_T and Image_Frame_B
local HEADER_GOLD={R=0.147,G=0.127,B=0.028,A=0.702}      -- Canvas_WorkComp's Image_WorkLevel_TextBase
local GRD_GOLD,OUTLINE={R=1,G=0.883,B=0,A=0.07},{R=1,G=0.808,B=0.5,A=0.2} -- Image_Base_Grd, Image_AreaFrame
local TEXT_GOLD={R=1,G=0.863,B=0.202}                    -- every text, each with its own alpha
local THUMB_GOLD,THUMB_BLUE={R=0.4,G=0.359,B=0.16,A=1},{R=0,G=0.485,B=1,A=1} -- the bar's thumb at rest, hovered or dragged
-- the icon fills the module must use, by EPalWorkSuitability (fill_colours.py of .local/research-colours-20261212/)
local ICONS={[1]={237,109,69},[2]={66,238,246},[3]={180,249,72},[4]={247,204,0},[5]={254,222,157},[7]={194,120,42},
    [8]={152,173,221},[10]={183,205,85},[11]={119,241,248}}
-- the research icon of each of them (MainTypeIcons of WBP_ResearchEffectIcon)
local RESEARCH={[1]='00',[2]='01',[3]='02',[4]='03',[5]='04',[7]='06',[8]='07',[10]='08',[11]='09'}

local E
local function obj(t) t=t or {};t.alive=true;function t:IsValid() return self.alive end return t end
local function param(v) return {get=function() return v end} end
local function fname(name) return {ToString=function() return name end} end
local function class(name) return {GetFName=function() return fname(name) end} end
local function named(t,name,cls) t=obj(t);function t:GetFName() return fname(name) end;function t:GetClass() return class(cls or name) end return t end
local function texture(name) return named({},name,'Texture2D') end
local function researchIcon(work) return texture('T_icon_Research_PalWork_'..RESEARCH[work]..'_0') end
local function rgba(c) return {R=c.R,G=c.G,B=c.B,A=c.A} end
local function full(c) for _,k in ipairs({'R','G','B','A'}) do assert(type(c[k])=='number','a full linear color') end end
local function image(name,c)
    local im=named({ColorAndOpacity=rgba(c)},name,'Image')
    function im:SetColorAndOpacity(x) full(x);self.ColorAndOpacity=rgba(x) end
    return im
end
local function panel(name,children)
    local p=named({children=children},name,'CanvasPanel')
    function p:GetChildrenCount() return #self.children end
    function p:GetChildAt(i) return self.children[i+1] end
    return p
end
-- a text block of the game, gold at its own alpha; written as a slate color with a specified color
local function text(name,alpha)
    local x=named({ColorAndOpacity={SpecifiedColor={R=TEXT_GOLD.R,G=TEXT_GOLD.G,B=TEXT_GOLD.B,A=alpha}}},name,'BP_PalTextBlock_C')
    function x:SetColorAndOpacity(c) assert(c.ColorUseRule==0,'a specified color');full(c.SpecifiedColor);self.ColorAndOpacity={SpecifiedColor=rgba(c.SpecifiedColor)} end
    return x
end
-- a band as the game's SetLevelHeight leaves it: its Image_Base gold at its level's alpha, its icon the work's, in gold
local function band(alpha,icon)
    local b=named({},'WBP_Research_TreeLv_C_'..alpha,'WBP_Research_TreeLv_C')
    b.Image_Base=named({ColorAndOpacity={R=GOLD.R,G=GOLD.G,B=GOLD.B,A=alpha}},'Image_Base','Image')
    function b.Image_Base:SetColorAndOpacity(c) E.writes=E.writes+1;full(c);self.ColorAndOpacity=rgba(c) end
    b.WBP_ResearchEffectIcon=named({ColorAndOpacity=rgba(ICON_GOLD),Icon=obj({Brush={ResourceObject=icon}})},'WBP_ResearchEffectIcon','WBP_ResearchEffectIcon_C')
    function b.WBP_ResearchEffectIcon:SetColorAndOpacity(c) E.iconWrites=E.iconWrites+1;full(c);self.ColorAndOpacity=rgba(c) end
    -- its widget tree: the line under it and its "Lv." and number, which are no variables of the band
    b.line=image('Image_LvLine',LINE_GOLD);b.lv,b.number=text('BP_PalTextBlock_C',1),text('BP_PalTextBlock_Level',1)
    -- the label's look, which the research bar's badge copies: "Lv." bold 10 (the game's word), the number medium 14, a
    -- pixel up
    b.lv.Font,b.lv.Slot,b.lv.FontSizeOverride_VeryLarge={TypefaceFontName='Bold',Size=10},{Padding={Left=0,Top=0,Right=0,Bottom=0}},12
    function b.lv:GetText() return {text='Lv.'} end
    b.number.Font,b.number.Slot,b.number.FontSizeOverride_VeryLarge={TypefaceFontName='Medium',Size=14},{Padding={Left=0,Top=-1,Right=0,Bottom=0}},16
    b.WidgetTree=obj({RootWidget=panel('CanvasPanel',{named({},'Spacer'),b.Image_Base,b.line,
        panel('Canvas_Icon',{b.WBP_ResearchEffectIcon,panel('HorizontalBox_0',{b.lv,b.number})})})})
    return b
end
local function other() -- a child of the box that is no band
    local s=named({},'Spacer')
    s.Image_Base=obj({});function s.Image_Base:SetColorAndOpacity() error('not a band') end
    return s
end
local function seven(icon) local c={} for i=1,7 do c[i]=band(ALPHAS[i],icon) end return c end
-- the grid: the game's dot pattern tinted gold at 7 %
local PATTERN=texture('T_prt_pattern_Dot')
local function newGrid()
    local g=named({ColorAndOpacity=rgba(GRID_GOLD),Brush={ResourceObject=PATTERN,UVRegion={Min={X=0,Y=0},Max={X=0,Y=0},bIsValid=0}}},'Image_Base_GridTile','Image')
    function g:SetBrushResourceObject(o) E.sets=E.sets+1;self.Brush.ResourceObject=o end
    function g:SetColorAndOpacity(c) full(c);self.ColorAndOpacity=rgba(c) end
    function g:InvalidateLayoutAndVolatility() E.invalidates=E.invalidates+1 end
    return g
end
-- a node of the tree as the game builds it (WBP_Research_TreeIcon_C): its small and large looks, each with a lock canvas
-- and a researched one; the researched one shows the game's gold picture under a white tint, and a faint gold glow over it
-- (2 % small, 5 % large); the large one's ring turns while it is researched, light gold (255,245,188)
local NODE_PICTURES={texture('T_prt_Research_IconBase_0_On'),texture('T_prt_Research_IconBase_1_On')}
for i,size in ipairs({128,256}) do local p=NODE_PICTURES[i] function p:Blueprint_GetSizeX() return size end function p:Blueprint_GetSizeY() return size end end
local NODE_GOLD={R=1,G=0.863157,B=0.198069}               -- the glow's gold, 255,239,123: the pictures' own
local RING_GOLD={R=1,G=0.913099,B=0.502886,A=1}
local holders={}                                           -- the node images, which hold their render target
local function nodeImage(name,picture)
    local im=named({ColorAndOpacity={R=1,G=1,B=1,A=1},Brush={ResourceObject=picture,TintColor={SpecifiedColor={R=1,G=1,B=1,A=1}}}},name,'Image')
    function im:SetBrushResourceObject(o) E.nodeSets=E.nodeSets+1;self.Brush.ResourceObject=o end
    holders[#holders+1]=im
    return im
end
local function node()
    local n=named({},'WBP_Research_TreeIcon_C_1','WBP_Research_TreeIcon_C')
    n.base={nodeImage('Image_Base_S',NODE_PICTURES[1]),nodeImage('Image_Base_L',NODE_PICTURES[2])}
    n.glow={image('Image_Base_S_Grd',{R=NODE_GOLD.R,G=NODE_GOLD.G,B=NODE_GOLD.B,A=0.02}),image('Image_Base_L_Grd',{R=NODE_GOLD.R,G=NODE_GOLD.G,B=NODE_GOLD.B,A=0.05})}
    n.off={image('Image_Base_S_0',{R=1,G=1,B=1,A=1}),image('Image_Base_L_0',{R=1,G=1,B=1,A=1})}
    n.Canvas_Icon_S=panel('Canvas_Icon_S',{panel('Canvas_S_Lock',{n.off[1]}),panel('Canvas_S_Unlock',{n.base[1],image('Image_BaseFrame_S',{R=1,G=1,B=1,A=1}),n.glow[1]})})
    n.Canvas_Icon_L=panel('Canvas_Icon_L',{panel('Canvas_L_Lock',{n.off[2]}),panel('Canvas_L_Unlock',{n.base[2],image('Image_BaseFrame_L',{R=1,G=1,B=1,A=1}),n.glow[2]})})
    n.Image_Progress_Rotate_L=obj({Brush={TintColor={SpecifiedColor=rgba(RING_GOLD)}}})
    function n.Image_Progress_Rotate_L:InvalidateLayoutAndVolatility() E.ringWrites=E.ringWrites+1 end
    return n
end

-- the research bar's badge as the module makes it: the game's research icon widget, a size box, a box and two texts
local function researchWidget()
    local w=named({ColorAndOpacity={R=1,G=1,B=1,A=1}},'WBP_ResearchEffectIcon_C_0','WBP_ResearchEffectIcon_C')
    function w:SetupIcon(work,sub) self.work,self.sub=work,sub;E.barSets=E.barSets+1 end
    function w:SetColorAndOpacity(c) full(c);self.ColorAndOpacity=rgba(c) end
    return w
end
local function slotted(w)
    local s={};function s:SetVerticalAlignment(v) self.v=v end;function s:SetPadding(p) self.pad=p end
    w.Slot=s;return s
end
local function hbox(n)
    local b=named({children={}},n,'HorizontalBox')
    function b:GetChildrenCount() return #self.children end
    function b:GetChildAt(i) return self.children[i+1] end
    function b:AddChildToHorizontalBox(w) self.children[#self.children+1]=w;return slotted(w) end
    function b:SetVisibility(v) self.visibility=v end
    return b
end
local function sizebox(n)
    local b=named({children={}},n,'SizeBox')
    function b:GetChildrenCount() return #self.children end
    function b:GetChildAt(i) return self.children[i+1] end
    function b:SetWidthOverride(x) self.w=x end
    function b:SetHeightOverride(x) self.h=x end
    function b:AddChild(w) assert(#self.children==0,'one child');self.children[1]=w end
    return b
end
local function madeText(n)
    local t=named({ColorAndOpacity={SpecifiedColor={R=0,G=0,B=0,A=0}}},n,'BP_PalTextBlock_C')
    function t:SetFont(f) self.Font=f end
    function t:SetText(x) self.Text=x;E.barSets=E.barSets+1 end
    function t:SetColorAndOpacity(c) self.ColorAndOpacity={SpecifiedColor=rgba(c.SpecifiedColor)} end
    return t
end
-- the menu's "Research in progress" bar as the game builds it (WBP_ResearchMenu, read in the pak on 2026-12-13):
-- collapsed until a research runs, in the game's gold, each part with its own alpha
local BAR_BASE,BAR_FRAME,GAUGE_BACK={R=0.072,G=0.059,B=0.007,A=0.75},{R=1,G=0.863,B=0.202,A=0.4},{R=0,G=0,B=0,A=0.6}
local function progressBar()
    local p={}
    p.base,p.frame,p.label=image('Image_ProgressBase',BAR_BASE),image('Image_ProgressFrame',BAR_FRAME),image('Image_114',LINE_GOLD)
    p.title,p.name=text('Text_Progress',1),text('Text_ResearchName',1)
    p.back,p.line=image('Image_ProgressGauge_Back',GAUGE_BACK),image('Image_ProgressGauge_Line',LINE_GOLD)
    p.fill=named({FillColorAndOpacity=rgba(LINE_GOLD)},'ProgressBar_Progress','ProgressBar')
    function p.fill:SetFillColorAndOpacity(c) full(c);self.FillColorAndOpacity=rgba(c);E.barSets=E.barSets+1 end
    for _,w in ipairs({p.base,p.frame,p.label,p.title,p.name,p.back,p.line}) do -- each write to the bar's look counted
        local set=w.SetColorAndOpacity;function w:SetColorAndOpacity(c) E.barSets=E.barSets+1;set(self,c) end
    end
    local bar=panel('Canvas_Progress',{p.base,p.frame,panel('HorizontalBox_0',{panel('Overlay_Progress',{p.label,p.title}),
        named({},'Spacer_76','Spacer'),p.name}),panel('Canvas_ProgressGauge',{p.back,p.line,p.fill})})
    bar.visibility,bar.opacity,bar.opacities,bar.vis=1,1,0,0
    function bar:GetVisibility() return self.visibility end
    function bar:SetVisibility(v) self.visibility=v;self.vis=self.vis+1 end
    function bar:SetRenderOpacity(a) self.opacity=a;self.opacities=self.opacities+1 end
    function bar:AddChildToCanvas(w)
        self.children[#self.children+1]=w
        local s={};function s:SetAnchors(a) self.anchors=a end;function s:SetAlignment(a) self.align=a end
        function s:SetAutoSize(b) self.auto=b end;function s:SetPosition(x) self.at=x end
        w.Slot=s;return s
    end
    p.bar=bar
    return p
end
-- the menu around a tree: the outer of the widget tree that is Canvas_Tree's outer; its model names the research
local function menuOf(t,p)
    local canvas=t:GetParent();table.insert(canvas.children,p.bar)
    E.player=obj({})
    local m=named({ids=0,infos=0},'WBP_ResearchMenu_C_1','WBP_ResearchMenu_C')
    function m:GetOwningPlayer() return E.player end
    E.menu,E.widgetTree=m,named({},'WidgetTree','WidgetTree')
    function E.widgetTree:GetOuter() return m end
    function canvas:GetOuter() return E.widgetTree end
    m.LabModel=obj({})
    function m.LabModel:GetCurrentProgressingResearchID() m.ids=m.ids+1;return fname(m.research and m.research.id or 'None') end
    function m.LabModel:GetResearchInfo(id)
        m.infos=m.infos+1;assert(id:ToString()==m.research.id,'the research in progress')
        if m.research.broken then error('struct return unreadable') end
        return {ResearchId=id,MasterData={LabCategoryWorkSuitability=m.research.work},RequiredWorkSuitabilityRank=m.research.rank,bCompleted=false}
    end
    return m
end

-- a tree as the game builds it: its seven bands listed in LvBlocks (the loader's array: ForEach, place from 1, entry by
-- :get()), all in one box (VerticalBox_Lv, no variable of the tree: reached as a band's parent); another mod may add a band
-- to the box, never to LvBlocks. The tree and the grid are children of Canvas_Tree. Its scroll box: 1300 high in all,
-- 694 at the farthest, so 606 shown.
local function tree(work,children,grid,nodes)
    local t=named({ResearchType=work,visible=true},'WBP_Research_Tree')
    local box=obj({children=children})
    function box:GetChildrenCount() return #self.children end
    function box:GetChildAt(i) return self.children[i+1] end
    local own={}
    for _,c in ipairs(children) do
        function c:GetParent() return box end
        if c.Image_Base and c:GetClass():GetFName():ToString()=='WBP_Research_TreeLv_C' and #own<7 then own[#own+1]=c end
    end
    t.LvBlocks={ForEach=function(self,fn) for i,b in ipairs(own) do fn(i,param(b)) end end}
    t.box=box
    t.grid=grid or newGrid()
    t.top,t.bottom,t.header=image('Image_Frame_T',LINE_GOLD),image('Image_Frame_B',LINE_GOLD),image('Image_WorkLevel_TextBase',HEADER_GOLD)
    t.grd,t.outline=image('Image_Base_Grd',GRD_GOLD),image('Image_AreaFrame',OUTLINE)
    t.texts={text('Text_PalWork',1),text('Text_PalWork_Comp',0.6),text('Text_PalWork_CompNum_0',1),text('Text_PalWork_CompNum_1',0.5)}
    local canvas=panel('Canvas_Tree',{named({},'Image_AreaBase_0','Image'),t.outline,t.grd,t.grid,t,t.bottom,t.top})
    local header=panel('Canvas_WorkComp',{named({},'WBP_IconPalWork'),t.header,panel('SizeBox_0',{t.texts[1]}),panel('SizeBox_2',{t.texts[2]}),
        panel('Horizontal_PalWorkComp',{named({},'Spacer_66','Spacer'),t.texts[3],t.texts[4]})})
    local over=panel('CanvasPanel_OverView',{header,canvas})
    function canvas:GetParent() return over end
    function t:GetParent() return canvas end
    function t:IsVisible() return self.visible end
    -- as the game measures them: the bands' box (Lv.1 two blocks of 140, the others one), the canvas 40 more (the last
    -- node's half past the last band), the scroll box 606 high, its farthest scroll the canvas less that, with the padding
    function box:GetDesiredSize() local h=0 for i,c in ipairs(self.children) do if c.Image_Base and c:GetClass():GetFName():ToString()=='WBP_Research_TreeLv_C' then h=h+(i==1 and 280 or 140) end end return {X=106,Y=h} end
    -- the scroll box's content: the bands' box, the node lines and the nodes (CanvasPanel_Nodes), when the tree has any
    local content=obj({nodes=40,Slot={Padding={Left=0,Top=0,Right=0,Bottom=0}},children={named({},'VerticalBox_Lv','VerticalBox')}})
    if nodes then t.nodes=nodes;content.children[2]=panel('CanvasPanel_Nodes',nodes) end
    function content:GetChildrenCount() return #self.children end
    function content:GetChildAt(i) return self.children[i+1] end
    function content:GetDesiredSize() return {X=110,Y=box:GetDesiredSize().Y+self.nodes} end
    function content.Slot:SetPadding(p) E.pads=E.pads+1;self.Padding={Left=p.Left,Top=p.Top,Right=p.Right,Bottom=p.Bottom} end
    t.content=content
    t.ScrollBox=obj({offset=0,WidgetBarStyle={NormalThumbImage={TintColor={SpecifiedColor=rgba(THUMB_GOLD)}},
        HoveredThumbImage={TintColor={SpecifiedColor=rgba(THUMB_BLUE)}},DraggedThumbImage={TintColor={SpecifiedColor=rgba(THUMB_BLUE)}}}})
    function t.ScrollBox:InvalidateLayoutAndVolatility() E.barWrites=E.barWrites+1 end
    function t.ScrollBox:GetScrollOffset() E.reads=E.reads+1;return self.offset end
    function t.ScrollBox:GetScrollOffsetOfEnd() return content:GetDesiredSize().Y+content.Slot.Padding.Bottom-606 end
    function t.ScrollBox:GetChildAt(i) assert(i==0);return content end
    return t
end
local function lumber(work,grid) work=work or 7;return tree(work,seven(RESEARCH[work] and researchIcon(work)),grid) end

local function load(opts)
    opts=opts or {}
    E={made={},barSets=0,now=100,clockReads=0,jobs={},logs={},writes=0,iconWrites=0,barWrites=0,sets=0,nodeSets=0,ringWrites=0,invalidates=0,reads=0,pads=0,created={},clears=0,loaded=opts.loaded~=false,registers=0,loops={}}
    print=function(s) E.logs[#E.logs+1]=tostring(s):gsub('\n$','') end
    -- nothing of /Game is looked up or loaded, in the hook or out of it (17-27 ms each, JEU.md); the rendering library only
    local lib={}
    function lib:CreateRenderTarget2D(context,w,h,format,clear,mips)
        assert(context.ResearchType and ((w==96 and h==96) or (w==h and (w==128 or w==256))) and format==2 and clear.A==0 and mips==false,'a clear RGBA8 target, 96 px or a node picture\'s size, the tree as world')
        local rt=named({drawn={}},'TextureRenderTarget2D_'..(#E.created+1),'TextureRenderTarget2D');E.created[#E.created+1]=rt;return rt
    end
    function lib:ClearRenderTarget2D(_,rt,c) assert(c.A==0);rt.drawn={};E.clears=E.clears+1 end
    function lib:BeginDrawCanvasToRenderTarget(_,rt,canvas,context,size)
        assert(rt:IsValid() and not E.drawing,'one live target at a time');E.drawing=rt
        canvas.Canvas={K2_DrawTexture=function(_,tex,pos,sz,uv,uvSize,color,blend)
            assert(E.drawing==rt);rt.drawn[#rt.drawn+1]={tex=tex,x=pos.X,y=pos.Y,w=sz.X,h=sz.Y,u=uv.X,v=uv.Y,uw=uvSize.X,uh=uvSize.Y,blend=blend,color=color}
        end}
        context.RenderTarget=rt
    end
    function lib:EndDrawCanvasToRenderTarget(_,context) assert(context.RenderTarget==E.drawing);E.drawing=nil end
    -- the game's real-time clock, which the loop reads; a tick of the fake loop is 33 ms of it
    local statics=obj({});function statics:GetRealTimeSeconds(ctx) assert(ctx.ResearchType,'the tree as world');E.clockReads=E.clockReads+1;return E.now end
    -- the research bar's badge: two UMG classes and the widget library, /Script objects (cheap); widgets made in the
    -- menu's widget tree, each name given once
    local classes={['/Script/UMG.HorizontalBox']=class('HorizontalBox'),['/Script/UMG.SizeBox']=class('SizeBox')}
    local widgets=obj({})
    function widgets:Create(owner,cls,player)
        assert(owner==E.menu and player==E.player,'made for the menu and its player')
        if E.noCreate then return nil end
        assert(cls:GetFName():ToString()=='WBP_ResearchEffectIcon_C','the game\'s research icon widget');return researchWidget()
    end
    StaticFindObject=function(path)
        if path=='/Script/Engine.Default__GameplayStatics' then return statics end
        if classes[path] then return classes[path] end
        if path=='/Script/UMG.Default__WidgetBlueprintLibrary' then return widgets end
        assert(path==RENDERING,'unexpected find '..path);return lib
    end
    FName=function(s) return fname(s) end
    FText=function(s) return {text=s} end
    E.names={}
    StaticConstructObject=function(cls,outer,name)
        assert(outer==E.widgetTree,'in the menu\'s widget tree')
        local n=name:ToString();assert(not E.names[n],'a name given once: '..n);E.names[n]=true
        local kind=cls:GetFName():ToString()
        E.made[#E.made+1]=n
        if kind=='HorizontalBox' then return hbox(n) elseif kind=='SizeBox' then return sizebox(n) end
        assert(kind=='BP_PalTextBlock_C','unexpected class '..kind);return madeText(n)
    end
    LoadAsset=function(path) error('unexpected load '..path) end
    NotifyOnNewObject=function(path,fn) assert(path==PATH);E.notify=fn end
    RegisterHook=function(path,fn)
        E.registers=E.registers+1
        -- the loader refuses a function whose package is not loaded (no UFunction with the specified name)
        if not E.loaded then error('no UFunction '..path) end
        assert(path==HOOK and not E.hook,'one hook');E.hook=fn
    end
    LoopInGameThreadWithDelay=function(ms,fn) E.loops[#E.loops+1]={ms=ms,fn=fn,live=true};return #E.loops end
    CancelDelayedAction=function(h) E.loops[h].live=false end
    RegisterLoadMapPreHook=function(fn) E.mapPre=fn end
    local later=function(ms,fn) E.jobs[#E.jobs+1]={ms=ms,fn=fn} end
    assert(_G.load(SRC,'@research_colors.lua'))()(later,opts.options)
    return E
end
-- each timer job, then a garbage collection: a render target no grid holds is gone
local grids={}
local function run()
    local j=E.jobs;E.jobs={}
    for _,job in ipairs(j) do job.fn() end
    for _,rt in ipairs(E.created) do
        local held=false
        for _,g in ipairs(grids) do if g.Brush.ResourceObject==rt then held=true end end
        for _,im in ipairs(holders) do if im.Brush.ResourceObject==rt then held=true end end
        if not held then rt.alive=false end
    end
end
local function construct(t) grids[#grids+1]=t.grid;E.hook(param(t),param(rawget(t,'ResearchType'))) end
local function live() local n=0 for _,l in ipairs(E.loops) do if l.live then n=n+1 end end return n end
local function tick(dt) E.now=E.now+(dt or 0.033);for _,l in ipairs(E.loops) do if l.live then l.fn() end end end
local function logged(text) local n=0 for _,l in ipairs(E.logs) do if l:find(text,1,true) then n=n+1 end end return n end
local function linear(byte) local c=byte/255;return c<=0.04045 and c/12.92 or ((c+0.055)/1.055)^2.4 end
local function close(a,b) return math.abs(a-b)<1e-6 end
-- a widget shows the icon's hue, `dark` darker: its color, turned back to sRGB, is the icon's bytes; its alpha the game's
local function shows(c,work,alpha,dark)
    local rgb,f=ICONS[work],1-(dark or 0)
    for i,k in ipairs({'R','G','B'}) do if not close(c[k],linear(rgb[i]*f)) then return false end end
    return close(c.A,alpha)
end
local function same(c,d) return close(c.R,d.R) and close(c.G,d.G) and close(c.B,d.B) and close(c.A,d.A) end
-- each band's icon: brighter by level, up to the last in the work's own color
local function icons(bands,work)
    for i,b in ipairs(bands) do
        local c=b.WBP_ResearchEffectIcon.ColorAndOpacity
        if not shows(c,work,1,0.06*(#bands-i)) then return false,i end
    end
    return true
end
-- the header's base and the two lines in the work's color, each with the game's alpha; the base as dark as the game's
local function dressed(t,work)
    local rgb,k=ICONS[work],0.147
    local h=t.header.ColorAndOpacity
    for i,key in ipairs({'R','G','B'}) do if not close(h[key],linear(rgb[i])*k) then return false end end
    if not (close(h.A,0.702) and shows(t.top.ColorAndOpacity,work,1) and shows(t.bottom.ColorAndOpacity,work,1)) then return false,'header' end
    if not (shows(t.grd.ColorAndOpacity,work,0.07) and shows(t.outline.ColorAndOpacity,work,0.2)) then return false,'background' end
    -- the texts halfway to white, alphas kept
    local light={}
    for i=1,3 do light[i]=linear(rgb[i]+(255-rgb[i])*0.5) end
    local function lit(x,alpha) local c=x.ColorAndOpacity.SpecifiedColor return close(c.R,light[1]) and close(c.G,light[2]) and close(c.B,light[3]) and close(c.A,alpha) end
    for i,alpha in ipairs({1,0.6,1,0.5}) do if not lit(t.texts[i],alpha) then return false,'header text '..i end end
    for i,b in ipairs(t.box.children) do
        if b.line then
            if not shows(b.line.ColorAndOpacity,work,1) then return false,'line '..i end
            if not (lit(b.lv,1) and lit(b.number,1)) then return false,'label '..i end
        end
    end
    -- the thumb: dark at rest (0.4), the color when hovered or dragged
    local st=t.ScrollBox.WidgetBarStyle
    local n,hv,dr=st.NormalThumbImage.TintColor.SpecifiedColor,st.HoveredThumbImage.TintColor.SpecifiedColor,st.DraggedThumbImage.TintColor.SpecifiedColor
    for i,key in ipairs({'R','G','B'}) do
        if not (close(n[key],0.4*linear(rgb[i])) and close(hv[key],linear(rgb[i])) and close(dr[key],linear(rgb[i]))) then return false,'thumb' end
    end
    return true
end
-- everything back to the game's gold, each alpha its own
local function gold(t)
    if not (same(t.header.ColorAndOpacity,HEADER_GOLD) and same(t.top.ColorAndOpacity,LINE_GOLD) and same(t.grd.ColorAndOpacity,GRD_GOLD) and same(t.outline.ColorAndOpacity,OUTLINE)) then return false end
    for i,alpha in ipairs({1,0.6,1,0.5}) do local c=t.texts[i].ColorAndOpacity.SpecifiedColor if not (close(c.R,1) and close(c.G,0.863) and close(c.A,alpha)) then return false end end
    local st=t.ScrollBox.WidgetBarStyle
    return same(st.NormalThumbImage.TintColor.SpecifiedColor,THUMB_GOLD) and same(st.HoveredThumbImage.TintColor.SpecifiedColor,THUMB_BLUE)
end

-- 1. a Lumbering tree: the seven bands in the log icon's brown, each with its own alpha; their icons brown, a step darker
-- at each level up; the spacer untouched
do
    load();assert(logged(LOADED)==1,'load line');run();assert(E.hook,'hooked one second after load')
    local t=lumber();local bands={};for i=1,7 do bands[i]=t.box.children[i] end
    table.insert(t.box.children,1,other());construct(t)
    for i=1,7 do assert(shows(bands[i].Image_Base.ColorAndOpacity,7,ALPHAS[i]),'band '..i..': Lumbering, alpha kept') end
    assert(icons(bands,7),'icons brown, brighter by level, the last the work\'s own')
    assert(E.writes==7 and E.iconWrites==7,'seven of each, none to the spacer')
    assert(bands[1].Image_Base.ColorAndOpacity.R>bands[1].Image_Base.ColorAndOpacity.G,'brown: more red than green')
    assert(bands[6].WBP_ResearchEffectIcon.ColorAndOpacity.R>bands[1].WBP_ResearchEffectIcon.ColorAndOpacity.R,'Lv.6 brighter than Lv.1')
    local ok,what=dressed(t,7);assert(ok,'the header row, lines, background, texts and thumb in Lumbering\'s color: '..tostring(what))
    assert(E.barWrites==1,'the scroll box redrawn for its thumb')
    assert(logged('Research colors: work 7, 7 bands')==1,'one line for the work')
    construct(t);assert(logged('Research colors: work 7, 7 bands')==1,'said once')
end

-- 2. an eighth band another mod put in the box (Growing Grounds' Lv.8, gold, alpha one step past Lv.7): colored too, its
-- icon the brightest
do
    load();run()
    local bands=seven(researchIcon(10));bands[8]=band(0.56,researchIcon(10))
    construct(tree(10,bands))
    for i=1,7 do assert(shows(bands[i].Image_Base.ColorAndOpacity,10,ALPHAS[i]),'band '..i..': Medicine Production') end
    assert(shows(bands[8].Image_Base.ColorAndOpacity,10,0.56),'the eighth band: the same color, its own alpha')
    assert(icons(bands,10),'the eighth band\'s icon the work\'s own color, Lv.7\'s one step darker, Lv.1 seven')
    assert(logged('Research colors: work 10, 8 bands')==1)
end

-- 2b. Growing Grounds adds its Lv.8 band in its own hook, after this one: painted right after the hooks, its icon the
-- last one, Lv.7's no longer
do
    load();run()
    local bands=seven(researchIcon(10));local t=tree(10,bands);construct(t)
    assert(shows(bands[7].WBP_ResearchEffectIcon.ColorAndOpacity,10,1),'Lv.7 last, for now: the work\'s own color')
    bands[8]=band(0.56,researchIcon(10));bands[8].GetParent=function() return t.box end -- GG's hook
    run()
    assert(shows(bands[8].Image_Base.ColorAndOpacity,10,0.56) and icons(bands,10),'after the hooks: Lv.8 in the color, its icon the last, Lv.7\'s dark')
    assert(logged('Research colors: work 10, 8 bands after the hooks')==1)
end

-- 2c. on the first lab of a session, Growing Grounds' Lv.8 came after both paints (seen in game): the loop sees the box
-- gain a band and paints again, once
do
    load();run()
    local bands=seven(researchIcon(7));local t=tree(7,bands);construct(t);run();tick()
    bands[8]=band(0.56,researchIcon(7));bands[8].GetParent=function() return t.box end
    assert(not shows(bands[8].WBP_ResearchEffectIcon.ColorAndOpacity,7,1),'not painted yet')
    local writes=E.writes;tick()
    assert(shows(bands[8].Image_Base.ColorAndOpacity,7,0.56) and icons(bands,7),'next look: Lv.8 in the color, its icon the last, Lv.7\'s dark')
    assert(logged('Research colors: work 7, 8 bands after one came')==1 and E.writes==writes+8,'one paint')
    tick();tick();assert(E.writes==writes+8,'and no more')
end

-- 3. one tree reused for another work (the game's own): bands and icons take the new work's color, alphas unchanged
do
    load();run()
    local t=lumber(1);construct(t)
    for i=1,7 do assert(shows(t.box.children[i].Image_Base.ColorAndOpacity,1,ALPHAS[i]),'Kindling first') end
    t.ResearchType=11;construct(t)
    for i=1,7 do
        local b=t.box.children[i]
        assert(shows(b.Image_Base.ColorAndOpacity,11,ALPHAS[i]),'then Cooling, alpha '..i..' kept')
    end
    local seven7={};for i=1,7 do seven7[i]=t.box.children[i] end
    assert(icons(seven7,11) and dressed(t,11),'its icons, header and lines too')
end

-- 4. each of the lab's nine works has its icon's color; a work without one (None, Anyone) keeps the gold bands, unwritten,
-- and gets the game's gold back on its icons
do
    load();run()
    for work in pairs(ICONS) do
        local t=lumber(work);construct(t)
        for i=1,7 do assert(shows(t.box.children[i].Image_Base.ColorAndOpacity,work,ALPHAS[i]),'work '..work..', band '..i) end
    end
    E.writes=0
    local reused=lumber(7);construct(reused)
    for _,work in ipairs({0,14}) do
        E.writes=0;reused.ResearchType=work
        for i=1,7 do local im=reused.box.children[i].Image_Base;im.ColorAndOpacity={R=GOLD.R,G=GOLD.G,B=GOLD.B,A=ALPHAS[i]} end -- SetLevelHeight
        construct(reused)
        assert(reused.box.children[1].Image_Base.ColorAndOpacity.R==GOLD.R,'gold kept');assert(E.writes==0,'not one band write')
        for i=1,7 do assert(same(reused.box.children[i].WBP_ResearchEffectIcon.ColorAndOpacity,ICON_GOLD),'icon '..i..': the game\'s gold back') end
        assert(gold(reused),'header, lines, background, texts and thumb: the game\'s gold back')
        for i=1,7 do local b=reused.box.children[i] assert(same(b.line.ColorAndOpacity,LINE_GOLD) and close(b.number.ColorAndOpacity.SpecifiedColor.G,0.863),'band '..i..': line and label gold') end
    end
    -- two colors near each other in the game's own icons stay apart: Watering and Cooling
    local w,c=lumber(2),lumber(11);construct(w);construct(c)
    assert(w.box.children[7].Image_Base.ColorAndOpacity.R<c.box.children[7].Image_Base.ColorAndOpacity.R,'Watering bluer than Cooling')
end

-- 5. the grid: out of the hook, the work's research icon on two of the pattern's "+" (24,24 and 72,72), 16 px, and the
-- pattern's own "+" on the other two (its 24 px square around them, from the same place), so a row reads icon + icon;
-- drawn opaque on a new 96 px target set on the grid in the same call (it survives the collection); tinted with the
-- work's color at the pattern's 7 %. The next tree draws on the same target, cleared first.
do
    load();run()
    local t=lumber(7);construct(t)
    assert(#E.created==0 and t.grid.Brush.ResourceObject==PATTERN,'nothing drawn in the hook')
    run()
    local rt=E.created[1]
    assert(#E.created==1 and t.grid.Brush.ResourceObject==rt and rt:IsValid(),'one target, on the grid, kept through the collection')
    assert(#rt.drawn==4,'two icons, two "+"')
    local spots,pluses={},{}
    for _,d in ipairs(rt.drawn) do
        assert(d.color.R==1 and d.color.G==1 and d.color.B==1 and d.color.A==1 and d.blend==0,'white, opaque: the grid\'s tint colors it')
        if d.tex==PATTERN then
            assert(d.w==24 and d.h==24 and d.u==d.x/96 and d.v==d.y/96 and d.uw==0.25 and d.uh==0.25,'the pattern\'s own square, where it sits')
            pluses[#pluses+1]=string.format('%d,%d',d.x+12,d.y+12)
        else
            assert(d.tex:GetFName():ToString()=='T_icon_Research_PalWork_06_0' and d.w==16 and d.h==16,'the icon, 16 px')
            spots[#spots+1]=string.format('%d,%d',d.x+8,d.y+8)
        end
    end
    table.sort(spots);table.sort(pluses)
    assert(table.concat(spots,' ')=='24,24 72,72' and table.concat(pluses,' ')=='24,72 72,24','icons on a diagonal, "+" on the other: '..table.concat(spots,' ')..' / '..table.concat(pluses,' '))
    assert(shows(t.grid.ColorAndOpacity,7,0.07),'the grid in Lumbering\'s color at the pattern\'s alpha')
    assert(logged('Research colors: grid of work 7 drawn')==1)
    t.ResearchType=8;for i=1,7 do t.box.children[i].WBP_ResearchEffectIcon.Icon.Brush.ResourceObject=researchIcon(8) end
    construct(t);run()
    assert(#E.created==1 and E.clears==1 and E.sets==1,'the same target, cleared, not set again')
    assert(rt.drawn[1].tex:GetFName():ToString()=='T_icon_Research_PalWork_07_0' and #rt.drawn==4,'Mining\'s icon')
    assert(shows(t.grid.ColorAndOpacity,8,0.07),'Mining\'s color, the alpha still the pattern\'s')
    -- a work without a color: the game's pattern and gold back on the grid
    t.ResearchType=0;construct(t);run()
    assert(t.grid.Brush.ResourceObject==PATTERN and same(t.grid.ColorAndOpacity,GRID_GOLD),'the game\'s grid back')
end

-- 5b. the nodes (PK: "The colors of the nodes needs also to be color themed"): in the hook, each size's gold picture drawn
-- once, opaque and whole, on a render target of its size, tinted by the work's color over the pictures' gold channel by
-- channel, and set on every node of that size in the same call (kept through the collection); each glow in the work's
-- color with its own alpha; the large ring in the lighter color; the lock canvas left grey. The next paint redraws the same
-- targets, set again nowhere; a work without a color gets the game's pictures, glow and ring back.
do
    load();run()
    local nodes={node(),node(),node()}
    local t=tree(7,seven(researchIcon(7)),nil,nodes);construct(t)
    assert(#E.created==2,'one target per size, in the hook')
    for size=1,2 do
        local rt=nodes[1].base[size].Brush.ResourceObject
        assert(rt==E.created[size] and #rt.drawn==1,'size '..size..': one drawing')
        local d=rt.drawn[1]
        assert(d.tex==NODE_PICTURES[size] and d.x==0 and d.y==0 and d.w==({128,256})[size] and d.h==d.w and d.u==0 and d.v==0 and d.uw==1 and d.uh==1 and d.blend==0,'the whole picture, opaque')
        local rgb=ICONS[7]
        for i,k in ipairs({'R','G','B'}) do assert(math.abs(d.color[k]-linear(rgb[i])/NODE_GOLD[k])<1e-5,'tint '..k..': the work over the gold') end
        assert(d.color.A==1,'opaque tint')
        for _,n in ipairs(nodes) do
            assert(n.base[size].Brush.ResourceObject==rt,'every node of that size shows it')
            assert(shows(n.glow[size].ColorAndOpacity,7,({0.02,0.05})[size]),'the glow in the color, its alpha kept')
            assert(same(n.off[size].ColorAndOpacity,{R=1,G=1,B=1,A=1}),'the lock canvas left as it is')
        end
    end
    local light={}
    for i=1,3 do light[i]=linear(ICONS[7][i]+(255-ICONS[7][i])*0.5) end
    local ring=nodes[2].Image_Progress_Rotate_L.Brush.TintColor.SpecifiedColor
    assert(close(ring.R,light[1]) and close(ring.G,light[2]) and close(ring.B,light[3]) and close(ring.A,1) and E.ringWrites==3,'the ring in the lighter color')
    assert(logged('Research colors: work 7, 3 nodes')==1,'one line for the nodes')
    local sets=E.nodeSets;run()
    assert(E.created[1]:IsValid() and E.created[2]:IsValid(),'kept through the collection: the nodes hold them')
    assert(#E.created==3 and E.clears==2 and E.nodeSets==sets,'the paint after the hooks: the same targets, cleared and drawn, set again nowhere (the third: the grid\'s)')
    -- Cooling: the same targets, Cooling's tint
    t.ResearchType=11;construct(t);run()
    assert(#E.created==3 and E.created[1].drawn[1].color.B>1,'Cooling: blue far over the gold\'s blue')
    -- a work without a color: the game's back
    t.ResearchType=0;construct(t);run()
    for _,n in ipairs(nodes) do
        for size=1,2 do
            assert(n.base[size].Brush.ResourceObject==NODE_PICTURES[size],'the game\'s picture back')
            assert(same(n.glow[size].ColorAndOpacity,{R=NODE_GOLD.R,G=NODE_GOLD.G,B=NODE_GOLD.B,A=({0.02,0.05})[size]}),'the glow gold again')
        end
        assert(same(n.Image_Progress_Rotate_L.Brush.TintColor.SpecifiedColor,RING_GOLD),'the ring gold again')
    end
    -- a tree without nodes: nothing drawn for them
    load();run();local bare=lumber(7);construct(bare);run()
    assert(#E.created==1,'the grid only')
end

-- 6. the icon is still the last work's (the game loads a research icon after TreeConstruct the first time): the grid waits
-- 100 ms at a time; it gives up when a newer tree came, and after ten tries
do
    load();run()
    local t=lumber(7);construct(t);run()
    for i=1,7 do t.box.children[i].WBP_ResearchEffectIcon.Icon.Brush.ResourceObject=researchIcon(7) end
    t.ResearchType=1;construct(t);run()
    assert(#E.jobs==1 and E.jobs[1].ms==100 and E.created[1].drawn[1].tex:GetFName():ToString()=='T_icon_Research_PalWork_06_0','waits: Kindling\'s icon is not there yet')
    for i=1,7 do t.box.children[i].WBP_ResearchEffectIcon.Icon.Brush.ResourceObject=researchIcon(1) end
    run();assert(E.created[1].drawn[1].tex:GetFName():ToString()=='T_icon_Research_PalWork_00_0' and #E.jobs==0,'drawn once it came')
    t.ResearchType=2;construct(t);run();assert(#E.jobs==1,'Watering waits')
    t.ResearchType=11;construct(t);for i=1,7 do t.box.children[i].WBP_ResearchEffectIcon.Icon.Brush.ResourceObject=researchIcon(11) end
    local clears=E.clears;run()
    assert(E.clears==clears+1 and #E.jobs==0 and E.created[1].drawn[1].tex:GetFName():ToString()=='T_icon_Research_PalWork_09_0','the older wait gave up, the newer drew')
    t.ResearchType=4;construct(t)
    local n=0;while #E.jobs>0 do run();n=n+1;assert(n<20,'bounded') end
    assert(n==11,'one try out of the hook and ten 100 ms apart, then none: '..n)
end

-- 7. the grid in motion: one loop of 33 ms from the first tree; by the game's real time between two looks, the grid's UV
-- region drifts up and left at 8 px a second and eases toward half the scroll over the grid's height (606: the canvas
-- less the strip less the farthest scroll), 1/e of the way left after 0.2 s; a slow look (94 ms) moves it as far as
-- that time asks; another work in the same menu goes on from there; the loop stops once the tree is hidden, and a later
-- tree starts it again
do
    load();run()
    local t=lumber(7);construct(t);run()
    assert(#E.loops==1 and E.loops[1].ms==33 and live()==1,'one loop')
    construct(t);assert(#E.loops==1,'not a second one for the same tree')
    local n,d=0,8*33/1000
    local function step() tick();n=n+1 end
    step();local r=t.grid.Brush.UVRegion
    assert(t.content.Slot.Padding.Bottom==-40 and E.pads==1 and t.ScrollBox:GetScrollOffsetOfEnd()==514,'the 40 px strip out of the scroll (1160 less 40 less 606)')
    assert(close(r.Min.Y,d/606) and close(r.Max.Y,1+d/606) and close(r.Min.X,d/700) and close(r.Max.X,1+d/700) and r.bIsValid==1 and E.invalidates==1,'at the top: the whole tile, drifted one tick')
    step();assert(E.invalidates==2 and close(r.Min.Y,2*d/606) and close(r.Min.X,2*d/700) and E.pads==1,'it drifts at each tick; the strip written once')
    t.ScrollBox.offset=347;step();local goal,k=0.5*347/606,1-math.exp(-0.033/0.2)
    assert(close(r.Min.Y,k*goal+n*d/606) and close(r.Max.Y,1+k*goal+n*d/606),'the grid starts toward half the scroll: 15 % of the way in 33 ms')
    step();assert(close(r.Min.Y,goal-((1-k)^2)*goal+n*d/606),'then 15 % of what is left')
    -- a slow look: 94 ms of easing and drift in one step
    local before=r.Min.Y-n*d/606;tick(0.094);local drifted=n*d+8*0.094
    assert(close(r.Min.Y,goal-(goal-before)*math.exp(-0.094/0.2)+drifted/606),'a slow look: as far as 94 ms asks')
    for _=1,60 do tick() end;local total=drifted+60*d
    assert(close(r.Min.Y,goal+total/606) and close(r.Max.Y,1+goal+total/606) and close(r.Min.X,total/700),'settled on half the scroll, over the grid\'s height (strip left out), still drifting')
    -- another work in the same menu (its scroll back at 0): the drift goes on, the grid eases back from where it is
    t.ScrollBox.offset=0;construct(t);tick();total=total+d
    assert(close(r.Min.X,total/700) and close(r.Min.Y,(1-k)*goal+total/606),'from where it was, 15 % of the way back')
    -- the game measures a new tree: the strip follows; a tree whose bands reach the canvas's end gets no padding
    t.content.nodes=0;local u=lumber(7);u.content=t.content;u.ScrollBox=t.ScrollBox;construct(u);tick()
    assert(t.content.Slot.Padding.Bottom==0 and E.pads==3,'no strip: the last tree\'s padding taken back')
    t.content.nodes=40;construct(t);tick();assert(t.content.Slot.Padding.Bottom==-40 and E.pads==4)
    assert(t.grid.Brush.ResourceObject==E.created[1],'the tile stays the icons')
    t.visible=false;tick();assert(live()==0,'the tree hidden: the loop stops')
    t.visible=true;construct(t);assert(#E.loops==2 and live()==1,'shown again: a new loop')
    local before=E.invalidates;tick();assert(E.invalidates==before+1 and close(r.Min.X,d/700),'shown again: one write, the drift from 0')
    E.mapPre();assert(live()==0,'a map load stops it')
end

-- 8. a menu that opens: TreeConstruct comes before the tree is shown; the loop waits up to 60 ticks for it, and stops when
-- it never shows; a broken look (no scroll box) stops the loop and is logged once
do
    load();run()
    local t=lumber(7);t.visible=false;construct(t)
    for _=1,30 do tick() end;assert(live()==1,'waiting for the menu');t.visible=true;t.ScrollBox.offset=100;tick()
    assert(close(t.grid.Brush.UVRegion.Min.Y,0.5*100/606+0.264/606),'shown: in its place at once, one tick of drift')
    local u=lumber(7);u.visible=false;construct(u)
    for _=1,61 do tick() end;assert(live()==0,'never shown: stopped after the grace')
    local b=lumber(7);b.ScrollBox=nil;construct(b);tick();tick()
    assert(live()==0 and logged('ERROR research colors: ')==1,'a broken look stops the loop, one error line')
end

-- 9. the options: colors off leaves bands, icons and grid to the game and keeps the parallax; parallax off starts no loop
do
    load({options={colors=false,parallax=true}});run()
    assert(logged("[Palished] Loaded: research lab its grid drifts and follows the scroll")==1,'its load line')
    local t=lumber(7);construct(t);run()
    assert(E.writes==0 and E.iconWrites==0 and #E.created==0 and t.grid.Brush.ResourceObject==PATTERN,'colors left to the game')
    assert(live()==1,'the grid still follows the scroll');t.ScrollBox.offset=200;tick();assert(E.invalidates==1 and t.content.Slot.Padding.Bottom==-40)
    load({options={colors=true,parallax=false}});run()
    assert(logged("[Palished] Loaded: research lab in each work's color")==1,'its load line')
    t=lumber(7);construct(t);run();tick();tick()
    assert(E.writes==14 and #E.created==1 and E.reads==0 and E.invalidates==0,'colored in the hook and after it, the grid still, no scroll read')
    assert(live()==1 and t.content.Slot.Padding.Bottom==-40,'the strip still out of the scroll')
end

-- 10. the tree's class not loaded yet: hooked at its creation notice; tries bounded; an error logged once, never thrown
do
    load({loaded=false});run();assert(not E.hook and E.registers==1,'one try at the one-second pass, no hook')
    E.loaded=true;E.notify();assert(E.hook,'hook put in at the creation notice, before the first TreeConstruct')
    local tries=E.registers;E.notify();E.notify();assert(E.registers==tries,'no try once hooked')
    local bad=obj({});setmetatable(bad,{__index=function(_,k) if k=='ResearchType' then error('stale tree') end end})
    construct(bad);construct(bad)
    assert(logged('ERROR research colors: ')==1,'one error line')
    local dead=lumber(7);dead.alive=false;construct(dead);run();assert(E.writes==0 and #E.created==0,'a dead tree is not written')
    local t=lumber(7);local lone={};for i=1,7 do lone[i]=t.box.children[i] end;t.box.alive=false;construct(t)
    for i=1,7 do assert(shows(lone[i].Image_Base.ColorAndOpacity,7,ALPHAS[i]),'box gone: the seven of LvBlocks still colored') end
    E.writes=0;local none=tree(7,{});construct(none);run();assert(E.writes==0,'no band: no write')
    load({loaded=false});run()
    for _=1,10 do E.notify();run() end
    assert(E.registers==6 and not E.hook,'at most six tries when the class never loads')
end

-- 11. the "Research in progress" bar (PK: "make it fade out when reaching the buttom, make it the style of what is being
-- researched and add details such has the icon, the Lv."): left alone while no research runs; once the game shows it,
-- it takes no clicks or wheel, fades out over the scroll's last 100 px (written only when it changes), and takes the
-- color of the research's work, not the shown tree's: the base dark as the game's, frames, line and fill, texts lighter,
-- the gauge's back black. A badge on its left in a band label's look: the game's research icon widget for the work, in
-- its color, 28 px, then the band's "Lv." (its word, font and large-text size) and the level in the number's font. The
-- research is read every 15 looks, its details only when it changes; a work without a color gets the game's gold back;
-- the badge is made once and found again on a menu shown again; an unknown level hides it; an unreadable research is
-- one log line, and the bar still fades
do
    load();run()
    local t=lumber(7);local p=progressBar();local m=menuOf(t,p);construct(t);run()
    tick();tick()
    assert(p.bar.vis==0 and p.bar.opacities==0 and m.ids==0 and #E.made==0,'no research: the bar left alone, nothing read')
    m.research={id='Handiwork_5',work=5,rank=5};p.bar.visibility=4;tick() -- Handiwork, while Lumbering is shown
    assert(p.bar.visibility==3,'no clicks or wheel')
    assert(p.bar.opacity==1 and p.bar.opacities==1,'at the top of the scroll: shown whole, written once')
    assert(m.ids==1 and m.infos==1,'the research read at once')
    local b=p.base.ColorAndOpacity
    for i,k in ipairs({'R','G','B'}) do assert(close(b[k],linear(ICONS[5][i])*0.072),'the base: Handiwork as dark as the game\'s gold') end
    assert(close(b.A,0.75))
    assert(shows(p.frame.ColorAndOpacity,5,0.4) and shows(p.label.ColorAndOpacity,5,1) and shows(p.line.ColorAndOpacity,5,1)
        and shows(p.fill.FillColorAndOpacity,5,1),'frames, line and fill in Handiwork\'s color, alphas kept')
    assert(same(p.back.ColorAndOpacity,GAUGE_BACK),'the gauge\'s back stays black')
    local function lit(x,work,alpha)
        local c,rgb=x.ColorAndOpacity.SpecifiedColor,ICONS[work]
        for i,k in ipairs({'R','G','B'}) do if not close(c[k],linear(rgb[i]+(255-rgb[i])*0.5)) then return false end end
        return close(c.A,alpha)
    end
    assert(lit(p.title,5,1) and lit(p.name,5,1),'the texts lighter')
    assert(#p.bar.children==5,'one badge')
    local badge=p.bar.children[5];local s=badge.Slot
    assert(badge:GetFName():ToString():find('^HorizontalBox_PalishedResearch_') and badge.visibility==3)
    assert(s.anchors.Minimum.X==0 and s.anchors.Maximum.X==0 and s.anchors.Minimum.Y==0.5 and s.anchors.Maximum.Y==0.5
        and s.align.X==0 and s.align.Y==0.5 and s.auto==true and s.at.X==10 and s.at.Y==-6,'on the bar\'s left, on the line of its texts')
    local size,word,number=badge.children[1],badge.children[2],badge.children[3]
    assert(size.w==28 and size.h==28 and size.Slot.v==2,'a 28 px icon')
    local icon=size.children[1]
    assert(icon.work==5 and icon.sub==0 and shows(icon.ColorAndOpacity,5,1),'the Handiwork icon in its color')
    assert(word.Text.text=='Lv.' and word.Font.TypefaceFontName=='Bold' and word.Font.Size==10 and word.FontSizeOverride_VeryLarge==12
        and word.Slot.pad.Left==6 and word.Slot.v==2,'the band\'s "Lv.", 6 px after the icon')
    assert(number.Text.text=='5' and number.Font.Size==14 and number.FontSizeOverride_VeryLarge==16 and number.Slot.pad.Top==-1
        and number.Slot.pad.Left==0 and number.Slot.v==2,'the level in the number\'s font')
    assert(lit(word,5,1) and lit(number,5,1),'the badge\'s texts lighter')
    assert(#E.made==4 and logged('Research colors: badge made on the research bar')==1 and logged('Research colors: research bar of work 5, Lv.5')==1)
    -- the scroll: 514 at the farthest
    t.ScrollBox.offset=464;tick();assert(close(p.bar.opacity,0.5) and p.bar.opacities==2,'50 px from the end: half')
    tick();assert(p.bar.opacities==2,'the same scroll: not written again')
    t.ScrollBox.offset=514;tick();assert(p.bar.opacity==0 and p.bar.opacities==3,'at the end: gone')
    t.ScrollBox.offset=300;tick();assert(p.bar.opacity==1 and p.bar.opacities==4,'scrolled up: back')
    -- the same research: its id read every 15 looks, its details not again, nothing written
    local ids,infos,sets=m.ids,m.infos,E.barSets;for _=1,30 do tick() end
    assert(m.ids==ids+2 and m.infos==infos and E.barSets==sets,'two reads of the id in 30 looks, no details, nothing written')
    -- another research, of a work without a color: the game's gold back, the badge's icon and level follow
    m.research={id='Anyone_2',work=14,rank=2};for _=1,15 do tick() end
    assert(same(p.base.ColorAndOpacity,BAR_BASE) and same(p.frame.ColorAndOpacity,BAR_FRAME) and same(p.label.ColorAndOpacity,LINE_GOLD)
        and same(p.line.ColorAndOpacity,LINE_GOLD) and same(p.fill.FillColorAndOpacity,LINE_GOLD),'the game\'s gold back')
    local c=p.name.ColorAndOpacity.SpecifiedColor;assert(close(c.R,1) and close(c.G,0.863) and close(c.A,1),'its text gold')
    assert(icon.work==14 and same(icon.ColorAndOpacity,ICON_GOLD) and number.Text.text=='2' and #E.made==4,'the badge followed, not made again')
    -- the research done: the game collapses the bar; nothing read or written; the next one is read at once
    p.bar.visibility=1;local vis,ops=p.bar.vis,p.bar.opacities;ids=m.ids;tick();tick()
    assert(p.bar.vis==vis and p.bar.opacities==ops and m.ids==ids,'a collapsed bar: left alone')
    m.research={id='GG_Color_Violet',work=5,rank=8};p.bar.visibility=4;tick()
    assert(number.Text.text=='8' and icon.work==5 and shows(p.frame.ColorAndOpacity,5,0.4),'Growing Grounds\' colour: Lv.8, at once')
    -- the menu shown again: the badge found on the bar, not made again
    construct(t);run();tick();assert(#E.made==4 and #p.bar.children==5,'found again')
    -- a level not known: the badge hidden; an unreadable research: one line, the bar still fades
    m.research={id='Odd',work=5,rank=0};for _=1,15 do tick() end;assert(badge.visibility==1,'no level: no badge')
    m.research={id='Broken',work=5,rank=3,broken=true};for _=1,30 do tick() end
    assert(logged('Research colors: the research in progress could not be read: ')==1,'one line')
    t.ScrollBox.offset=514;tick();assert(p.bar.opacity==0 and live()==1,'still fading, the loop alive')
end

-- 11b. colors off: the bar still fades and takes no clicks; nothing read, nothing made, the game's gold
do
    load({options={colors=false,parallax=true}});run()
    local t=lumber(7);local p=progressBar();local m=menuOf(t,p);construct(t);run()
    m.research={id='Handiwork_5',work=5,rank=5};p.bar.visibility=4;tick()
    assert(p.bar.visibility==3 and p.bar.opacity==1 and m.ids==0 and #E.made==0 and same(p.frame.ColorAndOpacity,BAR_FRAME),'faded only')
    t.ScrollBox.offset=514;tick();assert(p.bar.opacity==0)
end

-- 11c. parallax off: the scroll is read for the bar alone, only while it is shown
do
    load({options={colors=true,parallax=false}});run()
    local t=lumber(7);local p=progressBar();local m=menuOf(t,p);construct(t);run();tick();tick()
    assert(E.reads==0,'no research: no scroll read')
    m.research={id='Handiwork_5',work=5,rank=5};p.bar.visibility=4;t.ScrollBox.offset=514;tick()
    assert(E.reads==1 and p.bar.opacity==0 and E.invalidates==0,'one read, the bar gone at the end, no grid moved')
end

-- 11d. a badge the game refuses (no widget made): one line, the bar still styled and still fading, the loop alive; not
-- tried again for the next research, nor after a TreeConstruct
do
    load();run()
    local t=lumber(7);local p=progressBar();local m=menuOf(t,p);construct(t);run()
    E.noCreate=true;m.research={id='Handiwork_5',work=5,rank=5};p.bar.visibility=4;tick()
    assert(logged('ERROR research colors: research bar badge, left out: ')==1 and live()==1,'one line, the loop alive')
    assert(shows(p.frame.ColorAndOpacity,5,0.4),'the bar styled all the same')
    t.ScrollBox.offset=514;tick();assert(p.bar.opacity==0,'and still fading')
    local made=#E.made;m.research={id='Mining_3',work=8,rank=3};for _=1,15 do tick() end;construct(t);run();tick()
    assert(#E.made==made and live()==1 and shows(p.frame.ColorAndOpacity,8,0.4),'no other try; the next research styled')
    assert(logged('Research colors: research bar of work 8, Lv.3, no badge')==1)
end

-- 11e. the menu not found from the bar (the widget tree's outer is something else): one line; the bar fades, nothing read
do
    load();run()
    local t=lumber(7);local p=progressBar();local m=menuOf(t,p)
    function E.widgetTree:GetOuter() return named({},'Other','UserWidget') end
    construct(t);run();construct(t)
    m.research={id='Handiwork_5',work=5,rank=5};p.bar.visibility=4;t.ScrollBox.offset=514;tick()
    assert(logged("Research colors: the research bar's menu not found (outer UserWidget): no style, no badge")==1,'one line')
    assert(p.bar.opacity==0 and p.bar.visibility==3 and m.ids==0 and #E.made==0,'faded and clickless, nothing read or made')
end

print=realprint
print('PASS: research lab: bands in the work\'s icon color with their own alpha (the game\'s seven and an added eighth, also one added after the hook), icons brighter by level up to the last in the work\'s color, header row and lines, another child untouched, a reused tree recolored, the nine works and gold for none; the grid\'s icon tile on one target made and set in one call, reused, waiting for the icon with bounded tries; the strip under the last band out of the scroll; the parallax loop following the scroll and stopping; the research bar fading at the scroll\'s end, taking no clicks, in its research\'s work color with a badge of its icon and level; both options; hooked at the class notice with bounded tries, one error line.')
