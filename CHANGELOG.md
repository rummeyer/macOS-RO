# Changelog

## Unreleased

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
