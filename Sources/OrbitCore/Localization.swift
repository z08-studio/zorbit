import Foundation

public func localized(_ english: String, _ chinese: String) -> String {
    let language = Bundle.main.preferredLocalizations.first ?? Locale.preferredLanguages.first ?? "en"
    return language.hasPrefix("zh") ? chinese : english
}
