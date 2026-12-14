# Palished

![Palished: What Palworld should have had. The star slides into the mark over a Palished inventory, above eight of its features.](assets/showcase/banner/palished-banner.webp)

Quality-of-life details for a smoother day in Palworld: interface improvements, and since 1.5.0 a few gameplay changes.

**Gameplay** (where the world is hosted: your own game in solo or as a co-op host, or the dedicated server):

- **A missed Pal Sphere stays on the ground.** A thrown sphere that catches nothing is lost in the game. With Palished, where it stops bouncing one sphere of the same kind lies on the ground, to pick up again. One sphere for one sphere; a capture still uses its sphere up. A sphere thrown into the void is lost as before.
- **Pals no longer sleep on the floor short of their bed** (a game bug). A Pal on its way to bed can fall asleep before it gets there: beside the bed, under a floor after a restart, across the base, while the bed still counts it as its sleeper. Palished lays that Pal on its bed with the game's own call, after two looks five seconds apart so that the game gets the first try, and leaves it alone after three tries. Nothing is created and no save is edited.
- **Pals stuck under the floor are put back on the ground** (a game bug). After a restart every Pal of a base appears at once at the Palbox, and the engine can push some of them through the floor, where they stay; others end up under the map, or working a station from far away. Palished sets a base Pal that has not moved for a while back where it belongs: on the floor above it, on the ground beside the Palbox, or beside the station it works. The game's own unstick gets the first try (45 s; 10 s for a Pal under a floor, which nothing in the game frees). A Pal standing on a pile of logs or a fence is left alone, asleep, carried or in the hot spring too, and a Pal moved three times in ten minutes is left alone for an hour. Nothing is created and no save is edited.
- **A dedicated ammo slot.** Slot 0 of each player's inventory takes only ammo, and picked-up ammo goes there while it is free. The equipment screen shows it as a sixth section under the Sphere Module, with the game's own word for ammo, and the right column spreads down to the bottom of the Food row. The inventory gets **one slot more** than the game gives, so the ammo slot takes none of yours (`ammoExtraSlot`). That extra slot is **one way**: the game never takes a slot back, so it stays if you turn the setting off or remove Palished (one more ordinary slot, nothing lost). A player with no inventory pouch gets it with his first pouch.

**Interface:**

- **R** repairs the selected item at a repair bench.
- **Ctrl+R** opens the normal **Repair All** confirmation.
- Hold the repair key on a damaged structure to keep repairing it, instead of pressing it again and again: Palished repeats the game's own free repair request every 0.45 s until you let go, the piece is full, or you start repairing another piece. The server's repair stays what it is: 20 % of the piece's health per request, no materials.
- Repair buttons show their keyboard shortcuts while preserving the game's current language.
- The main weapon tile shows Palworld's own fist and localized Unarmed name when you select your bare hands.
- A compact bar and percentage show the equipped tool's durability in the weapon HUD. Blue normally, red below 20%, like the game's own item gauge.
- Accessory and Food slots align with Weapon, with consistent spacing between the three equipment sections.
- The right equipment column has evenly spaced groups, with Sphere Module's bottom aligned to the last accessory row.
- Two equipment layouts (**Equipment layout** in the Palished tab, with a picture of each): **Normal**, the aligned columns above; **Compact**, both columns raised to just under the name bar, each title on the left right under the box above it, the five food slots folded two on top, three below, and the right column spread down to the last food row.
- The craft ring over a workbench glides from one progress update to the next instead of jumping, and finishes its turn before the next item starts.
- A workbench's craft panel shows the time left on its whole queue next to the count ("48 /110  0:32"), counting down every second at the game's own pace.
- On the compass and on the world map, a supply drop shows what really fell: a bandit crate or a meteorite.
- On the compass, a field boss or bounty within 300 m (the same distance as a fast-travel statue) shows with the world map's own icon: "?" while its place is still hidden, its portrait once found, with a boss badge until you defeat it, then the game's blue check. In a randomizer world it shows the boss that world really has.
- The base panel counts Pal beds against the Pals that actually sleep. Insomnia Pals and Dark Pals work through the night, so they no longer set off "Pals without Pal beds will get stressed!".
- In the research lab, each tree takes the color of its work, the color of the game's own icon for it (orange for Kindling, blue for Mining, green for Medicine Production...), instead of the same gold for every tree: the level bands left of the tree (Lv.1, Lv.2...), keeping the game's gradient, lighter at Lv.1 and stronger at the top; their icons, a little brighter at each level up to the last one, in the work's own color; the researched nodes of the tree, their glow and the ring around the one being researched; the line between levels; the header row, the lines above and under the tree, the background behind it and the scrollbar; the texts, in a lighter shade; and the faint pattern behind the tree, where the work's own icon alternates with the small "+" (icon + icon +). That pattern drifts slowly on a diagonal and follows the tree at half its speed when you scroll, easing into place, as if it were farther away (its own setting). The tree no longer scrolls down past its last band into an empty strip.
- Above the money in your inventory, the effigies of each kind and the notes you picked up, out of all the world holds, with the game's own effigy pictures. Mimog effigies, earned by catching Pals, are counted too: the ones you kept plus the ones spent at the Statue of Power. Three displays: **All** (a grid of every kind), **Compact** (Lifmunk and the notes, and one box that changes from kind to kind) or **Off**.
- A **Palished** tab in the **Mod Settings** menu (Settings, left column, under Controls): every feature in one place, in the game's own style, with pictures where words are not enough.
- Palished's own texts follow the game's **Minimum font size**.
- Every feature can be turned off in the Mod Settings menu (Settings, left column), Palished tab, or in `config.lua`.

