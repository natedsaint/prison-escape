#!/bin/bash
# Builds every export preset into build/. Needs Godot's export templates
# (Editor > Manage Export Templates > Download and Install) for the same
# version and flavor as the editor that runs this.
#
# Uses the standard Godot editor in /Applications (the project is pure
# GDScript). Falls back to the .NET editor, which can't export to Web, so the
# Web preset is skipped then.
#
#   tools/export.sh              # all presets
#   tools/export.sh Web macOS    # just these
#   GODOT=/path/to/Godot tools/export.sh
set -euo pipefail
cd "$(dirname "$0")/.."
if [ -z "${GODOT:-}" ]; then
	if [ -x /Applications/Godot.app/Contents/MacOS/Godot ]; then
		GODOT=/Applications/Godot.app/Contents/MacOS/Godot
	else
		GODOT=/Applications/Godot_mono.app/Contents/MacOS/Godot
	fi
fi
echo "Using $GODOT"
PRESETS=("$@")
if [ ${#PRESETS[@]} -eq 0 ]; then
	PRESETS=(macOS Windows Linux)
	# The .NET editor can't export to Web; only build it with the standard editor.
	if [[ "$GODOT" != *mono* ]]; then PRESETS+=(Web); else echo "Skipping Web: needs the standard (non-.NET) editor."; fi
fi

# Refuse to ship a story with errors.
"$GODOT" --headless --path . --script res://tools/story_cli.gd -- validate

for preset in "${PRESETS[@]}"; do
	path=$(awk -v name="$preset" '
		/^name=/ { gsub(/"/, "", $0); current = substr($0, 6) }
		/^export_path=/ && current == name { gsub(/"/, "", $0); print substr($0, 13); exit }
	' export_presets.cfg)
	if [ -z "$path" ]; then echo "No preset named $preset"; exit 1; fi
	mkdir -p "$(dirname "$path")"
	echo "== $preset -> $path"
	"$GODOT" --headless --path . --export-release "$preset" "$path"
done
echo "Done. Builds are in build/."
