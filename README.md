# Brickbox Racers

Build. Race. Break. Repeat.

A small racing game where the way a car is built affects how it drives.
Needs Godot 4.8. Run it with `godot --path .`

A new game asks you to make a driver: pick a name, hair or a hat, a face, a body and
legs, or start from a ready-made one. The same driver races every car. Then pick the
rules, which last for the whole game. Under Normal, a wrecked car is rebuilt. Under Mean,
it is out of the race.

Each game keeps its own driver, cars, best laps and wins. A win is finishing a race first.
Deleting a game moves it to the Bin.

Then comes the garage. The car sits on a lift with its front to the roller door. The camera can zoom out
through the door, but not through the walls. Click a part in the tray, then click where it should
clip on. Dragging works too. Click a part on the car to pick it up again. Race, Time trial and Test drive take
the car to the track picked in the Track list. Only Save adds a car to the saved cars; the car on the lift is kept
as it is when the garage is left, saved or not, and New and Load ask before losing changes. The strip along the top has the way back to the menu,
New, Save and Load, the car's name, Test drive, and Race, which opens the choice of race or time trial,
track, rivals and laps. Undo, Centre of mass and Help are at the foot of the parts panel. Controls are a small subset of Kerbal Space Program's vehicle assembly building:

| Control | Does |
|---|---|
| Drag empty space, or right-drag | Look around |
| Scroll or two-finger swipe | Move the view up and down |
| Pinch or Shift-scroll | Zoom |
| A/D | Turn the part in hand |
| Click the floor | Put the part in hand down |
| Shift-click a part | Copy it |
| Delete, or drop it on the tray | Bin the part in hand |
| Cmd-Z | Undo |
| H | Help |

Parts put down on the floor stay there, see-through, until another car is opened or the
game is quit. They are not part of the car: they add no weight, are not saved with it and
do not race.

Centre of mass marks where the car balances with a yellow ball. If it is behind the
back wheels, or high above them, the car tips back when it pulls away.

A car needs a seat to race. Drag the driver from the Driver tab to choose a seat,
or press Race and they take the first free one. Change appearance goes back to the
driver's look.

The Cars tab shows the saved cars and six ready-made ones. Double-click one to load it,
or click its name to change it; the buttons at the bottom do the same, and delete. A
ready-made car opens as a copy. They are LDraw files in `cars/`.

The people in the background are the ready-made drivers. They keep out of the way.

The garage is an LDraw model too, `scenery/garage.ldr`, so it can be changed in any
LDraw editor.

Ready-made drivers are LDraw models in `drivers/`; add a file there to add one.
What the driver can wear is listed in `data/driver_parts.json`.

On the track, W/S accelerate and brake, and A/D steer. On a controller, use the triggers
and the left stick. Esc, or the menu button, opens a menu in every scene. On the track it
stops the game: resume, rebuild the car, restart, or go back to the garage. The map in the top
right corner shows every car; yours is red. The look, scroll and zoom controls work
there too.

Rivals, on the main menu, is a race for two on one screen, each with their own half.
Each player picks a ready-made car with its driver, or a saved game: its driver then
takes any of its cars or the ready-made ones. The track, laps, rules and up to three
computer cars are picked for each race. The left player drives with W/A/S/D or the first
controller, the right with the arrow keys or the second. Nothing from it is kept in a
saved game.

A race is against one to three rivals, over the number of laps picked in the garage. The
big number is your place. The first three home stand on the podium. A time trial has
no rivals and no end. A test drive has no clock, and the car can go anywhere; it shows
the top speed and the best time from standing to 50 km/h. A lap counts if the car keeps
to the track all the way round. Each car's best lap on each circuit is kept under its
name. After 5 seconds off the track, or if it tips over, the car is put back with its
damage. The Rebuild button repairs it.

Cars and scenery are bricks held together by their studs, so a hard enough hit breaks
them. Speed, weight, where the hit lands and how many studs hold each part all count.
Hits below 16 km/h do no damage. A car that loses its driver, all its wheels or all its power is rebuilt on the track
after 3 seconds, or is out if the rules are Mean. Under Mean, damage lasts until the
race restarts, and a rival that cannot move for 10 seconds is out too. Smashed scenery stays smashed until the race restarts. The saved car
never changes. `STUD_HOLD` in `scripts/structure.gd` sets how strong a stud is.

