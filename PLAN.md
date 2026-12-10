# macOS-RO: plan

A native macOS file manager in the spirit of **RO**, the MUI file manager for
AmigaOS (1994–1996, source: https://github.com/rummeyer/amiga-RO). This is a
**rewrite, not a port**: RO's 10,500 lines of SAS/C are wired to MUI (≈1,400
MUI references), dos.library, ARexx, XPK and ARCHandler, none of which exist on
macOS. What carries over is the *design*: two directory panes, a source/target
model, a bank of freely programmable buttons, filetype actions and hotdirs.
The config becomes JSON instead of RO's line format.

Reference material from the original is in [`reference/`](reference/):

| File | What |
|---|---|
| `screenshot-main.png` | The main window: two panes with Directory/Buffers/Volumes tabs, info bar, path field, drive buttons, 3×8 command buttons, status bar |
| `screenshot-prefs.png` | The prefs program |
| `RO.prefs.default` | The default config: filetypes, variables, buttons, drives, hotdirs, hotkeys |
| `RO.guide.english.txt` | The full manual (AmigaGuide markup): every function, variable, `%`/`&` parameter, the ARexx port |

---

## 1. Goal

A small, fast, keyboard-friendly two-pane file manager for macOS that *feels*
like RO:

- Left and right pane; one is **active** (source), the other the **target**.
- Every operation works on the selected entries of the active pane, towards the
  other pane.
- A **button bank** (3 × 8, several banks) where each button is either an
  internal function (`COPY`, `DELETE`, …) or a shell command with placeholders
  (`open -a Preview %f`).
- **Filetypes**: double-click a file → the action configured for its type
  (by name pattern and/or magic bytes), falling back to the macOS default app.
- **Drive buttons / hotdirs** for fast access, a **path history** (Buffers),
  a **Volumes** list.
- Configured in a **JSON file** (`config.json`) with the same content as
  `RO.prefs`, editable by hand and later through a settings window.

### Not goals (v1)

- No App Store build (needs full disk access, runs arbitrary commands →
  no sandbox). Distributed as a signed + notarized app or simply built locally.
- No ARexx. Scripting comes later via AppleScript/App Intents or a URL scheme
  (done: App Intents and `ro://` links, Manual › Scripting).
- No XPK / PowerPacker / ARCHandler. Archives are handled by external tools
  (`ditto`, `tar`, `unzip`, `7z`) via buttons/archive types.
- No Amiga-specific functions (Reboot, Relabel, Assign, CopyDev, Icon `.info`).

---

## 2. Concept mapping: Amiga → macOS

| RO / AmigaOS | macOS-RO |
|---|---|
| MUI window, register groups, listviews | SwiftUI window; `Table` per pane (or `NSTableView` via `NSViewRepresentable` if `Table` is too slow for 10k+ entries) |
| Register: Directory / Buffers / Volumes | Segmented control above each pane with the same three pages |
| Info text field (free %, KB, selection summary; click = Parent) | Same: `URLResourceValues.volumeAvailableCapacityForImportantUsage`, selection count/bytes; click goes to parent |
| Path gadget with name completion (`SYS:Devs/DOS` → `System:Devs/DOSDrivers`) | Path field with completion of the last component, `~` expansion, `..` resolution |
| Drive buttons (`DF0:`, `DH0:`, `RAM:`) | Drive buttons from config; defaults: `/`, `~`, `~/Desktop`, `~/Downloads`, `~/Documents`, `/Applications`, `/Volumes`, iCloud Drive |
| Volumes listview (mounted volumes) | `FileManager.mountedVolumeURLs` + `NSWorkspace` mount/unmount notifications |
| Buffers (path history) | Per-window history of visited paths, size from `HISTORY` |
| Command buttons, 5 banks × 24 | Same grid; bank switch by clicking the status bar or ⌥⇥ |
| Underscore hotkey in button text (`_Copy`) | Keyboard shortcut: the marked letter (without modifier when the pane has focus, like RO) |
| HotKeys (global commodity hotkeys) | App-local shortcuts; with `"global": true` system-wide via Carbon `RegisterEventHotKey` (no Accessibility needed) ✅ |
| HotDirs 1–10 | ⌘1 … ⌘0 load a configured directory into the active pane |
| User menus (MENU) | A "User" menu in the menu bar |
| Datatypes / MultiView | Quick Look (`QLPreviewPanel`, space bar), `NSWorkspace.open` |
| Shell commands, `Run`, `Execute`, output in `CON:` window | `Process` with `/bin/zsh -lc`; output in an output sheet/console window (`OUTPUT` variable → on/off/auto) |
| Filenote (comment) | **Finder tags** (`URLResourceValues.tagNames`): visible in Finder, Spotlight and Files on iPhone; a "Tags" column in the panes |
| Protection bits `rwed` / `hsparwed` | POSIX permissions + the "locked" flag (`URLResourceValues.isUserImmutable`) |
| Delete | **Move to Trash** by default (`FileManager.trashItem`); real delete only with a config switch / ⌥ |
| Copy with `COPYDATE`/`COPYFLAGS`/`COPYNOTE` | `copyfile(3)` with `COPYFILE_ALL` (+ `COPYFILE_CLONE` on APFS) keeps dates, permissions, xattrs, tags |
| Progress window, close = abort, iconify = background | Progress sheet with Cancel; "Continue in background" moves it to a small activity indicator |
| AppIcon (drop files on the icon) | Dock icon drop → filetype action (`application(_:open:)`) |
| Locale catalogs (en/de/fr/sv) | String Catalog (`Localizable.xcstrings`), English + German first |
| `RO.prefs` in `S:` / `ENV:` | `~/Library/Application Support/RO/config.json` (created from defaults on first run) |

