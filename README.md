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

**Server or co-op host?** Put the same Palished folder there too, for spheres, ammo slot, beds and stuck Pals.

**To remove it:** close Palworld and delete the `Palished` folder. Want the game's normal inventory size back first? In Settings › Mod Settings › Palished, turn off **Ammo slot is one slot more**, restart Palworld and load your own world once (on a dedicated server: `ammoExtraSlot = false` in its `config.lua`, then restart it). Otherwise your inventory keeps its one extra slot as an ordinary slot: nothing is lost.

**Stuck?** Tell us on [Nexus](https://www.nexusmods.com/palworld/mods/6048?tab=posts), [CurseForge](https://www.curseforge.com/palworld/lua-code-mods/palished) or [GitHub](https://github.com/leloraxe/Palished/issues): every report helps.

**Gameplay** (where the world is hosted: your own game in solo or as a co-op host, or the dedicated server):

- **A missed Pal Sphere stays on the ground.** A thrown sphere that catches nothing is lost in the game. With Palished, where it stops bouncing one sphere of the same kind lies on the ground, to pick up again. One sphere for one sphere; a capture still uses its sphere up. A sphere thrown into the void is lost as before.
- **Pals no longer sleep on the floor short of their bed** (a game bug). A Pal on its way to bed can fall asleep before it gets there: beside the bed, under a floor after a restart, across the base, while the bed still counts it as its sleeper. Palished lays that Pal on its bed with the game's own call, after two looks five seconds apart so that the game gets the first try, and leaves it alone after three tries. Nothing is created and no save is edited.
- **Pals stuck under the floor are put back on the ground** (a game bug). After a restart every Pal of a base appears at once at the Palbox, and the engine can push some of them through the floor, where they stay; others end up under the map, or working a station from far away. Palished sets a base Pal that has not moved for a while back where it belongs: on the floor above it, on the ground beside the Palbox, or beside the station it works. The game's own unstick gets the first try (45 s; 10 s for a Pal under a floor, which nothing in the game frees). A Pal standing on a pile of logs or a fence is left alone, asleep, carried or in the hot spring too, and a Pal moved three times in ten minutes is left alone for an hour. Nothing is created and no save is edited.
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
- The base panel counts Pal beds against the Pals that actually sleep. Insomnia Pals and Dark Pals work through the night, so they no longer set off "Pals without Pal beds will get stressed!".
- Above the money in your inventory, the effigies of each kind and the notes you picked up, out of all the world holds, with the game's own effigy pictures. Mimog effigies, earned by catching Pals, are counted too: the ones you kept plus the ones spent at the Statue of Power. Three displays: **All** (a grid of every kind), **Compact** (Lifmunk and the notes, and one box that changes from kind to kind) or **Off**.
- A **Palished** tab in the **Mod Settings** menu (Settings, left column, under Controls): every feature in one place, in the game's own style, with pictures where words are not enough.
- Palished's own texts follow the game's **Minimum font size**.
- Every feature can be turned off in the Mod Settings menu (Settings, left column), Palished tab, or in `config.lua`.

Repair shortcuts only act in the repair-bench menu; Disabled buttons remain disabled, the pending-repair overlay blocks repeat requests, and the game/server keeps its normal repair costs. The HUD reads durability; it does not change it. The craft ring, the craft time, the compass and map icons, the bed count and the effigy count only change what is drawn: crafting, supply drops, bosses, Pals, beds, effigies, research and rewards stay the game's.

## Install details

**Install it in your own game.** For the missed spheres, the ammo slot, the beds and stuck Pals on a **dedicated server**, install the same folder on the server too (`Pal/Binaries/Win64/ue4ss/Mods` of the server), then restart it: there Palished runs only these server features (spheres, ammo slot, beds, stuck Pals), and a player without Palished still gets the spheres back and an ordinary slot that holds ammo. In solo or as a co-op host, your own game is the server: nothing more to install. The loader must provide `ExecuteInGameThreadWithDelay` and `LoopInGameThreadWithDelay` (available in the tested Palworld fork **2281fa31**); otherwise Palished stops at load with a message in the log. The craft ring and the craft time also need `CancelDelayedAction` from the same fork; without it only those two are left out, with a line in the log.

Keep the included `enabled.txt`. If your loader uses an explicit mods list, enable `Palished` there without replacing the other entries.

**Turning a feature off:** in Settings, open **Mod Settings** (left column, under Controls), then the **Palished** tab, turn the feature off and apply; or open `config.lua` in the `Palished` folder and set that feature's line to `false`. Either way the change applies the next time Palworld starts, except the effigy display, which changes at once. A missing line keeps the feature on. Keep your `config.lua` when you update.

**Updating from 1.1.2 or earlier?** Delete the old mod folder and its line in the loader's mods list first, so that two copies never run together; see `INSTALL.txt`.

Remove only the `Palished` folder and its loader-list entry while the game is closed. No direct save or item edits are performed.

## Version and testing

Current release: **1.6.0-beta**: made for Palworld 1.1; a game bug fixed, a base Pal stuck under a floor, under the map or piled at the Palbox is put back on the ground (from Palatable); the ammo slot is now your last inventory slot, so removing Palished shifts nothing; the compass bosses work again on 1.1, without the skull badge the game removed; hold-to-repair retired, since 1.1 does it itself. Earlier: 1.5.1-beta brought the two equipment layouts and the bed fix; 1.5.0-beta took in the missed Pal Spheres and the dedicated ammo slot from Palatable, drew the interface in the game's own frame and added the Mod Settings menu; 1.4.0-beta brought the collection count, the settings tab, the supply drops on the world map and the randomizer's bosses on the compass.
Tested on Palworld **1.1** (game build 27199634, dedicated server v1.1.0.106683) with UE4SS Palworld **4.0.0** (Okaetsu/RE-UE4SS, 30afe5ff), running Windows executables through Wine/Proton. Use one loader only: the Workshop UE4SS and a manual install together crash the game. Automated checks cover menu/disabled-button guards, native repair routes, Ctrl priority, cooldown, localized button hints, the durability HUD, the unarmed icon, the equipment layout, the craft ring (also at a dedicated server's uneven pace), the craft time, the compass markers and boss icons, the bed count, the collection count, the ammo slot and its extra slot, the missed spheres, the bed fix, the stuck-Pal rescue, the Palatable link, the Mod Settings menu and its Palished tab, and the feature switches of `config.lua`.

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
lua tests/test_settings.lua ./
lua tests/test_collection_count.lua ./
lua tests/test_config_file.lua ./
lua tests/test_settings_tab.lua ./
python3 tools/package.py
```

The archive contains only the mod's Lua scripts, its settings file, its pictures (compass, notes, settings tab), enable marker, installation notes and license. Development tools and game assets are not bundled.
