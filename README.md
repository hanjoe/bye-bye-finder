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
| `g P` / `e p` | **Drop in**: drop zone that saves Finder files, browser images (file promises), raw image data or http links into the current folder |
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
yazi/plugins/tools.yazi     Quick Look, reveal, open with, image actions, newest, Rex splits, share
yazi/plugins/dragdrop.yazi  talks to the helper for drag out / drop in
yazi/plugins/sysclip.yazi   clipboard plugin (vendored + modified, AGPL-3.0, see below)
helper/yazi-dnd.swift       AppKit helper: drag source, drop target, share sheet, AirDrop
shell/y.zsh                 `y` wrapper
install.sh
```

## Why a helper app

A terminal cannot start a macOS drag or receive one: dropping a file on the terminal just types its path.
`yazi-dnd` opens a tiny floating window that does it for yazi. A drag has to start with a mouse press, so
`g D` shows the panel and you drag from it. Drops go onto the `g P` panel, not onto the terminal window.
(Dropping an image straight on Rex types a temp path like `.../rex-clipboard-<uuid>.png`; use the panel instead.)

## Notes

- Rex splits (`e t/g/n`) use `$REX_SESSION` and `$REX_BLOCK`, so they only work when yazi runs inside Rex.
- Only tested on macOS with yazi 26.9.x. The drag panel, the share sheet and AirDrop open; the Rex split actions and sending via AirDrop are not covered by tests.
- `yazi/plugins/sysclip.yazi` is a modified copy of [XYenon/clipboard.yazi](https://github.com/XYenon/clipboard.yazi) at rev `4b4b6c5` and stays under its **AGPL-3.0** license (see its `LICENSE`). Changes: image content on the clipboard for single PNG/JPEG, and paste of image-only clipboards.
- No license has been chosen for the rest of the repo yet.
