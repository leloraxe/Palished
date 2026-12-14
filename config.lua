-- Palished settings. Set a line to false to turn that feature off, then restart Palworld; or use the Palished tab of the Mod Settings menu
-- (Settings, left column). A missing line, or a missing file, keeps that feature on. Keep this file when you update Palished.
return {
    repairKeys = true,              -- R and Ctrl+R at the repair bench
    holdRepair = true,              -- hold the repair key on a structure to keep repairing it
    durabilityBar = true,           -- durability bar and percentage in the weapon tile
    unarmedTile = true,             -- fist icon and name when you choose bare hands
    equipmentLayout = "normal",     -- the equipment screen: "normal" (aligned columns) or "compact" (packed, food 2 then 3)
    ammoSlot = true,                -- slot 0 of the inventory takes only ammo, shown under the Sphere Module (where the world is hosted, and in your game)
    ammoExtraSlot = true,           -- the ammo slot is one slot MORE, so it takes none of yours. ONE WAY: the slot stays if you turn this off
    missedSpheres = true,           -- a thrown Pal Sphere that catches nothing stays on the ground to pick up (where the world is hosted)
    craftRing = true,               -- smooth progress ring over workbenches
    craftTime = true,               -- time left on a workbench's queue
    compassSupplyDrops = true,      -- bandit crate and meteorite pictures on the compass and the map
    compassBosses = true,           -- nearby bosses on the compass, with the map's own icon
    bedCount = true,                -- base bed count leaves out Pals that never sleep
    bedSnap = true,                 -- a game bug fixed: a Pal that falls asleep before reaching its bed is put in it (where the world is hosted)
    stuckPals = true,               -- a game bug fixed: a base Pal stuck under a floor or under the map is put back on the ground (where the world is hosted)
    researchColors = true,          -- research lab: bands, lines, texts, scrollbar and grid in the work's color instead of gold
    researchParallax = true,        -- research lab: the grid behind the tree drifts slowly and trails half the tree's scroll
    collectionCount = "all",        -- effigies and notes above the money: "all", "compact" (one box that changes) or "off"
    settingsTab = true,             -- the Palished tab of the Mod Settings menu in Settings, left column (false: edit this file instead)
}
