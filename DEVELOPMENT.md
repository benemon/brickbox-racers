# Developing Brickbox Racers

## Run from source

Needs Godot 4.8.

```bash
godot --path .
```

The game reads brick shapes, studs and tubes from the LDraw parts library while it runs. Without
the library it draws plain boxes, and the garage cannot build. To install it (about 600 MB):

```bash
curl -LO https://library.ldraw.org/library/updates/complete.zip
unzip -q complete.zip 'ldraw/*'
touch ldraw/.gdignore
```

## Cars, drivers and scenery

Cars are LDraw `.ldr` files. The stock cars are in `cars/`. Every per-part number is in
`data/parts.json`.

Ready-made drivers are LDraw models in `drivers/`. Add a file there to add one. What the driver
can wear is listed in `data/driver_parts.json`. The people in the garage's background are the
ready-made drivers.

The garage is an LDraw model too, `scenery/garage.ldr`, so it can be changed in any LDraw editor.

`STUD_HOLD` in `scripts/structure.gd` sets how strong a stud is.

## Engine and tyre noises

These are not in the repository, and without them the cars are silent. They are takes in
`sounds/` named `<sound>_a_<n>.wav` for the player's car and `<sound>_b_<n>.wav` for the rivals',
where the sound is `idle`, `flat`, `rev`, `slow`, `gear`, `jet` or `screech`.

## Rivals

Each rival is a driver from a file in `rivals/`. In a race each is given a car by lot from the
cars of the game being played and the stock ones, so two may get the same car, or the player's.
Where they start, their lanes and their skill are in `GRID` in `scripts/racer.gd`.

A rival drives flat out on the straights and slows for a bend to what its car's tyres hold and its
height allows, so a car is as quick or as slow in a rival's hands as in the player's. Skill is the
share of that a driver uses. A rival more than 10 metres ahead of the player eases off, and one
behind pushes on, by up to a fifth at 60 metres; half that under Mean rules. None goes faster than
its car can.

They break like any other car, and go back to the track after 4 seconds stuck, wrecked or off it.
Under Mean, a rival that cannot move for 10 seconds is out. In a derby they go for whoever is
nearest. The cars in `rivals/` themselves lap the test track outside the garage.

## Circuits

Circuits are in `data/circuits.json`, with distances in metres. `corners` lists each bend as x, z
and radius; a radius of 0 is a point on a straight. The first corner is the start line. `scenery`
places models from `scenery/` at a distance round the lap (`at`) and to the left (`side`; negative
is right). `every` and `count` repeat one, and `turn` rotates it in degrees. Minifigures set the
scale of the buildings: each has a door they fit through.

The test track outside the garage is in the same file, but not in the Track list. It has the
garage at its origin, and `pit` lists the bends of its pit lane.

Circuit shapes are adapted from OpenStreetMap data, so `data/circuits.json` is under the Open
Database License.

## Saved games

Each game is a folder in `games/` under Godot's user data folder for the project, with its cars in
`cars/` and the car on the lift in `lift.ldr`. On a Mac that is
`~/Library/Application Support/Godot/app_userdata/Brickbox Racers/games/`. Cars saved before there
were games are copied into the first one.

## Checks

```bash
godot --headless --path . --import
godot --headless --fixed-fps 60 --path . --script tests/check.gd
```

## Package a release

```bash
./package.sh v0.1.0
```

This builds what is committed into `build/` as three archives, with their SHA-256 sums in
`build/checksums.txt`: `brickbox-racers_v0.1.0_darwin_arm64.tar.gz` for a Mac with Apple silicon,
`..._windows_amd64.zip` for Windows and `..._linux_amd64.tar.gz` for Linux, both on x86-64. It
needs Godot's export templates (Editor, Manage Export Templates). Each archive holds the game,
`README.md` with its pictures, and the licences of Godot and the LDraw parts. The game carries only the LDraw files
it uses, about 2,100 of them, so add a part to `data/parts.json` and the next build carries it.

Pushing a `v*` tag runs the same script on GitHub and uploads the archives to a draft release.
Publishing the draft is done by hand.
