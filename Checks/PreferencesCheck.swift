import SwiftUI

@main
struct PreferencesCheck {
  static func main() {
    for (setting, preferred, expected) in [
      (AppLanguage.system, ["ja-JP"], "ja"), (.system, ["fr-FR"], "en"),
      (.system, [], "en"), (.ja, ["en-US"], "ja"), (.en, ["ja"], "en")
    ] {
      let locale = setting.resolved(preferred: preferred)
      precondition(locale.ui("ja", "en") == expected)
    }
    let suite = "local.pocketpalette.test.\(UUID())"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    AppAppearance.migrate(in: defaults)
    precondition(defaults.object(forKey: "appearance") == nil)
    for dark in [true, false] {
      defaults.removeObject(forKey: "appearance")
      defaults.set(dark, forKey: "darkPalette")
      AppAppearance.migrate(in: defaults)
      precondition(defaults.string(forKey: "appearance") == (dark ? "dark" : "light"))
      defaults.set("system", forKey: "appearance")
      AppAppearance.migrate(in: defaults)
      precondition(defaults.string(forKey: "appearance") == "system")
    }
    print("Preferences OK")
  }
}
