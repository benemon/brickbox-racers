#!/bin/sh
# Builds the game into build/ for macOS on Apple silicon, Windows and Linux on x86-64, as an
# archive each and their checksums.
# Usage: ./package.sh [version]    The version defaults to what git describes.
set -eu
cd "$(dirname "$0")"
version=${1:-$(git describe --tags --always --dirty)}
case $version in (*[!A-Za-z0-9._-]*) echo "refusing version: $version" >&2; exit 1 ;; esac
stage=build/stage
rm -rf "$stage"
mkdir -p "$stage"

# The build is of what is committed, with the LDraw files it uses in place of the library.
git archive HEAD | tar -x -C "$stage"
godot --headless --path . --import
godot --headless --path . --script tools/ldraw_subset.gd -- "$PWD/$stage"
godot --headless --path "$stage" --import
godot --headless --path . --script tools/godot_licence.gd > "$stage/Godot.txt"

# pack <export preset> <platform> <file the game is exported as>
pack() {
	name=brickbox-racers_${version}_$2
	rm -rf "build/$name" "build/$name.tar.gz" "build/$name.zip"
	mkdir -p "build/$name/licences"
	godot --headless --path "$stage" --export-release "$1" "$PWD/build/$name/$3"
	cp -R "$stage/README.md" "$stage/LICENSE" "$stage/LICENSES.md" "$stage/screenshots" "build/$name/"
	cp ldraw/CAlicense.txt ldraw/CAlicense4.txt "$stage/Godot.txt" "build/$name/licences/"
	case $2 in
		windows_*) (cd build && zip -qr "$name.zip" "$name") ;;
		*) tar -czf "build/$name.tar.gz" -C build "$name" ;;
	esac
}
pack macOS darwin_arm64 "Brickbox Racers.app"
pack Windows windows_amd64 "Brickbox Racers.exe"
pack Linux linux_amd64 brickbox-racers.x86_64

(cd build && shasum -a 256 "brickbox-racers_${version}"_*.tar.gz "brickbox-racers_${version}"_*.zip > checksums.txt)
cat build/checksums.txt
