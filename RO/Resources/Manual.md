# RO for macOS – Manual

RO is a two-pane file manager in the spirit of RO for AmigaOS (1994–1996).
© 2026 Rummeyer Consulting GmbH. All rights reserved.

## The window

- **Two panes.** One is *active* (the source, its info bar is coloured),
  the other is the *target*. Every function works on the selection of the
  active pane, towards the target.
- **Pages** above each pane: *Directory*, *Buffers* (the directories you
  visited) and *Volumes* (mounted volumes). Double-click to load.
- **Info bar**: free space of the volume, or a summary of the selection.
  Click it to go to the parent directory.
- **Path field**: type a path and press Return. `~` is your home, relative
  paths start at the current directory, `..` goes up, and the last part is
  completed: `~/Doc` loads `~/Documents`.
- **Drive buttons** load a directory: into the pane above them ("normal")
  or into the active pane ("active", see Settings).
- **Command buttons**: 3 × 8 per bank. Blue = internal function, black =
  shell command. The underlined letter is the shortcut: press it while a
  list has focus. Click the status bar (or ⌘] / ⌘[) to switch banks.
- **Status bar**: messages, clock, bank number.

## Keyboard (while a list has focus)

| Key | Does |
|---|---|
| Return | Enter a directory / run the filetype action on a file (⌥: enter packages) |
| ⌫ | Parent directory |
| ⌘⌫ | Delete (to the Trash; ⌥⌘⌫ deletes permanently) |
| Tab, \` or ^ | Switch the active pane |
| Space | Quick Look |
| Letters | The command button with that underlined letter |
| ⌘1 … ⌘0 | Hot directories |
| ⌘↑ / ⇧⌘↑ | Parent / root |
| ⌘R / ⇧⌘R | Reload / reload both |
| ⇧⌘. | Show hidden files |
| F5 / F6 | Copy / Move |

Drag files between the panes or from/to the Finder to copy them; hold ⌥
to move.

## Settings

*RO › Settings…* (⌘,) edits everything: switches, copy and delete,
listviews, drives, hot dirs, buttons, filetypes, archives, user menu and
hot keys. **Save** writes the config file and uses it, **Use** uses it
until RO quits, **Cancel** throws the changes away.

The config is a JSON file:
`~/Library/Application Support/RO/config.json`. You can edit it by hand
(*RO › Open Config File*) and load it with *Reload Config* (⌥⌘R). A file
with an error is not used; the status bar tells you where the error is.

## Commands

A command button runs its text with `/bin/zsh -lc`, so your `PATH`
works. These placeholders are replaced (as in RO):

| | |
|---|---|
| `%f` / `%F` | the file with its path, quoted / unquoted |
| `%n` / `%N` | only the file name, quoted / unquoted |
| `%p` / `%P` | the source directory, quoted / unquoted |
| `%t` / `%T` | the target directory, quoted / unquoted |
| `%s` / `%S` | the source volume, quoted / unquoted |
| `%d` / `%D` | the target volume, quoted / unquoted |
| `%r` | ask for a text for every file |
| `%R` | ask for a text once |
| `%%` / `&&` | a `%` / a `&` |

A command with `%f %F %n %N` or `%r` runs once for every selected entry,
otherwise once. Quoted placeholders are always safe, whatever the file
name contains.

Flags anywhere in the command:

| | |
|---|---|
| `&b` | don't stop when a command fails |
| `&c` / `&C` | run in the source / target directory (default: source) |
| `&d` | keep the selection |
| `&r` / `&R` | reload the source / target pane afterwards |
| `&w` | show the output window |

Note: `&&` is RO's way to write a single `&`. To chain shell commands use
`;` or write `&&&&`.

## Filetypes

Double-click or *Action* on a file runs the command of its type. Custom
types are checked in order: a **pattern** for the name (`*.jpg`,
`*.{md,txt}`, `[a-c]*`, or Amiga style `#?.info`, `(a|b)#?`, `~(#?.bak)`)
and optionally a **magic** for the first bytes (`GIF8?a`, or hex
`$FFD8FF` with `??` as wildcard). Without a match, text files use the
*text* command, other files the *binary* command, empty or unreadable
files the *default* command.

**Archive types** work the same way and give the commands for *ListArc*
and *UnArc*.

## Functions

| Function | |
|---|---|
| ACTION | filetype command for each selected file |
| ALL, NONE, TOGGLE | select all, none, invert |
| BYNAME | select by pattern |
| UPDATE | select files missing in or newer than the target |
| BYTES | count the selection, recursively |
| FIT | does the selection fit on the target volume? |
| COPY, COPYAS, MOVE, MOVEAS | copy / move to the target (AS: ask for new names) |
| DELETE | to the Trash (asks first; ⌥ = permanently) |
| RENAME, DUP, MAKEDIR, MDLOAD | rename, duplicate, new directory (and load it) |
| TOUCH, SETDATE | set the date to now / to a date; TOUCH without selection creates a file |
| TAGS (NOTE) | Finder tags |
| PROTECT | permissions (`rwxr-xr-x` or `755`) and the locked flag |
| INFO, DISK | information about files / the volume |
| CHANGE | next sort order |
| PARENT, ROOT, RELOAD (L…/R… for one side) | |
| CURRENT | the previous directory |
| LCOPY, LSWAP, LFOLD | same directory in the target, swap panes, hide the other pane |
| LACTIVE, RACTIVE | activate a pane |
| DIRECTORY, BUFFERS, VOLUMES | switch the page |
| LISTARC, UNARC | list / extract archives |
| QUICKLOOK, TERMINAL, REVEAL | Quick Look, Terminal here, show in Finder |
| HELP, ABOUT, QUIT | |

Copying keeps dates, permissions, tags and extended attributes (see
Settings). Existing files: ask, replace, replace older ones, or never.
Nothing is removed from a source before its copy succeeded.
