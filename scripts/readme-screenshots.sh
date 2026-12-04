#!/bin/bash
# Takes the README's screenshots of a real window with its shadow, showing the Lighthouse demo project in
# /Users/Shared and a home folder called "demo". Nothing of the real home folder or settings shows.
# Usage: scripts/readme-screenshots.sh [--guide] [scene...]   (no scene: all of the folder's scenes)
#   the README's: tools/capture/readme/*.json, into docs/screenshots (committed)
#   --guide: the guide on the web's own, tools/capture/help/*.json, into build/help-shots, which isn't committed: only
#   the site published to gh-pages holds them (scripts/help-site.sh), so main's history stays small
# The app needs Screen Recording once: macOS asks, or allow "File Trail" in Privacy & Security. A scene with a sheet or a
# popover takes the screen as well, and macOS may ask again over the window: answer Allow and the picture is taken
# again; a window still over it after two minutes fails the scene. Leave the Mac alone otherwise while it runs (about 2
# minutes): the windows have to stay in front. A disk other than the startup disk shows in the
# sidebar, so eject those first.
# A README picture is a new scene: tools/capture/readme/<name>.json ends in a windowShot (or marqueeShot) called <name>,
# and lands in docs/screenshots/<name>.png. A scene of the guide's may take several pictures, each windowShot by its
# own name, so that pictures to compare are of one window. A scene's "setup" list asks for what the project needs
# beyond the fixture: hideRaw (the empty raw/ folder out of photos), sidecars (XMP sidecars and tags on five photos),
# gather (two shoots and a Keepers folder to gather into), portfolio (a Portfolio folder of six photos, as two-panes has). When the UI changes, run this again and every picture is
# taken again; a
# scene whose step no longer works fails by name. At the end it names any picture README.md, docs/features.md or the
# guide on the web (site/pages) shows that no scene makes, and any picture in docs/screenshots that none of them shows.
set -euo pipefail
cd "$(dirname "$0")/.."

scenes_dir=tools/capture/readme
dest=docs/screenshots
if [ "${1:-}" = --guide ]; then
    scenes_dir=tools/capture/help
    dest=build/help-shots
    shift
fi

project=/Users/Shared/Lighthouse
cache="${FILETRAIL_DEV_CACHE:-$HOME/Library/Caches/filetrail-dev}"
fixture="$cache/fixtures/lighthouse/Lighthouse"
out=build/readme-shots
folder=build/readme-app
app="$PWD/$folder/File Trail.app"
home_root="$cache/readme-home"

others="$(find /Volumes -mindepth 1 -maxdepth 1 ! -lname / 2>/dev/null || true)"
if [ -n "$others" ] && [ -z "${FILETRAIL_SHOTS_ANY_DISK:-}" ]; then
    echo "Eject these first, they would show in the sidebar:" >&2
    echo "$others" >&2
    exit 1
fi
[ -d "$fixture" ] || bun tools/fixtures/generate.ts lighthouse
if [ -e "$project" ]; then
    echo "$project already exists: move it away first." >&2
    exit 1
fi

# The grant in Privacy & Security goes by the signature, so it lasts from one build to the next.
identity="${MACOS_SIGN_IDENTITY:-$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application:.*\)"/\1/p' | head -1)}"
if [ -z "$identity" ]; then
    echo "No Developer ID Application identity in the keychain to sign the app with: set MACOS_SIGN_IDENTITY to the name or SHA-1 of a code signing identity there." >&2
    exit 1
fi

scripts/build-app.sh debug --out "$folder"
codesign --force --sign "$identity" "$app"

