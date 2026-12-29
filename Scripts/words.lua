-- Palished's own words in the game's language (PK, 2026-12-18: "Add Chinese"): English, and Simplified Chinese when the
-- game shows its text in it (the culture "zh-Hans", one of the game's 17 text languages: Pal/Content/L10N/ in its pak).
-- A Chinese word is the game's own where the game has one, read in its English and Chinese text tables (DT_UI_Common_Text,
-- DT_ItemNameText, DT_MapObjectNameText, 18 Dec 2026): 帕鲁球 Pal Sphere, 帕鲁球模块 Sphere Module, 雕像 effigy, 手记
-- journals, 金币 gold, 修理台 repair bench, 工作台 workbench, 耐久度 durability, 徒手 bare hands, 弹药 ammo, 物品栏 inventory,
-- 装备 equipment, 据点 base, 高塔 tower, 头目 boss, 补给物资 supplies, 区域 region, 不透明度 opacity, 颜色 colour, 关闭 off; the
-- effigies' Pals, their item names without 雕像 (DT_ItemNameText_Common, 20 Dec 2026).
-- What this file does not change: the shared "Mod Settings" button and tabs (mods_tab.lua, the same file in every mod), the
-- game's own words Palished shows (ON/OFF, the ammo slot's title, the region names), and the log. Traditional Chinese
-- (zh-Hant) and the other languages read English.
local M = {}
local LIBRARY = "/Script/Engine.Default__KismetInternationalizationLibrary"