---

## 3. Architecture

```
macOS-RO/
├── RO/                    Xcode app target "RO" (SwiftUI, macOS 26+)
│   ├── ROApp.swift        @main, window, menus, commands
│   ├── Views/             PaneView, InfoBar, PathField, DriveBar, ButtonBank, StatusBar, OutputView, ProgressSheet
│   └── Platform/          QuickLook, Trash, NSWorkspace, global hotkeys, dock drop
└── ROCore/                Swift package, no UI, unit-tested with `swift test`
    ├── Config/            Codable config types, load/save JSON, defaults, validation
    ├── Model/             Entry, Pane (path, entries, selection, sort), Workspace (two panes, active side)
    ├── FileTypes/         pattern (Amiga `#?` and shell globs) + magic-byte matcher
    ├── Commands/          placeholder expansion (%f %F %n %N %p %P %t %T %s %S %d %D %r %R, &b &c &C &d &r &R &w)
    ├── Functions/         registry: name → async operation on a Workspace (COPY, MOVE, DELETE, …)
    └── FileOps/           copy/move/delete with progress, cancellation, overwrite policy
```

Why the split: everything that decides *what* happens (config, matching,
placeholder expansion, function semantics) lives in `ROCore` and is testable
without a UI. The app only displays and wires input to it.

Key decisions:

- **App name "RO"** (dock, menu bar, bundle ID `com.rummeyer.RO`); the
  repository stays `macOS-RO`.
- **Swift 6, SwiftUI, macOS 26 (Tahoe) minimum, Xcode 26.** Newest SwiftUI
  only (`Table`, `@Observable`, the Liquid Glass design), no availability
  checks for older systems. Structured concurrency for file operations.
- **Look:** the standard macOS 26 look (light/dark) with RO's layout. A
  **retro theme** (Amiga grey/blue, white/black/orange pens, a Topaz-style
  pixel font) can be switched on in the settings (`general.theme`); built in
  M6. Views take colours and fonts from a `Theme` value, never hard-coded,
  so the retro theme needs no second set of views. The original Topaz font
  belongs to the Amiga ROMs: use a freely licensed look-alike and check its
  licence before bundling it. Bundled: Workbench by Jens Kutílek (SIL OFL
  1.1, `RO/Resources/Fonts/`).
- **Model:** `@Observable final class Pane { url, entries, selection, sort, page }`,
  `@Observable final class Workspace { left, right, active }`. Directory loads
  via `FileManager.contentsOfDirectory(at:includingPropertiesForKeys:)` with the
  needed resource keys prefetched; refresh on change via `DispatchSource` file
  system events (or FSEvents) on the visible directory.
- **File operations** run as `Task`s with a progress stream (`AsyncStream`),
  cancellable; one operation at a time per pane like RO, queued otherwise.
- **Commands** run through `/bin/zsh -lc "<expanded>"` so the user's `PATH`
  works; working directory from `&c`/`&C`; output captured to the output view.
  Placeholders are **shell-quoted** in the quoted variants (`%f`), raw in the
  unquoted ones (`%F`) — exactly RO's semantics.
- **Config format: JSON**, read and written with `Codable`
  (`JSONEncoder` with `.prettyPrinted, .sortedKeys` so hand edits and diffs
  stay readable). Every field is optional with a default, so a config that
  lacks a newer field still loads; unknown keys are ignored. Invalid JSON →
  the app keeps the last good config and shows the error with line/column.

---

## 4. Config (`config.json`)

The content of `RO.prefs` (see `reference/RO.prefs.default`), as JSON. Path:
`~/Library/Application Support/RO/config.json`, written from the
built-in defaults on first launch. Shortened example of the default:

```json
{
  "version": 1,
  "general": {
    "quitVerify": true,
    "history": 50,
    "showHidden": false,
    "output": "auto",
    "completed": "flash",
    "driveButtons": "normal",
    "theme": "modern"
  },
  "copy": { "keepDates": true, "keepAttributes": true, "verify": false, "checkFit": true, "overwrite": "verify" },
  "delete": { "toTrash": true, "verify": true },
  "panes": {
    "left":  { "load": "~",           "page": "directory", "first": "dirs", "sort": "name", "order": "ascending", "columns": ["name", "size", "date", "time", "tags"] },
    "right": { "load": "~/Downloads", "page": "directory", "first": "dirs", "sort": "name", "order": "ascending", "columns": ["name", "size", "date", "time", "tags"] }
  },
  "fileTypes": {
    "text":    "open -t %f",
    "binary":  "qlmanage -p %f >/dev/null 2>&1",
    "default": "open %f",
    "custom": [
      { "pattern": "*",      "magic": "%PDF", "name": "PDF Document",   "action": "open -a Preview %f" },
      { "pattern": "*.md",   "magic": "",     "name": "Markdown",       "action": "open -a 'Visual Studio Code' %f" },
      { "pattern": "*.mod",  "magic": "",     "name": "Tracker Module", "action": "open -a OpenMPT %f" }
    ]
  },
  "archiveTypes": [
    { "pattern": "*.zip",    "name": "ZIP",    "list": "unzip -l %f", "extract": "ditto -x -k %f %T &C &R" },
    { "pattern": "*.tar.gz", "name": "tar.gz", "list": "tar tzf %f",  "extract": "tar xzf %f -C %T &R" },
    { "pattern": "*.lha",    "name": "LhA",    "list": "lha l %f",    "extract": "lha x %f &C &R" }
  ],
  "drives": [
    { "label": "/",      "path": "/" },
    { "label": "Home",   "path": "~" },
    { "label": "Desk",   "path": "~/Desktop" },
    { "label": "Down",   "path": "~/Downloads" },
    { "label": "Docs",   "path": "~/Documents" },
    { "label": "Apps",   "path": "/Applications" },
    { "label": "Vol",    "path": "/Volumes" },
    { "label": "iCloud", "path": "~/Library/Mobile Documents/com~apple~CloudDocs" }
  ],
  "hotDirs": ["~/Work"],
  "buffers": [],
  "menu": [ { "label": "Terminal here", "command": "open -a Terminal %P" } ],
  "hotKeys": [ { "key": "cmd+shift+t", "command": "open -a Terminal %P" } ],
  "banks": [
    [
      { "label": "Read",    "command": "open -t %f" },
      { "label": "Run",     "command": "open %f" },
      { "label": "_Delete", "function": "delete" },
      { "label": "_Move",   "function": "move" },
      { "label": "_Copy",   "function": "copy" },
      { "label": "_Bytes",  "function": "bytes" },
      { "label": "All",     "function": "all" },
      { "label": "Arc",     "command": "zip -r %R %n &c &r" },
      { "label": "View",    "function": "quicklook" },
      { "label": "_Edit",   "command": "open -t %f" },
      { "label": "Term",    "command": "open -a Terminal %P" }
    ]
  ]
}
```

Rules:

- **Buttons:** `banks` is a list of banks, each a list of up to 24 buttons
  (3 × 8, filled row by row). A button has `label` and either `function`
  (internal, §5) or `command` (shell, with placeholders); `null` = empty slot.
  `_` in the label marks the shortcut letter, as in RO.
- **Placeholders** in commands keep RO's syntax (`%f %F %n %N %p %P %t %T
  %s %S %d %D %r %R`, `&b &c &C &d &r &R &w`, `%%`, `&&`), so the manual in
  `reference/` stays valid.
- **Patterns:** shell globs (`*.zip`, `*.{jpg,png}`); Amiga patterns
  (`#?`, `(a|b)`) are accepted too. **Magic:** ASCII with `?` wildcards, or
  `$` + hex (`$424D`), as in RO.
