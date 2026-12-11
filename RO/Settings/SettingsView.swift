import AppKit
import SwiftUI
import ROCore

/// RO Prefs inside the app: edits a draft of the config.
/// Save writes config.json and applies it, Use applies it for this session,
/// Cancel throws the changes away; each closes the window (as in the original RO Prefs).
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var draft = ROConfig.defaults
    @State private var loaded = false

    var body: some View {
        VStack(spacing: 0) {
            TabView {
                Tab("Switches", systemImage: "switch.2") { GeneralSettings(config: $draft) }
                Tab("Copy & Delete", systemImage: "doc.on.doc") { CopySettingsView(config: $draft) }
                Tab("Listviews", systemImage: "sidebar.squares.left") { ListviewSettings(config: $draft) }
                Tab("Drives", systemImage: "externaldrive") { DriveSettings(config: $draft) }
                Tab("Hot Dirs", systemImage: "folder.badge.gearshape") { HotDirSettings(config: $draft) }
                Tab("Buttons", systemImage: "square.grid.3x3") { ButtonSettings(config: $draft) }
                Tab("Filetypes", systemImage: "doc.badge.gearshape") { FileTypeSettings(config: $draft) }
                Tab("Archives", systemImage: "archivebox") { ArchiveSettings(config: $draft) }
                Tab("Menu & Keys", systemImage: "command") { MenuSettings(config: $draft) }
            }
            .padding(.top, 8)
            Divider()
            HStack {
                Button("Save") { if model.saveConfig(draft) { close() } }
                    .keyboardShortcut("s", modifiers: .command)
                    .help("Write config.json and use it")
                Spacer()
                Button("Use") { model.useConfig(draft); close() }
                    .help("Use these settings until RO quits, without saving")
                Spacer()
                Button("Cancel") { draft = model.config; close() }
                    .keyboardShortcut(.cancelAction)
                    .help("Discard the changes")
            }
            .padding(12)
        }
        .frame(minWidth: 720, minHeight: 520)
        .onAppear {
            if !loaded { draft = model.config; loaded = true }
        }
        .onChange(of: model.config) { _, new in
            // Reload Config from the file replaces the draft if it was not edited.
            if loaded { draft = new }
        }
    }

    /// Closes the Settings window: the one the button was clicked in, key at that moment.
    private func close() {
        NSApp.keyWindow?.close()
    }
}

// MARK: - Helpers

/// Edits a list: rows with remove buttons, drag to reorder, an add button.
struct EditableList<Item, Row: View>: View {
    @Binding var items: [Item]
    let newItem: () -> Item
    let addTitle: String
    @ViewBuilder let row: (Binding<Item>) -> Row

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            List {
                ForEach(items.indices, id: \.self) { i in
                    HStack {
                        row($items[i])
                        Button {
                            items.remove(at: i)
                        } label: {
                            Image(systemName: "minus.circle")
                        }
                        .buttonStyle(.borderless)
                        .help("Remove")
                    }
                }
                .onMove { items.move(fromOffsets: $0, toOffset: $1) }
            }
            .listStyle(.bordered(alternatesRowBackgrounds: true))
            Button {
                items.append(newItem())
            } label: {
                Label(addTitle, systemImage: "plus")
            }
        }
        .padding()
    }
}

/// Picks a function or a shell command for a button, menu item or hotkey.
struct ActionEditor: View {
    @Binding var function: String?
    @Binding var command: String?

    enum Kind: String, CaseIterable { case empty = "Empty", function = "Function", command = "Command" }

    private var kind: Binding<Kind> {
        Binding {
            if let f = function, !f.isEmpty { return .function }
            if command != nil { return .command }
            return .empty
        } set: { k in
            switch k {
            case .empty: function = nil; command = nil
            case .function: function = function ?? "copy"; command = nil
            case .command: command = command ?? ""; function = nil
            }
        }
    }

    var body: some View {
        Picker("", selection: kind) {
            ForEach(Kind.allCases, id: \.self) { Text(LocalizedStringKey($0.rawValue)).tag($0) }
        }
        .labelsHidden()
        .frame(width: 110)
        switch kind.wrappedValue {
        case .function:
            Picker("", selection: Binding { (function ?? "copy").lowercased() } set: { function = $0 }) {
                ForEach(ROFunction.allCases, id: \.rawValue) { Text($0.displayName).tag($0.rawValue) }
                // Keep an unknown or aliased name selectable.
                if let f = function?.lowercased(), ROFunction(rawValue: f) == nil {
                    Text(f.uppercased()).tag(f)
                }
            }
            .labelsHidden()
            .frame(minWidth: 140)
        case .command:
            TextField("Command, e.g. open -a Preview %f", text: Binding { command ?? "" } set: { command = $0 })
                .font(.system(.body, design: .monospaced))
        case .empty:
            Spacer()
        }
    }
}

