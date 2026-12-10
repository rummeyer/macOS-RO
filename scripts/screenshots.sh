#!/bin/zsh
# Makes the README and website screenshots in English and German, for both
# themes, from demo files in a throwaway home folder (CFFIXED_USER_HOME), so
# nothing of the real home shows up or is touched.
#
#   scripts/screenshots.sh            builds the Debug app first
#
# Writes docs/screenshot-<variant>.png (README, English, 2x) and
# docs/site-<variant>-<lang>.png (website, 1200 px wide). Variants are the
# appearances: modern (Mac look), retro (Classic Amiga), magicwb (MagicWB).
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT=$PWD

xcodebuild -scheme RO -configuration Debug -destination 'platform=macOS' build -quiet
APP=$(xcodebuild -scheme RO -configuration Debug -showBuildSettings 2>/dev/null \
      | awk -F' = ' '/ BUILT_PRODUCTS_DIR /{print $2; exit}')/RO.app

DEMO=$(mktemp -d "${TMPDIR:-/tmp}/ro-shots.XXXXXX")
trap 'rm -rf "$DEMO"' EXIT
HOME_DIR=$DEMO/home
mkdir -p "$HOME_DIR"/{Work/{Docs,Music,Pictures,Projects},Downloads,Desktop,Documents,Library}

# file <path> <kilobytes>
file() { head -c $(( $2 * 1024 )) /dev/zero | tr '\0' 'x' > "$HOME_DIR/$1"; }
file Work/Demo.lha 4;   file Work/Intro.mod 37;  file Work/notes.txt 16
file Work/README.md 21; file Work/Workbench.adf 94
file Downloads/Archive.zip 143; file Downloads/Manual.pdf 98; file Downloads/Photo.jpg 83
file Downloads/Song.mod 18;     file Downloads/Startup-Sequence 99
# A red tag on README.md.
TAG=$(python3 -c 'import plistlib,sys; sys.stdout.write(plistlib.dumps(["Red\n6"], fmt=plistlib.FMT_BINARY).hex())')
xattr -wx com.apple.metadata:_kMDItemUserTags "$TAG" "$HOME_DIR/Work/README.md"
STAMP=$(date +%Y%m%d)
find "$HOME_DIR/Work" "$HOME_DIR/Downloads" -mindepth 1 -exec touch -t "${STAMP}1518" {} +
touch -t "${STAMP}1521" "$HOME_DIR/Work/Projects"

shot() { # shot <variant> <lang> <locale> <out>
  # The Mac look shows the tags column (README.md is tagged Red); the Amiga
  # looks leave it out, so name, size, date and time fit.
  local config=$DEMO/config-$1.json cols='"name", "size", "date", "time"'
  [[ $1 == modern ]] && cols="$cols, \"tags\""
  cat > "$config" <<EOF
{ "version": 1,
  "general": { "theme": "$1" },
  "panes": { "left": { "load": "~/Work", "columns": [$cols] },
             "right": { "load": "~/Downloads", "columns": [$cols] } } }
EOF
  CFFIXED_USER_HOME=$HOME_DIR HOME=$HOME_DIR RO_CONFIG=$config \
  RO_SNAPSHOT=$4 RO_SNAPSHOT_DELAY=3 RO_SNAPSHOT_ACTIVE=1 \
  RO_SNAPSHOT_SIZE=1200x785 \
    "$APP/Contents/MacOS/RO" -AppleLanguages "($2)" -AppleLocale "$3" >/dev/null 2>&1 &
  local pid=$!
  for _ in {1..80}; do [[ -s $4 ]] && break; sleep 0.1; done
  sleep 0.3
  kill $pid 2>/dev/null || true
  wait $pid 2>/dev/null || true
  [[ -s $4 ]] || { echo "no snapshot: $4" >&2; exit 1; }
}

for theme in modern retro magicwb; do
  for lang in en de; do
    locale=$([[ $lang == de ]] && echo de_DE || echo en_US)
    out=$DEMO/$theme-$lang.png
    shot $theme $lang $locale "$out"
    sips -Z 1200 "$out" --out "$ROOT/docs/site-$theme-$lang.png" >/dev/null
    [[ $lang == en ]] && cp "$out" "$ROOT/docs/screenshot-$theme.png"
  done
done
echo "Done: docs/screenshot-*.png, docs/site-*-{en,de}.png"
