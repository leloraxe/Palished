-- Palished settings. Use Settings > Mod Settings menu > Palished, or edit this file and restart Palworld.
-- Missing settings use their defaults. The minimap starts off. Keep this file when you update Palished.
return {
    repairKeys = true,              -- R and Ctrl+R at the repair bench
    durabilityBar = true,           -- durability bar and percentage in the weapon tile
    unarmedTile = true,             -- fist icon and name when you choose bare hands
    equipmentLayout = "normal",     -- the equipment screen: "normal" (aligned columns) or "compact" (packed, food 2 then 3)
    ammoSlot = true,                -- the last inventory slot takes only ammo, shown under the Sphere Module (where the world is hosted, and in your game)
    ammoExtraSlot = true,           -- the ammo slot is one slot MORE, so it takes none of yours. Turn this off and load the world once to give that slot back
    missedSpheres = true,           -- a thrown Pal Sphere that catches nothing stays on the ground to pick up (where the world is hosted)
    craftRing = true,               -- smooth progress ring over workbenches
    craftTime = true,               -- time left on a workbench's queue
    compassSupplyDrops = true,      -- bandit crate and meteorite pictures on the compass and the map
    compassBosses = true,           -- nearby bosses on the compass, with the map's own icon
    towerBosses = "leader",         -- tower bosses on the compass, and on the map once beaten: "leader" (the tower's leader), "duo" (its Pal with the leader) or "off"
    collectionCount = "all",        -- effigies and notes above the money: "all", "compact" (one box that changes) or "off"
    minimap = "off",                -- a minimap on the HUD: "off", "round" or "square"; + and - zoom while you play
    minimapTurn = "north",          -- the minimap's top: "north", or "turn" with your view
    minimapSize = "medium",         -- "medium", "large", "xlarge", "xsmall" or "small"
    minimapZoom = "medium",         -- from its centre to its edge: "medium" (150 m), "near" (75 m) or "far" (300 m)
    minimapFlyZoom = "off",        -- range on a flying mount in metres ("off" keeps your ground zoom, "150", "300", "450" or "600")
    minimapEnlarge = "off",        -- hold to enlarge the minimap ("off", "h", "leftalt", "rightalt" or "mouse5")
    minimapMarkers = "nearby",     -- your map pins ("nearby", "off" or "edge" for distant pins on the rim too)
    minimapPlace = "topleft",       -- a corner or a side of the screen: "topleft", "topright", "bottomleft", "bottomright", "left" or "right". The game's own panels sit at the top right (quests, bases), the bottom left (party) and the bottom right (weapons)
    minimapOffsetX = "0",           -- pixels it moves away from its side edge, toward the middle of the screen (1080p canvas): "0", "50", "100", "150", "200", "300", "400", "500", or any whole number from 0 to 1000. The minimap itself always stays whole on the screen: a number that would push it off stops at the edge
    minimapOffsetY = "0",           -- pixels it moves away from the top or bottom edge, toward the middle (down for "left" and "right"): the same steps or any whole number from 0 to 1000
    minimapPanels = "game",         -- the game's quest and base panels (top right): "game" (where the game puts them) or "below" (moved under the minimap when it is at the top right and they still fit in the top half of the screen; a tall block stops above the Pal command prompts at the bottom right; they go back at once if it moves away or is off)
    minimapOpacity = "100",         -- "100", "80" or "60" percent
    minimapInfo = "both",           -- "both" (the region above it, the coordinates on it), "coordinates", "region" or "off"
    minimapEffigies = "off",        -- effigies on it: "off", "secret" (a dark grey shape until picked up, then its picture with a check) or "shown" (each with its kind's picture; one picked up is greyed, with a check) or "missing" (only those still to pick up)
    minimapEffigyKind = "all",      -- which effigies: "all", or one kind, by its Pal: "lifmunk", "lamball", "pengullet", "munchill", "rooby", "herbil", "tanzee", "depresso", "cattiva", "lunaris", "relaxaurus" or "yakumo"
    minimapDungeons = "off",        -- dungeon and sealed realm entrances on it: "off", "all" (those near you; one whose boss is beaten is greyed, with a check) or "open" (only those whose boss is not beaten)
    minimapBosses = "off",          -- bosses on it: "off", "all" (the field bosses, towers, World Tree bosses and the whale near you, with the map's own boss icons; one you have beaten is greyed, with a check) or "unbeaten" (only those you have not beaten)
    minimapPals = "off",            -- Pals on it: "off", or "wild" (the wild Pals near you, alphas ringed red; raiders and their Pals on a red ring) or "counts" (also show wild Pals’ capture bonus progress)
    minimapUnderground = "off",     -- in a dungeon or a cave: "off", or "view" (the floor around you seen from above, nearer)
    minimapPlaceIcons = "medium",   -- the size of places' icons (fast travel, bases, dungeons...; bases and towers a little larger): "medium", "large", "xlarge" or "small"
    minimapEffigyIcons = "medium",  -- the effigies' icons: "medium", "large", "xlarge" or "small"
    minimapPalIcons = "medium",     -- the Pals' portraits: "medium", "large", "xlarge" or "small"
    minimapFrameColor = "white",    -- the frame and text: "white", "gold", "black", "red", "blue", "green" or "purple"
    minimapTint = "normal",         -- the map picture: "normal", "darker", "vivid" (more colour) or "grey"
    minimapBattle = true,           -- two lines sweep the minimap while the fight music plays
    minimapBattleColor = "red",     -- their colour: "red", "orange", "yellow", "purple", "blue" or "white"
    minimapSmooth = "frame",        -- how often it moves: "frame" (every frame, smoothest), "30" or "15" times a second
    -- Switch any species off to hide its effigies, even with the kind filter set to "all".
    minimapShowLifmunk = true,
    minimapShowLamball = true,
    minimapShowPengullet = true,
    minimapShowMunchill = true,
    minimapShowRooby = true,
    minimapShowHerbil = true,
    minimapShowTanzee = true,
    minimapShowDepresso = true,
    minimapShowCattiva = true,
    minimapShowLunaris = true,
    minimapShowRelaxaurus = true,
    minimapShowYakumo = true,
    settingsTab = true,             -- the Palished tab of the Mod Settings menu in Settings, left column (false: edit this file instead)
}