- **Enums** are lowercase strings (`"overwrite": "always" | "never" | "older" | "verify"`).
- `RO.prefs` variables without a macOS meaning (`FLUSHMEMORY`, `CREATEICONS`,
  `CLOCKPRI`, `COPYBUF`, `MIDDLEMOUSE`, `TEMPDIR`, …) are dropped.
- A JSON Schema (`config.schema.json`, generated from the types or written by
  hand) ships with the app, so editors like VS Code validate and complete the
  file (`"$schema"` key at the top).
- Optional later: a one-time importer for an old `RO.prefs` (buttons, drives,
  hotdirs, filetypes) – nice to have, not needed.

---

## 5. Functions: keep, adapt, drop

Internal functions from RO (see `reference/RO.guide.english.txt`, nodes
`About` … `Volumes`):

| RO function | macOS-RO | Notes |
|---|---|---|
| ACTION | keep | Filetype action on each selected file |
| ALL / NONE / TOGGLE | keep | Select all / none / invert |
| BYNAME (Pattern) | keep | Select by pattern (Amiga or glob) |
| UPDATE | keep | Select files that are newer than / missing in the target |
| BYTES | keep | Sum size of selection (recursive) into the info bar |
| FIT | keep | Does the selection fit on the target volume? |
| COPY / COPYAS | keep | `copyfile`, overwrite policy, progress |
| MOVE / MOVEAS | keep | `rename(2)` on same volume, else copy + delete |
| DELETE | adapt | Trash by default (`DELTRASH`), confirm per `DELVERIFY` |
| RENAME | keep | Inline rename or requester per file |
| DUP | keep | Duplicate in place ("name copy") |
| MAKEDIR (+ load) | keep | New folder, optionally enter it |
| TOUCH / SETDATE | keep | Set modification date / create empty file |
| NOTE (Comment) | adapt → TAGS | Edit Finder tags of the selection (add/remove, with the system's tag colours); `note` is accepted as an alias in the config |
| PROTECT | adapt | POSIX permissions + locked flag |
| INFO | adapt | Show info sheet (size, dates, kind, permissions, UTI) or open Finder's Get Info |
| DISK | adapt | Volume info: name, format, capacity, free |
| CHANGE | keep | Change sort of the active pane |
| PARENT / ROOT / RELOAD (+ L/R variants) | keep | Root = `/` or volume root |
| CURRENT | keep | Load the app's working dir / last dir |
| LCOPY / LSWAP / LFOLD | keep | Copy active path to other pane, swap panes, collapse a pane |
| LEFT / RIGHT (Active) | keep | Activate a pane |
| DIRECTORY / BUFFERS / VOLUMES | keep | Switch pane page |
| LISTARC / UNARC | keep | Via ARCHIVETYPE commands |
| HELP / ABOUT / QUIT | keep | Help opens the bundled manual |
| QUICKLOOK | new | Quick Look selection |
| TERMINAL | new | Open Terminal (or iTerm) at the active path |
| REVEAL | new | Reveal selection in Finder |
| EXPAND / SHRINK | drop | ARCHandler paths |
| ASSIGN | drop | Replaced by hotdirs/drive buttons |
| COPYDEV | drop | Device copy |
| ICON | drop | `.info` files |
| RELABEL | drop (maybe later: rename volume) | |
| REBOOT | drop | |

---

## 6. Milestones

Each milestone ends with something runnable. Write `ROCore` tests first where
logic is involved.

**M0 – Skeleton (½ day) ✅**
Xcode project `RO` (app, macOS 26) + local Swift package `ROCore`
(library + test target). App opens one window with two empty panes.
`swift test` in `ROCore/` runs. CI: GitHub Actions `macos-latest` running
`swift test` and `xcodebuild build`.

**M1 – Two panes that browse ✅**
`Pane` model, directory loading, `Table` with name/size/date columns,
double-click on folder enters it, ⌫/⌘↑ = parent, path field (enter path,
`~`, completion), info bar (free space; selection summary), active pane
highlighted, ⇥ switches active pane (RO used the backtick key). Sorting
(dirs first). Hidden files toggle.
*Done when:* you can navigate the whole disk in both panes with the keyboard.

**M2 – Config + buttons + drives ✅**
`ROCore/Config`: `Codable` types for the whole `config.json` (§4),
defaults, load/save, tests for: missing fields → defaults, unknown keys
ignored, invalid JSON → readable error, round trip load → save → load. Default config written on first launch. Drive bar,
button grid with banks, underscore shortcuts, status bar (clock, bank).
Buttons with `FUNCTION` call stubs that log.
*Done when:* editing `config.json` and pressing "Reload config" changes buttons
and drives.

**M3 – File operations ✅**
`FileOps`: copy, move, delete-to-trash, rename, makedir, dup, touch — with
progress, cancel, overwrite policy (`OVERWRITE`), errors per file with
"skip / retry / abort". Drag & drop between panes (copy; ⌥ = move) and from/to
Finder. Auto-refresh of panes on file system changes.
*Done when:* COPY/MOVE/DELETE of a large folder tree works, can be cancelled,
and nothing is lost on error.

**M4 – Commands + filetypes ✅**
Placeholder expansion (`%f … %R`, `&b … &w`) with exhaustive tests,
`%r`/`%R` string requesters, `Process` runner, output window. Filetype
matching (pattern + magic), ACTION on double-click, Quick Look on space,
ARCHIVETYPE list/extract (LISTARC/UNARC).
*Done when:* the default buttons (Read, Run, Arc, Edit, Term) work on a
multi-selection.

**M5 – The rest of the functions + pages ✅**
Selection functions (ALL, NONE, TOGGLE, BYNAME, UPDATE), BYTES, FIT, INFO,
DISK, PROTECT, TAGS, SETDATE, CHANGE, LCOPY, LSWAP, LFOLD; Buffers page (path
history), Volumes page (live), hotdirs (⌘1…⌘0), user menu.
*Done when:* every "keep"/"adapt" row in §5 is implemented.

**M6 – Settings window + polish ✅**
Settings window writing `config.json` (buttons editor with drag-to-reorder,
filetypes, drives, variables), retro theme, German localisation, app icon,
dock-drop, "Open with RO" for folders, signing + notarization script, README with
screenshots.

**Later:** ~~global hotkeys~~ ✅, ~~App Intents (replacement for the ARexx
port: `LOAD side dir`, `PATH side`, `GETENTRY`, `COMMAND`, `FUNCTION`) and
`ro://` links~~ ✅ (no AppleScript dictionary: AppleScript runs shortcuts),
tabs per pane, FTP/SFTP via `rclone`?, ~~archive browsing as folders~~ ✅.

---

## 7. Risks and how to handle them

| Risk | Handling |
|---|---|
| Permissions: Desktop/Documents/Downloads/external drives prompt (TCC) | No sandbox; ask the user to grant Full Disk Access once; handle "operation not permitted" gracefully in the pane |
| `Table` slow for huge folders | Prefetch resource keys, load off the main actor, diff updates; fall back to `NSTableView` if needed |
| Destructive operations | Trash by default, confirmations, never overwrite without policy, tests for move across volumes |
| Shell injection via filenames | Quoted placeholders always escape with single quotes (`'…'\''…'`); tests with spaces, quotes, `$`, newlines |
| iCloud placeholders (`.icloud` files, dataless) | Show as cloud entries; copy triggers download (`startDownloadingUbiquitousItem`) |
| Packages (`.app`, `.photoslibrary`) | Treat as files by default (double-click opens), ⌥-double-click enters |

---

## 8. Decisions (07.12.2026)

| Question | Decision |
|---|---|
| App name | **RO** (bundle ID `com.rummeyer.RO`); repository stays `macOS-RO` |
| Look | **Modern macOS look**, **retro Amiga theme** as an option in the settings (M6) |
| Filenotes (NOTE) | **Finder tags**, function `TAGS` (alias `NOTE`), "Tags" column |
| Minimum macOS | **macOS 26 Tahoe**, Xcode 26 |
| Rights and licence | Rummeyer Consulting GmbH; **PolyForm Shield 1.0.0** (`LICENSE`): free for everyone, also at work, not to be sold or offered as a competing product; donations via Buy Me a Coffee. `reference/` stays MIT (from amiga-RO) |

---

## 9. Getting started on the Mac

1. Install Xcode 26 or newer (App Store), then `xcode-select --install`.
   The Mac needs macOS 26 Tahoe.
2. `git clone git@github.com:rummeyer/macOS-RO.git && cd macOS-RO`
3. Start with **M0**: in Xcode *File › New › Project › macOS › App*
   (SwiftUI, Swift, no tests, no Core Data), product name `RO`, organisation
   identifier `com.rummeyer`, save into the
   repo root; then *File › New › Package* `ROCore` into the repo and add it to
   the app target (*Frameworks, Libraries…* → `ROCore`).
   Or let Claude Code do it: open the folder in Claude Code on the Mac and say
   "Start with M0 from PLAN.md".
4. Turn off App Sandbox in *Signing & Capabilities* (file manager needs the
   whole disk); keep Hardened Runtime on.
5. `cd ROCore && swift test` must pass before every commit.
