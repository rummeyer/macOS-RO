import Foundation
import Synchronization

/// The language of the texts ROCore makes (status bar, information bar, results, errors).
///
/// The keys are the English texts, with `%@` and `%lld` for arguments; translations are
/// in `Resources/<language>.lproj/Localizable.strings`. ROCore does not follow the system
/// language by itself: the app sets `language` at launch to its own language, so
/// tests stay English unless they ask for another language with `with(language:_:)`.
public enum L10n {
    private static let global = Mutex<String?>(nil)
    /// Set by `with(language:_:)` for the current task only.
    @TaskLocal private static var scoped: String?? = nil

    /// A language code like "de"; nil = English.
    public static var language: String? {
        get { scoped ?? global.withLock { $0 } }
        set { global.withLock { $0 = newValue } }
    }

    /// Runs `body` with another language for the current task (tests).
    public static func with<R>(language: String?, _ body: () throws -> R) rethrows -> R {
        try $scoped.withValue(.some(language), operation: body)
    }

    /// The translation of `key`, formatted with `args` (`%@` for strings, `%lld` for Int).
    public static func text(_ key: String, _ args: any CVarArg...) -> String {
        let language = language
        let format = language.flatMap(bundle(for:))?.localizedString(forKey: key, value: key, table: nil) ?? key
        guard !args.isEmpty else { return format }
        return String(format: format, locale: Locale(identifier: language ?? "en"), arguments: args)
    }

    /// "1 file" / "3 files": `one` and `other` are keys with one `%lld`.
    public static func count(_ n: Int, one: String, other: String) -> String {
        text(n == 1 ? one : other, n)
    }

    private static func bundle(for language: String) -> Bundle? {
        let code = Locale(identifier: language).language.languageCode?.identifier ?? language
        guard code != "en", let path = Bundle.module.path(forResource: code, ofType: "lproj") else { return nil }
        return Bundle(path: path)
    }
}
