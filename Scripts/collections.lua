-- Palworld's placed relics in EPalRelicType order. Only persist plain data.
-- The totals are a census of the world, not the number currently streamed in.
local M = {notes = 64, noteIcon = "collection-note.png", names = {}, choices = {"all"}, kinds = {}}
M.relics = {
    {name="Lifmunk",    stat="CapturePower",        total=155},
    {name="Lamball",    stat="HungerReduction",      total=30},
    {name="Pengullet",  stat="SwimSpeed",           total=30},
    {name="Munchill",   stat="FoodDecayReduction",  total=30},
    {name="Rooby",      stat="JumpPower",           total=30},
    {name="Herbil",     stat="GliderSpeed",         total=30},
    {name="Tanzee",     stat="ClimbSpeed",          total=30},
    {name="Depresso",   stat="StatusAilmentResist", total=30},
    {name="Cattiva",    stat="StaminaReduction",    total=30},
    {name="Lunaris",    stat="SphereHoming",        total=4},
    {name="Relaxaurus", stat="ExpBonus",            total=4},
    {name="Yakumo",     stat="RainbowPassiveRate",  total=4},
}
local function texture(kind)
    local name = kind == 0 and "T_itemicon_Relic" or string.format("T_itemicon_Relic_%02d", kind)
    return "/Game/Others/InventoryItemIcon/Texture/" .. name .. "." .. name
end
for i, relic in ipairs(M.relics) do
    local word = relic.name:lower()
    relic.flag = "RelicObtainForInstanceFlag_" .. relic.stat
    relic.texture = texture(i - 1)
    M.names[i], M.choices[i + 1], M.kinds[word] = relic.name, word, i - 1
end
-- Mimog is earned through captures, with no world marker or pickup flag.
M.mimog = {kind=12, texture=texture(12)}
return M
