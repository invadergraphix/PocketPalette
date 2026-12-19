import Combine
import Foundation

struct NameTarget: Identifiable {
  let slot: Int
  let pad: Int?
  var id: String {
    let bank = "p\(slot / 7 + 1).b\(slot % 7 + 1)"
    return pad.map { "\(bank).pad\($0 + 1)" } ?? bank
  }
  var label: String {
    let base = "Preset \(slot / 7 + 1)  /  Bank \(slot % 7 + 1)"
    return pad.map { "\(base)  /  PAD \($0 + 1)" } ?? base
  }
}

final class LocalNames: ObservableObject {
  private let defaults: UserDefaults
  private let key = "PocketPalette.localNames.v1"
  @Published private var values: [String: String]

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    values = defaults.dictionary(forKey: key) as? [String: String] ?? [:]
  }

  func name(_ slot: Int, pad: Int? = nil) -> String? {
    guard (0..<28).contains(slot) else { return nil }
    return values[NameTarget(slot: slot, pad: pad).id]
  }

  func save(_ text: String, for target: NameTarget) {
    guard (0..<28).contains(target.slot),
      target.pad.map({ (0..<16).contains($0) }) ?? true
    else { return }
    let name = text.trimmingCharacters(in: .whitespacesAndNewlines)
    values[target.id] = name.isEmpty ? nil : name
    defaults.set(values, forKey: key)
  }
}
