# RO for macOS

<p align="center">
  <img src="docs/screenshot-modern.png" width="900" alt="RO on macOS">
</p>

A native macOS two-pane file manager in the spirit of **RO**, the MUI file
manager for AmigaOS (1994–1996, [amiga-RO](https://github.com/rummeyer/amiga-RO)).

Two panes – the active one is the source, the other the target – path
fields, drive buttons, banks of 3 × 8 freely programmable buttons (blue =
internal function, black = shell command, underlined letter = shortcut)
and a status bar with clock and bank switch. Double-click runs the action
configured for the file's type (name pattern and magic bytes), as in RO.

Status: **M0–M6 done** (see [PLAN.md](PLAN.md)). macOS 26+, Swift 6,
SwiftUI with `NSTableView` lists. English and German.

## Features

- Browse with the keyboard: Return enters, ⌫ goes up, Tab or the key above
  Tab switches panes, letters press the buttons, Space is Quick Look,
  ⌘1…⌘0 are hot directories. Path field with `~`, `..` and completion.
- Copy, move, delete (to the Trash; ⌥ = permanently), rename, duplicate,
  new folder, touch, set date – with progress, cancel, "continue in
  background", overwrite policy (ask / replace / older / never) and
  skip / retry / abort per file. Nothing is removed from a source before
  its copy succeeded. Dates, permissions, Finder tags and extended
  attributes are kept (APFS clones when possible).
- Drag & drop between the panes and with the Finder (⌥ = move).
- Shell commands with RO's placeholders (`%f %n %p %t %r %R …`, `&c &r &w …`),
  file names always safely quoted, output window.
- Filetypes and archive types (LISTARC / UNARC), select by pattern (shell
  globs and AmigaDOS patterns like `#?.info`), select updates, bytes, fit,
  info, disk, permissions and locked flag, Finder tags (RO's filenotes),
  swap / copy / fold panes, buffers (history) and live volumes page, user
  menu and hot keys.
- **Settings…** (⌘,) is RO Prefs: switches, copy & delete, listviews,
  drives, hot dirs, buttons, filetypes, archives, menu & keys – with
  Save / Use / Cancel like the original.
- The config is a readable JSON file,
  `~/Library/Application Support/RO/config.json`, with a JSON Schema next
  to it so editors validate and complete it.
- Folders: *Open With › RO*; files dropped on the Dock icon get their
  filetype action.
- The manual is under *Help › RO Help* ([RO/Resources/Manual.md](RO/Resources/Manual.md)).

## Retro theme

<p align="center">
  <img src="docs/screenshot-retro.png" width="900" alt="RO on macOS – retro theme">
</p>

*Settings › Switches › Theme › Retro (Amiga)*: Workbench grey, blue,
black and white pens, square buttons, a monospaced font.

## Building

```sh
cd ROCore && swift test      # the logic, with unit tests
xcodebuild -scheme RO build  # the app (or open RO.xcodeproj in Xcode 26+)
```

`scripts/release.sh` builds a Developer ID signed, notarized zip (needs a
certificate and a `notarytool` profile, see the script).
`scripts/make-icon.swift` makes the app icon from `docs/icon-source.png`.

RO needs no sandbox; for the Desktop, Documents, Downloads and external
drives macOS asks for access once (or grant Full Disk Access).

## The original on the Amiga

<p align="center">
  <img src="reference/screenshot-main.png" width="556" alt="RO on the Amiga">
</p>

The planning mockups are in [`docs/`](docs/) (`mockup.html`).

---

© 2026 Rummeyer Consulting GmbH. All rights reserved, see [LICENSE](LICENSE).
