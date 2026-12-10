import Foundation
import Testing
import ROCore
@testable import RO

@MainActor
struct ConfigModelTests {
    @Test func missingConfigIsCreatedWithDefaultsAndSchema() throws {
        let s = Scratch()
        let url = s.url.appendingPathComponent("new/config.json")
        let m = AppModel(configURL: url, loadStartDirectories: false, system: SystemSpy().actions)
        #expect(FileManager.default.fileExists(atPath: url.path))
        #expect(m.config == ROConfig.defaults)
        #expect(s.exists("new/config.schema.json"))
        #expect(m.theme.id == "modern")
    }

    @Test func brokenConfigKeepsDefaultsAndReportsTheError() throws {
        let s = Scratch()
        let url = s.file("config.json", "{ \"general\": ")
        let m = AppModel(configURL: url, loadStartDirectories: false, system: SystemSpy().actions)
        #expect(m.config == ROConfig.defaults)
        #expect(m.workspace.status.hasPrefix("Config error"))
    }

    @Test func reloadKeepsLastGoodConfigOnError() async throws {
        var c = ROConfig.defaults
        c.general.theme = .retro
        let h = await Harness(config: c)
        #expect(h.model.theme.id == "retro")
        try Data("not json".utf8).write(to: h.model.configURL)
        h.model.loadConfig()
        #expect(h.model.config.general.theme == .retro)
        #expect(h.model.workspace.status.hasPrefix("Config error"))

        var d = ROConfig.defaults
        d.general.showHidden = true
        try ConfigStore.save(d, to: h.model.configURL)
        h.model.loadConfig()
        #expect(h.model.workspace.status == "Config reloaded")
        #expect(h.model.theme.id == "modern")
        #expect(h.leftPane.showHidden)
    }

    @Test func useAppliesWithoutSaving() async throws {
        let h = await Harness()
        let before = try Data(contentsOf: h.model.configURL)
        var c = h.model.config
        c.general.theme = .retro
        h.model.useConfig(c)
        #expect(h.model.config.general.theme == .retro)
        #expect(h.model.workspace.status == "Settings in use (not saved)")
        #expect(try Data(contentsOf: h.model.configURL) == before)
    }

    @Test func saveWritesAndApplies() async throws {
        let h = await Harness()
        var c = h.model.config
        c.general.history = 7
        h.model.saveConfig(c)
        #expect(h.model.workspace.status == "Settings saved")
        #expect(try ConfigStore.load(from: h.model.configURL).general.history == 7)
        #expect(h.leftPane.historyLimit == 7)
    }

    @Test func saveSaysWhenTheLanguageChanges() async throws {
        let h = await Harness()
        var c = h.model.config
        c.general.language = .de
        #expect(h.model.saveConfig(c))
        #expect(h.model.workspace.status == "Settings saved – the language changes when RO is restarted")
        #expect(try ConfigStore.load(from: h.model.configURL).general.language == .de)
        #expect(h.model.saveConfig(c))
        #expect(h.model.workspace.status == "Settings saved")
    }

    @Test func saveReportsWriteErrors() async throws {
        let s = Scratch()
        let blocker = s.file("blocker")   // a file where the config's folder should be
        let m = AppModel(configURL: blocker.appendingPathComponent("config.json"), loadStartDirectories: false,
                         system: SystemSpy().actions)
        #expect(!m.saveConfig(ROConfig.defaults))
        #expect(m.workspace.status.hasPrefix("Cannot save settings"))
    }

    @Test func openAndRevealConfigUseTheSystem() async {
        let h = await Harness()
        h.model.openConfigFile()
        h.model.revealConfigFile()
        #expect(h.spy.opened == [h.model.configURL])
        #expect(h.spy.revealed == [[h.model.configURL]])
    }

    @Test func banksWrapAround() async {
        let h = await Harness()
        #expect(h.model.banks.count == 2)
        h.model.nextBank(); #expect(h.model.bank == 1)
        h.model.nextBank(); #expect(h.model.bank == 0)
        h.model.previousBank(); #expect(h.model.bank == 1)
    }

    @Test func emptyBanksGiveOneEmptyBankAndResetTheIndex() async {
        let h = await Harness()
        h.model.nextBank()
        var c = h.model.config
        c.banks = []
        h.model.useConfig(c)
        #expect(h.model.banks.count == 1)
        #expect(h.model.bank == 0)
    }

    @Test func expandHandlesTildeAndEmpty() async {
        let h = await Harness()
        #expect(h.model.expand("  ") == nil)
        #expect(same(h.model.expand("~"), FileManager.default.homeDirectoryForCurrentUser))
    }

    @Test func startDirectoriesComeFromTheConfig() async {
        let s = Scratch()
        let a = s.dir("a"), b = s.dir("b"), buf = s.dir("buf")
        var c = ROConfig.defaults
        c.panes.left.load = a.path
        c.panes.right.load = b.path
        c.panes.right.page = .volumes
        c.buffers = [buf.path]
        let url = s.url.appendingPathComponent("config.json")
        try? ConfigStore.save(c, to: url)
        let m = AppModel(configURL: url, loadStartDirectories: true, system: SystemSpy().actions)
        await m.startup?.value
        #expect(same(m.workspace.left.url, a))
        #expect(same(m.workspace.right.url, b))
        #expect(m.workspace.right.page == .volumes)
        #expect(m.workspace.left.history.contains { same($0, buf) })
    }

    @Test func themes() {
        #expect(Theme.modern.bevels == false)
        #expect(Theme.retro.bevels)
        #expect(Theme.retro.colorScheme == .light)
        #expect(Theme.modern.colorScheme == nil)
        #expect(Theme.retro.showsIcons == false)
    }

    @Test func globalHotKeysFollowTheConfig() async throws {
        let h = await Harness()
        let front = HotKey(key: "ctrl+opt+r", function: "front", global: true)
        #expect(h.spy.registeredHotKeys == [[front]])

        // Unchanged global hot keys are not registered again.
        var c = h.model.config
        c.general.history = 7
        h.model.useConfig(c)
        #expect(h.spy.registeredHotKeys.count == 1)

        // A taken combination is reported, the rest of the config still applies.
        let terminal = HotKey(key: "ctrl+opt+t", command: "true", global: true)
        c.hotKeys.append(terminal)
        h.spy.takenHotKeys = ["⌃⌥T"]
        h.model.saveConfig(c)
        #expect(h.spy.registeredHotKeys.last == [front, terminal])
        #expect(h.model.workspace.status == "Global hot key ⌃⌥T could not be registered")
        #expect(h.model.config.general.history == 7)

        // Reloading a config without global hot keys unregisters them.
        h.spy.takenHotKeys = []
        c.hotKeys = [HotKey(key: "cmd+shift+t", function: "terminal")]
        try ConfigStore.save(c, to: h.model.configURL)
        h.model.loadConfig()
        #expect(h.spy.registeredHotKeys.last == [])
        #expect(h.model.workspace.status == "Config reloaded")

        L10n.with(language: "de") {
            h.spy.takenHotKeys = ["⌃⌥R"]
            c.hotKeys = [front]
            h.model.useConfig(c)
            #expect(h.model.workspace.status == "Globale Tastenkombination ⌃⌥R konnte nicht registriert werden")
        }
    }

    @Test func pressingAGlobalHotKeyRunsItsAction() async {
        let h = await Harness()
        h.spy.hotKeyPressed?(.function("front"))
        #expect(h.spy.activations == 1)
        h.spy.hotKeyPressed?(.function("ractive"))
        #expect(h.model.workspace.activeSide == .right)
    }
}
