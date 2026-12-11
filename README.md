<h1 align="center"><img src="docs/icon.png" alt="" width="32" height="32" align="absmiddle"> RO for macOS</h1>

<p align="center">
  <a href="https://github.com/rummeyer/macOS-RO/releases"><img src="https://img.shields.io/github/v/release/rummeyer/macOS-RO?label=release" alt="Release"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/licence-PolyForm%20Shield-blue" alt="Licence: PolyForm Shield"></a>
  <a href="https://buymeacoffee.com/rummeyer"><img src="https://img.shields.io/badge/Buy%20Me%20a%20Coffee-ffdd00?logo=buymeacoffee&logoColor=000" alt="Buy Me a Coffee"></a>
  <img src="https://img.shields.io/badge/macOS-26%2B-black" alt="macOS 26+">
  <img src="https://img.shields.io/badge/Swift-6-f05138" alt="Swift 6">
</p>

<p align="center"><b><a href="https://rummeyer.github.io/macOS-RO/">rummeyer.github.io/macOS-RO</a></b></p>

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
- Select by dragging up or down, as on the Amiga; drag sideways for drag
  & drop between the panes and with the Finder (⌥ = move).
- Shell commands with RO's placeholders (`%f %n %p %t %r %R …`, `&c &r &w …`),
  file names always safely quoted, output window.
