import AppKit
import SwiftUI

struct AboutButton: View {
  @Environment(\.openWindow) private var openWindow
  let locale: Locale

  var body: some View {
    Button(locale.ui("Pocket Paletteについて", "About Pocket Palette")) {
      openWindow(id: "about")
    }
  }
}

struct AboutView: View {
  @Environment(\.locale) private var locale
  @Environment(\.colorScheme) private var scheme
  private var dark: Bool { scheme == .dark }
  // Use the original silhouette without the system icon surround.
  private static let artwork = Bundle.main.url(forResource: "B2-B", withExtension: "png")
    .flatMap { NSImage(contentsOf: $0) }

  private var version: String {
    Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "DEV"
  }

  var body: some View {
    VStack(spacing: 0) {
      Image(nsImage: Self.artwork ?? NSApplication.shared.applicationIconImage)
        .resizable().scaledToFit().frame(width: 110, height: 110)
        .accessibilityHidden(true)
        .padding(.top, 12)
      Text("Pocket Palette")
        .font(.system(size: 30, weight: .semibold)).tracking(-1)
        .foregroundStyle(rgb(dark ? 0xf4f3ee : 0x20211f))
      Text(locale.ui("SMC-PAD Pocket 用 MIDI エディター", "MIDI Editor for SMC-PAD Pocket"))
        .font(.system(size: 14, weight: .medium)).padding(.top, 7)
      Text("VERSION " + version)
        .font(.system(size: 12, weight: .semibold, design: .monospaced))
        .foregroundStyle(rgb(dark ? 0x42e58b : 0x00894b)).padding(.top, 12)
      Spacer()
      Rectangle().fill(rgb(dark ? 0x494a49 : 0xc6c7c1)).frame(height: 1)
      HStack {
        Text("© INVADERGRAPHIX").font(.system(size: 11, weight: .medium, design: .monospaced))
        Spacer()
        Text(locale.ui("非公式アプリ", "Unofficial app")).font(.system(size: 11, weight: .medium))
      }.frame(height: 53)
    }
    .padding(.horizontal, 30)
    .ignoresSafeArea(.container, edges: .top)
    .frame(width: 450, height: 280)
    .foregroundStyle(rgb(dark ? 0xcdcdcc : 0x595b59))
    .background(rgb(dark ? 0x232425 : 0xebeae6).ignoresSafeArea())
  }
}
