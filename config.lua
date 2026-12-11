-- Palished settings. Set a line to false to turn that feature off, then restart Palworld; or use the Palished tab of the Mod Settings menu
-- (Settings, left column). A missing line, or a missing file, keeps that feature on. Keep this file when you update Palished.
return {
    repairKeys = true,              -- R and Ctrl+R at the repair bench
    holdRepair = true,              -- hold the repair key on a structure to keep repairing it
    durabilityBar = true,           -- durability bar and percentage in the weapon tile
    unarmedTile = true,             -- fist icon and name when you choose bare hands
    equipmentLayout = true,         -- aligned columns in the equipment screen
    ammoSlot = true,                -- the ammo slot under the Sphere Module, when the server runs Palatable with it
    hardwoodForWood = true,         -- hardwood stands in for missing wood when you build or craft, when the server runs Palatable with it
    craftRing = true,               -- smooth progress ring over workbenches
    craftTime = true,               -- time left on a workbench's queue
    compassSupplyDrops = true,      -- bandit crate and meteorite pictures on the compass and the map
    compassBosses = true,           -- nearby bosses on the compass, with the map's own icon
    bedCount = true,                -- base bed count leaves out Pals that never sleep
    collectionCount = "all",        -- effigies and notes above the money: "all", "compact" (one box that changes) or "off"
    settingsTab = true,             -- the Palished tab of the Mod Settings menu in Settings, left column (false: edit this file instead)
}
