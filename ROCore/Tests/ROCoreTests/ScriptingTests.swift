import Foundation
import Testing
@testable import ROCore

@Suite struct ScriptingTests {
    @Test func sides() throws {
        #expect(try ScriptSide(name: "Left") == .left)
        #expect(try ScriptSide(name: " INACTIVE ") == .inactive)
        #expect(throws: ScriptError.unknownSide("top")) { try ScriptSide(name: "top") }
        #expect(ScriptSide.left.resolve(active: .right) == .left)
        #expect(ScriptSide.right.resolve(active: .left) == .right)
        #expect(ScriptSide.active.resolve(active: .right) == .right)
        #expect(ScriptSide.inactive.resolve(active: .right) == .left)
    }

    @Test func entryKinds() {
        let file = Entry(url: URL(fileURLWithPath: "/x/a"), isDirectory: false)
        let dir = Entry(url: URL(fileURLWithPath: "/x/d"), isDirectory: true)
        let app = Entry(url: URL(fileURLWithPath: "/x/A.app"), isDirectory: true, isPackage: true)
        #expect(ScriptEntryKind.any.includes(file) && ScriptEntryKind.any.includes(dir))
        #expect(ScriptEntryKind.files.includes(file) && ScriptEntryKind.files.includes(app) && !ScriptEntryKind.files.includes(dir))
        #expect(ScriptEntryKind.dirs.includes(dir) && !ScriptEntryKind.dirs.includes(app))
    }

    @Test func functionNames() throws {
        #expect(try ROFunction.scripted("COPYAS") == .copyas)
        #expect(try ROFunction.scripted("refresh") == .reload)
        #expect(throws: ScriptError.droppedFunction("reboot")) { try ROFunction.scripted("Reboot") }
        #expect(throws: ScriptError.unknownFunction("frob")) { try ROFunction.scripted("frob") }
    }

    @Test func urlActivate() throws {
        #expect(try ScriptURLRequest(URL(string: "ro://activate?side=right")!) == .activate(.right))
        #expect(try ScriptURLRequest(URL(string: "ro://activate?side=inactive")!) == .activate(.inactive))
        #expect(throws: ScriptError.missingParameter("side")) { try ScriptURLRequest(URL(string: "ro://activate")!) }
    }

    @Test func urlLoad() throws {
        #expect(try ScriptURLRequest(URL(string: "ro://load?side=left&path=~/Down%20loads")!)
                == .load(.left, path: "~/Down loads"))
        #expect(try ScriptURLRequest(URL(string: "RO://LOAD?PATH=/tmp")!) == .load(.active, path: "/tmp"))
        #expect(try ScriptURLRequest(URL(string: "ro:load?path=/tmp&side=inactive")!) == .load(.inactive, path: "/tmp"))
        #expect(throws: ScriptError.missingParameter("path")) { try ScriptURLRequest(URL(string: "ro://load?side=left")!) }
        #expect(throws: ScriptError.unknownSide("up")) { try ScriptURLRequest(URL(string: "ro://load?side=up&path=/")!) }
    }

    @Test func urlSelectAndFunction() throws {
        #expect(try ScriptURLRequest(URL(string: "ro://select?pattern=*.jpg&side=right")!) == .select(.right, pattern: "*.jpg"))
        #expect(try ScriptURLRequest(URL(string: "ro://function?name=Reload")!) == .function(.reload))
        #expect(throws: ScriptError.notFromURL("delete")) { try ScriptURLRequest(URL(string: "ro://function?name=delete")!) }
        #expect(throws: ScriptError.droppedFunction("reboot")) { try ScriptURLRequest(URL(string: "ro://function?name=reboot")!) }
        #expect(throws: ScriptError.unknownURL("ro://command?cmd=rm")) { try ScriptURLRequest(URL(string: "ro://command?cmd=rm")!) }
        #expect(throws: ScriptError.unknownURL("https://load?path=/")) { try ScriptURLRequest(URL(string: "https://load?path=/")!) }
    }

    @Test func linksNeverChangeFiles() {
        for f in [ROFunction.copy, .move, .delete, .rename, .makedir, .action, .unarc, .touch, .quit, .terminal] {
            #expect(!f.allowedFromURL, "\(f)")
        }
        #expect(ROFunction.reload.allowedFromURL && ROFunction.front.allowedFromURL)
    }

    @Test func messagesInGerman() {
        L10n.with(language: "de") {
            #expect(ScriptError.unknownFunction("x").message == "Unbekannte Funktion: x")
            #expect(ScriptError.notFromURL("delete").message == "DELETE kann nicht über einen Link ausgeführt werden")
            #expect(ScriptError.noDirectory.localizedDescription == "Kein Verzeichnis geladen")
        }
        #expect(ScriptError.droppedFunction("reboot").message == "REBOOT does not exist on macOS")
    }
}