private extension Binding where Value == String? {
    /// Edits an optional string as a plain string (empty = nil).
    var orEmpty: Binding<String> {
        Binding<String> { wrappedValue ?? "" } set: { wrappedValue = $0.isEmpty ? nil : $0 }
    }
}

// MARK: - Tabs

struct GeneralSettings: View {
    @Binding var config: ROConfig

    var body: some View {
        Form {
            Section("General") {
                Toggle("Ask before quitting", isOn: $config.general.quitVerify)
                Toggle("Show hidden files", isOn: $config.general.showHidden)
                Toggle("Enter archives like folders", isOn: $config.general.enterArchives)
                Stepper("Buffers (history): \(config.general.history)", value: $config.general.history, in: 1...500)
                Picker("Appearance", selection: $config.general.theme) {
                    Text("Mac look").tag(ThemeName.modern)
                    Text("Classic Amiga").tag(ThemeName.retro)
                    Text("MagicWB Amiga").tag(ThemeName.magicwb)
                }
                Picker("Language", selection: $config.general.language) {
                    Text("System").tag(LanguageName.system)
                    Text(verbatim: "English").tag(LanguageName.en)
                    Text(verbatim: "Deutsch").tag(LanguageName.de)
                }
                .help("Takes effect when RO is restarted")
                Picker("Drive buttons", selection: $config.general.driveButtons) {
                    Text("Normal – load into the pane above").tag(DriveButtonMode.normal)
                    Text("Active – load into the active pane").tag(DriveButtonMode.active)
                }
                Toggle("Icons on drive buttons", isOn: $config.general.driveIcons)
                Picker("Hot dirs", selection: $config.general.hotDirs) {
                    Text("Normal – ⌘1–5 left, ⌘6–0 right").tag(DriveButtonMode.normal)
                    Text("Active – into the active pane").tag(DriveButtonMode.active)
                }
                TextField("Terminal app", text: $config.general.terminal)
            }
            Section("Commands") {
                Picker("Output window", selection: $config.general.output) {
                    Text("Off").tag(OutputMode.off)
                    Text("Always").tag(OutputMode.on)
                    Text("When there is output").tag(OutputMode.auto)
                }
                Picker("When done in the background", selection: $config.general.completed) {
                    Text("Quiet").tag(CompletedMode.quiet)
                    Text("Bounce the Dock icon once").tag(CompletedMode.flash)
                    Text("Bounce until noticed").tag(CompletedMode.popup)
                }
            }
            Section("Status bar") {
                Toggle("Day", isOn: $config.general.clock.day)
                Toggle("Date", isOn: $config.general.clock.date)
                Toggle("Time", isOn: $config.general.clock.time)
                Toggle("Seconds", isOn: $config.general.clock.seconds).disabled(!config.general.clock.time)
                Toggle("Free memory", isOn: $config.general.clock.memory)
            }
        }
        .formStyle(.grouped)
    }
}

struct CopySettingsView: View {
    @Binding var config: ROConfig

    var body: some View {
        Form {
            Section("Copy") {
                Toggle("Keep dates", isOn: $config.copy.keepDates)
                Toggle("Keep permissions, tags and extended attributes", isOn: $config.copy.keepAttributes)
                Toggle("Verify copied files", isOn: $config.copy.verify)
                Toggle("Check that it fits on the target", isOn: $config.copy.checkFit)
                Picker("Existing files", selection: $config.copy.overwrite) {
                    Text("Ask").tag(OverwritePolicy.verify)
                    Text("Replace").tag(OverwritePolicy.always)
                    Text("Replace older ones").tag(OverwritePolicy.older)
                    Text("Never replace").tag(OverwritePolicy.never)
                }
            }
            Section("Delete") {
                Toggle("Move to the Trash (⌥ deletes permanently)", isOn: $config.delete.toTrash)
                Toggle("Ask before deleting", isOn: $config.delete.verify)
            }
        }
        .formStyle(.grouped)
    }
}

struct ListviewSettings: View {
    @Binding var config: ROConfig

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            PaneSettingsForm(title: "Left", settings: $config.panes.left)
            PaneSettingsForm(title: "Right", settings: $config.panes.right)
        }
    }
}

struct PaneSettingsForm: View {
    let title: String
    @Binding var settings: PaneSettings

