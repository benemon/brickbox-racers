# Brickbox Racers

Build. Race. Break. Repeat.

A small racing game. You build a car from bricks, then race it. How you build it changes how it
drives, and a hard enough crash breaks it.

![The title menu over the test track](screenshots/menu.jpg)

## Get the game

1. Download the archive for your computer from the
   [releases page](https://github.com/benemon/brickbox-racers/releases).
2. Unpack it.
3. On a Mac, clear the quarantine flag from the unpacked folder in Terminal. The game is not
   signed by Apple, so macOS refuses to open a downloaded copy without this.

   ```sh
   xattr -dr com.apple.quarantine brickbox-racers_<version>_darwin_arm64
   ```

4. Open the game.

| Computer | Archive | Open |
|---|---|---|
| Mac with Apple silicon | `brickbox-racers_<version>_darwin_arm64.tar.gz` | `Brickbox Racers.app` |
| Windows, x86-64 | `brickbox-racers_<version>_windows_amd64.zip` | `Brickbox Racers.exe` |
| Linux, x86-64 | `brickbox-racers_<version>_linux_amd64.tar.gz` | `brickbox-racers.x86_64` |

Windows may warn about an unknown publisher before it runs the game.

To check a download, compare its SHA-256 with the one in `checksums.txt` on the releases page.

| Computer | Command |
|---|---|
| Mac | `shasum -a 256 <archive>` |
| Windows | `certutil -hashfile <archive> SHA256` |
| Linux | `sha256sum <archive>` |

## Start playing

A new game asks you to make a driver. Pick a name, hair or a hat, a face, a body and legs, or
start from a ready-made driver. The same driver races every car.

![The driver maker, with the ready-made drivers](screenshots/driver.jpg)

Then pick the rules. They last for the whole game. A test drive always follows Normal.

| Rules | A wrecked car |
|---|---|
| Normal | Is rebuilt on the track after 3 seconds |
| Mean | Is out of the race, and damage lasts until the race restarts |

## Build a car

The car sits on a lift in the garage, with its front to the roller door. Click a part in the tray,
then click where it should clip on. Dragging works too. Click a part on the car to pick it up
again.

![A rally car on the lift in the garage, with the parts tray](screenshots/garage.jpg)

| Control | Does |
|---|---|
| Drag empty space, or right-drag | Look around |
| Scroll or two-finger swipe | Move the view up and down |
| Pinch or Shift-scroll | Zoom |
| A/D | Turn the part in hand |
| Click a colour | Recolour the part in hand |
| Click the floor | Put the part in hand down |
| Shift-click a part | Copy it |
| Delete, or drop it on the tray | Bin the part in hand |
| Ctrl-Z, or Cmd-Z on a Mac | Undo |
| H | Help |

Parts put down on the floor stay there, see-through, until you open or start another car, or leave the game. They are
not part of the car. They add no weight, are not saved with it and do not race.

The strip along the top has the way back to the menu, New, Save and Load, the car's name, Test
drive, and Race. Undo, Centre of mass and Help are at the foot of the parts panel.

### The driver

A car needs a seat to race. Drag the driver from the Driver tab to choose a seat, or press Race and
they take the first free one. Change appearance goes back to the driver's look.

### Centre of mass

Centre of mass marks where the car balances with a yellow ball. If it is behind the back wheels, or
high above them, the car tips back when it pulls away. A red arrow on the ball points the way the
weight leans from the middle of the wheels, which is the way the car is likely to tip. The longer
the arrow, the further off balance.

### Saving and loading

Only Save adds a car to your saved cars. The car on the lift is kept as it is when you leave the
garage, saved or not. New and Load ask before losing changes.

Load shows your saved cars and six stock ones. Double-click a car to load it. Click the name
of a selected saved car to rename it. The buttons at the bottom load, rename and delete. A stock
car opens as a copy and cannot be renamed or deleted.

## Drive

| Control | Does |
|---|---|
| W/S, or the triggers | Accelerate and brake |
| A/D, or the left stick | Steer |
| C | Put the camera back behind the car (one player only) |
| Esc, or the menu button | Stop the game and open the menu |

The look, scroll and zoom controls from the garage work on the track too. The menu offers resume,
restart, and the way back to the garage or the Rivals menu. Under Normal rules, and in any test
drive, it also offers Rebuild, which repairs the car. The map in the top right corner shows every
car. Yours is red. In Rivals, the right-hand player's is magenta.

![A race, with the map, lap, speed and place](screenshots/race.jpg)

Cars and scenery are bricks held together by their studs, so a hard enough hit breaks them. Speed,
weight, where the hit lands and how many studs hold each part all count. Hits below 10 mph do no
damage. Smashed scenery stays smashed until the race restarts. The saved car never changes.

After 5 seconds off the track, or if it tips over, the car is put back with its damage. A car that
loses its driver, all its wheels or all its power is wrecked.

## Game modes

Test drive and Race are on the garage's top strip. Race opens the choice of mode, track, rivals
and laps.

| Mode | What it is |
|---|---|
| Test drive | The track outside the garage, with no clock. The car can go anywhere. It shows the top speed and the best time from standing to 30 mph. Stopping in the garage again goes back to building. |
| Race | One to three rivals, over the laps you picked. The big number is your place. The first three home stand on the podium. |
| Time trial | No rivals and no last lap. Under Mean rules it ends if the car is wrecked. |
| Brick Derby | Eight cars in a walled bowl. Nothing is repaired. A car that tips over is stood up again where it is. A car that cannot drive, or that stays within 5 metres for 10 seconds, is out. The last one driving wins. |

A lap counts if the car drives on the tarmac in each of the track's 16 stretches, in order. Each car's best lap on each circuit
is kept under its name.

![A Brick Derby in the bowl](screenshots/derby.jpg)

### Rivals

Rivals, on the main menu, is for two players on one screen, each with their own half. Each player
picks a ready-made car with its driver, or a saved game. A saved game's driver takes any of its
cars or the ready-made ones. Pick a race or a derby, and the rules. For a race, also pick the track, laps
and up to three computer cars. A derby always has eight cars.

![Rivals, with a half of the screen each](screenshots/rivals.jpg)

| Player | Keys | Controller |
|---|---|---|
| Left | W/A/S/D | First |
| Right | Arrow keys | Second |

Nothing from Rivals is kept in a saved game.

## Saved games

Each game keeps its own driver, rules, cars, best laps and wins. A win is finishing a race first, or being the last car driving in a derby.
Deleting a game moves it to the Bin.

## Credits

Part models come from the [LDraw parts library](https://www.ldraw.org), by the LDraw community.

The sounds are cut from recordings on [Freesound](https://freesound.org), by _lourii (491745), 18hiltc (203939), c_sander
(721040, 721043), craigsmith (438421), cribbler (376500), flashtrauma (401803), foxfire (844254),
laurawebdev (257246), liezeldippenaar (707542, 707543), monotraum (376195), pappabert (417983)
and sampson021 (262584).

The icons are from [Lucide](https://lucide.dev), except the balance icon.

The music is "Limit 70" and, on the podium, "Mighty Like Us", both by Kevin MacLeod
(incompetech.com). "Limit 70" has been compressed to a smaller file.

Circuit shapes and the places of buildings and trees are adapted from
[OpenStreetMap](https://www.openstreetmap.org/copyright) data, © OpenStreetMap contributors.

The game is made with [Godot](https://godotengine.org).

[LICENSES.md](LICENSES.md) lists the licence of each part of the game.

LEGO is a trademark of the LEGO Group, which does not sponsor or endorse this project.

## Development

Running from source, adding cars, drivers and circuits, the checks and packaging are in
[DEVELOPMENT.md](DEVELOPMENT.md).
