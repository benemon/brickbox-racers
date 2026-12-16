# Brick Racer

A small racing game where the way a car is built affects how it drives.
Needs Godot 4.8. Run it with `godot --path .`

W/S accelerate and brake, A/D steer, Tab swaps car.

## Brick models

The game draws real brick shapes from the LDraw parts library, read while it
runs. Without the library it draws plain boxes. To install it (about 600 MB):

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
