# macOS-RO – notes for Claude Code

- The plan is in `PLAN.md`; work milestone by milestone (M0 first). Tick off
  what is done in PLAN.md (add "✅" to the milestone heading) in the same commit.
- Reference for behaviour: `reference/RO.guide.english.txt` (the original
  manual, AmigaGuide markup) and `reference/RO.prefs.default`. Original source:
  https://github.com/rummeyer/amiga-RO (C, MUI) – for semantics only, do not
  port code line by line.
- Config is JSON (`config.json`, Codable, PLAN.md §4) – not RO's line format.
- App name "RO" (scheme `RO`, bundle ID `com.rummeyer.RO`); repo `macOS-RO`.
- Swift 6, SwiftUI, macOS 26+ (Xcode 26), no checks for older systems.
  Colours and fonts only via the `Theme` value (modern / retro).
- Logic in the `ROCore` package with unit tests; the app target only displays
  and wires input.
- Rights belong to Rummeyer Consulting GmbH. Licence: PolyForm Shield 1.0.0
  (`LICENSE`), free for everyone incl. business use, no selling or competing
  product (`LICENSING.md`); donations via buymeacoffee.com/rummeyer. Copyright in the app's About panel and
  Info.plist: "© 2026 Rummeyer Consulting GmbH". Don't add an open-source
  licence.
- Before each commit: `cd ROCore && swift test` passes, the app builds
  (`xcodebuild -scheme RO build`) and its tests pass (`xcodebuild -scheme RO test`).
- Commit and push finished, tested work without asking; no releases unless
  asked. Never commit secrets or personal data.
- File operations are destructive: test with temporary directories only,
  never against the user's real folders. Delete goes to the Trash by default.
- The user writes German (often with autocorrect typos); answer in German.
  Code, comments, commits and docs in English.
