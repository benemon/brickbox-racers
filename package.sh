#!/bin/sh
# Builds the game for macOS on Apple silicon into build/, as an archive and its checksum.
# Usage: ./package.sh [version]    The version defaults to what git describes.
set -eu
cd "$(dirname "$0")"
version=${1:-$(git describe --tags --always --dirty)}
name=brickbox-racers_${version}_darwin_arm64
stage=build/stage
rm -rf "$stage" "build/$name" "build/$name.tar.gz"
mkdir -p "$stage" "build/$name/licences"

# The build is of what is committed, with the LDraw files it uses in place of the library.
git archive HEAD | tar -x -C "$stage"
godot --headless --path . --import
godot --headless --path . --script tools/ldraw_subset.gd -- "$PWD/$stage/ldraw"
godot --headless --path "$stage" --import
godot --headless --path "$stage" --export-release macOS "$PWD/build/$name/Brickbox Racers.app"

cp README.md "build/$name/"
cp ldraw/CAlicense.txt ldraw/CAlicense4.txt "build/$name/licences/"
godot --headless --path . --script tools/godot_licence.gd > "build/$name/licences/Godot.txt"
tar -czf "build/$name.tar.gz" -C build "$name"
(cd build && shasum -a 256 ./*.tar.gz > checksums.txt)
echo "build/$name.tar.gz"
