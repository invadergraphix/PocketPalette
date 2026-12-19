import SwiftUI

@main
struct PresetDialogCheck {
  @MainActor static func main() async {
    var active = false
    var count = 0
    let binding = Binding(get: { active }, set: { active = $0 })
    for _ in 0..<2 {
      PresetDialog.present(binding) {
        precondition(active)
        count += 1
        PresetDialog.present(binding) { fatalError("Nested dialog") }
        // Simulate cancel or early validation failure.
        return
      }
      precondition(active)
      PresetDialog.present(binding) { fatalError("Duplicate menu selection") }
      await withCheckedContinuation { continuation in
        DispatchQueue.main.async { continuation.resume() }
      }
      precondition(!active)
    }
    precondition(count == 2)
    print("PASS menu double action, nested dialog, cancellation and reopening")
  }
}
