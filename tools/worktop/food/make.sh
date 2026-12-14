#!/bin/bash
# DR-42: makes one time of day's food pictures for the app from Codex's pictures (tools/worktop/README.md).
# Use: tools/worktop/food/make.sh <morning|midday|evening> <folder>
# The folder can hold:
#   lit-topright.png, lit-bottomleft.png     the two large pictures with the window light (top left)
#   dark-topright.png, dark-bottomleft.png   their dark-room versions
#   lay-crumbs-a.png, lay-crumbs-b.png       the small bits, four spills in each
# A file that is not there is left out: its pictures in the app stay as they are. The dark-room version of the small
# bits is made here from the light one. Every picture is shown at 3x, at 0.75 of the size Codex gave it. Food that
# came out too large or too small beside the rest gets its own figure: SCALE_TOP, SCALE_CORNER, SCALE_BITS
# (README.md has the figures that were used, and the true size to aim for: about 10 points for each centimetre).
set -euo pipefail

part="${1:?morning, midday or evening}"
from="${2:?the folder with the pictures from Codex}"
case "$part" in morning | midday | evening) ;; *) echo "MAKE_BAD_PART: $part"; exit 1 ;; esac
[ -d "$from" ] || { echo "MAKE_NO_FOLDER: $from"; exit 1; }

here="$(cd "$(dirname "$0")" && pwd)"
assets="$(cd "$here/../../.." && pwd)/App/Assets.xcassets"
top="${SCALE_TOP:-0.75}"
corner="${SCALE_CORNER:-0.75}"
small="${SCALE_BITS:-0.75}"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

# Each tool is built once.
run() {
    local tool="$1"
    shift
    [ -x "$work/$tool" ] || swiftc -O "$here/$tool.swift" -o "$work/$tool" 2>/dev/null
    "$work/$tool" "$@"
}

# The picture set: the light picture, and the dark-room one for the dark page when it is there.
contents() {
    local dir="$assets/$1.imageset" dark=""
    [ -f "$dir/$1-dark.png" ] && dark=",
    {
      \"idiom\": \"universal\",
      \"scale\": \"3x\",
      \"filename\": \"$1-dark.png\",
      \"appearances\": [{ \"appearance\": \"luminosity\", \"value\": \"dark\" }]
    }"
    printf '{\n  "images": [\n    {\n      "idiom": "universal",\n      "scale": "3x",\n      "filename": "%s.png"\n    }%s\n  ],\n  "info": { "author": "xcode", "version": 1 }\n}\n' \
        "$1" "$dark" > "$dir/Contents.json"
}

# A large picture: $1 is Codex's name (topright, bottomleft), $2 the app's (top, corner), $3 its scale.
large() {
    local name="lay-$part-$2"
    local dir="$assets/$name.imageset"
    mkdir -p "$dir"
    if [ -f "$from/lit-$1.png" ]; then
        # A mild light of the same direction from each piece's own shape, so both pictures match.
        run relight "$from/lit-$1.png" "$work/lit.png" 0.08 0.20
        run prep-lay "$work/lit.png" "$dir/$name.png" "x$3" 12
    fi
    if [ -f "$from/dark-$1.png" ] && [ -f "$dir/$name.png" ]; then
        # The far side of each piece a little deeper, so its edge melts into the dark stone.
        run darkroom "$from/dark-$1.png" "$work/dark.png" 1.0 0.6 - 0
        # Its soft shadows make it a few points larger than the light one; the app places each by its own size.
        run prep-lay "$work/dark.png" "$dir/$name-dark.png" "x$3" 12
    fi
    [ -f "$dir/$name.png" ] && contents "$name"
    return 0
}

# The small bits: each of Codex's two pictures is cut into four along its clear middle lines.
bits() {
    local first=1 letter
    for letter in a b; do
        if [ -f "$from/lay-crumbs-$letter.png" ]; then
            run prep-lay "$from/lay-crumbs-$letter.png" "$work/crumbs-$letter.png" "x$small" 12 full
            run cut4 "$work/crumbs-$letter.png" "$work/cut-" "$first"
            local n
            for n in $first $((first + 1)) $((first + 2)) $((first + 3)); do
                mkdir -p "$assets/lay-$part-crumbs-$n.imageset"
                cp "$work/cut-$n.png" "$assets/lay-$part-crumbs-$n.imageset/lay-$part-crumbs-$n.png"
            done
        fi
        first=5
    done
    local n
    for n in 1 2 3 4 5 6 7 8; do
        local name="lay-$part-crumbs-$n"
        [ -f "$assets/$name.imageset/$name.png" ] || continue
        # The app turns each bit, so the dark-room version has no window side.
        run darkroom "$assets/$name.imageset/$name.png" "$assets/$name.imageset/$name-dark.png" 1 1 5 0.45 0.62 flat
        contents "$name"
    done
}

large topright top "$top"
large bottomleft corner "$corner"
bits
echo "make: $part done"
