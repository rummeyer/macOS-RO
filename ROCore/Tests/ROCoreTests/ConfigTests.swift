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
