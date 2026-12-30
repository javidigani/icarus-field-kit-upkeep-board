A board that lists nearby animals, generators and drills that need attention.

## Install

The easiest way is the [Icarus Vanilla+ Mod Manager](https://github.com/javidigani/icarus-vanilla-plus-mod-manager/releases).

By hand: install the stable [UE4SS v4.0.0](https://github.com/UE4SS-RE/RE-UE4SS/releases) if you don't have it, close Icarus, and extract `@ZIP@` into `<Steam library>\steamapps\common\Icarus\Icarus\Binaries\Win64\ue4ss\Mods\`. If the folder is already there, copy over it instead of deleting it first.

Install it on your own PC. A dedicated server needs nothing installed. The [README](https://github.com/javidigani/icarus-vanilla-plus-upkeep-board#readme) has the full steps.

## Changes

- The board now shows only **tames, generators and drills**. Troughs, pet bowls and crop plots are gone from it.
- New: **generators** that burn fuel, and water wheels, when they have stopped, with the reason when the game shares it.
- New: a **settings window** in the game, with a checkbox for each of the three and the range. Changes show at once and are remembered.
- New: the **range** can be 100 m, 500 m or the full map. In somebody else's game or on a dedicated server, the game sends your PC machines only up to about 500 m away, so farther ones only show for the host. Tames show from anywhere.
- New: each row shows the **map cell**, such as "O10".
- In the F2 menu, **Nearby upkeep** slides out two options: show or hide, and settings.
- The board no longer looks up things the game has removed, which could freeze the game for a moment.

## Status

Tested in the game before this version: tames, and showing and hiding the board. Generators, drills, the settings window, the longer ranges, the map cells and the new way of reading have not been confirmed in the game yet.
