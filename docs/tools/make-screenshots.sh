#!/usr/bin/env bash
# Regenerate the README screenshots from a made-up demo home folder (user "alex"), so no real
# files or screen content end up in the pictures. Writes docs/yazi.png, docs/yazi-actions.png
# and docs/drag-card.png.
#
# Needs: yazi, tmux, ImageMagick (magick), librsvg (rsvg-convert), the CaskaydiaCove Nerd Font
# (brew install --cask font-caskaydia-cove-nerd-font) and a built helper (./install.sh).
# docs/how-it-works.svg is drawn from docs/how-it-works.d2 with D2 (sketch style).
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OUT="$REPO/docs"
DEMO="$(mktemp -d)/demo"
H="$DEMO/Users/alex"
HELPER="${YAZI_DND:-$HOME/.local/bin/yazi-dnd}"
trap 'tmux kill-session -t bbfshot 2>/dev/null || true; rm -rf "$(dirname "$DEMO")"' EXIT

for t in yazi tmux magick rsvg-convert; do command -v "$t" >/dev/null || { echo "missing: $t" >&2; exit 1; }; done
[ -x "$HELPER" ] || { echo "helper not found at $HELPER (run ./install.sh)" >&2; exit 1; }

# ── demo home folder ─────────────────────────────────────────────────────────
mkdir -p "$H"/{Applications,Desktop,Documents,Downloads,Movies,Music,Pictures} "$H/Downloads/Tax 2026" "$H/Downloads/Wedding photos"
cd "$H/Downloads"
magick -size 1600x1000 gradient:'#ff9a5a'-'#ffd27a' \( -size 1600x420 gradient:'#2f80c8'-'#0d3b66' \) -gravity south -composite \
  -fill '#fff3c4' -draw "circle 1150,430 1150,330" -fill '#ffffff66' -draw "rectangle 0,575 1600,585" "Holiday in Lisbon.jpg"
magick -size 1440x900 xc:'#f4f6fb' -fill '#2563eb' -draw "rectangle 0,0 1440,70" -fill '#ffffff' -draw "roundrectangle 80,140 700,820 18,18" \
  -fill '#e2e8f0' -draw "roundrectangle 760,140 1360,470 18,18" -draw "roundrectangle 760,500 1360,820 18,18" "Screenshot 2026-11-26 at 10.12.03.png"
magick -size 1240x1754 xc:white -fill '#111827' -draw "rectangle 100,120 700,170" -fill '#9ca3af' \
  -draw "rectangle 100,260 1140,275" -draw "rectangle 100,300 1000,315" "Invoice 2026-11.pdf"
cat > "Meeting notes.md" <<'EOF'
# Team meeting, 26 November

## Agenda
- Plan for January
- New coffee machine
- Holiday rota

## Decisions
1. The new website goes live on 15 January
2. Friday demos stay at 3 pm

## To do
- [ ] Alex: book the big room
- [ ] Sam: send the slides around
- [x] Kim: order the coffee machine
EOF
: > "Budget 2027.xlsx"; : > "Presentation.key"
cp "Holiday in Lisbon.jpg" "Wedding photos/beach.jpg"; zip -qr photos-archive.zip "Wedding photos"

# yazi with this repo's config, in the demo home
mkdir -p "$H/.config/yazi/plugins"
ln -s "$REPO/yazi/keymap.toml" "$H/.config/yazi/keymap.toml"; ln -s "$REPO/yazi/init.lua" "$H/.config/yazi/init.lua"
for p in "$REPO"/yazi/plugins/*.yazi; do ln -s "$p" "$H/.config/yazi/plugins/$(basename "$p")"; done

shot() { # shot <name> <start path> [keys...]
  local name=$1 start=$2; shift 2
  tmux kill-session -t bbfshot 2>/dev/null || true
  tmux new -d -s bbfshot -x 112 -y 26 "env -i HOME='$H' TERM=xterm-256color COLORTERM=truecolor LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8 PATH='$PATH' yazi '$start'"
  sleep 2.5
  for k in "$@"; do tmux send -t bbfshot "$k"; sleep 0.8; done
  sleep 1
  tmux capture-pane -e -p -t bbfshot > "$DEMO/$name.ansi"
  tmux kill-session -t bbfshot
}
shot main "$H/Downloads/Meeting notes.md"
shot menu "$H/Downloads/Meeting notes.md" e
python3 "$REPO/docs/tools/ansi2png.py" "$DEMO/main.ansi" "$OUT/yazi.png" --title "yazi — ~/Downloads" --cols 112
python3 "$REPO/docs/tools/ansi2png.py" "$DEMO/menu.ansi" "$OUT/yazi-actions.png" --title "yazi — press e for actions" --cols 112

# ── drag card, rendered offscreen by the helper ──────────────────────────────
round() { # round <in> <out>: rounded corners and a soft shadow
  local w h; read -r w h < <(magick identify -format "%w %h\n" "$1")
  magick -size "${w}x${h}" xc:none -fill white -draw "roundrectangle 0,0 $((w - 1)),$((h - 1)) 36,36" "$DEMO/mask.png"
  magick "$1" "$DEMO/mask.png" -alpha off -compose CopyOpacity -composite "$DEMO/r.png"
  magick "$DEMO/r.png" \( +clone -background '#000000' -shadow 45x18+0+14 \) +swap -background none -layers merge +repage "$2"
}
YAZI_DND_SNAPSHOT="$DEMO/c1.png" "$HELPER" drag "$H/Downloads/Holiday in Lisbon.jpg"
YAZI_DND_SNAPSHOT="$DEMO/c3.png" "$HELPER" drag "$H/Downloads/Holiday in Lisbon.jpg" "$H/Downloads/Invoice 2026-11.pdf" "$H/Downloads/Meeting notes.md"
round "$DEMO/c1.png" "$DEMO/c1r.png"; round "$DEMO/c3.png" "$DEMO/c3r.png"
magick "$DEMO/c1r.png" "$DEMO/c3r.png" -background none -gravity south +smush 70 -bordercolor none -border 20 "$OUT/drag-card.png"

echo "updated: docs/yazi.png docs/yazi-actions.png docs/drag-card.png"