Cars are LDraw `.ldr` files. On a Mac, each game is a folder in
`~/Library/Application Support/Godot/app_userdata/Brickbox Racers/games/`, with its cars in
`cars/` and the car on the lift in `lift.ldr`. Cars saved before there were games are copied into the first one.

## Rivals

Each rival is a driver from a file in `rivals/`. In a race each is given a car by lot from
the cars of the game being played and the ready-made ones, so two may get the same car,
or the player's. Where they start, their lanes and their skill are in `GRID` in
`scripts/racer.gd`.

A rival drives flat out on the straights and slows for a bend to what its car's tyres
hold and its height allows, so a car is as quick or as slow in a rival's hands as in the
player's. Skill is the share of that a driver uses. A rival more than 10 metres ahead of
the player eases off, and one behind pushes on, by up to a fifth at 60 metres; half that
under Mean rules. None goes faster than its car can.

They break like any other car, and go back to the track after 4 seconds stuck, wrecked
or off it. The cars in `rivals/` themselves lap the test track outside the garage.

## Circuits

Circuits are in `data/circuits.json`, with distances in metres. `corners` lists each
bend as x, z and radius; a radius of 0 is a point on a straight. The first corner is the
start line. `scenery` places models from `scenery/` at a distance round the lap (`at`)
and to the left (`side`; negative is right). `every` and `count` repeat one, and `turn`
rotates it in degrees. Minifigures set the scale of the buildings: each has a door they fit through.

The test track outside the garage is in the same file, but not in the Track list. It has
the garage at its origin, and `pit` lists the bends of its pit lane. A test drive starts
in the garage, and stopping in there again goes back to building.

## Brick models

The game reads brick shapes, studs and tubes from the LDraw parts library while it
runs. Without the library it draws plain boxes, and the garage cannot build. To install it (about 600 MB):

```bash
curl -LO https://library.ldraw.org/library/updates/complete.zip
unzip -q complete.zip 'ldraw/*'
touch ldraw/.gdignore
```

## Checks

```bash
godot --headless --path . --import
godot --headless --fixed-fps 60 --path . --script tests/check.gd
```

## Build

```bash
./package.sh v0.1.0
```

This builds what is committed into `build/` as `brickbox-racers_v0.1.0_darwin_arm64.tar.gz`, for
a Mac with Apple silicon, with its SHA-256 in `build/checksums.txt`. It needs Godot's export
templates for macOS (Editor, Manage Export Templates). The archive holds the game, this file and
the licences of Godot and the LDraw parts. The game carries only the LDraw files it uses, about
2,100 of them, so add a part to `data/parts.json` and the next build carries it.

The game is not signed by Apple, so macOS refuses to open a downloaded copy at first. Clear the
quarantine flag from the extracted folder in Terminal:

```sh
xattr -dr com.apple.quarantine brickbox-racers_v0.1.0_darwin_arm64
```

## Credits

Part models come from the [LDraw parts library](https://www.ldraw.org), by the
LDraw community, licensed under CC BY 4.0. See `ldraw/CAreadme.txt`.

The sounds in `sounds/` are cut from public domain (CC0) recordings on
[Freesound](https://freesound.org), by _lourii (491745), 18hiltc (203939), c_sander (721040, 721043),
cribbler (376500), flashtrauma (401803), foxfire (844254), laurawebdev (257246),
liezeldippenaar (707542, 707543), monotraum (376195), pappabert (417983) and sampson021
(262584).

The icons are from [Lucide](https://lucide.dev), under the ISC licence in `icons/LICENSE`,
except `icons/balance.svg`.

The music is "Limit 70" by Kevin MacLeod (incompetech.com), licensed under
[Creative Commons: By Attribution 4.0](https://creativecommons.org/licenses/by/4.0/). It
has been compressed to a smaller file.

Circuit shapes and the places of buildings and trees are adapted from
[OpenStreetMap](https://www.openstreetmap.org/copyright) data, © OpenStreetMap
contributors, available under the Open Database License. So `data/circuits.json` is
under that licence too.

LEGO is a trademark of the LEGO Group, which does not sponsor or endorse this
project.
