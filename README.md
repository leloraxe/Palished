# Palished - Custom Minimap and QoL Fixes

![Palished: What Palworld should have had. The star slides into the mark over a Palished inventory, above eight of its features.](assets/showcase/banner/palished-banner.webp)

Drag and resize your minimap in a preview of your screen. Spot wild Pals, follow dungeon paths and find journal notes you’re missing. Under **Responsiveness**, choose how quickly you switch weapons, open your inventory and deploy your glider.

**Upgrading from 1.6?** [Growing Grounds](https://www.nexusmods.com/palworld/mods/6047) 0.2.9-beta or later now handles the bed fix, bed count and stuck-Pal rescue. If you need those features without Growing Grounds, keep Palished 1.6.0-beta.

Using Growing Grounds 0.2.7-beta or 0.2.10-beta? Load your world before opening Mod Settings to avoid a crash we saw on Proton. With 0.2.10-beta, the base panel stays together. We recommend Growing Grounds 0.2.12-beta for the title-screen fix and separate Base Info placement.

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

**Before removal**  To restore the original inventory size, [return the extra ammo slot](#missed-spheres-and-the-ammo-slot) while Palished is still installed.

**Stuck?** Tell us on [Nexus](https://www.nexusmods.com/palworld/mods/6048?tab=posts), [CurseForge](https://www.curseforge.com/palworld/lua-code-mods/palished) or [GitHub](https://github.com/leloraxe/Palished/issues): every report helps.

## Your minimap

![Palished minimap showing a base, a wild Pal and a dungeon floor](assets/showcase/card-minimap.png)

New installs start with a round minimap. In Settings › Mod Settings › Palished, choose Off, Round or Square and apply. Use + and - to zoom as you play. Reassign or disable **Zoom in key** and **Zoom out key** independently.

- **Follow your route.** Keep north at the top or let the map turn with you. See bases, fast travel points, towers and supply drops. Custom map markers start on Nearby. You can hide them or keep up to four distant pins on the rim. Unexplored land stays covered.
- **Zoom out in flight.** Choose a distance under Map range while flying. The map eases back to your ground zoom when you land. Use the zoom keys to adjust each view separately. **Hold to enlarge panel** makes the panel bigger without changing the distance you see.
- **Find journal notes.** Look for the blue page from the inventory counter. By default, Shown with checks marks the notes you’ve collected. Under Collectibles, choose Missing only to hide collected notes or Off to hide all notes.
- **Adjust collected icons.** Collectibles also lets you resize notes and effigies together. Set greying and transparency independently to Light, Medium, Strong or Off. The check stays visible even with both effects off.
- **Hunt for effigies.** Choose Off, Discovered (grey) or Full view. New minimaps start on Discovered. Pass within 150 m to remember an effigy across sessions for that character. Its grey silhouette becomes a checked species icon when you pick it up. Full view shows the species without a visit. Hide collected effigies separately. The previous Missing only setting carries over as Full view with collected effigies hidden.
- **Use the world map or compass.** Enable effigies and journal notes separately under World map and compass. Both start off and work with the minimap disabled. The compass defaults to five nearby collectibles within 150 m. The open world map shows up to 96 markers in view. Zoom in to separate clusters. Full view can reveal effigies in unexplored areas. The Effigy species filter applies to all three displays.
- **Track catches.** Under Tracking, Pals can show wild Pals and raiders, with a red ring for alphas. Choose **With capture progress**, then set **Capture style** to Numbers (default), Progress ring, or Ring and numbers. A blue segment fills with each catch toward the usual five. The ring turns green when complete. With a custom goal the ring shows approximate progress and the numbers stay exact. In a crowd, numbers give way to portraits. Adjust Place icons and Pal icons separately under Tracking.
- **Find a challenge.** Show nearby dungeons, sealed realms, field bosses, bounties, towers, World Tree bosses and the whale. Grey out beaten targets with a check or hide them. Dungeon entrances can reappear when their bosses return.
- **Go underground.** Set Underground to View from above. The map eases in to 30 m from centre to edge in caves and dungeons. Press + for 25 m or − to pull back as far as 100 m. The game remembers that distance for the session and restores your surface zoom when you leave.
- **Place the minimap.** Open **Minimap › Place on the screen**. Drag the map in the preview or click one of six light squares to move it without changing its size. The preview follows your screen proportions. Drag the size slider from 160 to 540 HUD units or choose a preset. Leave room for the party list at the bottom left and weapons at the bottom right.
- **Move quests and base info.** In the same preview, select **Quest and base panels** to place them together while the minimap is on. The list adjusts as workers come and go. Choose **Game's place** to reset it. For a top-right map, **Left and below** keeps the base panel under the map while it fits. If space runs out, Pal Work Mode and workers move left under the quest. The Pal and bed counts stay under the map when there’s room. Cards from other mods stay together unless they support separate placement of Base Info. The preview uses your current list in a world and a sample base at the title screen. Pal inspection stays at the bottom. Apply to save both placements.
- **Adjust the picture.** In Appearance, change opacity, colours, brightness and refresh rate. Try Vivid or greyscale. Enable the optional combat light to see a red glow travel around the frame during fights. You can change its colour.

## Missed spheres and the ammo slot

These features run where the world is hosted, either in your own game or on the dedicated server.

- **A missed Pal Sphere stays on the ground.** A thrown sphere that catches nothing is lost in the game. With Palished, where it stops bouncing one sphere of the same kind lies on the ground, to pick up again. One sphere for one sphere; a capture still uses its sphere up. A sphere thrown into the void is lost as before.
- **A dedicated ammo slot.** With `ammoExtraSlot` enabled, you keep all **42 starter slots** and every slot your pouches add. Ammo appears under the Sphere Module, even with no pouch. Allow about 30 seconds after loading your world. On older saves, slot 42 accepts regular items again even if you saved arrows there. When you add a pouch, Ammo moves to the end of the larger bag. Your stack stays in its original position. Right-click it in the grid to put it back in Ammo. Matching pickups top it up, and it stays there when you sort.

**Returning the extra slot.** Before removing Palished, leave room in your inventory and turn off `ammoExtraSlot` on the host. Restart and load the world once. If needed, the game sorts your inventory to free the last slot. A full inventory keeps it until a later load. Removing the mod without this step leaves an extra ordinary slot. Palished skips this step when Palatable is installed.

## Responsiveness

Open **Settings › Mod Settings › Palished › General**, choose **Responsiveness**, apply and restart Palworld.

- **Disabled** keeps the game's timing.
- **Snappier** is the default, including when you keep an older config. It plays supported transitions at twice their usual speed.
- **Instant** uses the shortest supported transitions. Some actions still need a few frames or a response from the server.

This covers glider deployment, weapon changes, mounting, effigy pickups, opening the inventory and some Settings transitions. It also shortens the follow-through after throwing a Pal Sphere and any remaining dismount or air dash animation on landing. Some moves finish before you touch the ground.

In Snappier and Instant, right-click a weapon in your bag to equip it, or right-click an equipped weapon to put it away. The game acts when you press the button. You can still drag items with the left button. In multiplayer, the server still confirms the move.

Both faster modes speed up the Pal selector in either direction and bring the sphere display back faster when you cycle spheres with the panel hidden. They can remember one early weapon switch for up to 120 ms. They leave stamina costs, cooldowns and server checks in place.

## Equipment, crafting and navigation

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
- Field bosses and bounties within 300 m appear on the compass. Tower bosses show up as you approach and stay on the world map with a blue check after you beat them. Pick Leader, Pal + leader or Off for tower portraits.
- Above the money in your inventory, the effigies of each kind and the notes you picked up, out of all the world holds, with the game's own effigy pictures. Mimog effigies, earned by catching Pals, are counted too: the ones you kept plus the ones spent at the Statue of Power. Three displays: **All** (a grid of every kind), **Compact** (Lifmunk and the notes, and one box that changes from kind to kind) or **Off**.
- A **Palished** tab in the **Mod Settings** menu (Settings, left column, under Controls): every feature in one place, in the game's own style, with pictures where words are not enough.
- The Palished tab reads in **Simplified Chinese** (简体中文) when the game does, with the game's own words where it has them (帕鲁球, 雕像, 据点...); every other language reads English. If a Chinese row reads oddly, a better wording is welcome in the comments.
- Palished's own texts follow the game's **Minimum font size**.
- Every feature can be turned off in the Mod Settings menu (Settings, left column), Palished tab, or in `config.lua`.

Repair shortcuts only act in the repair-bench menu; Disabled buttons remain disabled, the pending-repair overlay blocks repeat requests, and the game/server keeps its normal repair costs. The HUD reads durability; it does not change it. The craft ring, the craft time, the compass and map icons and the effigy count only change what is drawn: crafting, supply drops, bosses, effigies, research and rewards stay the game's.

## Install details

**Install it in your own game.** For the missed spheres and the ammo slot on a **dedicated server**, install the same folder on the server too (`Pal/Binaries/Win64/ue4ss/Mods` of the server), then restart it: there Palished runs only these two server features, and a player without Palished still gets the spheres back and an ordinary slot that holds ammo. In solo or as a co-op host, your own game is the server: nothing more to install. The loader must provide `ExecuteInGameThreadWithDelay` and `LoopInGameThreadWithDelay` (available in the tested Palworld fork **2281fa31**); otherwise Palished stops at load with a message in the log. The craft ring and the craft time also need `CancelDelayedAction` from the same fork; without it only those two are left out, with a line in the log.

Keep the included `enabled.txt`. If your loader uses an explicit mods list, enable `Palished` there without replacing the other entries.

**Updating from an earlier version**

Close the game and stop any server you are updating. Move your old `Palished` folder outside `Mods` as a backup. Install the new folder and copy your old `config.lua` and any `discovered-*.txt` files into it. These files keep your settings and discovery history. To roll back, close the game and replace the new folder with the backup. Do the same on any updated server while it is stopped. Keep only one copy in `Mods`.

**Changing settings**

The Palished tab supports English and Simplified Chinese (简体中文). Minimap and collection changes take effect when you apply. Restart for other settings. Keep your config.lua when updating. Missing lines use their defaults. The original 1.8.4 config keeps the minimap off and combat effects on. To use the new defaults, choose Round and turn off Combat light under Appearance.

**Updating from 1.1.2 or earlier?** Delete the old mod folder and its line in the loader's mods list first, so that two copies never run together; see `INSTALL.txt`.

To remove Palished, follow the [extra slot instructions](#missed-spheres-and-the-ammo-slot) first if you want to restore the original inventory size. Close the game and remove the `Palished` folder and its loader-list entry. Palworld saves inventory capacity itself.

## Version and testing

**1.8.6-preview.3** is a local test build. The discovery options, world map and compass collectibles, and configurable zoom keys described above are in this preview. The latest published version is 1.8.5-beta.

**1.8.5-beta** keeps all 42 starter slots, adds capture rings and an optional combat light, and fixes Square selection and the north marker. [Read the release notes](publishing/release-1.8.5-beta.txt).

We tested the minimap in solo play on Palworld **1.1.1** (build 27405241) with UE4SS Palworld **4.0.0** (Okaetsu/RE-UE4SS, 30afe5ff), running Windows executables through Wine/Proton. Use one loader only: the Workshop UE4SS and a manual install together crash the game. Automated checks cover menu/disabled-button guards, native repair routes, Ctrl priority, cooldown, localized button hints, the durability HUD, the unarmed icon, the equipment layout, the craft ring (also at a dedicated server's uneven pace), the craft time, the compass markers, boss and tower boss icons, the minimap, the collection count, the ammo slot, its extra slot and its way back, the missed spheres, the Palatable link, the Mod Settings menu and its Palished tab, and the feature switches of `config.lua`.

For 1.8.5-beta, we checked the combat light during a fight and sorted the inventory with one and two pouches in a solo save. A remote player upgrading a pouch, sorting and reconnecting still needs testing.

Earlier checks for 1.8.4-beta covered a solo world, an open-world cave and a dungeon. With Growing Grounds 0.2.12-beta, both load orders passed the transition from Mod Settings at the title screen into a solo world. In the earlier 1.8.2-beta test, one client also joined a private dedicated server twice. We checked that the panel stayed together when it fit, split when the map grew too large, and regrouped after resizing. Live raids and multiple players connected at once still need testing.

Not verified across other game/loader versions, native Windows OS installations, controller bindings, or other HUD mods. A meteorite far from you may keep the game's own icon on the world map, when the game has not loaded it yet. A randomizer world's bosses were checked in Completely Random (five bosses), not in Randomize by Region; a defeated moved boss's blue check is not seen yet. The effigy totals are the effigies and notes placed in the world in this game version; a game update that places more leaves them behind. UI names may change in future game updates. The durability HUD is for the equipped tool/weapon, not every inventory item.

## Share your experience

We’d love to hear how Palished feels in your game! Leave a comment, share your experience, or report a bug on [Nexus Mods](https://www.nexusmods.com/palworld/mods/6048?tab=posts), [CurseForge](https://www.curseforge.com/palworld/lua-code-mods/palished) or [GitHub](https://github.com/leloraxe/Palished/issues) so we can investigate and improve it. For bugs, include your game/UE4SS versions, what you expected, and steps to reproduce. Remove personal information before sharing logs.

## Credits and permissions

Made with OpenAI Codex and Claude under LeLorax's direction. The Lua code, tests and documentation are AI-generated. The author tested the mod in game. The screenshot is actual gameplay, not generated imagery. No AI service runs inside the mod.

Unofficial Palworld mod, not affiliated with Pocketpair. All rights reserved; download and use are allowed. Reuploads, published modifications and reuse require permission. See [LICENSE.txt](LICENSE.txt).

## Working on the minimap

Start in `Scripts/minimap.lua` for the HUD and refresh loop. For a specific change, go directly to the module that owns it.

| Change | Files in `Scripts/` |
| --- | --- |
| Defaults, menu choices and live updates | [settings_schema.lua](Scripts/settings_schema.lua) |
| Zoom shortcuts | [minimap_keys.lua](Scripts/minimap_keys.lua) |
| Size, projection and placement | [minimap_layout.lua](Scripts/minimap_layout.lua) for the math, [minimap_panels.lua](Scripts/minimap_panels.lua) for native quest and base widgets |
| Nearby Pals, raiders and capture labels | [minimap_pals.lua](Scripts/minimap_pals.lua) |
| Towers, standalone and field bosses | [minimap_bosses.lua](Scripts/minimap_bosses.lua) for tracking, [bosses.lua](Scripts/bosses.lua) for data shared with the compass |
| Other players and flight | [minimap_players.lua](Scripts/minimap_players.lua) |
| Landmarks, dungeons and custom pins | [minimap_places.lua](Scripts/minimap_places.lua) |
| Which collectibles qualify | [minimap_markers.lua](Scripts/minimap_markers.lua) for all three displays, [effigy_discovery.lua](Scripts/effigy_discovery.lua) for saved visits |
| World map and compass | [collection_view.lua](Scripts/collection_view.lua) for selection, [collection_hud.lua](Scripts/collection_hud.lua) for widgets, [compass_slot.lua](Scripts/compass_slot.lua) for native compass markers |

## Build

```sh
for suite in tests/test_*.lua
do
    lua "$suite" ./ || exit 1
done
python3 tools/package.py
```

The archive contains only the mod's Lua scripts, its settings file, its icons and settings media, enable marker, installation notes and license. Development tools and game assets are not bundled.
