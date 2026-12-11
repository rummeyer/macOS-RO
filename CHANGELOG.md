# Changelog

## 1.5.0 – 2026-12-11

- The status bar is centred, as on the Amiga, and shows the free memory
  after the clock – like RO's SHOWMEMORY (*Settings › Switches › Status
  bar*, `clock.memory`).
- Archives are also recognised by their contents (zip, 7z, tar) when the
  name has no extension, an unknown one or an archive type such as `.jar`;
  documents that are zips inside (`.docx`, `.pages`, `.epub`) stay
  documents.
- Drop files on a command button to run it on exactly those files.
- *Icons on drive buttons* (`driveIcons`, off by default): Finder icons in
  the Mac look, Workbench drawers and drives in the Amiga looks.
- New Shortcuts action *Activate Pane* and `ro://activate?side=…`, like
  ARexx `SIDE`.
- Website: the original RO for AmigaOS, © 1994–1998 Oliver Rummeyer.

## 1.4.0 – 2026-12-11

- *Classic Amiga* now looks like Kickstart 3.1 without MUI: the default
  Workbench blue (`#6688BB`), *Directory*/*Buffers*/*Volumes* as page
  buttons instead of register tabs, a solid blue active information bar,
  raised listviews with GadTools scrollers, a ridged path field and a
  recessed status bar.
- *MagicWB Amiga* keeps RO's MUI look and now uses MagicWB's own system
  font XEN (XEN/11, © Martin Huttenloher) in the official MagicWB palette.
- With a wider font the name column shrinks so the list never scrolls
  sideways; Amiga buttons keep less padding so their labels fit.
- New screenshots; README and website describe the looks.

## 1.3.1 – 2026-12-10

- The scrollbar in the Amiga looks no longer leaves a smeared trail of
  the old knob when scrolling.

## 1.3.0 – 2026-12-10

- *Settings › Switches › Appearance* has three choices: *Mac look*,
  *Classic Amiga* (the retro theme with the Topaz-style pixel font) and
  the new *MagicWB Amiga* – the MagicWB palette with a readable
  monospaced font. It replaces 1.2.0's pixel font switch; a config with
  the pixel font off opens as MagicWB.
- The quit question (and the update messages) appear centred on RO's
  window instead of the middle of the screen.
- Website: links to GitHub and the manual; new screenshots.

## 1.2.0 – 2026-12-10

- *Pixel font (retro theme)* in *Settings › General* (`general.pixelFont`)
  turns the pixel font off; the retro theme then uses the system
  monospaced font.
- Scripting, as RO's ARexx port did: actions for the Shortcuts app –
  *Load Directory*, *Get Pane Path*, *Get Selected Entries*, *Select by
  Pattern*, *Run RO Function* and *Run Command in RO* – usable from
  `shortcuts run`, Spotlight, Siri and AppleScript via Shortcuts.
  `ro://` links load a directory, select by pattern or run a function
  that changes no files (`ro://load?side=left&path=~/Downloads`). See
  *Scripting* in the manual.
- Archives as folders: Return or a double-click on a zip, tar, tar.gz,
  tar.bz2, tar.xz or 7z archive shows its contents in the listview, like
  a directory, with the path in the path field (`~/Downloads/x.zip/docs/`)
  and the archive's name and number of entries in the information bar.
  ⌫ goes up and out of the archive. COPY and COPY AS extract the
  selection into the other side with the usual overwrite questions;
  viewing a file (double-click, Quick Look, *Read*) extracts it to a
  temporary folder first. Archives are read-only: DELETE, MOVE, RENAME
  and the other changes are refused. *Enter archives like folders* in
  *Settings › General* (`enterArchives`) turns it off; then ⌥ enters.
  Uses the `tar` built into macOS, nothing to install.
- COMPARE (*Functions › Compare Panes*, or the function `compare` on a
  button, menu item or hot key) selects in both panes what differs:
  entries missing on the other side, and files with a different size or
  date. Directories on both sides count as equal (no recursion, so it
  stays fast). The status bar says e.g. "3 differ left, 2 right".
- Global hot keys, like RO's commodity hotkeys on the Amiga: a hot key
  with `"global": true` (*Global* in *Settings › Menu & Keys*) works in
  every app. The new function FRONT brings RO and its window to the
  front; new configs get ⌃⌥R for it. A combination another app already
  uses is reported in the status bar. No Accessibility permission needed.
- RENAME with a pattern: with several entries selected, RENAME asks for a
  pattern pair, AmigaDOS style – `IMG_#?.jpg` → `Holiday_#?.jpg`, or
  `*.jpeg` → `*.jpg` – with a live preview of the new names. Invalid
  names, names used twice and names that are taken are marked and stop
  the rename; swaps and chains are renamed safely through temporary
  names. *One by One* asks for each name as before.
