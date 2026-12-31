import Foundation

enum PixelStrings {
    static func bundle(for language: AppLanguage) -> Bundle {
        let code: String
        switch language {
        case .system: return .main
        case .en: code = "en"
        case .hi: code = "hi"
        case .es: code = "es"
        case .fr: code = "fr"
        case .de: code = "de"
        case .pa: code = "pa"
        case .ur: code = "ur"
        case .id: code = "id"
        case .it: code = "it"
        case .ko: code = "ko"
        case .nb: code = "nb"
        case .pt: code = "pt"
        case .ru: code = "ru"
        case .zhHans: code = "zh-Hans"
        }
        guard let path = Bundle.main.path(forResource: code, ofType: "lproj"),
              let bundle = Bundle(path: path) else {
            return .main
        }
        return bundle
    }

    static func localized(_ key: String, fallback: String, language: AppLanguage = .system) -> String {
        let b = bundle(for: language)
        let value = b.localizedString(forKey: key, value: nil, table: nil)
        return value == key ? fallback : value
    }
}
