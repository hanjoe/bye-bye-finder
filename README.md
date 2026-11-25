# bye-bye-finder

Replace Finder with [yazi](https://yazi-rs.github.io) running in the Rex terminal on macOS:
real clipboard and drag & drop with other apps, Quick Look, AirDrop/Share, image tools and Rex splits.

## Install

```sh
brew install yazi pngpaste imagemagick exiftool zoxide fzf fd ripgrep lazygit neovim
./install.sh          # builds ~/.local/bin/yazi-dnd, symlinks yazi/ into ~/.config/yazi
echo "source $PWD/shell/y.zsh" >> ~/.zshrc   # optional: `y` cd's your shell on quit
```

Existing files are moved to `*.bak.<timestamp>`. Needs Xcode command line tools (`swiftc`). Restart yazi afterwards.

## Keys

| Key | Action |
|---|---|
| `y` / `x` | Copy / cut to the macOS clipboard. A single PNG/JPEG also puts the **image content** on the clipboard (no path text), so browsers, chat and editors paste the picture; Finder still pastes the file |
| `Ctrl-p` | Paste files from the clipboard. If it only holds an image (e.g. browser "Copy Image"), it is saved as `pasted-<time>.png` |
| `g D` / `e d` | **Drag out**: a small panel opens under the mouse, drag it into a browser, Finder, Slack, ... |
| `g P` / `e p` | **Drop in** (uses Rex's own drop/paste support): a prompt opens; drop files onto the Rex window or paste an image (Cmd+V), press Enter, and they are copied into the current folder. Pasted images become `pasted-<time>.png` |
| `e P` | Fallback drop panel (AppKit helper) for drags Rex does not accept, e.g. browser images or links |
| `e q` / `Ctrl-q` | Quick Look |
| `e f` | Reveal in Finder |
| `e o` | Open with app (type the name) |
| `e a` / `e s` | AirDrop / Share menu |
| `e i` | Image actions: to JPG / PNG / WebP, resize 1600px / 50%, strip EXIF (via `magick`, `sips` for HEIC, `exiftool`) |
| `e t` / `e g` / `e n` | Rex split: terminal below / lazygit below / hovered file in nvim on the right |
| `g n` | Jump to the newest file in `~/Downloads` |
| `g r` `g k` `g m` `g p` `g i` | `~/repos`, Desktop (screenshots), Documents, Pictures, iCloud Drive |

Built in to yazi and kept: `d` move to Trash, `o`/`O` open / open with, `Z` zoxide jump, `z` fzf, `g t` Trash, `g d` Downloads.
Press `e` or `g` in yazi to see the key popup.

## Layout

```
yazi/keymap.toml            key bindings
yazi/init.lua               zoxide learns the folders you visit in yazi
yazi/plugins/tools.yazi     Quick Look, reveal, open with, receive drops, image actions, newest, Rex splits, share
yazi/plugins/dragdrop.yazi  talks to the helper for drag out (and the fallback drop panel)
yazi/plugins/sysclip.yazi   clipboard plugin (vendored + modified, AGPL-3.0, see below)
helper/yazi-dnd.swift       AppKit helper: drag source, drop target, share sheet, AirDrop
shell/y.zsh                 `y` wrapper
install.sh
```

## How drag & drop works

- **Into yazi** needs no extra window: Rex already takes files dropped on it and images pasted into it, and *types their
  paths* into the terminal (pasted images are first saved as `$TMPDIR/rex-clipboard-<uuid>.png`). yazi would read those
  keystrokes as commands, so `g P` opens a prompt that catches them and copies the files into the current folder
  (shell-escaped, quoted, `file://` and multi-file input are handled).
- **Out of yazi** needs the helper: a terminal cannot start a macOS drag. `yazi-dnd` opens a tiny floating window under
  the mouse (`g D`); a drag has to start with a mouse press, so you drag from that panel into a browser, Finder, Slack, ...
- `e P` opens the helper's drop panel too, as a fallback for drags Rex may not take (browser images, links).

## Notes

- Debugging the helper: it always logs to `/tmp/yazi-dnd.log` (override with `YAZI_DND_LOG=path`): launch state, mouse presses (also ones that went to another app), and the result of each drag.
- The drag panel opens on the Mac's screen and needs a physical mouse press, so `g D` cannot work from a remote Rex client (e.g. the iOS app) or while the screen is locked. Receiving (`g P`) does not have that limit.

- Rex splits (`e t/g/n`) use `$REX_SESSION` and `$REX_BLOCK`, so they only work when yazi runs inside Rex.
- Only tested on macOS with yazi 26.9.x. Receive was tested by typing and bracketed-pasting the paths, not with a real mouse drop onto Rex. The drag panel, the share sheet and AirDrop open; the Rex split actions and sending via AirDrop are not covered by tests.
- `yazi/plugins/sysclip.yazi` is a modified copy of [XYenon/clipboard.yazi](https://github.com/XYenon/clipboard.yazi) at rev `4b4b6c5` and stays under its **AGPL-3.0** license (see its `LICENSE`). Changes: image content on the clipboard for single PNG/JPEG, and paste of image-only clipboards.
- No license has been chosen for the rest of the repo yet.