- The retro theme now shows its text in a Topaz-style pixel font like
  RO on the Amiga: Workbench by Jens Kutílek (SIL Open Font License 1.1),
  bundled with the app and credited in the About panel. If it can't be
  loaded, the theme falls back to the system's monospaced font.
- German: the Volumes page is called *Laufwerke*.

## 1.1.1 – 2026-12-10

- Status messages, the information bar and the progress window in German
  when RO runs in German (system language, or *Language* in the settings),
  as are the questions RO asks and the INFO, DISK, BYTES and FIT texts.
  The retro theme's Amiga dates stay English, as on the Amiga.

## 1.1.0 – 2026-12-10

- Retro theme: dates and times as RO showed them on the Amiga – "24.Nov 95"
  and "18:56:00" in the lists, "Friday 24-Nov-95 18:56" in the status bar.
- Updates: *RO › Check for Updates…* finds a newer release on GitHub and
  installs it with *Install and Relaunch* – downloaded, checked (RO, the
  announced version, a valid signature of the same team), swapped in for
  the running copy once RO has quit, and started again. RO also looks once
  a day at start (*Check for Updates Automatically*, on by default).
- Retro theme: a Workbench title bar of its own – blue while the window is
  active, grey otherwise, with the close gadget on the left and the zoom and
  depth gadgets on the right (depth sends the window to the Dock). Drag the
  title to move the window, double-click it to zoom. Zoom fills the screen
  above the Dock and, when the window already does, goes back to its size
  before. The gadgets are AppKit
  views, since SwiftUI buttons get no clicks in the title bar area.
- Website: German screenshots on the German page, English ones on the
  English page; `scripts/screenshots.sh` makes them all.

## 1.0.0 – 2026-12-10

The first stable release, after a run through every function of the app.

- Retro theme closer to RO on the Amiga, with colours measured from an
  original screenshot: the active information bar in MUI's "Fillback"
  raster with black text, a frame around the active listview, black
  directory names with RO's drawer image in the size column, a drive image
  on the Volumes page, black button labels and a light grey status bar.
- Listviews without icons start names at the left edge; the size column
  fits "999 bytes".
- Extracting archives (UNARC): the default commands put the target
  directory in quotes – a target with a space in its name extracted into
  the wrong directory – and keep files that are already there instead of
  overwriting them. ZIP files are extracted with `tar` (bsdtar), which
  restores Finder metadata like `ditto`. A config that still has the old
  default commands gets the new ones when it is loaded.
- Listviews also update when a file in them changes (size, date, tags,
  permissions), not only when entries come and go – e.g. while another app
  writes a file.
- A command that starts a background process (`server &`) is done when the
  shell is; RO no longer waits for the background process.
- SETDATE suggests the date on disk.
- ⌘⌥⌫ deletes permanently reliably (the ⌥ comes from the key press).
- The path field shows the pane's directory again when you leave it
  without Return.
- BYTES and INFO say "1 file", not "1 files".
- CI: a test that could wait forever on a runner with few cores no longer
  does.
- Closing the main window with *Ask before quitting* on: *Cancel* no
  longer brings the question back again and again; the window stays.
- Settings: Save, Use and Cancel close the window, as in RO-Prefs; Esc is
  Cancel.
- Settings › Switches › Language: English or German whatever the system's
  language is, or the system's; it changes when RO is restarted.
- Free for everyone, at work too: the licence is now PolyForm Shield 1.0.0
  instead of PolyForm Noncommercial; no commercial license any more. Not to
  be sold or offered as a competing product. A coffee is welcome:
  <https://buymeacoffee.com/rummeyer>.
- Copying a folder whose contents cannot be read now reports an error
  instead of silently creating an empty copy.
- Error messages from file operations (e.g. "… already exists") are shown
  as such in the status bar instead of a generic system message.
- A directory refresh while changing directories no longer takes the
  listview back to the previous directory.
- Unit tests for the app (hosted in RO) next to the ROCore tests; CI runs
  both.

## 0.9.0 – 2026-12-09

The first release: RO's feature set on macOS, before 1.0.

- Two listviews with Directory, Buffers and Volumes pages, information
  bars, path fields with completion, drive buttons, banks of 3 × 8
  command buttons and a status bar with clock.
- Copy, move, delete (to the Trash), rename, duplicate, make directory,
  touch, set date, permissions and Finder tags – with progress, cancel,
  background operation and overwrite policies.
- Shell commands with RO's `%` placeholders and `&` flags, filetypes by
  name pattern and magic bytes, archive types, user menu, hot keys and
  hot directories.
- Settings window (RO-Prefs) with Save / Use / Cancel; the config is a
  JSON file with a JSON Schema.
- Modern and retro (MUI) theme; English and German.
- Amiga-style selection: dragging up or down selects, dragging sideways
  starts drag & drop.
- Manual in the app (*Help › RO Help*) and in the README.
- Free for private use (PolyForm Noncommercial 1.0.0); commercial
  license 20 € per user plus VAT.

Signed with Developer ID and notarized by Apple.
