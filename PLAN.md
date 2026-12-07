# macOS-RO: plan

A native macOS file manager in the spirit of **RO**, the MUI file manager for
AmigaOS (1994–1996, source: https://github.com/rummeyer/amiga-RO). This is a
**rewrite, not a port**: RO's 10,500 lines of SAS/C are wired to MUI (≈1,400
MUI references), dos.library, ARexx, XPK and ARCHandler, none of which exist on
macOS. What carries over is the *design*: two directory panes, a source/target
model, a bank of freely programmable buttons, filetype actions, hotdirs and a
plain-text config.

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
- Configured in a **plain-text file** close to `RO.prefs`, editable by hand
  and later through a settings window.

### Not goals (v1)

- No App Store build (needs full disk access, runs arbitrary commands →
  no sandbox). Distributed as a signed + notarized app or simply built locally.
- No ARexx. Scripting comes later via AppleScript/App Intents or a URL scheme.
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
| HotKeys (global commodity hotkeys) | v1: app-local shortcuts. Later: global hotkey via `NSEvent.addGlobalMonitorForEvents` (needs Accessibility) |
| HotDirs 1–10 | ⌘1 … ⌘0 load a configured directory into the active pane |
| User menus (MENU) | A "User" menu in the menu bar |
| Datatypes / MultiView | Quick Look (`QLPreviewPanel`, space bar), `NSWorkspace.open` |
| Shell commands, `Run`, `Execute`, output in `CON:` window | `Process` with `/bin/zsh -lc`; output in an output sheet/console window (`OUTPUT` variable → on/off/auto) |
| Filenote (comment) | Finder comment (`kMDItemFinderComment` via AppleScript or `xattr com.apple.metadata:kMDItemFinderComment`) – or Finder tags |
| Protection bits `rwed` / `hsparwed` | POSIX permissions + the "locked" flag (`URLResourceValues.isUserImmutable`) |
| Delete | **Move to Trash** by default (`FileManager.trashItem`); real delete only with a config switch / ⌥ |
| Copy with `COPYDATE`/`COPYFLAGS`/`COPYNOTE` | `copyfile(3)` with `COPYFILE_ALL` (+ `COPYFILE_CLONE` on APFS) keeps dates, permissions, xattrs, tags |
| Progress window, close = abort, iconify = background | Progress sheet with Cancel; "Continue in background" moves it to a small activity indicator |
| AppIcon (drop files on the icon) | Dock icon drop → filetype action (`application(_:open:)`) |
| Locale catalogs (en/de/fr/sv) | String Catalog (`Localizable.xcstrings`), English + German first |
| `RO.prefs` in `S:` / `ENV:` | `~/Library/Application Support/macOS-RO/RO.prefs` (created from defaults on first run) |

---

## 3. Architecture

```
macOS-RO/
├── ROApp/                 Xcode app target (SwiftUI, macOS 14+)
│   ├── ROApp.swift        @main, window, menus, commands
│   ├── Views/             PaneView, InfoBar, PathField, DriveBar, ButtonBank, StatusBar, OutputView, ProgressSheet
│   └── Platform/          QuickLook, Trash, NSWorkspace, global hotkeys, dock drop
└── ROCore/                Swift package, no UI, unit-tested with `swift test`
    ├── Config/            RO.prefs tokenizer + parser + writer, defaults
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

- **Swift 6, SwiftUI, macOS 14 (Sonoma) minimum.** `Table`, `@Observable`,
  structured concurrency for file operations.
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
- **Config format:** keep RO's line format (`KEYWORD args…`, `;` comments,
  quoted strings) so `RO.prefs` stays readable and the old file is a guide.
  Unknown/Amiga-only keywords are ignored with a warning, not an error.

---

## 4. Config (RO.prefs for macOS)

Same keywords; macOS defaults. Example of what the shipped default becomes:

```
; Filetypes
FILETYPE    ASCII      "open -t %f"
FILETYPE    BINARY     "qlmanage -p %f >/dev/null 2>&1"
FILETYPE    DEFAULT    "open %f"