M.ZH_HANS = {
    -- the panel's note and its section titles
    ["changes apply the next time Palworld starts; the effigy display and the minimap change at once."] =
        "更改将在下次启动幻兽帕鲁时生效；雕像显示和小地图会立即更改。",
    ["General"] = "常规",
    ["Responsiveness"] = "操作响应",
    ["Disabled"] = "禁用",
    ["Snappier"] = "更快",
    ["Instant"] = "即时",
    ["Appearance"] = "外观",
    ["Tracking"] = "追踪",
    ["Collectibles"] = "收藏品",
    ["Repair bench"] = "修理台",
    ["HUD"] = "界面",
    ["Workbenches"] = "工作台",
    ["Equipment"] = "装备",
    ["Inventory"] = "物品栏",
    ["Compass and map"] = "指南针和地图",
    ["Minimap"] = "小地图",
    ["Effigy species"] = "雕像筛选",
    ["Zoom in key"] = "拉近地图按键", ["Zoom out key"] = "拉远地图按键",
    ["Map range, centre to edge"] = "地图范围（中心到边缘）", ["Map range while flying"] = "飞行时的地图范围",
    ["Hold to enlarge panel"] = "按住放大面板", ["Discovered (grey)"] = "已发现（灰色）", ["Full view"] = "全部显示",
    ["Hide collected effigies on minimap"] = "小地图隐藏已收集的雕像",
    ["World map and compass"] = "世界地图和指南针", ["World map effigies"] = "世界地图雕像", ["World map journal notes"] = "世界地图手记",
    ["Compass effigies"] = "指南针雕像", ["Compass journal notes"] = "指南针手记",
    ["Compass collectible range"] = "指南针收集品范围", ["Maximum compass collectibles"] = "指南针收集品数量上限",
    ["Hide collected effigies on map and compass"] = "世界地图和指南针隐藏已收集的雕像",
    ["Zoom while flying"] = "飞行时的缩放距离",
    ["Hold to enlarge"] = "按住放大小地图",
    ["Custom map markers"] = "自定义地图标记",
    ["450 m"] = "450 米",
    ["600 m"] = "600 米",
    ["H"] = "H 键",
    ["Left Alt"] = "左 Alt",
    ["Right Alt"] = "右 Alt",
    ["Mouse 5"] = "鼠标侧键 5",
    ["Nearby"] = "仅附近",
    ["Nearby and distant at edge"] = "显示附近标记，远处标记显示在边缘",
    ["Missing only"] = "仅未拾取的",
    ["Capture style"] = "捕获进度样式",
    ["Numbers"] = "数字",
    ["Progress ring"] = "进度环",
    ["Ring and numbers"] = "进度环和数字",
    ["With capture progress"] = "显示野生帕鲁捕获进度和袭击者",
    ["Minimap look"] = "小地图外观",
    ["Pal Spheres"] = "帕鲁球",
    -- the rows
    ["Repair keys: R and Ctrl+R at the repair bench"] = "修理快捷键：在修理台按 R 和 Ctrl+R",
    ["Durability bar in the weapon tile"] = "武器栏显示耐久度条",
    ["Fist icon when you choose bare hands"] = "选择徒手时显示拳头图标",
    ["Equipment layout"] = "装备界面布局",
    ["Ammo slot under the Sphere Module"] = "帕鲁球模块下方的弹药栏",
    ["Ammo slot is one slot more, not one of yours"] = "弹药栏为额外格子，不占用你的格子",
    ["A missed Pal Sphere stays on the ground"] = "未命中的帕鲁球留在地上",
    ["Smooth craft ring over workbenches"] = "工作台上方的平滑制作进度环",
    ["Time left at workbenches"] = "工作台显示剩余时间",
    ["Supply drop pictures on the compass and the map"] = "指南针和地图上显示补给物资和陨石图片",
    ["Nearby bosses on the compass"] = "指南针上显示附近的头目",
    ["Tower bosses on the compass, and on the map once beaten"] = "指南针上显示高塔头目，击败后也显示在地图上",
    ["Effigies and notes above the money"] = "金币上方显示雕像和手记数量",
    ["Minimap (+ and - zoom while you play)"] = "小地图（游戏中按 + 和 - 缩放）",
    ["Top of the minimap"] = "小地图上方",
    ["Size"] = "大小",
    ["Zoom, centre to edge"] = "缩放（中心到边缘）",
    ["Place on the screen"] = "屏幕位置",
    ["Click or drag to move"] = "点击或拖动来移动",
    ["Drag to resize"] = "拖动调整大小",
    ["Custom"] = "自定义",
    ["Quest and base panels"] = "任务与据点面板",
    ["Opacity"] = "不透明度",
    ["Minimap text"] = "小地图文字",
    ["Journal notes"] = "手记",
    ["Effigies"] = "雕像",
    ["None"] = "无",
    ["All %d"] = "全部 %d 种",
    ["%d of %d"] = "已选择 %d / %d 种",
    ["%s only"] = "仅%s",
    ["Select all"] = "全选",
    ["Clear"] = "清空",
    ["Dungeons"] = "地下城",
    ["Bosses"] = "头目",
    ["Pals"] = "帕鲁",
    ["Underground"] = "地下",
    ["Place icons"] = "地点图标",
    ["Effigy and note icons"] = "雕像和手记图标",
    ["Grey out collected icons"] = "已拾取图标灰度",
    ["Collected icon transparency"] = "已拾取图标透明度",
    ["Light"] = "轻微",
    ["Strong"] = "强",
    ["Pal icons"] = "帕鲁图标",
    ["Frame and text colour"] = "边框和文字颜色",
    ["Map picture"] = "地图画面",
    ["Combat light around the minimap"] = "战斗时沿小地图边框显示流光",
    ["Combat light colour"] = "战斗流光颜色",
    ["Smoothness"] = "流畅度",
    -- the choices
    ["All"] = "全部",
    ["Compact"] = "紧凑",
    ["Off"] = "关闭",
    ["Normal"] = "普通",
    ["Leader"] = "首领",
    ["Pal + leader"] = "帕鲁 + 首领",
    ["Round"] = "圆形",
    ["Square"] = "方形",
    ["North"] = "北方",
    ["Your view"] = "跟随视角",
    ["Medium"] = "中",
    ["Large"] = "大",
    ["Extra large"] = "特大",
    ["Extra small"] = "特小",
    ["Small"] = "小",
    ["Default"] = "默认", ["50 m"] = "50 米", ["100 m"] = "100 米",
    ["150 m"] = "150 米",
    ["75 m"] = "75 米",
    ["300 m"] = "300 米",
    ["Game's place"] = "游戏原位",
    ["Left and below"] = "左侧和下方",
    ["100%"] = "100%",
    ["80%"] = "80%",
    ["60%"] = "60%",
    ["Region and coordinates"] = "区域和坐标",
    ["Coordinates"] = "坐标",
    ["Region"] = "区域",
    ["Nothing"] = "无",
    ["Hidden until picked up"] = "拾取前隐藏",
    ["Shown with checks"] = "显示，已拾取的打勾",
    ["Lifmunk"] = "翠叶鼠",
    ["Lamball"] = "棉悠悠",
    ["Pengullet"] = "企丸丸",
    ["Munchill"] = "肚肚鳄",
    ["Rooby"] = "燎火鹿",
    ["Herbil"] = "达鼠泥",
    ["Tanzee"] = "新叶猿",
    ["Depresso"] = "瞅什魔",
    ["Cattiva"] = "捣蛋猫",
    ["Lunaris"] = "秘斯媞雅",
    ["Relaxaurus"] = "佩克龙",
    ["Yakumo"] = "八云犬",
    ["All, cleared ones greyed"] = "全部，已通关的变灰",
    ["Only those not cleared"] = "仅未通关的",
    ["All, beaten ones greyed"] = "全部，已击败的变灰",
    ["Only those not beaten"] = "仅未击败的",
    ["Wild Pals and raiders"] = "野生帕鲁和袭击者",
    ["View from above"] = "俯视",
    ["White"] = "白色",
    ["Gold"] = "金色",
    ["Black"] = "黑色",
    ["Red"] = "红色",
    ["Blue"] = "蓝色",
    ["Green"] = "绿色",
    ["Purple"] = "紫色",
    ["Orange"] = "橙色",
    ["Yellow"] = "黄色",
    ["Darker"] = "更暗",
    ["Vivid"] = "鲜艳",
    ["Grey"] = "灰色",
    ["Every frame"] = "每帧",
    ["30 a second"] = "每秒 30 次",
    ["15 a second"] = "每秒 15 次",
}

-- The game's text language now, as its culture name ("en", "zh-Hans"...); "en" when it cannot be read.
function M.language()
    local ok, lang = pcall(function()
        local v = StaticFindObject(LIBRARY):GetCurrentLanguage()
        if type(v) ~= "string" then v = v:ToString() end
        return v
    end)
    return ok and type(lang) == "string" and lang ~= "" and lang or "en"
end

-- Simplified Chinese as the game knows it: its program lists "zh-hans", "zh-hans-", "zh-cn" and "zh-sg" (Traditional:
-- "zh-hant", "zh-tw", "zh-hk", "zh-mo"), compared in lower case, and gives Steam's "schinese" as "zh-Hans" (strings of
-- Palworld-Win64-Shipping.exe, 18 Dec 2026; the sandbox reads "zh-Hans" back once it is set).
local function simplified(lang)
    lang = lang:lower()
    return lang == "zh-hans" or lang:find("^zh%-hans%-") ~= nil or lang == "zh-cn" or lang == "zh-sg"
end
-- The words of a language: a function from an English text to its own, the English kept where it has none.
function M.say(lang)
    lang = lang or M.language()
    local words = simplified(lang) and M.ZH_HANS
    if not words then return function(text) return text end end
    return function(text) return words[text] or text end
end

return M
