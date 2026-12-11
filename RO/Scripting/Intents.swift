import AppIntents
import ROCore

// App Intents: RO's ARexx port for the Shortcuts app, `shortcuts run`, Siri and
// Spotlight. They run in the app (launched if needed) on AppModel.current; the work
// is done by the model's script functions (ScriptingModel.swift).

/// A pane, as RO's ARexx commands name it.
enum PaneParameter: String, AppEnum {
    case active, inactive, left, right

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Pane"
    static let caseDisplayRepresentations: [PaneParameter: DisplayRepresentation] = [
        .active: "Active Pane",
        .inactive: "Inactive Pane",
        .left: "Left Pane",
        .right: "Right Pane",
    ]

    var side: ScriptSide {
        switch self {
        case .active: .active
        case .inactive: .inactive
        case .left: .left
        case .right: .right
        }
    }
}

/// Which selected entries to return (GETENTRY's `Files`, `Dirs`, `Any`).
enum EntryKindParameter: String, AppEnum {
    case any, files, dirs

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Entry Kind"
    static let caseDisplayRepresentations: [EntryKindParameter: DisplayRepresentation] = [
        .any: "Files and Folders",
        .files: "Files",
        .dirs: "Folders",
    ]

    var kind: ScriptEntryKind {
        switch self {
        case .any: .any
        case .files: .files
        case .dirs: .dirs
        }
    }
}

/// LOAD side dir
struct LoadDirectoryIntent: AppIntent {
    static let title: LocalizedStringResource = "Load Directory"
    static let description = IntentDescription("Loads a directory into a pane of RO. Returns the loaded path.")
    static let supportedModes: IntentModes = .foreground

    @Parameter(title: "Directory", description: "A path; ~ is your home folder.")
    var path: String

    @Parameter(title: "Pane", default: .active)
    var pane: PaneParameter

    static var parameterSummary: some ParameterSummary {
        Summary("Load \(\.$path) in \(\.$pane)")
    }

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let model = try await AppModel.forScripting()
        let url = try await model.scriptLoad(pane.side, path: path)
        return .result(value: url.path)
    }
}

/// SIDE – which pane is the active one (the source of COPY, MOVE, …).
struct ActivatePaneIntent: AppIntent {
    static let title: LocalizedStringResource = "Activate Pane"
    static let description = IntentDescription("Makes a pane of RO the active one, the source for its functions and commands. Returns which pane is active: left or right.")
    static let supportedModes: IntentModes = .background

    @Parameter(title: "Pane", default: .inactive)
    var pane: PaneParameter

    static var parameterSummary: some ParameterSummary {
        Summary("Activate \(\.$pane)")
    }

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let model = try await AppModel.forScripting()
        return .result(value: model.scriptActivate(pane.side) == .left ? "left" : "right")
    }
}

/// PATH side
struct GetPanePathIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Pane Path"
    static let description = IntentDescription("Returns the path of the directory a pane of RO shows.")
    static let supportedModes: IntentModes = .background

    @Parameter(title: "Pane", default: .active)
    var pane: PaneParameter

    static var parameterSummary: some ParameterSummary {
        Summary("Get the path of \(\.$pane)")
    }

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let model = try await AppModel.forScripting()
        return .result(value: try model.scriptPath(pane.side).path)
    }
}

/// GETENTRY side type – all selected entries at once; the selection stays.
struct GetSelectionIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Selected Entries"
    static let description = IntentDescription("Returns the paths of the entries selected in a pane of RO.")
    static let supportedModes: IntentModes = .background

    @Parameter(title: "Pane", default: .active)
    var pane: PaneParameter

    @Parameter(title: "Entries", default: .any)
    var kind: EntryKindParameter

    static var parameterSummary: some ParameterSummary {
        Summary("Get the selected \(\.$kind) in \(\.$pane)")
    }

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<[String]> {
        let model = try await AppModel.forScripting()
        return .result(value: model.scriptSelection(pane.side, kind: kind.kind).map(\.path))
    }
}

/// BYNAME without the requester.
struct SelectByPatternIntent: AppIntent {
    static let title: LocalizedStringResource = "Select by Pattern"
    static let description = IntentDescription("Adds the entries matching a pattern (e.g. *.jpg) to the selection of a pane of RO. Returns how many match.")
    static let supportedModes: IntentModes = .background

    @Parameter(title: "Pattern", description: "Like Select by Name: *.jpg, *.{md,txt}, #?.info")
    var pattern: String

    @Parameter(title: "Pane", default: .active)
    var pane: PaneParameter

    @Parameter(title: "Files Only", default: false)
    var filesOnly: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("Select \(\.$pattern) in \(\.$pane)") {
            \.$filesOnly
        }
    }

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<Int> {
        let model = try await AppModel.forScripting()
        return .result(value: model.scriptSelect(pane.side, pattern: pattern, filesOnly: filesOnly))
    }
}

/// The function names offered in the Shortcuts editor.
struct FunctionNameOptions: DynamicOptionsProvider {
    func results() async throws -> [String] { ROFunction.allCases.map(\.displayName) }
}

/// FUNCTION name
struct RunFunctionIntent: AppIntent {
    static let title: LocalizedStringResource = "Run RO Function"
    static let description = IntentDescription("Runs one of RO's internal functions (COPY, RELOAD, BYNAME, …) as a button would, on the active pane.")
    static let supportedModes: IntentModes = .foreground

    @Parameter(title: "Function", optionsProvider: FunctionNameOptions())
    var name: String

    static var parameterSummary: some ParameterSummary {
        Summary("Run \(\.$name)")
    }

    @MainActor func perform() async throws -> some IntentResult {
        let model = try await AppModel.forScripting()
        try model.scriptFunction(name)
        return .result()
    }
}

/// COMMAND string file – shown in the status bar and the output window like any command.
struct RunCommandIntent: AppIntent {
    static let title: LocalizedStringResource = "Run Command in RO"
    static let description = IntentDescription("Runs a shell command with RO's placeholders as a button would, and returns its output. Without files it works on the selection of the active pane.")
    static let supportedModes: IntentModes = .foreground

    @Parameter(title: "Command", description: "A command as on a button, with RO's placeholders.")
    var command: String

    @Parameter(title: "Files", description: "Paths to use instead of the selection.", default: [])
    var files: [String]

    static var parameterSummary: some ParameterSummary {
        Summary("Run \(\.$command) in RO") {
            \.$files
        }
    }

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let model = try await AppModel.forScripting()
        return .result(value: try await model.scriptCommand(command, files: files))
    }
}
