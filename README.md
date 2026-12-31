# MapButtonBar

A World of Warcraft addon for the 1.12 client (Turtle / Octo) and WoW Forever. It takes the buttons other addons pile up around your minimap and puts them in one movable box you can minimize.

## Install
- **WowUp (WoW Forever):** choose Get Addons, Install from URL, and paste this repository's address. Updates show up in WowUp.
- **By hand:** download the zip from the [latest release](https://github.com/ruin9k-beep/MapButtonBar/releases/latest), unzip it into `Interface/AddOns/`, and restart the game. The same zip works in both clients.

## Features
- Finds addon buttons by itself, including ones that appear late or are not attached to the minimap. Map pins from quest and gathering addons are left alone.
- Also takes the game's own donation shop, battleground, group finder, radio and unread mail buttons. Tracking, zoom and the clock stay on the minimap.
- On WoW Forever it takes the game's unread mail icon. The queue eye stays where it is, because the game's own Edit Mode controls it. Buttons the game protects in combat are left alone.
- Minimizes to one small round button. Position and open or minimized state are saved.
- Make it a bar or a box: choose how many buttons go in a row.
- Buttons that an addon hides take up no space, and the mail icon only shows while you have unread mail.
- Put each button in the box, leave it on the minimap, or hide it completely. You choose the order in the box.

## Use
- Left-click the round bag button to open or minimize the box. Drag it, or the edge of the box, to move everything.
- Click the gear at the end of the box, or right-click the bag button, for the options: buttons per row, box size, spacing, background, position lock, button order, and where each button goes.
- Buttons can't be dragged while they are in the box.

## Commands
- `/mapbar options` opens the options, `/mapbar toggle` opens or minimizes the box, `/mapbar lock` locks its position.
- `/mapbar columns 6` sets the buttons per row, `/mapbar reset` puts the box back in the middle of the screen.
- `/mapbar list` shows what was collected, `/mapbar scan` looks again, `/mapbar release` puts every button back on the minimap until you scan or log in again.

## A button was missed?
Open an issue with the name of the addon.

## License

[PolyForm Noncommercial 1.0.0](LICENSE.md): free to use, change and share for noncommercial purposes. Selling it is not allowed.
