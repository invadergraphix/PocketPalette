import SwiftUI

enum AppLanguage: String {
  case system, ja, en

  func resolved(preferred: [String] = Locale.preferredLanguages) -> Locale {
    let code = self == .system ? preferred.first ?? "en" : rawValue
    return Locale(
      identifier: Locale(identifier: code).language.languageCode?.identifier == "ja" ? "ja" : "en")
  }
}

enum AppAppearance: String {
  case system, light, dark

  var scheme: ColorScheme? {
    switch self {
    case .system: return nil
    case .light: return .light
    case .dark: return .dark
    }
  }

  static func migrate(in defaults: UserDefaults = .standard) {
    if defaults.object(forKey: "appearance") == nil,
      let dark = defaults.object(forKey: "darkPalette") as? Bool
    {
      defaults.set((dark ? Self.dark : Self.light).rawValue, forKey: "appearance")
    }
  }
}

// Store both variants so in-flight MIDI results also follow a language change.
struct StatusText: Sendable {
  let ja: String
  let en: String
  init(_ ja: String, _ en: String) {
    self.ja = ja
    self.en = en
  }
}

extension Locale {
  func ui(_ ja: String, _ en: String) -> String {
    language.languageCode?.identifier == "ja" ? ja : en
  }
}

struct PreferencesView: View {
  @AppStorage("language") private var language = AppLanguage.system
  @AppStorage("appearance") private var appearance = AppAppearance.system
  @Environment(\.locale) private var locale

  var body: some View {
    let system = locale.ui("システム設定に従う", "Follow System")
    Form {
      Picker(locale.ui("言語", "Language"), selection: $language) {
        Text(system).tag(AppLanguage.system)
        Text("日本語").tag(AppLanguage.ja)
        Text("English").tag(AppLanguage.en)
      }
      Picker(locale.ui("外観", "Appearance"), selection: $appearance) {
        Text(system).tag(AppAppearance.system)
        Text(locale.ui("ライト", "Light")).tag(AppAppearance.light)
        Text(locale.ui("ダーク", "Dark")).tag(AppAppearance.dark)
      }
    }.formStyle(.grouped).frame(width: 400, height: 150)
  }
}