    var body: some View {
        Form {
            Section(LocalizedStringKey(title)) {
                Picker("Page", selection: $settings.page) {
                    Text("Directory").tag(PanePage.directory)
                    Text("Buffers").tag(PanePage.buffers)
                    Text("Volumes").tag(PanePage.volumes)
                }
                Picker("First", selection: $settings.first) {
                    Text("Dirs").tag(FirstGroup.dirs)
                    Text("Files").tag(FirstGroup.files)
                    Text("Mixed").tag(FirstGroup.mixed)
                }
                Picker("Sort", selection: $settings.sort) {
                    Text("Name").tag(SortKey.name)
                    Text("Size").tag(SortKey.size)
                    Text("Date").tag(SortKey.date)
                    Text("Type").tag(SortKey.type)
                }
                Picker("Order", selection: $settings.order) {
                    Text("Ascending").tag(SortDirection.ascending)
                    Text("Descending").tag(SortDirection.descending)
                }
                HStack {
                    TextField("Load", text: $settings.load, prompt: Text("~"))
                    Button {
                        if let url = chooseFolder() { settings.load = Format.path(url) }
                    } label: { Image(systemName: "folder") }
                    .buttonStyle(.borderless)
                }
            }
            Section("Columns") {
                ForEach(Column.allCases, id: \.self) { col in
                    Toggle(col.title, isOn: Binding {
                        settings.columns.contains(col)
                    } set: { on in
                        if on {
                            settings.columns = Column.allCases.filter { settings.columns.contains($0) || $0 == col }
                        } else if col != .name {
                            settings.columns.removeAll { $0 == col }
                        }
                    })
                    .disabled(col == .name)
                }
            }
        }
        .formStyle(.grouped)
    }
}

struct DriveSettings: View {
    @Binding var config: ROConfig

    var body: some View {
        EditableList(items: $config.drives, newItem: { Drive(label: "New", path: "~") }, addTitle: "Add Drive") { $d in
            TextField("Label", text: $d.label).frame(width: 100)
            TextField("Path", text: $d.path)
            Button {
                if let url = chooseFolder() { d.path = Format.path(url) }
            } label: { Image(systemName: "folder") }
            .buttonStyle(.borderless)
        }
    }
}

struct HotDirSettings: View {
    @Binding var config: ROConfig

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("⌘1 … ⌘0 load these directories (up to 10). Buffers are put into the history at launch.")
                .font(.callout).foregroundStyle(.secondary).padding([.horizontal, .top])
            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading) {
                    Text("Hot Dirs").font(.headline).padding([.horizontal, .top])
                    EditableList(items: $config.hotDirs, newItem: { "~" }, addTitle: "Add Hot Dir") { $p in
                        TextField("Path", text: $p)
                        Button {
                            if let url = chooseFolder() { p = Format.path(url) }
                        } label: { Image(systemName: "folder") }
                        .buttonStyle(.borderless)
                    }
                }
                VStack(alignment: .leading) {
                    Text("Buffers").font(.headline).padding([.horizontal, .top])
                    EditableList(items: $config.buffers, newItem: { "~" }, addTitle: "Add Buffer") { $p in
                        TextField("Path", text: $p)
                    }
                }
            }
        }
    }
}

struct ButtonSettings: View {
    @Binding var config: ROConfig
    @State private var bank = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Picker("Bank", selection: $bank) {
                    ForEach(config.banks.indices, id: \.self) { Text("Bank \($0 + 1)").tag($0) }
                }
                .frame(width: 160)
                Button("Add Bank") {
                    config.banks.append(Array(repeating: nil, count: 24))
                    bank = config.banks.count - 1
                }
                Button("Remove Bank") {
                    config.banks.remove(at: bank)
                    bank = max(0, bank - 1)
                }
                .disabled(config.banks.count <= 1)
                Spacer()
                Text("_ marks the shortcut letter: _Copy").font(.callout).foregroundStyle(.secondary)
            }
            .padding([.horizontal, .top])
            if config.banks.indices.contains(bank) {
                List {
                    ForEach(slots.indices, id: \.self) { i in
                        HStack {
                            Text("\(i / 8 + 1)·\(i % 8 + 1)").monospacedDigit().foregroundStyle(.secondary).frame(width: 34)
                            ButtonSlotEditor(slot: slotBinding(i))
                        }
                    }
                    .onMove { from, to in
                        var s = slots
                        s.move(fromOffsets: from, toOffset: to)
                        config.banks[bank] = s
                    }
                }
                .listStyle(.bordered(alternatesRowBackgrounds: true))
                .padding([.horizontal, .bottom])
            }
        }
        .onChange(of: config.banks.count) { if bank >= config.banks.count { bank = 0 } }
    }

    /// The 24 slots of the bank (shorter banks are padded with empty slots).
    private var slots: [ButtonConfig?] {
        let b = config.banks[bank]
        return Array(b.prefix(24)) + Array(repeating: nil, count: max(0, 24 - b.count))
    }

    private func slotBinding(_ i: Int) -> Binding<ButtonConfig?> {
        Binding {
            slots[i]
        } set: { new in
            var s = slots
            s[i] = new
            // Trailing empty slots are not written.
            while let last = s.last, last == nil { s.removeLast() }
            config.banks[bank] = s
        }
    }
}

