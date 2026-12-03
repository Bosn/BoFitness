import SwiftUI

/// The interface language: a stored preference, or the first supported system language.
enum AppLanguage {
    static let supported = ["zh-Hans", "en", "ja", "ko"]
    static let preferenceKey = "interfaceLanguage"

    static var resolvedCode: String {
        let preferred = UserDefaults.standard.string(forKey: preferenceKey)
        if let preferred, supported.contains(preferred) { return preferred }
        for tag in Locale.preferredLanguages {
            let language = Locale(identifier: tag).language.languageCode?.identifier
            if language == "zh" { return "zh-Hans" }
            if let language, supported.contains(language) { return language }
        }
        return "zh-Hans"
    }

    static var locale: Locale { Locale(identifier: resolvedCode) }

    static var bundle: Bundle {
        guard let path = Bundle.main.path(forResource: resolvedCode, ofType: "lproj"),
              let bundle = Bundle(path: path) else { return .main }
        return bundle
    }
}

func L(_ key: String) -> String {
    AppLanguage.bundle.localizedString(forKey: key, value: key, table: "Localizable")
}

func displayDate(_ date: Date, includeTime: Bool = true) -> String {
    let format = Date.FormatStyle(date: .abbreviated, time: includeTime ? .shortened : .omitted)
        .locale(Locale(identifier: AppLanguage.resolvedCode))
    return date.formatted(format)
}

/// The calendar day of `date` relative to the day of `now`, counted in days: "today", "yesterday", "12 days ago".
func relativeDay(_ date: Date, now: Date = Date()) -> String {
    let formatter = RelativeDateTimeFormatter()
    formatter.locale = AppLanguage.locale
    formatter.dateTimeStyle = .named
    formatter.unitsStyle = .full
    formatter.formattingContext = .middleOfSentence
    let calendar = Calendar.current
    let days: Int = calendar.dateComponents([.day], from: calendar.startOfDay(for: date),
                                            to: calendar.startOfDay(for: now)).day ?? 0
    // Days, never weeks or months: a lifter counts rest in days.
    return formatter.localizedString(from: DateComponents(day: -days))
}

/// Sentences in a row. Chinese and Japanese full stops carry their own space; the other languages need one.
func joinSentences(_ sentences: [String]) -> String {
    let language = AppLanguage.resolvedCode
    return sentences.joined(separator: language == "zh-Hans" || language == "ja" ? "" : " ")
}

/// The weekday, month and day of `date`, such as "Saturday, November 28".
func longDateLine(_ date: Date) -> String {
    date.formatted(Date.FormatStyle().weekday(.wide).month(.wide).day().locale(AppLanguage.locale))
}
