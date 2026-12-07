# macOS-RO

A native macOS two-pane file manager in the spirit of **RO**, the MUI file
manager for AmigaOS (1994–1996, [amiga-RO](https://github.com/rummeyer/amiga-RO)).

Status: **planning**. App name: **RO**, macOS 26+. Nothing is built yet — see [PLAN.md](PLAN.md) for the
goal, the Amiga → macOS mapping, architecture, config format, function list
and milestones M0–M6. The original's default config, manual and screenshots
are in [`reference/`](reference/).

## How it will look (mockup)

The standard macOS 26 look, with RO's layout: two panes (the active one
marked by the coloured info bar), path fields, drive buttons, a bank of
3 × 8 command buttons (blue = internal function, black = shell command,
underlined letter = shortcut) and a status bar to switch banks.

![RO on macOS – mockup](docs/mockup-modern.png)

The optional retro theme:

![RO on macOS – retro theme mockup](docs/mockup-retro.png)

Mockups only, drawn in HTML (`docs/mockup.html`, open with `#retro` for the
retro theme); the real app is SwiftUI.

## The original on the Amiga

![RO on the Amiga](reference/screenshot-main.png)

---

© 2026 Rummeyer Consulting GmbH. All rights reserved, see [LICENSE](LICENSE).