struct ButtonSlotEditor: View {
    @Binding var slot: ButtonConfig?

    var body: some View {
        TextField("Label", text: Binding { slot?.label ?? "" } set: { label in
            if slot == nil { slot = ButtonConfig(label: label, function: nil, command: "") } else { slot?.label = label }
        })
        .frame(width: 120)
        ActionEditor(function: Binding { slot?.function } set: { f in
            if f == nil && slot?.command == nil { slot = nil; return }
            if slot == nil { slot = ButtonConfig(label: f?.capitalized ?? "") }
            slot?.function = f
        }, command: Binding { slot?.command } set: { c in
            if c == nil && slot?.function == nil { slot = nil; return }
            if slot == nil { slot = ButtonConfig(label: "") }
            slot?.command = c
        })
    }
}

struct FileTypeSettings: View {
    @Binding var config: ROConfig

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Form {
                Section("Built-in types") {
                    TextField("Text files", text: $config.fileTypes.text)
                    TextField("Binary files", text: $config.fileTypes.binary)
                    TextField("Empty / unreadable", text: $config.fileTypes.default)
                }
                .font(.system(.body, design: .monospaced))
            }
            .formStyle(.grouped)
            .frame(height: 170)
            Text("Custom types, checked in order. Pattern: *.jpg, *.{md,txt}, #?.info · Magic: GIF8?a or $FFD8FF")
                .font(.callout).foregroundStyle(.secondary).padding(.horizontal)
            EditableList(items: $config.fileTypes.custom, newItem: { CustomType(pattern: "*.ext", name: "New Type", action: "open %f") },
                         addTitle: "Add Filetype") { $t in
                TextField("Name", text: $t.name).frame(width: 110)
                TextField("Pattern", text: $t.pattern).frame(width: 90)
                TextField("Magic", text: $t.magic).frame(width: 80)
                TextField("Command", text: $t.action).font(.system(.body, design: .monospaced))
            }
        }
    }
}

struct ArchiveSettings: View {
    @Binding var config: ROConfig

    var body: some View {
        EditableList(items: $config.archiveTypes,
                     newItem: { ArchiveType(pattern: "*.ext", name: "New Archive", list: "", extract: "") },
                     addTitle: "Add Archive Type") { $a in
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    TextField("Name", text: $a.name).frame(width: 120)
                    TextField("Pattern", text: $a.pattern).frame(width: 110)
                    TextField("Magic", text: $a.magic).frame(width: 90)
                }
                HStack {
                    TextField("List (LISTARC)", text: $a.list)
                    TextField("Extract (UNARC)", text: $a.extract)
                }
                .font(.system(.body, design: .monospaced))
            }
        }
    }
}

struct MenuSettings: View {
    @Binding var config: ROConfig

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("User Menu").font(.headline).padding([.horizontal, .top])
            EditableList(items: $config.menu, newItem: { MenuItem(label: "New Item", function: "reveal") },
                         addTitle: "Add Menu Item") { $m in
                TextField("Title", text: $m.label).frame(width: 140)
                ActionEditor(function: $m.function, command: $m.command)
            }
            Text("Hot Keys, e.g. cmd+shift+t, ctrl+opt+x").font(.headline).padding(.horizontal)
            EditableList(items: $config.hotKeys, newItem: { HotKey(key: "cmd+shift+", function: "terminal") },
                         addTitle: "Add Hot Key") { $h in
                TextField("Key", text: $h.key).frame(width: 140).font(.system(.body, design: .monospaced))
                Toggle("Global", isOn: $h.global)
                    .help("Works in every app, not only while RO is active – FRONT brings RO to the front")
                ActionEditor(function: $h.function, command: $h.command)
            }
        }
    }
}

@MainActor
func chooseFolder() -> URL? {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.allowsMultipleSelection = false
    return panel.runModal() == .OK ? panel.url : nil
}

extension Column {
    var settingsTitle: String { title }
}
