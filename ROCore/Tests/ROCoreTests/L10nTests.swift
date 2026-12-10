import Foundation
import Testing
@testable import ROCore

@Suite struct L10nTests {
    @Test func englishByDefault() {
        #expect(L10n.language == nil)
        #expect(L10n.text("No Directory") == "No Directory")
        #expect(L10n.text("%lld done", 3) == "3 done")
        #expect(L10n.text("Not in the table %@", "x") == "Not in the table x")
    }

    @Test func germanTexts() {
        L10n.with(language: "de") {
            #expect(L10n.language == "de")
            #expect(Format.volume(nil) == "Kein Verzeichnis")
            let v = VolumeInfo(name: "Disk", url: URL(fileURLWithPath: "/"), total: 1000, available: 250)
            #expect(Format.volume(v) == "Disk  75 % belegt, \(Format.bytes(250)) frei, \(Format.bytes(750)) benutzt")
            #expect(Format.volumeDetail(v) == "75 %  \(Format.bytes(250)) frei")
            #expect(Format.count(1, "file", "files") == "1 Datei" && Format.count(3, "file", "files") == "3 Dateien")
            #expect(Format.count(1, "folder", "folders") == "1 Ordner" && Format.count(3, "folder", "folders") == "3 Ordner")
            #expect(Format.count(1, "item", "items") == "1 Eintrag" && Format.count(3, "item", "items") == "3 Einträge")
            #expect(Format.selection(dirs: 2, files: 1, bytes: nil) == "2 Verzeichnisse, 1 Datei ausgewählt")
            var r = FileOpResult()
            r.done = 3; r.skipped = 1; r.failed = 2; r.cancelled = true
            #expect(r.summary == "3 erledigt, 1 übersprungen, 2 fehlgeschlagen, abgebrochen")
            #expect(FileOpError(L10n.text("%@ already exists", "x")).message == "x gibt es schon")
            #expect(UpdateError.server(404).errorDescription == "GitHub antwortete mit Status 404.")
        }
        // Only the closure ran in German.
        #expect(Format.volume(nil) == "No Directory")
    }

    @Test func regionalCodeAndUnknownLanguage() {
        L10n.with(language: "de-DE") { #expect(L10n.text("cancelled") == "abgebrochen") }
        L10n.with(language: "fr") { #expect(L10n.text("cancelled") == "cancelled") }
    }

    @Test func everyGermanEntryKeepsItsArguments() throws {
        let url = try #require(Bundle.module.url(forResource: "Localizable", withExtension: "strings",
                                                 subdirectory: nil, localization: "de"))
        let table = try #require(NSDictionary(contentsOf: url) as? [String: String])
        #expect(table.count > 30)
        func specifiers(_ s: String) -> [String] {
            s.matches(of: /%(@|lld|%)/).map { String($0.output.0) }
        }
        for (key, value) in table {
            #expect(specifiers(key) == specifiers(value), "\(key)")
        }
    }

    @Test func renameErrorInGerman() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ROCore-l10n-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let a = dir.appendingPathComponent("a"), b = dir.appendingPathComponent("b")
        try Data().write(to: a); try Data().write(to: b)
        L10n.with(language: "de") {
            #expect(throws: FileOpError.self) { try FileOperations.rename(a, to: "b") }
            do { _ = try FileOperations.rename(a, to: "b") } catch {
                #expect(Format.error(error) == "b gibt es schon")
            }
        }
    }
}