# The demo project and home are taken away however the script ends, a copy cut short too. Neither was there before.
trap 'rm -rf "$project" "$home_root"' EXIT
cp -cpR "$fixture" "$project"
swiftc -o "build/readme-photos" tools/capture/readme/photos.swift
build/readme-photos "$project/photos" tools/capture/readme/photos
# The photos folder holds photos alone in every picture: the contact sheet, a PDF the fixture puts beside them, goes to
# the design folder, where the PDF's own scene opens it. Both folders keep their dates.
mkdir -p "$out"
touch -r "$project/photos" "$out/photos-time"
touch -r "$project/design" "$out/design-time"
mv "$project/photos/Contact sheet.pdf" "$project/design/"
touch -r "$out/photos-time" "$project/photos"
touch -r "$out/design-time" "$project/design"
# The paste-conflict scene pastes design/screens into mobile, which has a screens folder of its own with two of the
# five pictures. The folder around it keeps its date, which the folder-sizes scene shows.
mkdir "$project/mobile/screens"
cp -p "$project/design/screens/home.png" "$project/design/screens/map.png" "$project/mobile/screens/"
touch -r "$project/design/screens" "$project/mobile/screens"
touch -r "$project/mobile/README.md" "$project/mobile"
mkdir -p "$out"
# The fixture's text files are placeholders; the scenes that show a file's text get real ones, each file and its
# folder keeping their dates.
(cd tools/capture/readme/files && find . -type f) | while read -r file; do
    target="$project/${file#./}"
    touch -r "$target" "$out/file-time"
    touch -r "$(dirname "$target")" "$out/folder-time"
    cp "tools/capture/readme/files/${file#./}" "$target"
    touch -r "$out/file-time" "$target"
    touch -r "$out/folder-time" "$(dirname "$target")"
done
# The fixture's big files are sparse, which would show as "on disk" sizes of nothing.
python3 - "$project" <<'PY'
import os, sys
for folder, _, names in os.walk(sys.argv[1]):
    for name in names:
        path = os.path.join(folder, name)
        info = os.stat(path)
        if info.st_blocks * 512 < info.st_size:
            data = open(path, "rb").read()
            open(path, "wb").write(data)
            os.utime(path, ns=(info.st_atime_ns, info.st_mtime_ns))
PY

