# Palished

![Palished: What Palworld should have had. The star slides into the mark over a Palished inventory, above eight of its features.](assets/showcase/banner/palished-banner.webp)

Quality-of-life details for a smoother day in Palworld: interface improvements, and since 1.5.0 a few gameplay changes.

## How to install

![How to install Palished: five steps and where each file goes](assets/showcase/install-palished.png)

You need **Palworld 1.1 on Steam** and a free mod loader, **UE4SS for Palworld 4.0.0**. It is not in this download.

1. **Close Palworld.**
2. **Open your Palworld folder.** In Steam, right-click Palworld, then **Manage**, then **Browse local files**.
3. **Get UE4SS, once for all your mods.** Mods already work in your game? Skip this step. If not, download **UE4SS-Palworld.zip** from [UE4SS for Palworld 4.0.0](https://github.com/Okaetsu/RE-UE4SS/releases/tag/palworld-4.0.0), open `Pal` › `Binaries` › `Win64`, and unzip it there. You now see `dwmapi.dll` and a `ue4ss` folder.
4. **Drop the `Palished` folder into `Pal` › `Binaries` › `Win64` › `ue4ss` › `Mods`.**
5. **Start Palworld.** Load your own world: an Ammo box is in your inventory.

**Only ONE UE4SS.** Two loaders crash the game. We test with the UE4SS from step 3. If you use the Steam Workshop UE4SS instead, put the `Palished` folder in `Mods` › `NativeMods` › `UE4SS` › `Mods`. We have not tested that one yet.

**Ctrl+R also reloads every mod** if UE4SS hot reload is on: set `EnableHotReloadSystem = 0` in `ue4ss` › `UE4SS-settings.ini` (Palished uses Ctrl+R for Repair All).

**Server or co-op host?** Put the same Palished folder there too, for spheres and the ammo slot.

**To remove it:** close Palworld and delete the `Palished` folder. Want the game's normal inventory size back first? In Settings › Mod Settings › Palished, turn off **Ammo slot is one slot more**, restart Palworld and load your own world once (on a dedicated server: `ammoExtraSlot = false` in its `config.lua`, then restart it). Otherwise your inventory keeps its one extra slot as an ordinary slot: nothing is lost.

**Stuck?** Tell us on [Nexus](https://www.nexusmods.com/palworld/mods/6048?tab=posts), [CurseForge](https://www.curseforge.com/palworld/lua-code-mods/palished) or [GitHub](https://github.com/leloraxe/Palished/issues): every report helps.

**Gameplay** (where the world is hosted: your own game in solo or as a co-op host, or the dedicated server):

- **A missed Pal Sphere stays on the ground.** A thrown sphere that catches nothing is lost in the game. With Palished, where it stops bouncing one sphere of the same kind lies on the ground, to pick up again. One sphere for one sphere; a capture still uses its sphere up. A sphere thrown into the void is lost as before.
- **Pal beds, stuck Pals and the bed count moved to [Growing Grounds](https://www.nexusmods.com/palworld/mods/6047) 0.2.9-beta.** The bed fix, the stuck-Pal rescue and the bed count that leaves out Pals that never sleep are Growing Grounds features now. Update both mods together: with this Palished and an older Growing Grounds, neither runs them until Growing Grounds is updated.
- **A dedicated ammo slot.** The last slot of each player's inventory takes only ammo: put a stack there once (click it, or right-click it in the grid) and the same ammo you pick up tops it up. The equipment screen shows it as a sixth section under the Sphere Module, with the game's own word for ammo, and the right column spreads down to the bottom of the Food row. The inventory gets **one slot more** than the game gives, so the ammo slot takes none of yours (`ammoExtraSlot`). To give that slot back before you remove Palished, turn `ammoExtraSlot` off where the world is hosted and load the world once: each player who has it gets it back. If something sits in it, the game's own sort makes room first; a full inventory keeps it until a later load. Removed without that, Palished leaves one more ordinary slot at the end: nothing lost, nothing shifted. A player with no inventory pouch gets the extra slot with his first pouch.

**Interface:**

- **R** repairs the selected item at a repair bench.
- **Ctrl+R** opens the normal **Repair All** confirmation.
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
- Tower bosses get their own icon instead of the tower picture: on the compass when you come near a tower, and on the world map once you have beaten that boss, with the game's blue check. **Tower bosses** in the Palished tab picks the picture: **Leader** (Zoe, Lily, Axel…), **Pal + leader** (Grizzbolt with Zoe…) or **Off**.
- A **minimap**, off until you turn it on in the Palished tab: the game's own world map around you, with its fog of unexplored land, your arrow, the fast travel statues, bases, dungeons, towers and supply drops near you (the crate or the meteorite when the supply drop pictures are on), your custom markers and the other players, and the region's name above it and your coordinates on it. As choices: the effigies, an effigy's shape in dark grey until you pick one up (it does not tell which kind), then its own picture, a little grey, with the game's check; the wild Pals near you, their portraits on a ring, an alpha's red with the game's strong-enemy mark, and the raiders of a raid and whoever fights you on a red ring; underground, in a dungeon or a cave, the floor around you seen from above, the roof cut away, nearer. Round or square, north up or turning with your view, five sizes, three zooms (**+** and **-** zoom while you play), top left, left or right of the screen, 100, 80 or 60% opacity. Its look: the size of each kind of icon, the frame and text's colour, the map picture darker, more vivid or grey, how often it moves (every frame by default), and two lines in the colour you pick that sweep it while the fight music plays (on by default). Changes in the tab show at once. It hides while the world map is open.
- Above the money in your inventory, the effigies of each kind and the notes you picked up, out of all the world holds, with the game's own effigy pictures. Mimog effigies, earned by catching Pals, are counted too: the ones you kept plus the ones spent at the Statue of Power. Three displays: **All** (a grid of every kind), **Compact** (Lifmunk and the notes, and one box that changes from kind to kind) or **Off**.
- A **Palished** tab in the **Mod Settings** menu (Settings, left column, under Controls): every feature in one place, in the game's own style, with pictures where words are not enough.
- The Palished tab reads in **Simplified Chinese** (简体中文) when the game does, with the game's own words where it has them (帕鲁球, 雕像, 据点...); every other language reads English. If a Chinese row reads oddly, a better wording is welcome in the comments.
- Palished's own texts follow the game's **Minimum font size**.
- Every feature can be turned off in the Mod Settings menu (Settings, left column), Palished tab, or in `config.lua`.

Repair shortcuts only act in the repair-bench menu; Disabled buttons remain disabled, the pending-repair overlay blocks repeat requests, and the game/server keeps its normal repair costs. The HUD reads durability; it does not change it. The craft ring, the craft time, the compass and map icons and the effigy count only change what is drawn: crafting, supply drops, bosses, effigies, research and rewards stay the game's.

## Install details

**Install it in your own game.** For the missed spheres and the ammo slot on a **dedicated server**, install the same folder on the server too (`Pal/Binaries/Win64/ue4ss/Mods` of the server), then restart it: there Palished runs only these two server features, and a player without Palished still gets the spheres back and an ordinary slot that holds ammo. In solo or as a co-op host, your own game is the server: nothing more to install. The loader must provide `ExecuteInGameThreadWithDelay` and `LoopInGameThreadWithDelay` (available in the tested Palworld fork **2281fa31**); otherwise Palished stops at load with a message in the log. The craft ring and the craft time also need `CancelDelayedAction` from the same fork; without it only those two are left out, with a line in the log.

Keep the included `enabled.txt`. If your loader uses an explicit mods list, enable `Palished` there without replacing the other entries.

**Turning a feature off:** in Settings, open **Mod Settings** (left column, under Controls), then the **Palished** tab, turn the feature off and apply; or open `config.lua` in the `Palished` folder and set that feature's line to `false`. Either way the change applies the next time Palworld starts, except the effigy display, which changes at once. A missing line keeps the feature on. Keep your `config.lua` when you update.

**Updating from 1.1.2 or earlier?** Delete the old mod folder and its line in the loader's mods list first, so that two copies never run together; see `INSTALL.txt`.

Remove only the `Palished` folder and its loader-list entry while the game is closed. No direct save or item edits are performed.

## Version and testing

Current release: **1.7.0-beta**: tower bosses get their own icon on the compass, and on the world map once beaten; the bed fix, the stuck-Pal rescue and the bed count moved to Growing Grounds 0.2.9-beta (update both together); turning off **Ammo slot is one slot more** gives that slot back; a lighter download. Earlier: 1.6.0-beta was made for Palworld 1.1; a game bug fixed, a base Pal stuck under a floor, under the map or piled at the Palbox is put back on the ground (from Palatable); the ammo slot is now your last inventory slot, so removing Palished shifts nothing; the compass bosses work again on 1.1, without the skull badge the game removed; hold-to-repair retired, since 1.1 does it itself; 1.5.1-beta brought the two equipment layouts and the bed fix; 1.5.0-beta took in the missed Pal Spheres and the dedicated ammo slot from Palatable, drew the interface in the game's own frame and added the Mod Settings menu; 1.4.0-beta brought the collection count, the settings tab, the supply drops on the world map and the randomizer's bosses on the compass.
Tested on Palworld **1.1** (game build 27199634, dedicated server v1.1.0.106683) with UE4SS Palworld **4.0.0** (Okaetsu/RE-UE4SS, 30afe5ff), running Windows executables through Wine/Proton. Use one loader only: the Workshop UE4SS and a manual install together crash the game. Automated checks cover menu/disabled-button guards, native repair routes, Ctrl priority, cooldown, localized button hints, the durability HUD, the unarmed icon, the equipment layout, the craft ring (also at a dedicated server's uneven pace), the craft time, the compass markers, boss and tower boss icons, the minimap, the collection count, the ammo slot, its extra slot and its way back, the missed spheres, the Palatable link, the Mod Settings menu and its Palished tab, and the feature switches of `config.lua`.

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
lua tests/test_tower_markers.lua ./
lua tests/test_minimap.lua ./
lua tests/test_settings.lua ./
lua tests/test_collection_count.lua ./
lua tests/test_config_file.lua ./
lua tests/test_settings_tab.lua ./
python3 tools/package.py
```

The archive contains only the mod's Lua scripts, its settings file, its pictures (compass, notes, settings tab), enable marker, installation notes and license. Development tools and game assets are not bundled.
