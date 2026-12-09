import SwiftUI
import ROCore

/// A question shown as a sheet (RO's requesters). Answered once.
@MainActor @Observable
final class Prompt: Identifiable {
    enum Kind {
        case choice
        case text(placeholder: String)
        case date
    }

    enum Answer: Equatable {
        case cancel
        case button(Int)
        case text(String)
        case date(Date)
    }

    let id = UUID()
    let title: String
    let message: String
    let kind: Kind
    /// Button titles; the first is the default, `cancelIndex` is triggered by Esc.
    let buttons: [String]
    let cancelIndex: Int?
    var text: String
    var date: Date
    /// Optional checkbox under the field (e.g. "Locked" in PROTECT).
    var toggleLabel: String?
    var toggle = false
    @ObservationIgnored private var continuation: CheckedContinuation<Answer, Never>?

    init(title: String, message: String = "", kind: Kind = .choice, buttons: [String],
         cancelIndex: Int? = nil, text: String = "", date: Date = Date()) {
        self.title = title
        self.message = message
        self.kind = kind
        self.buttons = buttons
        self.cancelIndex = cancelIndex
        self.text = text
        self.date = date
    }

    func wait() async -> Answer {
        await withCheckedContinuation { continuation = $0 }
    }

    func finish(_ answer: Answer) {
        continuation?.resume(returning: answer)
        continuation = nil
    }

    /// The answer for pressing button `i`.
    func answer(for i: Int) -> Answer {
        if i == cancelIndex { return .cancel }
        switch kind {
        case .choice: return .button(i)
        case .text: return i == 0 ? .text(text) : .button(i)
        case .date: return i == 0 ? .date(date) : .button(i)
        }
    }
}

extension AppModel {
    /// Shows a prompt and waits for the answer. Prompts queue up.
    func ask(_ prompt: Prompt) async -> Prompt.Answer {
        prompts.append(prompt)
        let answer = await prompt.wait()
        prompts.removeAll { $0.id == prompt.id }
        return answer
    }

    /// Returns the index of the chosen button, or nil for cancel.
    func choose(_ title: String, _ message: String = "", buttons: [String], cancel: Int? = nil) async -> Int? {
        let answer = await ask(Prompt(title: title, message: message, buttons: buttons, cancelIndex: cancel))
        if case .button(let i) = answer { return i }
        return nil
    }

    func confirm(_ title: String, _ message: String = "", ok: String) async -> Bool {
        await choose(title, message, buttons: [ok, "Cancel"], cancel: 1) == 0
    }

    /// Asks for a string; nil when cancelled.
    func askText(_ title: String, _ message: String = "", initial: String = "", ok: String = "OK") async -> String? {
        let answer = await ask(Prompt(title: title, message: message, kind: .text(placeholder: ""),
                                      buttons: [ok, "Cancel"], cancelIndex: 1, text: initial))
        if case .text(let s) = answer { return s }
        return nil
    }

    func askDate(_ title: String, _ message: String = "", initial: Date) async -> Date? {
        let answer = await ask(Prompt(title: title, message: message, kind: .date, buttons: ["Set", "Cancel"],
                                      cancelIndex: 1, date: initial))
        if case .date(let d) = answer { return d }
        return nil
    }
}

/// The sheet for the first queued prompt.
struct PromptSheet: View {
    @Bindable var prompt: Prompt
    @FocusState private var fieldFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(LocalizedStringKey(prompt.title)).font(.headline)
            if !prompt.message.isEmpty {
                Text(prompt.message).font(.system(.callout, design: prompt.message.contains("\n") ? .monospaced : .default))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            switch prompt.kind {
            case .text(let placeholder):
                TextField(placeholder, text: $prompt.text)
                    .textFieldStyle(.roundedBorder)
                    .focused($fieldFocused)
                    .onSubmit { prompt.finish(prompt.answer(for: 0)) }
                    .onAppear { fieldFocused = true }
            case .date:
                DatePicker("", selection: $prompt.date, displayedComponents: [.date, .hourAndMinute])
                    .labelsHidden()
                    .datePickerStyle(.field)
            case .choice:
                EmptyView()
            }
            if let label = prompt.toggleLabel {
                Toggle(LocalizedStringKey(label), isOn: $prompt.toggle)
            }
            HStack {
                Spacer()
                ForEach(Array(prompt.buttons.enumerated()).reversed(), id: \.offset) { i, title in
                    if i == 0 {
                        Button(LocalizedStringKey(title)) { prompt.finish(prompt.answer(for: i)) }
                            .keyboardShortcut(.defaultAction)
                    } else if i == prompt.cancelIndex {
                        Button(LocalizedStringKey(title)) { prompt.finish(.cancel) }
                            .keyboardShortcut(.cancelAction)
                    } else {
                        Button(LocalizedStringKey(title)) { prompt.finish(prompt.answer(for: i)) }
                    }
                }
            }
        }
        .padding(20)
        .frame(minWidth: 380, maxWidth: 520)
        .interactiveDismissDisabled()
    }
}
