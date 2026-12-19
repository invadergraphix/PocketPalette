import SwiftUI

// AppKit's runModal processes events while the original menu action is suspended.
// Reserve the dialog before leaving the menu, and release it on every exit path.
@MainActor
enum PresetDialog {
  static func present(_ active: Binding<Bool>, action: @escaping @MainActor () -> Void) {
    guard !active.wrappedValue else { return }
    active.wrappedValue = true
    DispatchQueue.main.async {
      defer { active.wrappedValue = false }
      action()
    }
  }
}
