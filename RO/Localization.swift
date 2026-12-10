import Foundation
import ROCore

extension String {
    /// A text from Localizable.xcstrings in RO's language (`L10n.language`, set at
    /// launch), the same language ROCore's texts use. Tests switch it with
    /// `L10n.with(language:)`; nil means English.
    nonisolated init(ro value: String.LocalizationValue) {
        var resource = LocalizedStringResource(value)
        resource.locale = Locale(identifier: L10n.language ?? "en")
        self.init(localized: resource)
    }
}

extension L10n {
    /// RO's language for this run: macOS picks it as the app launches (system
    /// language or the `AppleLanguages` default written from general.language),
    /// so a changed setting takes effect at the next start. English while hosting tests.
    static var appLanguage: String? {
        AppModel.isRunningTests ? nil : Bundle.main.preferredLocalizations.first
    }
}