; CUSTOMTYPE  pattern    magic           description         action
CUSTOMTYPE  "#?"       "%PDF"          "PDF Document"      "open -a Preview %f"
CUSTOMTYPE  "#?.md"    ""              "Markdown"          "open -a 'Visual Studio Code' %f"
CUSTOMTYPE  "#?.mod"   ""              "Tracker Module"    "open -a OpenMPT %f"

; ARCHIVETYPE pattern  magic  description  list-command  extract-command
ARCHIVETYPE "#?.zip"   ""     "ZIP"        "unzip -l %f" "ditto -x -k %f %T &C &R"
ARCHIVETYPE "#?.tar.gz" ""    "tar.gz"     "tar tzf %f"  "tar xzf %f -C %T &R"
ARCHIVETYPE "#?.lha"   ""     "LhA"        "lha l %f"    "lha x %f &C &R"

VARIABLE  DELVERIFY     "ON"
VARIABLE  DELTRASH      "ON"          ; new: Delete moves to Trash
VARIABLE  OVERWRITE     "VERIFY"      ; ALWAYS | NEVER | OLDER | VERIFY
VARIABLE  SORTLEFT      "Name"        ; Name | Size | Date | Type
VARIABLE  FIRSTLEFT     "Dirs"        ; Dirs | Files | Mixed
VARIABLE  FORMATLEFT    "NSDT"        ; columns: N name, S size, P permissions, D date, T time, C comment/tags
VARIABLE  HISTORY       "50"
VARIABLE  SHOWHIDDEN    "OFF"         ; new
VARIABLE  OUTPUT        "AUTO"        ; ON | OFF | AUTO (show output only if the command printed something)

DRIVE   1  "/"      "/"
DRIVE   2  "Home"   "~"
DRIVE   3  "Desk"   "~/Desktop"
DRIVE   4  "Down"   "~/Downloads"
DRIVE   5  "Docs"   "~/Documents"
DRIVE   6  "Apps"   "/Applications"
DRIVE   7  "Vol"    "/Volumes"
DRIVE   8  "iCloud" "~/Library/Mobile Documents/com~apple~CloudDocs"

HOTDIR  1  "~/Work"

BUTTON  1  COMMAND   "Read"     "open -t %f"
BUTTON  2  COMMAND   "Run"      "open %f"
BUTTON  3  FUNCTION  "_Delete"  DELETE
BUTTON  4  FUNCTION  "_Move"    MOVE
BUTTON  5  FUNCTION  "_Copy"    COPY
BUTTON  6  FUNCTION  "_Bytes"   BYTES
BUTTON  7  FUNCTION  "All"      ALL
BUTTON  8  COMMAND   "Arc"      "zip -r %R %n &c &r"
BUTTON  9  FUNCTION  "View"     QUICKLOOK  ; new
BUTTON 10  COMMAND   "_Edit"    "open -t %f"
BUTTON 11  COMMAND   "Term"     "open -a Terminal %P"
...
```

Pattern syntax: accept Amiga patterns (`#?`, `?`, `(a|b)`, `~`) *and* plain
shell globs (`*.zip`), so old configs read naturally. Magic: as in RO, ASCII
with `?` wildcards or `$` + hex (`$424D`).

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
| NOTE (Comment) | adapt | Finder comment, or Finder tags (decide, §8) |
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

**M0 – Skeleton (½ day)**
Xcode project `macOS-RO` (app, macOS 14) + local Swift package `ROCore`
(library + test target). App opens one window with two empty panes.
`swift test` in `ROCore/` runs. CI: GitHub Actions `macos-latest` running
`swift test` and `xcodebuild build`.

**M1 – Two panes that browse**
`Pane` model, directory loading, `Table` with name/size/date columns,
double-click on folder enters it, ⌫/⌘↑ = parent, path field (enter path,
`~`, completion), info bar (free space; selection summary), active pane
highlighted, ⇥ switches active pane (RO used the backtick key). Sorting
(dirs first). Hidden files toggle.
*Done when:* you can navigate the whole disk in both panes with the keyboard.

