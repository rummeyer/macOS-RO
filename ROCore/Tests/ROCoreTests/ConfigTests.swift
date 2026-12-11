import Foundation
import Testing
@testable import ROCore

@Suite struct ConfigTests {
    @Test func emptyObjectGivesDefaults() throws {
        let c = try ConfigStore.decode(Data("{}".utf8))
        #expect(c.general.history == 50)
        #expect(c.copy.overwrite == .verify)
        #expect(c.delete.toTrash)
        #expect(c.panes.left.load == "~")
        #expect(c.panes.right.columns == [.name, .size, .date, .time, .tags])
        #expect(c == ROConfig.defaults)
    }

    @Test func missingSectionsTakeBuiltInDefaults() throws {
        let c = try ConfigStore.decode(Data(#"{"panes": {"left": {"load": "/tmp"}}, "fileTypes": {"text": "less %f"}}"#.utf8))
        #expect(c.banks == ROConfig.defaults.banks)
        #expect(c.drives == ROConfig.defaults.drives)
        #expect(c.fileTypes.custom == ROConfig.defaults.fileTypes.custom)
        #expect(c.fileTypes.text == "less %f")
        // An explicitly empty list stays empty.
        #expect(try ConfigStore.decode(Data(#"{"banks": []}"#.utf8)).banks.isEmpty)
    }

    @Test func missingNestedFieldsGetDefaults() throws {
        let json = #"{"general": {"history": 7}, "copy": {"overwrite": "older"}, "panes": {"right": {"sort": "size"}}}"#
        let c = try ConfigStore.decode(Data(json.utf8))
        #expect(c.general.history == 7)
        #expect(c.general.quitVerify)
        #expect(c.copy.overwrite == .older)
        #expect(c.copy.keepDates)
        #expect(c.panes.right.sort == .size)
        #expect(c.panes.right.load == "~/Downloads")
        #expect(c.panes.left.load == "~")
    }

    @Test func languageDefaultsToTheSystems() throws {
        #expect(try ConfigStore.decode(Data("{}".utf8)).general.language == .system)
        #expect(try ConfigStore.decode(Data(#"{"general": {"language": "de"}}"#.utf8)).general.language == .de)
        #expect(LanguageName.system.appleLanguages == nil)
        #expect(LanguageName.en.appleLanguages == ["en"])
        #expect(LanguageName.de.appleLanguages == ["de"])
    }

    @Test func unknownKeysIgnored() throws {
        let json = #"{"FLUSHMEMORY": true, "general": {"middleMouse": "both"}, "banks": [[{"label": "X", "command": "ls", "colour": 3}, null]]}"#
        let c = try ConfigStore.decode(Data(json.utf8))
        #expect(c.banks.count == 1)
        #expect(c.banks[0][0]?.action == .command("ls"))
        #expect(c.banks[0][1] == nil)
    }

    @Test func unknownColumnsSkipped() throws {
        let c = try ConfigStore.decode(Data(#"{"panes": {"left": {"columns": ["size", "flags", "Date"]}}}"#.utf8))
        #expect(c.panes.left.columns == [.name, .size, .date])
    }

    @Test func invalidJSONHasLineAndColumn() {
        let json = "{\n  \"general\": {\n    \"history\": 5,,\n  }\n}"
        #expect(throws: ConfigError.self) { try ConfigStore.decode(Data(json.utf8)) }
        do { _ = try ConfigStore.decode(Data(json.utf8)) } catch {
            #expect(error.message.contains("line 3"), "\(error.message)")
        }
    }

    @Test func wrongTypeNamesThePath() {
        do {
            _ = try ConfigStore.decode(Data(#"{"general": {"history": "many"}}"#.utf8))
            Issue.record("should fail")
        } catch {
            #expect(error.message.contains("general.history"), "\(error.message)")
        }
        do {
            _ = try ConfigStore.decode(Data(#"{"copy": {"overwrite": "sometimes"}}"#.utf8))
            Issue.record("should fail")
        } catch {
            #expect(error.message.contains("copy.overwrite"), "\(error.message)")
        }
    }

    @Test func roundTrip() throws {
        let t = try TempDir()
        let url = t.url.appendingPathComponent("RO/config.json")
        let first = try ConfigStore.loadOrCreate(at: url)
        #expect(first == ROConfig.defaults)
        var changed = first
        changed.general.history = 9
        changed.banks[0][0] = .fn("_Quit", "quit")
        try ConfigStore.save(changed, to: url)
        let again = try ConfigStore.load(from: url)
        #expect(again == changed)
        // Stable output: saving again gives the same bytes.
        #expect(try ConfigStore.encode(again) == (try Data(contentsOf: url)))
        // Existing file is not overwritten by loadOrCreate.
        #expect(try ConfigStore.loadOrCreate(at: url).general.history == 9)
    }

    @Test func defaultsAreValid() {
        let c = ROConfig.defaults
        for bank in c.banks {
            #expect(bank.count <= 24)
            for case let b? in bank {
                if case .function(let name) = b.action { #expect(ROFunction(name: name) != nil, "\(name)") }
            }
            // Hotkeys unique within a bank.
            let keys = bank.compactMap { $0?.parsedLabel.hotkey }
            #expect(Set(keys).count == keys.count)
        }
        for m in c.menu { if case .function(let n) = m.action { #expect(ROFunction(name: n) != nil) } }
    }
}

@Suite struct ButtonLabelTests {
    @Test func underscore() {
        let l = ButtonLabel("_Copy")
        #expect(l.text == "Copy" && l.hotkey == "c" && l.before == "" && l.underlined == "C" && l.after == "opy")
        let r = ButtonLabel("R_ename")
        #expect(r.text == "Rename" && r.hotkey == "e" && r.before == "R")
        #expect(ButtonLabel("Fit").hotkey == nil)
        #expect(ButtonLabel("Fit").text == "Fit")
        #expect(ButtonLabel("a__b").text == "a_b")
        #expect(ButtonLabel("a__b").hotkey == nil)
        #expect(ButtonLabel("end_").text == "end_")
    }

    @Test func functionNames() {
        #expect(ROFunction(name: "COPY") == .copy)
        #expect(ROFunction(name: "Note") == .tags)
        #expect(ROFunction(name: "refresh") == .reload)
        #expect(ROFunction(name: "reboot") == nil)
        #expect(ROFunction.dropped.contains("reboot"))
    }
}

@Suite struct ConfigDetailTests {
    @Test func paneSettingsSortSpecAndPlainDecoding() throws {
        var p = PaneSettings()
        p.sort = .size; p.order = .descending; p.first = .files
        #expect(p.sortSpec == SortSpec(key: .size, order: .descending, first: .files))
        // Decoded on its own (not via Panes): the generic defaults apply.
        let d = try JSONDecoder().decode(PaneSettings.self, from: Data(#"{"sort": "date"}"#.utf8))
        #expect(d.sort == .date && d.load == "" && d.columns == PaneSettings().columns)
    }

    @Test func panesSubscript() {
        var panes = Panes()
        #expect(panes[.left].load == "~" && panes[.right].load == "~/Downloads")
        panes[.left] = PaneSettings(load: "/a")
        panes[.right] = PaneSettings(load: "/b")
        #expect(panes.left.load == "/a" && panes.right.load == "/b")
    }

    @Test func actions() {
        #expect(ButtonConfig(label: "Empty").action == .none)
        #expect(ButtonConfig(label: "x", function: "", command: "").action == .none)
        #expect(ButtonConfig.cmd("x", "ls").action == .command("ls"))
        #expect(HotKey(key: "cmd+t", function: "terminal").action == .function("terminal"))
        #expect(HotKey(key: "cmd+l", command: "ls").action == .command("ls"))
        #expect(HotKey(key: "cmd+n").action == .none)
        #expect(MenuItem(label: "M", command: "ls").action == .command("ls"))
    }

    @Test func globalHotKeysAreOptIn() throws {
        let c = try ConfigStore.decode(Data(#"{"hotKeys": [{"key": "cmd+t"}, {"key": "ctrl+opt+r", "global": true}]}"#.utf8))
        #expect(c.hotKeys.map(\.global) == [false, true])
        let json = String(decoding: try ConfigStore.encode(c), as: UTF8.self)
        #expect(json.components(separatedBy: "\"global\"").count == 2)
        #expect(throws: (any Error).self) { try ConfigStore.decode(Data(#"{"hotKeys": [{"global": true}]}"#.utf8)) }
    }

    @Test func emptyNestedObjectsGetFieldDefaults() throws {
        let json = #"""
        {"general": {"clock": {}}, "copy": {}, "delete": {}, "fileTypes": {"custom": [{}]},
         "archiveTypes": [{}], "banks": [[{}]]}
        """#
        let c = try ConfigStore.decode(Data(json.utf8))
        #expect(c.general.clock == ClockSettings())
        #expect(c.general.clock.memory)  // on by default, as SHOWMEMORY
        #expect(!c.general.driveIcons)
        #expect(c.copy == CopySettings())
        #expect(c.delete == DeleteSettings())
        #expect(c.fileTypes.text == ROConfig.defaults.fileTypes.text)
        #expect(c.fileTypes.binary == ROConfig.defaults.fileTypes.binary)
        #expect(c.fileTypes.default == ROConfig.defaults.fileTypes.default)
        #expect(c.fileTypes.custom == [CustomType()])
        #expect(c.archiveTypes == [ArchiveType(pattern: "*", name: "", list: "", extract: "")])
        #expect(c.banks == [[ButtonConfig(label: "")]])
    }

    @Test func defaultURLIsInApplicationSupport() {
        let url = ConfigStore.defaultURL
        #expect(url.lastPathComponent == "config.json")
        #expect(url.deletingLastPathComponent().lastPathComponent == "RO")
        #expect(url.path.contains("Application Support"))
    }

    func message(_ json: String) -> String {
        do {
            _ = try ConfigStore.decode(Data(json.utf8))
            return "no error"
        } catch {
            return error.description
        }
    }

    @Test func errorMessages() {
        #expect(message("") == "Invalid JSON: Unexpected end of file")
        #expect(message(#"{"hotDirs": ["a", null]}"#).hasPrefix("Missing value at hotDirs[1]"))
        #expect(message(#"{"drives": [{"path": "/"}]}"#) == #"Missing key "label" at drives[0]"#)
        #expect(message(#"["not an object"]"#).hasPrefix("Wrong type at top level"))
    }

    @Test func readAndWriteFailures() throws {
        let t = try TempDir()
        let missing = t.url.appendingPathComponent("nope.json")
        do { _ = try ConfigStore.load(from: missing); Issue.record("should fail") } catch {
            #expect(error.message.hasPrefix("Cannot read \(missing.path)"), "\(error.message)")
        }
        // The parent "directory" is a file, so the defaults cannot be written.
        let blocker = try t.file("blocker", "x")
        let url = blocker.appendingPathComponent("config.json")
        do { _ = try ConfigStore.loadOrCreate(at: url); Issue.record("should fail") } catch {
            #expect(error.message.hasPrefix("Cannot write \(url.path)"), "\(error.message)")
        }
    }

    @Test func buttonLabelWithoutUnderline() {
        let l = ButtonLabel("Fit")
        #expect(l.before == "Fit" && l.underlined == "" && l.after == "")
    }

    @Test func functionDisplayName() {
        #expect(ROFunction.copyas.displayName == "COPYAS")
    }
}
