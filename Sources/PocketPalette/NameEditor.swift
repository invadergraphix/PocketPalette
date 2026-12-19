import SwiftUI

struct NameEditor: View {
  @Environment(\.locale) private var locale
  let target: NameTarget
  @State var text: String
  let save: (String) -> Void
  @Environment(\.dismiss) private var dismiss
  @FocusState private var focused: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text(target.label).font(mono(12)).foregroundStyle(.secondary)
      Text(target.pad == nil ? locale.ui("バンク名", "Bank Name") : locale.ui("パッド名", "Pad Name")).font(
        .title2.bold())
      TextField(
        target.pad == nil ? locale.ui("例：DRUMS", "e.g. DRUMS") : locale.ui("例：キック", "e.g. KICK"),
        text: $text
      )
      .textFieldStyle(.roundedBorder).focused($focused)
      Text(
        locale.ui(
          "このMacに保存します。空欄で保存すると番号表示に戻ります。",
          "Names are stored on this Mac. Save a blank name to restore the default label.")
      )
      .font(.callout).foregroundStyle(.secondary)
      HStack {
        Spacer()
        Button(locale.ui("キャンセル", "Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
        Button(locale.ui("保存", "Save")) {
          save(text)
          dismiss()
        }.keyboardShortcut(.defaultAction)
      }
    }.padding(24).frame(width: 400)
      .onAppear { focused = true }
  }
}