**M2 – Config + buttons + drives**
`ROCore/Config`: tokenizer, parser for `VARIABLE`, `BUTTON`, `DRIVE`,
`HOTDIR`, `FILETYPE`, `CUSTOMTYPE`, `ARCHIVETYPE`, `MENU`, `BUFFER`,
`HOTKEY` (parse only). Default config written on first launch. Drive bar,
button grid with banks, underscore shortcuts, status bar (clock, bank).
Buttons with `FUNCTION` call stubs that log.
*Done when:* editing `RO.prefs` and pressing "Reload config" changes buttons
and drives.

**M3 – File operations**
`FileOps`: copy, move, delete-to-trash, rename, makedir, dup, touch — with
progress, cancel, overwrite policy (`OVERWRITE`), errors per file with
"skip / retry / abort". Drag & drop between panes (copy; ⌥ = move) and from/to
Finder. Auto-refresh of panes on file system changes.
*Done when:* COPY/MOVE/DELETE of a large folder tree works, can be cancelled,
and nothing is lost on error.

**M4 – Commands + filetypes**
Placeholder expansion (`%f … %R`, `&b … &w`) with exhaustive tests,
`%r`/`%R` string requesters, `Process` runner, output window. Filetype
matching (pattern + magic), ACTION on double-click, Quick Look on space,
ARCHIVETYPE list/extract (LISTARC/UNARC).
*Done when:* the default buttons (Read, Run, Arc, Edit, Term) work on a
multi-selection.

**M5 – The rest of the functions + pages**
Selection functions (ALL, NONE, TOGGLE, BYNAME, UPDATE), BYTES, FIT, INFO,
DISK, PROTECT, NOTE, SETDATE, CHANGE, LCOPY, LSWAP, LFOLD; Buffers page (path
history), Volumes page (live), hotdirs (⌘1…⌘0), user menu.
*Done when:* every "keep"/"adapt" row in §5 is implemented.

**M6 – Settings window + polish**
Settings window writing `RO.prefs` (buttons editor with drag-to-reorder,
filetypes, drives, variables), German localisation, app icon, dock-drop,
"Open with macOS-RO" for folders, signing + notarization script, README with
screenshots.

**Later:** global hotkeys, AppleScript/App Intents (replacement for the ARexx
port: `LOAD side dir`, `PATH side`, `GETENTRY`, `COMMAND`, `FUNCTION`),
tabs per pane, FTP/SFTP via `rclone`?, archive browsing as folders.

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

## 8. Open questions (decide on the Mac)

1. **Name** of the app: "RO", "macOS-RO", something new?
2. **Look:** modern macOS look with RO's layout — or a retro skin (Amiga
   grey/blue, Topaz-like font) as an option?
3. **NOTE:** Finder comments (closest to Amiga filenotes) or Finder tags (more
   useful on macOS)?
4. **Licence:** private for now; MIT like the original, or something else if
   it is ever sold?
5. **Minimum macOS:** 14 is assumed; 15 would allow newer SwiftUI APIs.

---

## 9. Getting started on the Mac

1. Install Xcode 16 or newer (App Store), then `xcode-select --install`.
2. `git clone git@github.com:rummeyer/macOS-RO.git && cd macOS-RO`
3. Start with **M0**: in Xcode *File › New › Project › macOS › App*
   (SwiftUI, Swift, no tests, no Core Data), name `macOS-RO`, save into the
   repo root; then *File › New › Package* `ROCore` into the repo and add it to
   the app target (*Frameworks, Libraries…* → `ROCore`).
   Or let Claude Code do it: open the folder in Claude Code on the Mac and say
   "Start with M0 from PLAN.md".
4. Turn off App Sandbox in *Signing & Capabilities* (file manager needs the
   whole disk); keep Hardened Runtime on.
5. `cd ROCore && swift test` must pass before every commit.
