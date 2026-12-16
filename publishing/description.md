# Palished

_Small details. Smoother everyday play._

Keep an eye on your tool's durability, repair with a keypress, and enjoy tidier
equipment slots that fit Palworld's existing interface.

## How to install

![How to install Palished: five steps and where each file goes](https://raw.githubusercontent.com/leloraxe/Palished/810cc641445086dae26ea7a15c0940fc9b3b5c68/assets/showcase/install-palished.png)

You need **Palworld 1.1 on Steam** and a free mod loader, **UE4SS for Palworld 4.0.0**. It is not in this download.

1. **Close Palworld.**
2. **Open your Palworld folder.** In Steam, right-click Palworld, then **Manage**, then **Browse local files**.
3. **Get UE4SS, once for all your mods.** Mods already work in your game? Skip this step. If not, download **UE4SS-Palworld.zip** from [UE4SS for Palworld 4.0.0](https://github.com/Okaetsu/RE-UE4SS/releases/tag/palworld-4.0.0), open `Pal` › `Binaries` › `Win64`, and unzip it there. You now see `dwmapi.dll` and a `ue4ss` folder.
4. **Drop the `Palished` folder into `Pal` › `Binaries` › `Win64` › `ue4ss` › `Mods`.**
5. **Start Palworld.** Load your own world: an Ammo box is in your inventory.

**Only ONE UE4SS.** Two loaders crash the game. We test with the UE4SS from step 3. If you use the Steam Workshop UE4SS instead, put the `Palished` folder in `Mods` › `NativeMods` › `UE4SS` › `Mods`. We have not tested that one yet.

**Ctrl+R also reloads every mod** if UE4SS hot reload is on: set `EnableHotReloadSystem = 0` in `ue4ss` › `UE4SS-settings.ini` (Palished uses Ctrl+R for Repair All).

**Server or co-op host?** Put the same Palished folder there too, for spheres, ammo slot, beds and stuck Pals.

**To remove it:** close Palworld and delete the `Palished` folder. Your inventory keeps its one extra slot as an ordinary slot: nothing is lost.

**Stuck?** Tell us on [Nexus](https://www.nexusmods.com/palworld/mods/6048?tab=posts), [CurseForge](https://www.curseforge.com/palworld/lua-code-mods/palished) or [GitHub](https://github.com/leloraxe/Palished/issues): every report helps.

## A cleaner inventory

Aligned slots, consistent section spacing, and a right column that ends level
with your accessories. Palworld's native styling, slot sizes and controls stay intact.

![Vanilla and Palished equipment layout comparison](https://raw.githubusercontent.com/leloraxe/Palished/3b9418d2fba883c1ad25039485ac7583b7534afd/assets/showcase/palished-slot-alignment.gif)

_Native UI renders: original layout → Palished. Both columns and the accessory/food slots are included._

## Durability at a glance

A compact bar and percentage show your equipped tool or weapon's condition.
Red below 20%, like the game's own gauge. Empty hands get Palworld's native fist icon
and localized **Unarmed** label.

![Equipped pickaxe with its durability display](https://raw.githubusercontent.com/leloraxe/Palished/3b9418d2fba883c1ad25039485ac7583b7534afd/assets/showcase/palished-durability.png)

## Quick repairs

At a repair bench, **R** repairs the selected item and **Ctrl+R** opens the normal
**Repair All** confirmation. The buttons show the shortcuts alongside their
localized labels. Repair costs stay unchanged.

## A ring that glides

The orange craft ring over a workbench moves in one even glide between the game's
progress updates, and finishes its turn before the next item starts. It follows the
game's own value, also when you play on a dedicated server.

## A compass that tells

A supply drop shows what really fell on your compass: a bandit crate or a meteorite.

## Updating

Updating from 1.1.2 or earlier? Delete the old mod folder and its mods-list line
first; see `INSTALL.txt`. Tested on Palworld 1.1 with UE4SS Palworld 4.0.0
through Proton/Wine (one loader only: two loaders crash the game); other versions and UI mods may need adjustments.

## Share your experience

We'd love to hear which little details make a difference for you! Leave a comment,
share your experience, or [report a bug](https://github.com/leloraxe/Palished/issues)
so we can investigate and improve Palished together.

[Source and compatibility notes](https://github.com/leloraxe/Palished)

_Made with OpenAI Codex and Claude under lelorax's direction. Screenshots are captured in game.
Free to use; all rights reserved. Reuploads, published modifications and reuse
require permission. Unofficial Palworld mod._
