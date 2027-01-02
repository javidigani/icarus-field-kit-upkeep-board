# Icarus Upkeep Board

A base upkeep mod for the Steam game **Icarus** that lists nearby hungry animals, stopped machines, worn things and low fuel, built as a client-side [UE4SS](https://github.com/UE4SS-RE/RE-UE4SS) Lua mod. Press F2 to see what needs attention.

**For players who love Icarus but can't play it every day.** These mods don't play the game for you. They get you back into it faster. This one helps you **pick up where you left off**: it shows what needs you, and the work stays yours.

- **Tames:** low on food, water or health.
- **Generators** that burn fuel: stopped, with the reason when the game shares it, such as no fuel.
- **Wind turbines, windmills, water wheels and solar panels:** no sun, sheltered from the wind, clogged or switched off.
- **Drills, extractors and ice borers:** stopped, with the reason when the game shares it.
- **Water pumps, reservoirs and tanks:** stopped, or low on water.
- **Other machines that need electricity or water:** no cable or pipe, no power or water, or switched off. Low battery racks are here too.
- **Fuel:** the level and the estimated time until empty, for everything that is burning fuel, from generators to campfires.
- **Durability:** everything placed that is below a limit you choose. It starts at 100%, so everything that has lost any shows. Walls, floors and other building pieces share one line for each map cell, so they don't fill the list.
- Each of these has its own checkbox in the game.
- Hides itself while a menu is open.
- **Range:** 100 m around you, 500 m, or the whole map. It starts at 100 m.
- **Map cell:** each row says where to go, as the square of the game's map grid, such as "O10".

If you joined somebody else's game or a dedicated server, the game sends your PC placed things only up to about 500 m away. Your range can be the whole map, but far-away machines then only show for the player who hosts. Tames show from anywhere. How much electricity and water flows is also only known to the host, so others see a missing cable or pipe, but not a network that is too weak.

The time until empty is an estimate. It is worked out from the fuel that is left and the game's own burn rates. Once the board has been open for a minute, it uses the rate it sees instead, so upgrades such as Efficiency count too. Fuel that reaches a machine through a pipe isn't counted.

It only reads game state. It does not change any game file or save data. It works on its own and needs no other mod except UE4SS.

Part of the **Icarus Field Kit**: the [Icarus Field Kit app](https://github.com/javidigani/icarus-field-kit) installs these mods, keeps them up to date and turns each one on or off.

## Install with the Icarus Field Kit app (easiest)

The Icarus Field Kit app is the easiest way to install the Field Kit mods and turn them on or off. It is a small program for Windows, and it can install UE4SS for you too.

1. Download [IcarusFieldKit-Setup.exe](https://github.com/javidigani/icarus-field-kit/releases/latest/download/IcarusFieldKit-Setup.exe) and run it. Windows may warn about an unknown publisher, because the app isn't signed. To run it anyway, choose **More info**, then **Run anyway**.
2. Open **Icarus Field Kit** from the Start menu.
3. Confirm the Icarus folder it finds, or choose the folder yourself.
4. Close Icarus. If the app offers to install UE4SS, do that first. Then turn on **Upkeep Board** with its switch. The first time, that also installs it.

If you'd rather not install the app, its [releases page](https://github.com/javidigani/icarus-field-kit/releases/latest) also has a zip with the same program. Extract it into a folder of its own and open `Icarus Field Kit.exe`.

If you only want this one mod, you can install it without the app, with an AI agent or by hand:

## Install with an AI agent

If you use an AI coding agent that can work with files on your PC (for example Claude Code), paste this prompt into it:

```text
Install the Icarus upkeep board mod from https://github.com/javidigani/icarus-field-kit-upkeep-board
on this Windows PC, following the "Manual install" steps in its README.

1. Find my Icarus install through Steam (check every Steam library folder listed in
   steamapps\libraryfolders.vdf). The target folder is
   <library>\steamapps\common\Icarus\Icarus\Binaries\Win64.
2. If UE4SS is not already there (no dwmapi.dll and ue4ss folder in Win64), download the
   stable UE4SS v4.0.0 zip (UE4SS_v4.0.0.zip, not the zDEV one) from
   https://github.com/UE4SS-RE/RE-UE4SS/releases and extract dwmapi.dll and the ue4ss
   folder into Win64.
3. Copy the IcarusFieldKit_UpkeepBoard folder from the repository into Win64\ue4ss\Mods\, keeping
   its enabled.txt file. If the mod is already installed, copy over it and don't delete
   anything: a Scripts\config.lua inside it holds my settings. Keep
   IcarusFieldKit_UpkeepBoard_settings.txt in Mods too.
   If there is a folder called IcarusVanillaPlus_UpkeepBoard
   or IcarusUpkeepBoard, the mod's earlier names, rename it to
   IcarusFieldKit_UpkeepBoard before copying, and remove its line from Mods\mods.txt if it has one.
4. Apart from that, only add new files. Don't change, move or delete any existing game
   file, and don't touch my save data.
5. Before each step, tell me what you will download or copy and where, and wait for my OK.
   At the end, list every file you added so I can remove them later.
```

Then start Icarus and load into a prospect. Check the agent's steps before you approve them, as you would with any download.

## Manual install

You only copy UE4SS and this mod folder into the game's `Win64` folder by hand.

1. Download the **stable UE4SS v4.0.0** release (the `UE4SS_v4.0.0` zip, not the `zDEV` one) from
   https://github.com/UE4SS-RE/RE-UE4SS/releases
2. Extract `dwmapi.dll` and the `ue4ss` folder into
   `<Steam library>\steamapps\common\Icarus\Icarus\Binaries\Win64`.
   These are new files; no existing game file is changed. Skip steps 1 and 2 if you already have UE4SS.
3. Copy the `IcarusFieldKit_UpkeepBoard` folder from this repository into
   `...\Win64\ue4ss\Mods\`, so you end up with `...\Win64\ue4ss\Mods\IcarusFieldKit_UpkeepBoard\Scripts\main.lua`.
   The `enabled.txt` file inside it turns the mod on.
4. Start Icarus, load into a prospect and press F2. In the menu, choose **Nearby upkeep**. The board appears on the right side of the screen.

### Updating

The app updates the mod for you. If you installed it without the app:

Close Icarus and replace the mod's folder with the new one. Your settings are kept beside it, in `ue4ss\Mods\IcarusFieldKit_UpkeepBoard_settings.txt`.

Earlier versions kept them in `Scripts\config.lua`. If the old folder still has that file, copy the new folder over the old one instead of deleting it first. The mod takes your settings over the next time the game starts.

The folder was called `IcarusVanillaPlus_UpkeepBoard` before, and `IcarusUpkeepBoard` before that. If you have one of those, close Icarus, rename it to `IcarusFieldKit_UpkeepBoard`, and copy the new folder over it. If `ue4ss\Mods\mods.txt` has a line for the earlier name, delete that line. The mod renames its files in `ue4ss\Mods` that start with the earlier name. If both folders are there and turned on, only the old one runs.

## Controls

| Key | Action |
| --- | --- |
| F2 | Open or close the menu |
| Esc, F2 | Close the settings window |
| 1 to 9 | Turn a row on or off in the settings window |
| 0 | Next range in the settings window |
| Mouse | Drag the durability limit in the settings window |

F2 opens one round menu for all Field Kit mods. Point at **Nearby upkeep** and two smaller slices slide out: **Show** or **Hide** for the board, and **Settings**. A click on **Nearby upkeep** itself also shows or hides the board. If this is your only Field Kit mod in the menu, the two options are the big slices. F2 or Esc closes the menu without a choice.

The key is the same for all Field Kit mods. To use another one, change `KEY` in `ue4ss\Mods\IcarusFieldKit_menu.txt` and restart the game. The file appears after the first start. Pick a key the game doesn't use: F3, for example, is its Take Screenshot key.

To look after a small base without starting the game, download [docs/simulation.html](docs/simulation.html) and open it in a browser.

The board stays on until you hide it, also after loading into another prospect. The most urgent things come first, then the nearest. Several things of the same kind with the same problem in the same map cell share one line, with the distance to the nearest, such as "Refrigerator x3". For fuel and durability, the line shows the one that is lowest.

### Settings

In the game, **Settings** in the menu opens a window with a checkbox for each group, a slider for the durability limit, and the range. A change shows on the board at once and is remembered.

For the other settings, edit `ue4ss\Mods\IcarusFieldKit_UpkeepBoard_settings.txt` and restart the game. The file appears after the first start. Delete it to go back to the defaults.

| Setting | What it does |
| --- | --- |
| `ENABLED` | Turns the whole mod on or off |
| `RADIUS_M` | How far from you things are checked, in metres. The settings window offers 100, 500 and the whole map, which is 0 here |
| `TAMES`, `GENERATORS`, `NATURE`, `DRILLS`, `WATER`, `MACHINES`, `FUEL`, `DAMAGE`, `BUILDINGS` | Turns each group on or off, the same as in the game |
| `DURABILITY` | The durability limit in percent, from 5 to 100. Placed things and building pieces only show below it |
| `LOW`, `CRITICAL` | The percentages at which food, water, fuel and durability show in amber or red. Fuel for less than 15 minutes is also amber, and for less than 5 minutes red |
| `MAX_ROWS` | The longest list shown |
| `DEBUG` | Logs the first object of each type, for troubleshooting |

Lines for `TROUGHS`, `CROPS` and `EMPTY_PLOTS` from earlier versions no longer do anything.

## Uninstall

Delete the `IcarusFieldKit_UpkeepBoard` folder, and `IcarusFieldKit_UpkeepBoard_settings.txt` beside it. If you remove all Field Kit mods, delete `IcarusFieldKit_menu.txt` and, if it is there, `IcarusVanillaPlus_menu.txt` too. To remove UE4SS entirely, delete `dwmapi.dll` and the `ue4ss` folder from `Win64`.

## Troubleshooting

Look in `...\Win64\ue4ss\UE4SS.log` for lines starting with `[IcarusFieldKit_UpkeepBoard]`.

- **"loaded, press F2 to show or hide the board"** means the mod started.
- **"first BP_..."** shows the raw values read from the first object of each type.
- **"slowest step so far"** says how long the board took in one go. A big base is read in several steps.
- **"burns ... units a second, expected ..."** compares the real fuel use with the one in the game's tables.
- **"can't use KEY = ..."** means the key in `IcarusFieldKit_menu.txt` isn't one UE4SS knows. The menu then opens with F2.
- **"can't use ..."** names a setting with a value that doesn't fit. The board uses the default for it.
- **"could not be read"** on the board itself means the game has not sent that value to your PC, so the mod can't tell whether the thing needs attention.

## Files

| Path | What it does |
| --- | --- |
| `Scripts/main.lua` | Entry point: default settings, menu entry and refresh timer |
| `Scripts/renamed.lua` | Keeps the mod from running twice while a copy under an earlier name is still turned on |
| `Scripts/bar.lua` | Tells the optional Icarus Field Kit icon bar that this mod is running |
| `Scripts/menu.lua`, `Scripts/wheel.lua` | The menu, the same in every Field Kit mod that has something to show |
| `Scripts/fonts.lua` | Finds the game's own fonts |
| `menu/` | The pictures of the menu |
| `IcarusFieldKit_menu.txt` | In `ue4ss\Mods`: the key that opens the menu |
| `Scripts/options.lua` | Reads your settings, and writes the file at the first start |
| `IcarusFieldKit_UpkeepBoard_settings.txt` | In `ue4ss\Mods`: your settings |
| `Scripts/scan.lua` | Reads tames, machines and placed things |
| `Scripts/data.lua` | Names, fuel values and connections from the game's own tables |
| `Scripts/rules.lua` | Decides what needs attention and sorts the list |
| `Scripts/panel.lua` | Builds and draws the board |
| `Scripts/window.lua` | The settings window |
| `enabled.txt` | Tells UE4SS to load the mod |
| `tests/menu_test.lua` | Checks the menu against a small stand-in for the game: `pip install lupa`, then `python tests/run_menu.py` |
| `tests/board_test.lua` | The same for the board and its settings window: `python tests/run_board.py` |
| `docs/` | Interactive simulation of the board, see [docs/README.md](docs/README.md) |
| `.github/` | Publishes a release with the mod's zip, started by hand from the Actions tab |

Tested with Icarus 3.1.1 and UE4SS v4.0.0, by a player who hosts. A dedicated server has not been confirmed yet.

## How does this mod control performance impact and lag?

Icarus can lag on its own, so this mod is built to stay out of the way:

- **Client-side only.** It runs on your PC and sends nothing to the server or other players. It can't add server lag or network traffic, and a dedicated server needs nothing installed.
- **Almost nothing runs while the board is hidden.** It reads nothing from the world until you show it.
- **It asks the game for its own list.** Scanning every object in the game, or looking for one that no longer exists, is what usually causes hitches in UE4SS mods. This mod asks the game for the tames and placed things that exist right now, and keeps no list of its own. One full scan is left: the first time you open the board in a world, to pick up the game's fonts, so that first press may hitch briefly.
- **An open board is read once a second,** or every five seconds for the whole map. Never per frame. A big base is read in small steps, so that no single frame takes long, and building pieces only every minute. Hiding the board stops the reading.
- **The menu costs almost nothing while it is closed.** Each frame it only looks whether you pressed the key or chose something. Its pictures are loaded when you first open it in a world.
- **Read-only.** It never changes game state or save data.
- **Parts can be turned off.** Each group has its own checkbox in the settings window, and a smaller range means fewer things are read in detail.

## License

Apache License 2.0, see [LICENSE](LICENSE).
