A board that lists nearby animals, machines and placed things that need attention.

## Install

The easiest way is the [Icarus Vanilla+ Mod Manager](https://github.com/javidigani/icarus-vanilla-plus-mod-manager/releases).

By hand: install the stable [UE4SS v4.0.0](https://github.com/UE4SS-RE/RE-UE4SS/releases) if you don't have it, close Icarus, and extract `@ZIP@` into `<Steam library>\steamapps\common\Icarus\Icarus\Binaries\Win64\ue4ss\Mods\`. If the folder is already there, copy over it instead of deleting it first.

Install it on your own PC. A dedicated server needs nothing installed. The [README](https://github.com/javidigani/icarus-vanilla-plus-upkeep-board#readme) has the full steps.

## Changes

- You choose **what the board shows**, with a checkbox for each group in a new **settings window**: tames, generators, wind, water and solar power, drills, pumps and tanks, other machines that need electricity or water, fuel, and durability. Troughs, pet bowls and crop plots are gone from it.
- New: **fuel level** and an **estimated time until empty** for everything that burns fuel.
- New: placed things **below 100% durability**. Building pieces share one line for each map cell.
- New: the **range** can be 100 m, 500 m or the full map. In somebody else's game or on a dedicated server, the game sends your PC placed things only up to about 500 m away, so farther ones only show for the host. Tames show from anywhere.
- New: each row shows the **map cell**, such as "O10".
- In the F2 menu, **Nearby upkeep** slides out two options: show or hide, and settings.
- The board no longer looks up things the game has removed, which could freeze the game for a moment.

## Status

Tested in the game: the board, the settings window, tames, and generators and drills that run or are switched off. Wind and solar power, pumps, other machines, fuel times, durability and dedicated servers have not been confirmed in the game yet.
