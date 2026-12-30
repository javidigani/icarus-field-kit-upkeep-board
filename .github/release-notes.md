A board that lists nearby animals, troughs, crops and drills that need attention.

## Install

The easiest way is the [Icarus Vanilla+ Mod Manager](https://github.com/javidigani/icarus-vanilla-plus-mod-manager/releases).

By hand: install the stable [UE4SS v4.0.0](https://github.com/UE4SS-RE/RE-UE4SS/releases) if you don't have it, close Icarus, and extract `@ZIP@` into `<Steam library>\steamapps\common\Icarus\Icarus\Binaries\Win64\ue4ss\Mods\`. If the folder is already there, copy over it instead of deleting it first.

Install it on your own PC. A dedicated server needs nothing installed. The [README](https://github.com/javidigani/icarus-vanilla-plus-upkeep-board#readme) has the full steps.

## Changes

- One key for all the mods: **F2** opens a round menu that shows and hides them. Choose **Upkeep Board** there. If this is your only mod with something to show, F2 still shows and hides the board directly. Update all your Vanilla+ mods together, so that none of them still listens to its old key.
- The key can be changed for all mods at once in `IcarusVanillaPlus_menu.txt`, in the `ue4ss\Mods` folder. A `KEY` line in this mod's own settings file no longer does anything.

## Status

Tested with tames, troughs and a ripe crop plot. Drills, pet bowls and powered troughs have not been confirmed in the game yet. The menu has not been tried in the game yet.