Repair shortcuts only act in the repair-bench menu; hold-to-repair rides the game's own repair interaction on structures and binds no key. Disabled buttons remain disabled, the pending-repair overlay blocks repeat requests, and the game/server keeps its normal repair costs. The HUD reads durability; it does not change it. The craft ring, the craft time, the compass and map icons, the bed count, the effigy count and the research lab's colors and pattern only change what is drawn: crafting, supply drops, bosses, Pals, beds, effigies, research and rewards stay the game's.

## Install

**Install it in your own game.** For the missed spheres, the ammo slot, the beds and stuck Pals on a **dedicated server**, install the same folder on the server too (`Pal/Binaries/Win64/ue4ss/Mods` of the server), then restart it: there Palished runs only these server features (spheres, ammo slot, beds, stuck Pals), and a player without Palished still gets the spheres back and an ordinary slot that holds ammo. In solo or as a co-op host, your own game is the server: nothing more to install. Requires a compatible [UE4SS Experimental (Palworld)](https://www.nexusmods.com/palworld/mods/2237) installation. UE4SS is not bundled. The loader must provide `ExecuteInGameThreadWithDelay` and `LoopInGameThreadWithDelay` (available in the tested Palworld fork **2281fa31**); otherwise Palished stops at load with a message in the log. The craft ring and the craft time also need `CancelDelayedAction` from the same fork; without it only those two are left out, with a line in the log.

1. Close Palworld. Extract the `Palished` folder into your existing UE4SS `Mods` folder, usually `Pal/Binaries/Win64/ue4ss/Mods/`. Keep its `Icons` and `Pictures` folders beside `Scripts`: the compass, notes and settings pictures are read from them.
2. Use the loader you already have. For a Workshop-installed UE4SS loader, its mod folder may instead be `Mods/NativeMods/UE4SS/Mods/`.
3. Keep the included `enabled.txt`. If your loader uses an explicit mods list, enable `Palished` there without replacing the other entries.
4. UE4SS hot reload uses Ctrl+R by default, which conflicts with Repair All. In your existing `UE4SS-settings.ini`, set `EnableHotReloadSystem = 0`, or change `HotReloadKey`.
5. Restart Palworld. Open a repair bench to use R or Ctrl+R; equip a tool to see its durability; work at a bench to see the ring and the time left.

**Turning a feature off:** in Settings, open **Mod Settings** (left column, under Controls), then the **Palished** tab, turn the feature off and apply; or open `config.lua` in the `Palished` folder and set that feature's line to `false`. Either way the change applies the next time Palworld starts, except the effigy display, which changes at once. A missing line keeps the feature on. Keep your `config.lua` when you update.

**Updating from 1.1.2 or earlier?** Delete the old mod folder and its line in the loader's mods list first, so that two copies never run together; see `INSTALL.txt`.

Remove only the `Palished` folder and its loader-list entry while the game is closed. No direct save or item edits are performed.

## Version and testing

Current release: **1.5.1-beta**: two equipment layouts, Normal and Compact; a game bug fixed, a Pal that falls asleep before reaching its bed is laid on it where the world is hosted (from Palatable); a missed sphere lies where the throw ended; the collection pictures no longer turn into plain squares. The hardwood help is hidden while it gets more testing. The bed fix ran on the author's dedicated server beside Palatable, with Palatable's own bed fix turned off: two Pals were laid on their beds on the first night. Earlier: 1.5.0-beta took in the missed Pal Spheres and the dedicated ammo slot from Palatable, drew the interface in the game's own frame and added the Mod Settings menu and hold-to-repair; 1.4.0-beta brought the collection count, the settings tab, the supply drops on the world map and the randomizer's bosses on the compass.
Tested on Palworld **1.0.5.102999**, UE4SS Palworld fork **2281fa31**, running Windows executables through Wine/Proton. Automated checks cover menu/disabled-button guards, native repair routes, Ctrl priority, cooldown, localized button hints, the durability HUD, the unarmed icon, the equipment layout, the craft ring (also at a dedicated server's uneven pace), the craft time, the compass markers and boss icons, the bed count, the collection count, hold-to-repair, the ammo slot and its extra slot, the missed spheres, the bed fix, the stuck-Pal rescue, the Palatable link, the Mod Settings menu and its Palished tab, and the feature switches of `config.lua`.

Not verified across other game/loader versions, native Windows OS installations, controller bindings, or other HUD mods. A meteorite far from you may keep the game's own icon on the world map, when the game has not loaded it yet. A randomizer world's bosses were checked in Completely Random (five bosses), not in Randomize by Region; a defeated moved boss's blue check is not seen yet. The effigy totals are the effigies and notes placed in the world in this game version; a game update that places more leaves them behind. UI names may change in future game updates. The durability HUD is for the equipped tool/weapon, not every inventory item.

## Share your experience

We’d love to hear how Palished feels in your game! Leave a comment, share your experience, or report a bug on [Nexus Mods](https://www.nexusmods.com/palworld/mods/6048?tab=posts), [CurseForge](https://www.curseforge.com/palworld/lua-code-mods/palished) or [GitHub](https://github.com/leloraxe/Palished/issues) so we can investigate and improve it. For bugs, include your game/UE4SS versions, what you expected, and steps to reproduce. Remove personal information before sharing logs.

## Credits and permissions

Made with OpenAI Codex and Claude under LeLorax's direction. The Lua code, tests and documentation are AI-generated. The author tested the mod in game. The screenshot is actual gameplay, not generated imagery. No AI service runs inside the mod.

Unofficial Palworld mod, not affiliated with Pocketpair. All rights reserved; download and use are allowed. Reuploads, published modifications and reuse require permission. See [LICENSE.txt](LICENSE.txt).

## Build

```sh
lua tests/test_repair.lua ./
lua tests/test_durability.lua ./
lua tests/test_unarmed.lua ./
lua tests/test_equipment_layout.lua ./
lua tests/test_craft_ring.lua ./
lua tests/test_craft_time.lua ./
lua tests/test_supply_markers.lua ./
lua tests/test_boss_markers.lua ./
lua tests/test_bed_count.lua ./
lua tests/test_research_colors.lua ./
lua tests/test_hold_repair.lua ./
lua tests/test_settings.lua ./
lua tests/test_collection_count.lua ./
lua tests/test_config_file.lua ./
lua tests/test_settings_tab.lua ./
python3 tools/package.py
```

The archive contains only the mod's Lua scripts, its settings file, its pictures (compass, notes, settings tab), enable marker, installation notes and license. Development tools and game assets are not bundled.
