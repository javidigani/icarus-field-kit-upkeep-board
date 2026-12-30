A board that lists nearby animals, machines and placed things that need attention.

## Install

The easiest way is the [Icarus Vanilla+ Mod Manager](https://github.com/javidigani/icarus-vanilla-plus-mod-manager/releases).

By hand: install the stable [UE4SS v4.0.0](https://github.com/UE4SS-RE/RE-UE4SS/releases) if you don't have it, close Icarus, and extract `@ZIP@` into `<Steam library>\steamapps\common\Icarus\Icarus\Binaries\Win64\ue4ss\Mods\`. If the folder is already there, copy over it instead of deleting it first.

Install it on your own PC. A dedicated server needs nothing installed. The [README](https://github.com/javidigani/icarus-vanilla-plus-upkeep-board#readme) has the full steps.

## Changes

- In a very big base, the board could stop updating for minutes while it read the building pieces. It now gets through them quickly, once a minute.
- The **time until empty** now follows how fast a thing really burns, once the board has been open for a minute. Before, things with an Efficiency upgrade showed too little time.

## Status

Version 1.2.0 was tried in the game by a player who hosts. These two fixes have not run in the game yet, and dedicated servers are not confirmed.
