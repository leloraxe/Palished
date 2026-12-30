# Palished - Custom Minimap and QoL Fixes

![Palished: What Palworld should have had.](https://raw.githubusercontent.com/leloraxe/Palished/8c8056e45e466670e502424ae2a37484d4fe1f29/assets/showcase/banner/palished-banner.webp)

**Drag the minimap where you want it. Spot wild Pals, follow dungeon paths and find journal notes you’re missing. Choose how quickly you switch weapons, open your inventory and deploy your glider.**

**Upgrading from 1.6?** Growing Grounds 0.2.9-beta or later now handles the bed fix, bed count and stuck-Pal rescue. If you need those features without Growing Grounds, keep Palished 1.6.0-beta.

Using Growing Grounds 0.2.7-beta or 0.2.10-beta? Load your world before opening Mod Settings to avoid a crash we saw on Proton. Growing Grounds 0.2.12-beta fixed that issue. We tested this release with Growing Grounds 0.3.11-beta.

## How to install

![How to install Palished: five steps and where each file goes](https://raw.githubusercontent.com/leloraxe/Palished/810cc641445086dae26ea7a15c0940fc9b3b5c68/assets/showcase/install-palished.png)

You need **Palworld 1.1 on Steam** and a free mod loader, **UE4SS for Palworld 4.0.0**. It is not in this download.

- **Close Palworld.**
- **Open your Palworld folder.** In Steam, right-click Palworld, then **Manage**, then **Browse local files**.
- **Get UE4SS, once for all your mods.** Mods already work in your game? Skip this step. If not, download **UE4SS-Palworld.zip** from [UE4SS for Palworld 4.0.0](https://github.com/Okaetsu/RE-UE4SS/releases/tag/palworld-4.0.0), open **Pal** › **Binaries** › **Win64**, and unzip it there. You now see **dwmapi.dll** and a **ue4ss** folder.
- **Drop the Palished folder into Pal › Binaries › Win64 › ue4ss › Mods.**
- **Start Palworld.** Load your own world: an Ammo box is in your inventory.

**Only ONE UE4SS.** Two loaders crash the game. We test with the UE4SS from step 3. If you use the Steam Workshop UE4SS instead, put the **Palished** folder in **Mods** › **NativeMods** › **UE4SS** › **Mods**. We have not tested that one yet.

**Ctrl+R also reloads every mod** if UE4SS hot reload is on: set **EnableHotReloadSystem = 0** in **ue4ss** › **UE4SS-settings.ini** (Palished uses Ctrl+R for Repair All).

**Server or co-op host?** Put the same Palished folder there too, for spheres and the ammo slot.

**To remove it:** close Palworld and delete the **Palished** folder. To return the extra slot first, follow the steps under “A slot just for ammo” below.

**Stuck?** Tell us on [Nexus](https://www.nexusmods.com/palworld/mods/6048?tab=posts), [CurseForge](https://www.curseforge.com/palworld/lua-code-mods/palished) or [GitHub](https://github.com/leloraxe/Palished/issues): every report helps.

## Set up your minimap

**Choose your shape.** New installs start with a round minimap. In Settings › Mod Settings › Palished, choose Off, Round or Square and apply. Your saved choice carries over when you update. Use + and - to zoom. Reassign or disable each zoom key in Mod Settings.

![Palished minimap at a base, near wild Pals and in a dungeon](https://raw.githubusercontent.com/leloraxe/Palished/6f930a948e203ad6504a64f78ccf9eb965dde9bc/assets/showcase/card-minimap.png)

- **Visual minimap editor.** Open Place on the screen. Drag the map in the preview, or click one of six light squares to snap it into place without changing its size. Choose a preset or drag the slider to resize it. The preview matches your screen’s proportions.
- **Make room for quests and workers.** Select Quest and base panels to move them together. With a top-right map, choose Left and below. The base panel stays under the map while it fits. When space runs out, the worker list can move left while Base Info stays below.
- **Follow your route.** Keep north at the top or let the map turn with you. Custom markers start on Nearby. Hide them or show directions to up to four distant pins at the edge. Unexplored land stays covered.
- **Find journal notes.** Look for the blue page from the inventory counter. Shown with checks is the default. Under Collectibles, choose Missing only to hide collected notes or Off to hide all notes. Adjust greying and transparency independently for collected notes and effigies. The check stays visible.
- **Hunt for effigies.** Choose Off, Discovered (grey) or Full view. New minimaps start on Discovered. Pass within 150 m to remember a grey silhouette across sessions. Pick it up to see a checked species icon. Full view shows species even in unexplored areas. The old Missing only setting becomes Full view with collected effigies hidden.
- **Use the world map or compass.** Under World map and compass, turn on effigies and journal notes separately for each display. Both start with these markers off and work even with the minimap off. The compass defaults to the five nearest within 150 m. The open map shows up to 96 in view. Zoom in to separate clusters. Effigy species filters apply to all three displays.
- **Zoom in flight.** Choose a separate distance for flying mounts. Land to return to your ground zoom. Hold to enlarge panel makes the panel bigger at the same range.
- **Track catches.** Under Tracking, set Pals to With capture progress. Choose Numbers, Progress ring or Ring and numbers under Capture style. The ring fills as you catch that species and turns green when you earn the full bonus. Alphas keep their red outline.
- **Find a challenge.** Show nearby dungeons, sealed realms and bosses. Grey out cleared targets with a check or hide them. Dungeon entrances can reappear when their bosses return.
- **Go underground.** Set Underground to View from above. The map eases in to 30 m in caves and dungeons. Use the zoom keys to adjust the distance from 25 to 100 m for this session. Your surface zoom returns when you leave.
- **Spot combat at a glance.** Under Appearance, enable Combat light for a red glow that travels around the frame during fights. The light starts off on new installs and replaces the old moving lines. You can also adjust the light colour, map opacity and refresh rate here.
- **Fine-tune the icons.** Resize places and Pal portraits separately under Tracking. Effigies and journal notes share a size under Collectibles.

The Palished tab supports English and Simplified Chinese (简体中文). Minimap and collection changes take effect when you apply. Restart for other settings. Keep your config.lua when updating.

## Responsiveness

Open **Settings › Mod Settings › Palished › General**, choose **Responsiveness**, apply and restart Palworld.

- **Snappier** is the default for new installs and upgrades from 1.8.1. It speeds up glider deployment, mounting, weapon changes, effigy pickups and opening your inventory.
- **Instant** uses the shortest supported transitions. Some actions still take a few frames.
- **Disabled** keeps the game’s timing.

Both faster modes speed up the Pal selector and bring the sphere display back sooner when you cycle spheres. Right-click a weapon to request the change as soon as you press the button. In multiplayer, the server still confirms weapon changes. Stamina costs and cooldowns stay the same.

## Bosses on your compass

Field bosses and bounties within 300 m appear on the compass. Tower bosses show up as you approach and stay on the world map with a blue check after you beat them. Pick Leader, Pal + leader or Off for tower portraits.

![Bosses on your compass](https://raw.githubusercontent.com/leloraxe/Palished/e7d2cf122827b2387baec894d963087dd2134c7b/assets/showcase/card-compass-bosses.png)

## Supply drops, told apart

Your compass and the world map show what really fell: a bandit crate or a meteorite.

![Supply drops, told apart](https://raw.githubusercontent.com/leloraxe/Palished/e7d2cf122827b2387baec894d963087dd2134c7b/assets/showcase/card-supply-drops.png)

## Everyday fixes

Pick up missed Pal Spheres, give ammo its own slot, track crafting time and repair gear with a keypress. Choose the features you want in the Palished tab.

## Missed spheres come back

A Pal Sphere that catches nothing is lost in the game. With Palished, one sphere of the same kind lies where your throw ended, ready to pick up. A capture still uses its sphere, and a sphere thrown into the void is lost as before.

![Missed spheres come back](https://raw.githubusercontent.com/leloraxe/Palished/eafeb7b3e68ad1d39462d612d7d5a9da081c3c60/assets/showcase/missed-sphere.webp)

## A slot just for ammo

Keep all 42 starter slots and get a separate Ammo slot under the Sphere Module. No pouch needed. Allow about 30 seconds after the world loads. Right-click ammo in the grid to equip it. Matching pickups join the stack, and sorting keeps it there. A pouch upgrade moves the Ammo slot to the end of the larger bag. Your stack stays in the grid until you equip it again.

To give the extra slot back, turn off “Ammo slot is one slot more” before removing Palished. Restart and load your world. On a server, set ammoExtraSlot = false there and restart. Leave room for the game to sort your items. A full inventory keeps the slot until a later load. This option is unavailable alongside Palatable.

![A slot just for ammo](https://raw.githubusercontent.com/leloraxe/Palished/195b06cf873466570789a5eaa331f205f00cb7a1/assets/showcase/card-ammo-slot.png)

## A tidier inventory

Aligned slots, even spacing, and a right column that ends level with your accessories. The game's own styling, slot sizes and controls stay. Two layouts in the Palished tab: **Normal**, the aligned columns, or **Compact**, both columns raised and the food slots folded two on top, three below (an idea from GGzPalz, thanks!).

![A tidier inventory](https://raw.githubusercontent.com/leloraxe/Palished/195b06cf873466570789a5eaa331f205f00cb7a1/assets/showcase/card-inventory.png)

## Durability at a glance

A bar and a percentage show your equipped tool or weapon's condition, red below 20%. Bare hands show the game's own fist icon and **Unarmed**.

![Durability at a glance](https://raw.githubusercontent.com/leloraxe/Palished/e7d2cf122827b2387baec894d963087dd2134c7b/assets/showcase/card-durability.png)

## Repair with a key

At a repair bench, **R** repairs the selected item and **Ctrl+R** opens the usual **Repair All** confirmation. Costs stay the same.

![Repair with a key](https://raw.githubusercontent.com/leloraxe/Palished/e7d2cf122827b2387baec894d963087dd2134c7b/assets/showcase/card-repairs.png)

## Your collection, counted

Above your money: the effigies of each kind and the notes you picked up, out of all the world holds, plus the Mimog effigies from catching Pals. Show **All**, **Compact** or **Off**.

![Your collection, counted](https://raw.githubusercontent.com/leloraxe/Palished/e7d2cf122827b2387baec894d963087dd2134c7b/assets/showcase/card-collection.png)

## Time left at a workbench

The craft panel counts down the time left on the whole queue, at the game's own pace. The orange ring turns smoothly between the game's updates, on a dedicated server too.

![Time left at a workbench](https://raw.githubusercontent.com/leloraxe/Palished/e7d2cf122827b2387baec894d963087dd2134c7b/assets/showcase/card-craft-time.png)

## Every setting in the game's menu

Go to Settings and select **Mod Settings** in the left column. Open the **Palished** tab. The minimap and collection display update right away. Restart Palworld for other settings. Prefer a file? Edit **config.lua** in the Palished folder.

![Every setting in the game's menu](https://raw.githubusercontent.com/leloraxe/Palished/e7d2cf122827b2387baec894d963087dd2134c7b/assets/showcase/card-settings.png)

## More about installing

**Playing on a dedicated server?** Missed spheres and the ammo slot work where the world is hosted. In solo or as a co-op host, that is your game. On a dedicated server, put the same Palished folder in the server's **Pal/Binaries/Win64/ue4ss/Mods** too and restart it.

**Updating?** Keep your **config.lua**. Copy any discovered-*.txt files too so your character remembers past visits. The original 1.8.4 config keeps the minimap off and combat effects on. Select Round and turn off Combat light for the new defaults. From 1.1.2 or earlier, delete the old mod folder and its mods-list line first (see **INSTALL.txt**).

Tested on Palworld 1.1.1 with UE4SS Palworld 4.0.0 under Proton in solo play and with one player on a dedicated server. Playing on Windows? A quick comment saying it works (or not) helps everyone. Palished does not edit save files directly.

## More from LeLorax
- [Growing Grounds · Bigger Bases with Every Upgrade](https://www.curseforge.com/palworld/lua-code-mods/growing-grounds): your base grows with every upgrade.
- [Beryl · LOD Optimization for Performance](https://www.curseforge.com/palworld/lua-code-mods/beryl-lod-optimisation): lighter trees, cliffs and mountains in the distance.
- [Reprisal · Boss Raids](https://www.curseforge.com/palworld/lua-code-mods/reprisal-boss-raids): raids on your base can bring a boss.

## Share your experience

We'd love to hear how Palished plays for you! Leave a comment, share your experience, or [report a bug](https://github.com/leloraxe/Palished/issues) so we can investigate and improve Palished together.

[Source and compatibility notes](https://github.com/leloraxe/Palished)

_Made with OpenAI Codex and Claude under LeLorax's direction. Screenshots are captured in game. Unofficial Palworld mod. Free to use; reuploads, published modifications and reuse require permission._