scenes=("$@")
if [ ${#scenes[@]} -eq 0 ]; then
    for file in "$scenes_dir"/*.json; do
        name="$(basename "$file" .json)"
        [ "$name" = visited-folders ] || scenes+=("$name")
    done
fi

# The pictures a scene takes: the names of its windowShot and marqueeShot steps. Its setup: the words of its "setup".
shots_of() { python3 -c 'import json, sys; print(" ".join(s["name"] for s in json.load(open(sys.argv[1]))["steps"] if s["step"] in ("windowShot", "marqueeShot")))' "$1"; }
setup_of() { python3 -c 'import json, sys; print(" ".join(json.load(open(sys.argv[1])).get("setup", [])))' "$1"; }

mkdir -p "$out" "$dest"
status=0
for scene in "${scenes[@]}"; do
    file="$scenes_dir/$scene.json"
    setup=" $(setup_of "$file") "
    has() { [[ "$setup" == *" $1 "* ]]; }
    home="$home_root/demo"
    rm -rf "$home_root" "$out/$scene"
    mkdir -p "$out/$scene" "$home/Desktop" "$home/Documents" "$home/Downloads"
    data="$home/Library/Application Support/com.filetrail.native"
    mkdir -p "$data"
    python3 - "$project" "$data/visited-folders.json" tools/capture/readme/visited-folders.json "$scene" <<'PY'
import datetime, json, sys
project, target, source, scene = sys.argv[1:]
now = int(datetime.datetime(2026, 10, 13, 14, 40).timestamp() * 1000)
folders = json.load(open(source))
visits = lambda rank: [[now - (rank + 1) * 3600_000 - i * 60_000, "stay"] for i in range(len(folders) - rank)]
json.dump({"folders": [{"path": f"{project}/{f}", "visits": visits(r)} for r, f in enumerate(folders)]}, open(target, "w"))
prefs = {"treeWidth": 205}
if scene == "folder-sizes":
    prefs["inspectorWidth"] = 255
    prefs["detailColumnWidths"] = {"name": 185, "modified": 150, "size": 110, "kind": 120}
if scene == "dark-mode":
    prefs["inspectorWidth"] = 272
if scene == "two-panes":
    prefs["detailColumnWidths"] = {"name": 195, "modified": 145, "size": 80, "kind": 60}
if scene in ("viewer", "tab-view"):
    prefs["detailColumnWidths"] = {"name": 250}
    prefs["detailColumns"] = {"modified": False, "size": False, "kind": False}
if scene == "markdown-pane":
    prefs["detailColumnWidths"] = {"name": 200, "modified": 150, "size": 70, "kind": 60}
# A kind the Mac's own apps name (a Zed.app Document) stays out of these pictures.
if scene in ("markdown-pane", "folder-view", "two-panes"):
    prefs["detailColumns"] = {"kind": False}
json.dump({"preferences": prefs}, open(target.replace("visited-folders", "app-state"), "w"))
PY
    # The two-panes scene copies three photos into a folder that holds six already. Only that scene has the folder.
    if [ "$scene" = two-panes ] || has portfolio; then
        touch -r "$project" "$out/project-time"
        mkdir "$project/Portfolio"
        for name in "Desert dusk" "Douro valley" "Fjord morning" "Fuji at dawn" "Lake Wanaka" "Milford Sound"; do
            cp -p "$project/photos/$name.jpg" "$project/Portfolio/"
        done
    fi
    # The picture-compare scene compares two consecutive frames of the same coastal lighthouse beside other coastline shots.
    if [ "$scene" = picture-compare ]; then
        touch -r "$project/photos" "$out/photos-time"
        build/readme-photos --burst "$project/photos/Coastline" tools/capture/readme/compare
        for name in "Arrabida coast" "Cape Point" "Coast road" "Harbor sunrise" "Vik beach"; do
            cp -p "$project/photos/$name.jpg" "$project/photos/Coastline/"
        done
    fi
    # Photo preview scenes hide the empty raw/ subfolder so the grid starts cleanly with photos.
    if [ "$scene" = preview-grid ] || [ "$scene" = previews ] || [ "$scene" = dark-mode ] || has hideRaw; then
        touch -r "$project/photos" "$out/photos-time"
        mv "$project/photos/raw" "$out/raw-stash"
    fi
    # The preview-grid scene shows folded XMP sidecar badges and Finder tag dots on several photos.
    if [ "$scene" = preview-grid ] || has sidecars; then
        for name in "Alpine lake" "Arrabida coast" "Cape Point" "Coast road" "Desert dusk"; do
            printf '<x:xmpmeta xmlns:x="adobe:ns:meta/"/>\n' > "$project/photos/$name.xmp"
            touch -r "$project/photos/$name.jpg" "$project/photos/$name.xmp"
        done
        build/readme-photos --tag Green "$project/photos/Cape Point.jpg" "$project/photos/Desert dusk.jpg" "$project/photos/Milford Sound.jpg"
        build/readme-photos --tag Yellow "$project/photos/Alpine lake.jpg" "$project/photos/Coast road.jpg"
    fi
    # The gather clip collects photos from two shoots into Keepers. Only that scene has these folders.
    if has gather; then
        touch -r "$project" "$out/project-time"
        mkdir -p "$project/Shoots/Monday" "$project/Shoots/Tuesday" "$project/Keepers"
        for name in "Alpine lake" "Biwa shore" "Cape Point" "Coast road"; do
            cp -p "$project/photos/$name.jpg" "$project/Shoots/Monday/"
        done
        for name in "Fjord morning" "Fuji at dawn" "Lake Wanaka" "Milford Sound"; do
            cp -p "$project/photos/$name.jpg" "$project/Shoots/Tuesday/"
        done
    fi
    # By `open`, so that macOS asks about Screen Recording for this app, not for whatever started the script.
    # Launch Services can refuse while the scene before is still going away, or, as the first launch after the app is
    # signed again, hand the scene to a copy it still counts as running: `open` then says the app "was already
    # running" and succeeds, and the scene never runs. So it waits for no copy to run, and a launch counts only once the
    # scene wrote its report.
    # Dates and numbers follow the region; the pictures show US English's formats whatever this Mac is set to.
    for attempt in 1 2 3 4 5; do
        for _ in $(seq 30); do pgrep -f "$app/Contents/MacOS/" >/dev/null || break; sleep 1; done
        open -W -n --env "CFFIXED_USER_HOME=$home" --env "FILETRAIL_NOW=2026-10-13T14:46:00" \
            --stdout "$PWD/$out/$scene/app.log" --stderr "$PWD/$out/$scene/app.log" "$app" --args \
            --automation "$PWD/$file" --out "$PWD/$out/$scene" \
            --elements "$PWD/tools/capture/elements.json" --user-data-dir "$data" -AppleLocale en_US || true
        [ -f "$out/$scene/report.json" ] && break
        echo "  $scene didn't run (attempt $attempt), launching again"
        sleep 2
    done
    if [ "$scene" = two-panes ] || has portfolio; then
        rm -rf "$project/Portfolio"
        touch -r "$out/project-time" "$project"
    fi
    if [ "$scene" = picture-compare ]; then
        rm -rf "$project/photos/Coastline"
        touch -r "$out/photos-time" "$project/photos"
    fi
    if has gather; then
        rm -rf "$project/Shoots" "$project/Keepers"
        touch -r "$out/project-time" "$project"
    fi
    if [ "$scene" = preview-grid ] || has sidecars; then
        for name in "Alpine lake" "Arrabida coast" "Cape Point" "Coast road" "Desert dusk"; do
            rm -f "$project/photos/$name.xmp"
        done
        build/readme-photos --clear-tags "$project/photos/Cape Point.jpg" "$project/photos/Desert dusk.jpg" \
            "$project/photos/Milford Sound.jpg" "$project/photos/Alpine lake.jpg" "$project/photos/Coast road.jpg"
    fi
    if [ "$scene" = preview-grid ] || [ "$scene" = previews ] || [ "$scene" = dark-mode ] || has hideRaw; then
        mv "$out/raw-stash" "$project/photos/raw"
        touch -r "$out/photos-time" "$project/photos"
    fi
    # A step the app couldn't do as asked (unsupported) leaves a picture that isn't the scene: that fails too.
    shots="$(shots_of "$file")"
    missing=""
    for shot in $shots; do [ -f "$out/$scene/$shot.png" ] || missing="$missing $shot"; done
    if [ -n "$shots" ] && [ -z "$missing" ] && ! grep -qE '"status" *: *"(failed|timeout|unsupported)"' "$out/$scene/report.json"; then
        for shot in $shots; do cp "$out/$scene/$shot.png" "$dest/$shot.png"; done
        echo "PASS $scene ($shots)"
    else
        echo "FAIL $scene: see $out/$scene${missing:+ (not taken:$missing)}"
        status=1
    fi
done

# Every picture some scene makes, of either folder.
made="$(for f in tools/capture/readme/*.json tools/capture/help/*.json; do
    if [ -f "$f" ] && [ "$(basename "$f")" != visited-folders.json ]; then shots_of "$f"; fi
done | tr ' ' '\n' | sort -u)"

# What the pages show against what the scenes make: the README, features.md, and the guide on the web (site/pages,
# whose <shot> and <tour> elements name a picture, and whose cards show its WebP).
readme_shown="$(grep -ohE 'screenshots/[a-z0-9-]+\.png' README.md docs/features.md | sed 's|.*/||; s|\.png$||' | sort -u)"
guide_shown="$(
    {
        grep -ohE '<(shot|tour) [^>]*name="[a-z0-9-]+"' site/pages/*.html | sed -E 's/.*name="([a-z0-9-]+)"/\1/'
        grep -ohE 'img/[a-z0-9-]+\.webp' site/pages/*.html | sed 's|img/||; s|\.webp$||'
    } | sort -u
)"
shown="$(printf '%s\n%s\n' "$readme_shown" "$guide_shown" | sort -u)"
for name in $shown; do
    if ! echo "$made" | grep -qx "$name"; then
        echo "FAIL $name is shown in README.md, docs/features.md or the guide, and no scene makes it"
        status=1
    fi
done
for name in $readme_shown; do
    [ -f "docs/screenshots/$name.png" ] || { echo "FAIL docs/screenshots/$name.png is shown in README.md or docs/features.md, and isn't there"; status=1; }
done
for file in docs/screenshots/*.png; do
    name="$(basename "$file" .png)"
    if ! echo "$shown" | grep -qx "$name"; then
        echo "FAIL $file is shown in neither README.md, docs/features.md nor the guide: remove it and its scene, or show it"
        status=1
    fi
done
exit $status
