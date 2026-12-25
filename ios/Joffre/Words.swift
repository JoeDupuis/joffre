import Foundation

enum Words {
    private static let key = "language"

    private(set) static var language = UserDefaults.standard.string(forKey: key)
    private static var bundle = bundle(for: language)

    static func say(_ words: String.LocalizationValue) -> String {
        String(localized: words, bundle: bundle)
    }

    static func speak(_ wanted: String) -> Bool {
        guard !wanted.isEmpty, wanted != language else { return false }

        language = wanted
        bundle = bundle(for: wanted)
        UserDefaults.standard.set(wanted, forKey: key)
        return true
    }

    private static func bundle(for language: String?) -> Bundle {
        language.flatMap { Bundle.main.path(forResource: $0, ofType: "lproj") }.flatMap(Bundle.init(path:)) ?? .main
    }
}
