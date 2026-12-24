#!/bin/zsh
# Copies a downloaded clip into the app as a character's sound hint.
# Trims it to the first few seconds, evens out the volume, and saves it as MP3
# with the exact name data.dart expects.
#
# Usage (from the character_guesser_app folder):
#   tool/add_sound.sh ~/Downloads/i-like-to-move-it.mp3 madagascar_julien
#   tool/add_sound.sh ~/Downloads/clip.mp3 madagascar_julien 1.5 4
#                                         (start at 1.5s, keep 4s)
set -euo pipefail
if [[ $# -lt 2 ]]; then
  echo "Usage: tool/add_sound.sh <downloaded file> <name, e.g. madagascar_alex> [start seconds] [length seconds]"
  echo "Run 'dart run tool/check_assets.dart --missing-sounds' to see the names you need."
  exit 1
fi
src="$1"; name="${2%.mp3}"; start="${3:-0}"; length="${4:-5}"
out="assets/sounds/${name}.mp3"
ffmpeg -hide_banner -loglevel error -y -ss "$start" -t "$length" -i "$src" \
  -af "loudnorm=I=-16:TP=-1.5,afade=t=out:st=$(( length - 0.3 )):d=0.3" \
  -ac 1 -b:a 96k "$out"
echo "Saved $out"
grep -q "assets/sounds/${name}.mp3" lib/models/data.dart \
  || echo "Warning: no character in data.dart uses assets/sounds/${name}.mp3. Check the name."