- Filetypes and archive types (LISTARC / UNARC), select by pattern (shell
  globs and AmigaDOS patterns like `#?.info`), select updates, bytes, fit,
  info, disk, permissions and locked flag, Finder tags (RO's filenotes),
  swap / copy / fold panes, buffers (history) and live volumes page, user
  menu and hot keys.
- Archives as folders: Return enters a zip, tar(.gz/.bz2/.xz) or 7z
  archive read-only; COPY takes files and folders out.
- COMPARE selects in both panes what differs; RENAME with several entries
  selected takes a pattern pair like `IMG_#?.jpg` → `Holiday_#?.jpg`, with
  a live preview.
- Global hot keys, like RO's commodity hotkeys: ⌃⌥R brings RO to the front
  from any app.
- Scripting instead of ARexx: Shortcuts actions (load a directory, get
  paths and selection, select by pattern, run a function or command) and
  `ro://` links.
- **Settings…** (⌘,) is RO Prefs: switches, copy & delete, listviews,
  drives, hot dirs, buttons, filetypes, archives, menu & keys – with
  Save / Use / Cancel like the original.
- The config is a readable JSON file,
  `~/Library/Application Support/RO/config.json`, with a JSON Schema next
  to it so editors validate and complete it.
- Folders: *Open With › RO*; files dropped on the Dock icon get their
  filetype action.
- Updates itself: *RO › Check for Updates…* (and once a day at start)
  finds a new release on GitHub, checks its signature and installs it with
  a relaunch.
- The manual is below and in the app under *Help › RO Help*.

## Amiga looks

*Settings › Switches › Appearance*: *Mac look*, *Classic Amiga* or
*MagicWB Amiga*.

<p align="center">
  <img src="docs/screenshot-retro.png" width="900" alt="RO on macOS – Classic Amiga">
</p>

**Classic Amiga**: Workbench as Kickstart 3.1 shipped it, without MUI –
the four default pens (grey `#AAAAAA`, black, white and blue `#6688BB`)
and the Intuition/GadTools gadgets:

- a Workbench title bar with close, zoom and depth gadgets, blue while
  the window is active;
- *Directory*, *Buffers* and *Volumes* as three buttons, the current page
  pressed in (3.1 has no register tabs);
- the active pane's information bar in solid blue, like an active title
  bar;
- raised listviews with GadTools scrollers: a raised container, a raised
  knob and two arrow buttons with Intuition's stepped arrows;
- the path field as a ridged string gadget, 3D buttons that turn blue
  while pressed, a recessed status bar;
- drawer and drive images, dates like `24.Nov 95 18:56:00`, listviews
  without column titles, and a Topaz-style pixel font (see
  [Credits](#credits)).

<p align="center">
  <img src="docs/screenshot-magicwb.png" width="900" alt="RO on macOS – MagicWB Amiga">
</p>

**MagicWB Amiga**: RO's original MUI look in the official MagicWB
palette – grey `#959595`, dark blue `#3B67A2` with white text, light grey
`#AFAFAF` and pink `#FFA997` for the active list, plus black and white –
with register tabs, MUI's raster on the active information bar and MUI
scrollbars, and MagicWB's own system font **XEN** (XEN/11, each pixel
1.5 points square) – a crisp, easy-to-read pixel font of fixed width.

<!-- manual -->
## Manual

RO is a two-pane file manager for macOS in the spirit of RO, the MUI file
manager for AmigaOS (1994–1996). This manual follows the chapters of the
original RO guide; where the Mac version differs, it says so.


### Contents

1. [Introduction](#introduction)
2. [System requirements and installation](#system-requirements-and-installation)
3. [Main window](#main-window)
4. [Keyboard and mouse](#keyboard-and-mouse)
5. [Menus](#menus)
6. [Configuration](#configuration)
7. [Commands: placeholders and flags](#commands-placeholders-and-flags)
8. [Internal functions](#internal-functions)
9. [Scripting](#scripting)
10. [Differences from RO on the Amiga](#differences-from-ro-on-the-amiga)

### Introduction

RO shows two directories side by side. One side is always **active**: it
is the *source*, the other side is the *target*. You select entries in the
source and press a button – Copy, Move, Delete, Rename, a shell command –
and RO does it, towards the target where that makes sense.

Almost everything is configurable: the buttons, the drive buttons, what a
double-click on a file does (by name pattern and by the first bytes of the
file), archive types, a user menu and hot keys. You do it in the Settings
window – the Mac version of RO-Prefs – or by editing a JSON file.

### System requirements and installation

- macOS 26 or later, Apple silicon or Intel.
- Copy `RO.app` to `/Applications` and start it.

On the first start RO creates its config file
`~/Library/Application Support/RO/config.json` with the defaults, and a
JSON Schema (`config.schema.json`) next to it.

RO is not sandboxed. The first time it opens your Desktop, Documents,
Downloads or an external drive, macOS asks whether RO may access it. If
you'd rather not be asked folder by folder, grant RO *Full Disk Access* in
*System Settings › Privacy & Security*.

**Updates.** *RO › Check for Updates…* looks for a newer release on
GitHub. With *Check for Updates Automatically* (on by default) RO looks
once a day at start and only speaks up when there is one. *Install and
Relaunch* downloads it, checks that it is RO signed by Rummeyer Consulting
GmbH, puts it in place of the running copy and starts it again; RO's folder
(usually `/Applications`) must be writable for you.

### Main window

![The main window](docs/screenshot-modern.png)

From top to bottom: the **pages** (Directory, Buffers, Volumes) and the
**information bar** above each listview, the two **listviews**, the
**path fields**, the **drive buttons**, the **command buttons** and the
**status bar**. The left side is active here – its information bar is
coloured.

#### Pages (the register)

Above each listview you choose what it shows:

- **Directory** – the directory listing, RO's main view.
- **Buffers** – the directories you visited, most recent first (a
  history). Double-click one to load it. Directories from the config's
  `buffers` list are there from the start. How many are kept is set by
  `general.history` (default 50).
- **Volumes** – all mounted volumes: the startup disk, external drives,
  disk images, network shares. Double-click to load one. The list
  updates when a volume is mounted or ejected.

#### Information bar

The bar above each listview shows how full the volume is and how much is
free. As soon as you select something it shows the selection instead:
how many files and directories, and how many bytes.

The information bar of the **active** side is coloured – that is how you
see which side is the source. Clicking into a listview makes that side
active; Tab switches sides.

As in RO, the information bar is also a hidden *Parent* button: click it
to load the parent directory.

#### Listview

Shows the directory: name, size, date, time and Finder tags (the columns
are configurable, see *Listviews*). Directories are shown with a ▸ and
sorted first (configurable). Click a column title to sort by it, click
again to reverse. (The retro theme has no column titles, like RO on the
Amiga; sort with CHANGE or in *Settings › Listviews*.)

- **Select** with click, ⌘-click and ⇧-click, or with the keyboard. As
  on the Amiga, clicking and dragging up or down selects all entries the
  mouse passes.
- **Double-click a directory** to load it.
- **Double-click a file** to run the command of its filetype (see
  *Filetypes*): RO looks at the name and at the first bytes of the file to
  find out what it is.
- **Double-click an archive** (zip, tar, tar.gz, tar.bz2, tar.xz, 7z) to
  look inside it like a directory (see *Archives as folders*).
- **Drag & drop**: drag the selection sideways out of the list – onto
  the other listview to copy it, hold ⌥ to move. You can also drag to and from the Finder and other apps.
- The listview **updates itself** when the directory changes on disk.

You can change the width of the two sides by dragging the divider
between them.

#### Path field

Below each listview is the path of its directory. Type a path and press
Return to load it:

- `~` is your home directory, `~/Music` a directory in it.
- A path without `/` at the start is relative to the current directory;
  `..` goes up.
- The **last part is completed**, as in RO: `~/Doc` loads `~/Documents`,
  `/Appl` loads `/Applications`. Only the last part is completed.
- A path into an archive loads its contents: `~/Downloads/x.zip/docs/`.

#### Archives as folders

Return or a double-click on an archive – zip, tar, tar.gz (tgz),
tar.bz2, tar.xz (txz) or 7z – shows its contents in the listview, like a
directory. RO reads them with the `tar` built into macOS, so nothing
needs to be installed. RO also recognises zip, 7z and tar archives by
their contents when the name doesn't say so – no extension, one macOS
doesn't know (`.apk`, `.cbz`, `.whl`, …) or an archive type such as
`.jar`. Documents that are zip files inside (`.docx`, `.pages`, `.epub`)
stay documents. Inside the archive:

- Directories open with Return or a double-click, ⌫ or a click on the
  information bar goes up – at the archive's top out of it, with the
  archive selected. ROOT goes to the archive's top first.
- The path field shows where you are, e.g. `~/Downloads/x.zip/docs/`,
  and the information bar the archive's name and number of entries.
  Paths in archives are kept in the Buffers page like directories.
- **COPY** and **COPY AS** extract the selected files and folders into
  the other side, with the usual progress, overwrite questions and
  options (*Copy & Delete*). BYTES, FIT, INFO, COMPARE and UPDATE work
  with what the archive lists.
- **Viewing** a file – a double-click, Return, ACTION, Quick Look (Space)
  or a command button such as *Read* – extracts it into a temporary
  folder first and works on that copy.
- The archive is **read-only**: DELETE, MOVE, RENAME, MAKEDIR, DUP,
  TOUCH, SETDATE, PROTECT and TAGS, copying or dropping into it are
  refused with "Archives are read-only" in the status bar. Dragging
  out of an archive is not possible; use COPY.

To get the old behaviour – a double-click on an archive runs its
filetype command – turn off *Enter archives like folders* in *Settings ›
General* (`enterArchives`). ⌥-Return and ⌥-double-click then still enter
an archive, and ACTION always runs the filetype command, LISTARC and
UNARC the archive commands.

#### Drive buttons

The drive buttons load a directory with one click. In **normal** mode
each listview has its own row of drive buttons below its path field, and
a button loads into the listview above it. In **active** mode there is
one row across the window, and a button loads into the active listview.
Set the mode in *Settings › Switches*, the buttons in *Settings ›
Drives*. *Icons on drive buttons* (`driveIcons`) puts the folder's or
volume's icon before each label – the Finder's icon in the Mac look, a
Workbench drawer or drive in the Amiga looks; a button too narrow for
both shows just its label.

#### Command buttons

Below the drive buttons are 3 × 8 command buttons per bank; RO comes
with two banks. They work on the selected entries of the active
listview.

- **Blue** buttons call an *internal function* (see *Internal
  functions*).
- **Black** buttons run a *shell command* (see *Commands*).
- The **underlined letter** is the button's shortcut: press that key
  while a listview has the focus.
- **Drop files on a button** – from a listview or the Finder – to run
  it on exactly those files. A shell command gets them instead of the
  selection; for an internal function (COPY, DELETE, …) the active
  listview loads their folder and selects them first, so they must come
  from one folder.

**Switch banks** by clicking the status bar, with ⌘] and ⌘[ (*View*
menu) or ⌥Tab.

Long operations open a progress window. **Cancel** aborts; **Continue in
Background** hides the window and RO goes on – you can keep working, and
RO tells you when it is done (see *When done in the background*).

#### Status bar

The bar at the bottom shows, centred, what RO is doing or why something
failed, the clock (day, date, time, seconds), the free memory – like the
Workbench memory display of RO's SHOWMEMORY – and the bank number. Clock
and memory are set in *Settings › Switches › Status bar*. Click the bar to
switch to the next bank.

### Keyboard and mouse

While a listview has the focus:

| Key | Does |
|---|---|
| ↑ ↓, ⇧↑ ⇧↓ | move, extend the selection |
| Return | load the directory or archive / run the filetype command of the file (⌥Return: open packages such as `.app` as directories, and archives) |
| ⌫ | parent directory |
| ⌘⌫ | delete (to the Trash; ⌥⌘⌫ deletes permanently) |
| Tab, \` or ^ | switch the active side (the key above Tab, as on the Amiga) |
| Space | Quick Look |
| a letter | the command button with that underlined letter |
| ⌥Tab | next button bank |
| F5 / F6 | copy / move |
| ⌘1 … ⌘0 | hot directories 1–10 |
| ⌘↑ / ⇧⌘↑ | parent / root |
| ⌘R / ⇧⌘R | reload / reload both sides |
| ⌥⌘[ | previous directory (CURRENT) |
| ⇧⌘. | show or hide hidden files |
| ⌘? | this manual |

The *Go* and *Functions* menus show the other shortcuts.

With the mouse: click the information bar for the parent directory,
click the status bar for the next bank, double-click entries in the
Buffers and Volumes pages to load them.

### Menus

- **RO**: *About RO*, *Settings…* (⌘,), *Open Config File* (⌥⌘,) opens
  `config.json` in your text editor, *Reveal Config File in Finder*,
  *Reload Config* (⌥⌘R) loads the file again after you edited it, *Quit*
  (asks first if *Ask before quitting* is on).
- **View**: *Show/Hide Hidden Files*, *Next/Previous Button Bank*.
- **Go**: *Parent*, *Root*, *Home*, *Reload*, *Update All* (both sides),
  *Switch Active Pane*, *Previous Directory* and the **hot directories**
  with ⌘1 … ⌘0.
- **Functions**: the internal functions – copy, move, make directory,
  delete, rename, duplicate, select, compare, info, permissions, tags, date,
  archives, panes, Quick Look, Finder, Terminal.
- **User**: your own menu items and hot keys (see *Menu & Keys*).
- **Window**: *Output* (⇧⌘O), the output of shell commands.
- **Help**: *RO Help* (⌘?) opens this manual.

RO's *Options* menu (copy flags, delete verify, replace mode) is in the
Settings window on the Mac, on the *Copy & Delete* tab.

### Configuration

*RO › Settings…* (⌘,) is the Mac version of RO-Prefs. It has a tab for
every part of the configuration. At the bottom, as in RO-Prefs:

- **Save** writes `config.json` and uses the settings at once.
- **Use** uses the settings until RO quits, without writing the file.
- **Cancel** throws the changes away.

Each of them closes the window. *Switches › Language* sets RO to English
or German whatever the system's language is; it changes when RO is
restarted.

#### The config file

All settings are in one JSON file:
`~/Library/Application Support/RO/config.json`. You can edit it with
any text editor (*RO › Open Config File*), then load it with *RO ›
Reload Config* (⌥⌘R). Editors that understand JSON Schema (VS Code,
Zed, Nova, …) check and complete the file with `config.schema.json`.

Every key is optional: what's missing gets its default, unknown keys are
ignored. A file with an error is not used – the status bar shows where
the error is (line and column) and RO keeps the last good settings.

The sections of the file, with the matching RO.prefs keywords:

| Key | Was in RO.prefs | Settings tab |
|---|---|---|
| `general` | VARIABLE (QUITVERIFY, CLOCK, OUTPUT, …) | Switches |
| `copy`, `delete` | VARIABLE (COPYDATE, COPYFLAGS, OVERWRITE, DELVERIFY, …) | Copy & Delete |
| `panes` | VARIABLE (LOADLEFT, SORTLEFT, FORMATLEFT, …) | Listviews |
| `drives` | DRIVE | Drives |
| `hotDirs` | HOTDIR | Hot Dirs |
| `banks` | BUTTON | Buttons |
| `fileTypes` | FILETYPE, CUSTOMTYPE | Filetypes |
| `archiveTypes` | ARCHIVETYPE | Archives |
| `menu`, `hotKeys` | MENU, HOTKEY | Menu & Keys |
| `buffers` | BUFFER | – (file only) |

A small example:

```json
{
  "$schema": "./config.schema.json",
  "general": { "theme": "retro", "showHidden": true },
  "panes": {
    "left":  { "load": "~/Work" },
    "right": { "load": "~/Downloads", "sort": "date", "order": "descending" }
  },
  "hotDirs": ["~", "~/Work", "~/Downloads"]
}
```

#### Switches (`general`)

| Setting | Key | Values |
|---|---|---|
| Ask before quitting | `quitVerify` | `true` / `false` |
| Show hidden files | `showHidden` | `true` / `false` |
| Enter archives like folders | `enterArchives` | `true` (Return and double-click show an archive's contents, see *Archives as folders*) / `false` (they run its filetype command) |
| Appearance | `theme` | `modern` (Mac look), `retro` (Classic Amiga: Kickstart 3.1 without MUI – the default Workbench pens grey, black, white and blue, a Workbench title bar, page buttons, GadTools listviews, scrollers and string gadgets, 3D buttons, Amiga dates, and the Topaz-style pixel font Workbench by Jens Kutílek, SIL Open Font License 1.1), `magicwb` (MagicWB Amiga: RO's original MUI look – register tabs, MUI scrollbars – in the official MagicWB palette – grey, dark blue, light grey, pink – with MagicWB's system font XEN, © Martin Huttenloher) |
| Drive buttons | `driveButtons` | `normal`, `active` (see *Drive buttons*) |
| Icons on drive buttons | `driveIcons` | `false` / `true` (see *Drive buttons*) |
| Hot dirs | `hotDirs` | `normal`, `active`: into which side a hot directory is loaded |
| Terminal app | `terminal` | the app for TERMINAL, e.g. `Terminal`, `iTerm`, `Ghostty` |
| Output window | `output` | `off` (only with `&w`), `on` (for every command), `auto` (as soon as a command prints something) |
| When done in the background | `completed` | what RO does when an operation finishes while another app is in front: `quiet` (nothing), `flash` (the Dock icon bounces once), `popup` (it bounces until you switch to RO) |
| Status bar | `clock` | `day`, `date`, `time`, `seconds`, `memory` (free memory) – `true` / `false` each |
| Buffers | `history` | how many directories the Buffers page keeps |

#### Copy & Delete (`copy`, `delete`)

| Setting | Key | Default |
|---|---|---|
| Keep dates | `copy.keepDates` | on |
| Keep permissions, tags and extended attributes | `copy.keepAttributes` | on |
| Verify copied files | `copy.verify` | off – compares each copy with its original |
| Check that it fits on the target | `copy.checkFit` | on |
| Existing files | `copy.overwrite` | `verify` (ask), `always`, `older` (replace only older files), `never` |
| Move to the Trash | `delete.toTrash` | on; ⌥ deletes permanently anyway |
| Ask before deleting | `delete.verify` | on |

When a file exists and the setting is *ask*, RO asks for every file:
**Replace**, **Skip**, **Replace All**, **Skip All**, **Abort**. When a
file can't be copied, RO asks whether to **Retry**, **Skip** or
**Abort**.

On the same volume, Move renames (fast); on another volume it copies and
then deletes. Nothing is removed from a source before its copy has
succeeded. On APFS copies are clones: instant, and they take no space
until changed.

#### Listviews (`panes.left`, `panes.right`)

| Setting | Key | Values |
|---|---|---|
| Load | `load` | the directory loaded at start |
| Page | `page` | `directory`, `buffers`, `volumes` |
| First | `first` | `dirs`, `files`, `mixed` |
| Sort | `sort` | `name`, `size`, `date`, `type` |
| Order | `order` | `ascending`, `descending` |
| Columns | `columns` | any of `name`, `size`, `date`, `time`, `tags`, `kind` (name is always shown) |

#### Drives (`drives`)

A list of buttons, each with a `label` and a `path`:

```json
"drives": [
  { "label": "Home", "path": "~" },
  { "label": "Work", "path": "~/Work" },
  { "label": "USB",  "path": "/Volumes/USB" }
]
```

#### Hot Dirs (`hotDirs`)

Up to ten directories, reached with ⌘1 … ⌘0 and from the *Go* menu.

#### Buttons (`banks`)

A list of banks; each bank is a list of up to 24 buttons, row by row (8
per row). An empty slot is `null`. A button has a `label` and either a
`function` (an internal function, blue) or a `command` (a shell command,
black):

```json
{ "label": "_Copy", "function": "copy" }
{ "label": "_Edit", "command": "open -a TextEdit %f" }
{ "label": "Zip",   "command": "zip -r %R %n &c &r" }
```

An underscore in the label marks the shortcut letter: `_Copy` is shown as
Copy with the C underlined and is pressed with the C key. Write `__` for
a real underscore.

In the Settings window: pick the bank, click a button, then set its
label and what it does. You can add and remove banks there.

#### Filetypes (`fileTypes`)

What a double-click (or ACTION) does with a file. RO goes through the
**custom types** in order and takes the first that matches:

- **Pattern** – the file name: shell style `*.jpg`, `*.{md,txt}`,
  `[a-c]*`, or AmigaDOS style `#?.info`, `(a|b)#?`, `~(#?.bak)`. Case
  doesn't matter.
- **Magic** (optional) – the first bytes of the file: text like
  `GIF8?a` (`?` is any byte) or hex like `$FFD8FF` (`??` is any byte).
- **Command** – a shell command, usually with `%f`.

If no custom type matches, RO uses one of the three built-in types:
**text** files (`open -t %f`), **binary** files (`open %f`) and empty or
unreadable files (the *default* command).

```json
"fileTypes": {
  "text": "open -t %f",
  "custom": [
    { "name": "JPEG Picture", "pattern": "*", "magic": "$FFD8FF", "action": "open -a Preview %f" },
    { "name": "Tracker Module", "pattern": "*.{mod,xm,s3m,it}", "action": "open -a OpenMPT %f" }
  ]
}
```

#### Archives (`archiveTypes`)

The same matching as filetypes, with two commands: **list** for
LISTARC (its output goes to the output window) and **extract** for UNARC
(into the target directory). Built in are zip, tar, tar.gz, tar.bz2,
tar.xz, 7-Zip and LhA (7-Zip and LhA need `7z` and `lha` installed, e.g.
with Homebrew).

```json
{ "name": "ZIP Archive", "pattern": "*.zip",
  "list": "unzip -l %f", "extract": "tar xkf %f -C %t &R" }
```

Browsing archives like folders does not use these commands (see
*Archives as folders*).

#### Menu & Keys (`menu`, `hotKeys`)

**User menu** items appear in the *User* menu; each has a `label` and a
`function` or `command`.

**Hot keys** run a function or command with a key combination: `key` is
written like `cmd+shift+t`, `ctrl+opt+f5` or `cmd+,` – modifiers `cmd`,
`shift`, `opt`, `ctrl`, then a letter, digit, `f1`…`f19` or a named key
(`space`, `return`, `delete`, `up`, …). A hot key needs at least ⌘, ⌥ or
⌃. Hot keys work while RO is the active app; they are listed in the
*User* menu.

**Global hot keys** (`"global": true`, *Global* in the settings) work in
every app, like RO's commodity hotkeys on the Amiga. With the function
`front` one brings RO to the front from anywhere – and its window back,
if it was minimized. A new config has ⌃⌥R for that; remove it or pick
another key in *Settings › Menu & Keys*. A global hot key that runs
another function or a command does so without bringing RO forward. If
another app already uses the combination, the status bar says so and the
key works only inside RO. Global hot keys need no Accessibility
permission.

```json
"menu":    [ { "label": "Disk Usage", "command": "du -sh %f &w" } ],
"hotKeys": [ { "key": "cmd+shift+t", "function": "terminal" },
             { "key": "ctrl+opt+r", "function": "front", "global": true } ]
```

#### Buffers (`buffers`)

Directories that are on the Buffers page from the start:

```json
"buffers": ["~/Work", "/Volumes/Backup"]
```

### Commands: placeholders and flags

A command (button, filetype, archive type, menu item, hot key) is run
with `/bin/zsh -lc`, so your `PATH` and shell setup work. Before that,
RO replaces these placeholders, as on the Amiga:

| Placeholder | Is replaced by |
|---|---|
| `%f` / `%F` | the selected entry with its full path – quoted / unquoted |
| `%n` / `%N` | only the name of the entry – quoted / unquoted |
| `%p` / `%P` | the source directory – quoted / unquoted |
| `%t` / `%T` | the target directory – quoted / unquoted |
| `%s` / `%S` | the source volume – quoted / unquoted |
| `%d` / `%D` | the target volume – quoted / unquoted |
| `%r` | a text RO asks you for, for every entry |
| `%R` | a text RO asks you for, once |
| `%%` | a `%` |

A command that contains `%f`, `%F`, `%n`, `%N` or `%r` runs **once for
every selected entry**; otherwise it runs once. The quoted forms are
always safe – spaces, quotes or `$` in a file name can't break the
command.

**Flags** can be anywhere in the command; RO removes them before running
it:

| Flag | Does |
|---|---|
| `&b` | go on with the next entry when the command fails |
| `&c` / `&C` | run in the source / target directory (default: source) |
| `&d` | keep the selection afterwards |
| `&r` / `&R` | reload the source / target listview afterwards |
| `&w` | show the output window |
| `&&` | a `&` |

`&&` is RO's way to write one `&`. To chain shell commands write `;` or
`&&&&` (which becomes `&&`).

The **output window** (*Window › Output*, ⇧⌘O) collects what commands
print, also while it is closed. Commands run one after another.

Examples:

| Command | Does |
|---|---|
| `open -a Preview %f` | open each selected file in Preview |
| `zip -r %R %n &c &r` | ask for an archive name, zip the selection into it, reload |
| `cp %f %t &R` | copy each file with `cp`, reload the target |
| `%R &c &w` | ask for any command, run it in the source directory, show the output |
| `du -sh %f &w` | show the size of each entry |

### Internal functions

Functions are used in buttons, the user menu and hot keys with
`"function": "name"` (case doesn't matter). Unless stated otherwise they
work on the selected entries of the active listview. Long functions show
a progress window and can be stopped or continued in the background.

**ABOUT** – shows the About panel.

**ACTION** – runs the filetype command for each selected file, as a
double-click does.

**ALL** – selects all entries of the active listview.

**BUFFERS** – brings the Buffers page of the active side to the front.

**BYNAME** (old name PATTERN) – asks for a pattern and selects all
entries that match. Shell and AmigaDOS wildcards work: `*.txt`,
`#?.info`, `~(#?.bak)`.

**BYTES** – counts the bytes of the selected entries and everything in
the selected directories, and shows e.g. *12 files, 3 dirs, 4.2 MB* in
the status bar.

**CHANGE** – sorts the active listview by the next key: name, size,
date, type, then name again.

**COMPARE** (new) – compares the two listviews and selects in both what
differs: entries missing on the other side, a file on one side and a
directory on the other, and files with a different size or a modification
date more than a second apart. Directories on both sides count as equal –
their contents are not compared, so COMPARE stays fast on big trees. The
status bar says e.g. *3 differ left, 2 right*. Also in *Functions ›
Compare Panes*.

**COPY** – copies the selected entries into the target directory. Dates,
permissions, Finder tags and extended attributes are kept (see *Copy &
Delete*). **COPYAS** asks for a new name for each entry.

**CURRENT** – loads the directory the active listview showed before.

**DELETE** – deletes the selected entries. By default they go to the
Trash and RO asks first; hold ⌥ to delete permanently.

**DIRECTORY** – brings the Directory page of the active side to the
front.

**DISK** – shows information about the volume of the active listview:
name, where it is mounted, format, capacity, free and used space, and
whether it is internal or external, removable or read-only.

**DUP** – duplicates the selected entries in the same directory and asks
for each copy's name (`name copy` is suggested).

**FIT** – adds up the selection and tells you in the status bar whether
it fits on the target volume.

**FRONT** – brings RO and its window to the front. Meant for a global
hot key (see *Menu & Keys*).

**HELP** – opens this manual.

**INFO** – shows information about each selected entry: kind, size,
dates, owner, permissions, tags, where it points to (for links). *OK*
goes to the next entry, *Show in Finder* shows it, *Stop* stops.

**LACTIVE**, **RACTIVE** – makes the left / right listview active.

**LCOPY** – loads the directory of the active listview into the other
one, too.

**LFOLD** – hides the inactive listview, so the active one gets the full
width; again to show both.

**LSWAP** – swaps the directories of the two listviews.

**LISTARC** – lists the contents of the selected archives in the output
window (see *Archives*).

**MAKEDIR** – asks for a name and creates a directory in the active
listview. **MDLOAD** also loads it.

**MOVE** – moves the selected entries into the target directory. On the
same volume this is a rename; otherwise RO copies and then deletes the
original once the copy is complete. **MOVEAS** asks for a new name for
each entry.

**NONE** – deselects all entries.

**PARENT** – loads the parent directory. **LPARENT** / **RPARENT** do it
for the left / right listview.

**PROTECT** – changes the permissions of each selected entry, written as
`rwxr-xr-x` or `755`, and its *locked* flag (the Mac's equivalent of
the Amiga's delete protection).

**QUICKLOOK** (VIEW) – shows the selection with Quick Look. Space does
the same.

**QUIT** – quits RO.

**RELOAD** (REFRESH) – reads the active directory again. **LRELOAD** /
**RRELOAD** for the left / right listview. Usually not needed – RO
notices changes by itself.

**RENAME** – asks for a new name for each selected entry; *Skip* leaves
one out, *Cancel* stops. With more than one entry selected, RENAME first
asks for a pattern pair, AmigaDOS style: *From* `IMG_#?.jpg`, *To*
`Holiday_#?.jpg` renames `IMG_0042.jpg` to `Holiday_0042.jpg`; `*.jpeg`
→ `*.jpg` changes the extension. In *From*, `#?` and `*` stand for any
text and `?` for one character (the other pattern characters of BYNAME
work too, case-insensitive); in *To*, each `#?`, `*` or `?` puts back what
the wildcards matched, in order (`'` quotes the next character). A
preview lists old and new names as you type and marks problems – an
invalid name, the same new name twice, a name another entry already has
(hidden ones included); *Rename* only works without problems. Entries the
pattern does not match keep their names. Swaps and chains (`a` → `ax`
while `ax` → `axx`) are fine: RO renames in a safe order, through a
temporary name where needed, and puts everything back if a rename fails.
*One by One* asks for each name as before.

**REVEAL** (FINDER) – shows the selection in the Finder.

**ROOT** – loads the root of the volume (`/` for the startup disk,
`/Volumes/Name` for others). **LROOT** / **RROOT** for the left / right
listview.

**SETDATE** – asks for a date and time and sets it as the modification
date of the selected entries.

**TAGS** (NOTE, COMMENT) – edits the Finder tags of the selected entries,
separated by commas. Finder tags are the Mac's file notes; they are shown
in the listview and kept when copying.

**TERMINAL** – opens the active directory in the Terminal app (see
*Switches*).

**TOGGLE** (REVERSE) – inverts the selection.

**TOUCH** – sets the date of the selected entries to now. Without a
selection it asks for a name and creates an empty file.

**UNARC** – extracts the selected archives into the target directory (see
*Archives*).

**UPDATE** – selects the entries that are missing in the target
directory or newer than the ones there – what you need to copy to bring
the target up to date.

**VOLUMES** – brings the Volumes page of the active side to the front.

### Scripting

On the Amiga, RO had an ARexx port. On the Mac its commands are actions
for the **Shortcuts** app (App Intents): find them under *RO* when you
add an action to a shortcut. A shortcut can also be run from the
Terminal (`shortcuts run "Name"`), from Spotlight, by Siri, or from
AppleScript (`tell application "Shortcuts Events" to run shortcut
"Name"`). The actions work on the running RO and start it if needed.

| Action | ARexx | What it does |
|---|---|---|
| **Load Directory** (*Directory*, *Pane*) | `LOAD SIDE DIR` | Loads a directory into a pane and returns its path. `~` is your home folder; a relative path is taken from that pane's directory. Brings RO to the front. |
| **Activate Pane** (*Pane*) | `SIDE` | Makes a pane the active one – the source of COPY, MOVE and the commands – and returns `left` or `right`. |
| **Get Pane Path** (*Pane*) | `PATH SIDE` | Returns the path of the directory a pane shows. |
| **Get Selected Entries** (*Pane*, *Entries*) | `GETENTRY SIDE TYPE` | Returns the paths of the selected entries: files and folders, files only or folders only. Unlike ARexx, all of them at once, and the selection stays. |
| **Select by Pattern** (*Pattern*, *Pane*, *Files Only*) | `FUNCTION BYNAME` | Adds the entries matching a pattern (as in BYNAME: `*.jpg`, `*.{md,txt}`, `#?.info`) to the selection; returns how many match. |
| **Run RO Function** (*Function*) | `FUNCTION NAME` | Runs one of the [internal functions](#internal-functions) on the active pane, as a button would (COPY, RELOAD, BYNAME, …). An unknown name is an error. |
| **Run Command in RO** (*Command*, *Files*) | `COMMAND STRING FILE` | Runs a shell command with RO's [placeholders](#commands-placeholders-and-flags), as a button would, and returns its output. *Files* (paths) replace the selection for `%f`. The command shows in the status bar and, depending on *Output*, in the output window; a failing command is an error. |

*Pane* is the active pane (the default), the inactive one, the left or
the right one – ARexx's `Active`, `Inactive`, `Left` and `Right`.

**Links.** RO also opens `ro://` links, e.g. from a web page, a note or
`open` in the Terminal:

```
open "ro://load?side=left&path=~/Downloads"
open "ro://select?side=active&pattern=*.jpg"
open "ro://function?name=reload"
open "ro://activate?side=right"
```

`side` is optional (default: the active pane). As a link can come from
anywhere, it can't run commands or functions that change files (COPY,
DELETE, RENAME, ACTION, …), open a Terminal or quit RO; use a shortcut
or a button for those. Errors go to the status bar.

There is no AppleScript dictionary; run a shortcut from AppleScript as
shown above.

### Differences from RO on the Amiga

- **Not available**, because macOS has no equivalent: ASSIGN, COPYDEV,
  EXPAND, SHRINK (ARCHandler), ICON (`.info` files), RELABEL and REBOOT.
  A config that still uses them loads; such a button only says so in the
  status bar.
- **New**: QUICKLOOK, TERMINAL, REVEAL, COMPARE, FRONT, drag & drop with the Finder, the
  Trash, Finder tags instead of file notes, live updating listviews,
  ⌘-shortcuts in the menus, archives shown as folders (what ARCHandler
  and EXPAND did on the Amiga, read-only).
- **File notes** are Finder tags, **protection bits** are Unix
  permissions plus the locked flag, **datatypes** are replaced by magic
  bytes and the system's `open`.
- **Configuration** is a JSON file instead of `ENV:RO/RO.prefs`, and
  RO-Prefs is built in as the Settings window.
- **ARexx** is replaced by actions for the Shortcuts app and `ro://`
  links (see [Scripting](#scripting)). QUIT, HIDE, SHOW, MESSAGE,
  SLEEP/WAKEUP and the requester commands have no action of their own;
  Shortcuts has its own for these.
- **Iconify** is simply hiding RO (⌘H). Files dropped on RO's Dock icon
  get their filetype command, as files dropped on the AppIcon did;
  directories dropped on it, or opened with *Open With › RO*, are
  loaded.
- RO was shareware; on the Mac it is free for everyone, at work too
  (see `LICENSING.md`). There is no unregistered version with reminders;
  if you like it, you can buy me a coffee
  (<https://buymeacoffee.com/rummeyer>).
<!-- /manual -->

## Building

```sh
cd ROCore && swift test      # the logic, with unit tests
xcodebuild -scheme RO build  # the app (or open RO.xcodeproj in Xcode 26+)
xcodebuild -scheme RO test   # the app's own tests (ROTests, hosted in RO)
```

`scripts/release.sh` builds a Developer ID signed, notarized zip (needs a
certificate and a `notarytool` profile, see the script).
`scripts/make-icon.swift` makes the app icon from `docs/icon-source.png`.
`scripts/amiga-font-to-ttf.py` turns an Amiga bitmap font into a
pixel-exact TrueType font (used for XEN).
`scripts/sync-manual.py` copies the manual (`RO/Resources/Manual.md`)
into this README. `scripts/screenshots.sh` makes the README and website
screenshots (all three looks, English and German) from demo files in a
throwaway home folder.

RO needs no sandbox; for the Desktop, Documents, Downloads and external
drives macOS asks for access once (or grant Full Disk Access).

## The original on the Amiga

<p align="center">
  <img src="reference/screenshot-main.png" width="556" alt="RO on the Amiga">
</p>

The planning mockups are in [`docs/`](docs/) (`mockup.html`).

## Credits

The Classic Amiga look uses the pixel font **Workbench** by Jens Kutílek
([homecomputer-fonts](https://github.com/jenskutilek/homecomputer-fonts),
[Google Fonts](https://fonts.google.com/specimen/Workbench)), an Amiga
Workbench look-alike, unmodified. It is licensed under the
[SIL Open Font License 1.1](RO/Resources/Fonts/Workbench-OFL.txt),
which is separate from RO's own licence.

The MagicWB look uses **XEN** (XEN/11), the system font of MagicWB,
© 1992–97 Martin "XEN" Huttenloher, all rights reserved
([note](RO/Resources/Fonts/XEN-COPYRIGHT.txt)). It is converted from the
Amiga bitmap font of MagicWB 2.1p to TrueType with
`scripts/amiga-font-to-ttf.py` and is not under RO's licence.

---

## License

Free for everyone, at home and at work, under the
[PolyForm Shield License 1.0.0](LICENSE): use it, change it, pass it on –
but don't sell it or offer it as a competing product. See
[LICENSING.md](LICENSING.md). If RO is useful to you, you can
[buy me a coffee](https://buymeacoffee.com/rummeyer).

© 2026 Rummeyer Consulting GmbH.
