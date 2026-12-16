# Brick Racer

A small racing game where the way a car is built affects how it drives.
Needs Godot 4.8. Run it with `godot --path .`

It starts in the garage. Click a part in the tray, then click where it should
clip on. Dragging works too. Click a part on the car to pick it up again. Race! saves the car and takes
it to the track. Controls are a small subset of Kerbal Space Program's vehicle assembly building:

| Control | Does |
|---|---|
| Drag empty space, or right-drag | Look around |
| Scroll or two-finger swipe | Move the view up and down |
| Pinch or Shift-scroll | Zoom |
| A/D | Turn the part in hand |
| Delete, or drop it on the tray | Bin the part in hand |
| Cmd-Z | Undo |

On the track, W/S accelerate and brake, A/D steer, and Esc goes back to the garage.
The look, scroll and zoom controls work there too. A lap counts if the car keeps
to the track all the way round. Each car's best lap is kept under its name.
After 5 seconds off the track, the car is put back where it left.

Cars are LDraw `.ldr` files, saved on a Mac in
`~/Library/Application Support/Godot/app_userdata/Brick Racer/cars/`.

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

## Credits

Part models come from the [LDraw parts library](https://www.ldraw.org), by the
LDraw community, licensed under CC BY 4.0. See `ldraw/CAreadme.txt`.

LEGO is a trademark of the LEGO Group, which does not sponsor or endorse this
project.
