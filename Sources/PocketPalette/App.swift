import AppKit
import Combine
import PadMIDI
import SwiftUI

@main
struct PaletteApp: App {
  @AppStorage("language") private var language = AppLanguage.system
  @AppStorage("appearance") private var appearance = AppAppearance.system
  init() { AppAppearance.migrate() }
  var body: some Scene {
    Window("Pocket Palette", id: "palette") {
      Editor().environment(\.locale, language.resolved())
        .preferredColorScheme(appearance.scheme)
    }.windowResizability(.contentSize)
    .commands {
      CommandGroup(replacing: .appInfo) {
        AboutButton(locale: language.resolved())
      }
    }
    Window("Pocket Palette", id: "about") {
      AboutView()
        .environment(\.locale, language.resolved())
        .preferredColorScheme(appearance.scheme)
    }
    .windowStyle(.hiddenTitleBar)
    .windowResizability(.contentSize)
    .defaultPosition(.center)
    Settings {
      PreferencesView().environment(\.locale, language.resolved())
        .preferredColorScheme(appearance.scheme)
    }
  }
}

func rgb(_ value: Int) -> Color {
  Color(
    .sRGB, red: Double(value >> 16) / 255,
    green: Double((value >> 8) & 255) / 255,
    blue: Double(value & 255) / 255, opacity: 1)
}

private struct Pad: Equatable {
  var channel, note, low, high, led: Int
  let isNote: Bool

  init(_ index: Int) {
    func field(_ f: Int32) -> Int { Int(pad_field(Int32(index), f)) }
    channel = field(1) + 1
    note = field(2)
    low = field(3)
    high = field(4)
    led = field(8)
    isNote = field(0) == 0 && field(3) <= field(4) && field(1) < 16 && (2...4).allSatisfy { field(Int32($0)) < 128 }
  }

  var name: String {
    let names = ["C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B"]
    return "\(names[note % 12])\(note / 12 - 1)"
  }
}

private struct MIDISettings: View {
  @Environment(\.locale) private var locale
  let index: Int
  let initial: Pad
  @State var draft: Pad
  let send: (Pad) -> Void
  @Environment(\.dismiss) private var dismiss

  private func control(_ label: String, _ value: Binding<Int>, _ range: ClosedRange<Int>)
    -> some View
  {
    HStack {
      Text(label).frame(width: 110, alignment: .leading)
      Slider(
        value: Binding(
          get: { Double(value.wrappedValue) },
          set: { value.wrappedValue = Int($0.rounded()) }),
        in: Double(range.lowerBound)...Double(range.upperBound), step: 1
      )
      .accessibilityLabel(label)
      Text("\(value.wrappedValue)").monospacedDigit().frame(width: 34, alignment: .trailing)
      Stepper(label, value: value, in: range).labelsHidden()
    }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("PAD \(index+1)   ·   \(draft.name)").font(.title2.bold())
      control(locale.ui("ノート番号", "Note Number"), $draft.note, 0...127)
      control(locale.ui("チャンネル", "Channel"), $draft.channel, 1...16)
      control("MinVel", $draft.low, 0...127)
      control("MaxVel", $draft.high, 0...127)
      control("LED", $draft.led, 0...255)
      if draft.low > draft.high {
        Text(locale.ui("MinVel は MaxVel 以下にしてください。", "MinVel must not exceed MaxVel."))
          .foregroundStyle(.red)
      } else {
        Text(
          locale.ui(
            "送信すると本体の設定が変わります。RGB値は維持します。",
            "Sending changes the device settings. RGB stays unchanged.")
        ).foregroundStyle(.secondary)
      }
      HStack {
        Button(locale.ui("変更を戻す", "Revert")) { draft = initial }
        Spacer()
        Button(locale.ui("キャンセル", "Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
        Button(locale.ui("設定を送信", "Send Settings")) { send(draft) }
          .disabled(draft == initial || draft.low > draft.high)
      }
    }.padding(24).frame(width: 460)
  }
}

func mono(_ s: CGFloat) -> Font { .system(size: s, weight: .medium, design: .monospaced) }

func number(_ i: Int) -> String { String(format: "%02d", i) }
let palette = [
  0xff3030, 0xff8000, 0xffde00, 0x50ed36, 0x00ebad, 0x00dfff, 0x2565ff, 0x914aff, 0xf239ac,
  0xffffff, 0x000000,
  0xff765e, 0xffa667, 0xffed82, 0xaff495, 0x8cebe0, 0x7edfff,
  0x82a6ff, 0xb895ff, 0xff99d4, 0xf4eede, 0x8b8d90,
  0xbd2443, 0xd45f1a, 0xc89b19, 0x138768, 0x225bb8, 0x753cbc,
]
struct Editor: View {
  @Environment(\.locale) private var locale
  @Environment(\.colorScheme) private var scheme
  private var dark: Bool { scheme == .dark }
  @StateObject private var names = LocalNames()
  @State private var renaming: NameTarget?
  @FocusState private var reloadFocused: Bool
  @State private var editing = false
  @State private var follow = true
  private let clock = Timer.publish(every: 0.06, on: .main, in: .common).autoconnect()



  private func checkConnection() {
    guard slot >= 0, !busy else { return }
    if pad_disconnected() == 0 {
      Self.worker.async { _ = pad_check_connection() }
      return
    }
    slot = -1
    viewed = -1
    editing = false
    picking = false
    confirming = false
    pads = []
    original = []
    colors = Array(repeating: 0x383942, count: 16)
    message = StatusText(
      "接続が切れました。Pocketを1台だけUSB接続し、再度読み込んでください。",
      "Connection lost. Connect one Pocket via USB and click Connect & Read.")
  }

  private func followHit() {
    let hit = Int(pad_take_hit())
    guard hit >= 0, follow, live, !busy, !editing, !picking, renaming == nil else { return }
    let matches = pads.indices.filter {
      let p = pads[$0]
      return p.isNote && (p.channel - 1) * 128 + p.note == hit
    }
    if matches.count == 1 { selected = matches[0] }
  }

  private func submit(_ pad: Pad) {
    guard live, !busy, pad.isNote else { return }
    let i = selected
    editing = false
    busy = true
    message = StatusText("本体の設定を確認中…", "Checking device settings…")
    Self.worker.async {
      let ok =
        pad_settings(
          Int32(i), Int32(pad.channel), Int32(pad.note),
          Int32(pad.low), Int32(pad.high), Int32(pad.led)) == 0
      DispatchQueue.main.async {
        busy = false
        if ok {
          pads[i] = pad
          message = StatusText(
            "PAD \(i+1) の設定を本体から読み返しました。", "Verified settings for PAD \(i+1) on the device.")
        } else {
          slot = -1
          message = StatusText(
            "一部反映された可能性があります。再接続して確認してください。",
            "Some changes may have been applied. Reconnect to check.")
        }
      }
    }
  }

  @State private var pads = [Pad]()
  @State private var viewed = -1
  private var live: Bool { slot >= 0 && slot == viewed }

  @State private var colors = Array(repeating: 0x383942, count: 16)
  @State private var original = [Int]()
  @State private var selected = 0
  @State private var slot = -1
  @State private var busy = false
  @State private var message = StatusText(
    "MidiSuiteを終了し、PocketをUSBで接続してください。", "Quit MidiSuite and connect your Pocket via USB.")
  @State private var picking = false
  @State private var custom = Color.white
  private static let worker = DispatchQueue(label: "PocketPalette.MIDI")

  @State private var confirming = false

  private func importFile() {
    let panel = NSOpenPanel()
    panel.title = locale.ui(
      "Preset \(viewed/7+1) に読み込む .spp を選択", "Choose an .spp file for Preset \(viewed/7+1)")
    panel.allowsMultipleSelection = false
    guard panel.runModal() == .OK, slot >= 0, pad_disconnected() == 0, let url = panel.url else { return }
    guard url.pathExtension.lowercased() == "spp",
      (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) == Backup.size,
      let data = try? Data(contentsOf: url), Backup.valid(Array(data))
    else {
      message = StatusText(
        "未対応のファイルです。Note形式の .spp を選んでください。",
        "Unsupported file. Choose an .spp file with Note pads only.")
      return
    }
    do {
      try Integrity.check(data, at: url)
    } catch {
      message = StatusText(
        "SHA256SUMS と照合できないため復元を中止しました。元のバックアップを確認してください。",
        "Restore canceled. Could not verify SHA256SUMS. Check the original backup.")
      return
    }
    manage(destination: viewed / 7, file: Array(data), name: url.lastPathComponent)
  }

  private func manage(
    destination: Int? = nil, file: [UInt8]? = nil, name: String? = nil, persist: Bool = false
  ) {
    guard !busy, viewed >= 0 else { return }
    let source = viewed / 7
    if persist {
      let alert = NSAlert()
      alert.messageText = locale.ui("本体の全4プリセットを永続保存しますか？", "Save all four presets to the device?")
      alert.informativeText =
        locale.ui(
          "本体上の現在の設定で、電源を切っても残る設定を上書きします。先に現在の4件をMacへバックアップします。保存中はほかのエディターを終了し、USBを抜かないでください。",
          "This overwrites all four presets retained after power off with the current device settings. A backup will be saved to your Mac first. Close other editors and keep USB connected."
        )
      alert.addButton(withTitle: locale.ui("キャンセル", "Cancel"))
      alert.addButton(withTitle: locale.ui("バックアップ先を選ぶ…", "Choose Backup Folder…"))
      guard alert.runModal() == .alertSecondButtonReturn, slot >= 0, pad_disconnected() == 0 else { return }
    }
    if let dest = destination {
      let alert = NSAlert()
      alert.messageText = locale.ui(
        "Preset \(dest+1) の全112パッドを上書きしますか？", "Overwrite all 112 pads in Preset \(dest+1)?")
      let title = name ?? "Preset \(source+1)"
      alert.informativeText =
        locale.ui(
          "コピー元：\(title)\n全4件をバックアップ後、Note設定・RGB・LEDを送信します。選択バンクと末尾の設定は保持します。中断時は一部だけ反映されることがあります。永続保存は行いません。",
          "Source: \(title)\nAll four presets will be backed up first. Note, RGB and LED settings will be copied. The selected bank and remaining preset settings will stay unchanged. Interruptions may leave partial changes. This does not save to permanent memory."
        )
      alert.addButton(withTitle: locale.ui("キャンセル", "Cancel"))
      alert.addButton(withTitle: locale.ui("保存先を選んで上書き", "Choose Folder and Overwrite"))
      guard alert.runModal() == .alertSecondButtonReturn, slot >= 0, pad_disconnected() == 0 else { return }
    }
    let panel = NSOpenPanel()
    panel.canChooseFiles = false
    panel.canChooseDirectories = true
    panel.canCreateDirectories = true
    panel.prompt =
      persist
      ? locale.ui("バックアップして全4件を永続保存", "Back Up and Save All to Device")
      : destination == nil
        ? locale.ui("バックアップ", "Back Up") : locale.ui("バックアップして上書き", "Back Up and Overwrite")
    panel.message = locale.ui(
      "4プリセットのバックアップ先を選んでください。専用フォルダを作成します。",
      "Choose where to create a backup folder for all four presets.")
    guard panel.runModal() == .OK, slot >= 0, pad_disconnected() == 0, let parent = panel.url else { return }
    let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
    let folder = parent.appendingPathComponent("Pocket-\(stamp)-\(UUID().uuidString.prefix(6))")
    busy = true
    message = StatusText("4プリセットを読み取り、照合しています…", "Reading and verifying all four presets…")
    Self.worker.async {
      do {
        let presets = try (0..<4).map(Backup.snapshot)
        try Backup.archive(presets, in: folder)
        if persist {
          DispatchQueue.main.async {
            message = StatusText(
              "全4件を照合・保存中です。USBを抜かないでください。",
              "Verifying and saving all four presets. Keep USB connected.")
          }
          try Backup.persist(presets)
        }
        if let dest = destination {
          let bytes = file ?? presets[source]
          guard Backup.valid(bytes), Backup.valid(presets[dest]) else {
            throw Backup.Failure.invalid
          }
          DispatchQueue.main.async {
            message = StatusText(
              "Preset \(dest+1) に送信中です。USBを抜かないでください。",
              "Sending to Preset \(dest+1). Keep USB connected.")
          }
          if file == nil, try Backup.snapshot(source) != bytes {
            throw Backup.Failure.changed
          }
          guard pad_restore_notes(Int32(dest), presets[dest], bytes, Int32(Backup.size)) == 0 else {
            throw Backup.Failure.partial
          }
        }
        DispatchQueue.main.async {
          busy = false
          if let dest = destination {
            load(
              completion: StatusText(
                "Preset \(dest+1) の112パッドを照合しました。本体の表示に戻りました。",
                "Verified all 112 pads in Preset \(dest+1). Showing the active bank."))
          } else if persist {
            message = StatusText(
              "本体から保存応答を受信し、全4件を照合しました。", "Device acknowledged the save. All four presets verified."
            )
          } else {
            message = StatusText("4プリセットをバックアップしました。", "Backed up all four presets.")
          }
          NSWorkspace.shared.activateFileViewerSelecting([folder])
        }
      } catch {
        DispatchQueue.main.async {
          busy = false
          switch error {
          case Backup.Failure.changed:
            message = StatusText(
              "内容が変わったため操作を中止しました。再読み込みしてください。",
              "Settings changed. Operation canceled. Reload the device.")
            NSWorkspace.shared.activateFileViewerSelecting([folder])
          case Backup.Failure.uncertain:
            slot = -1
            message = StatusText(
              "保存結果が不明です。再送せず、再接続して内容を確認してください。",
              "Save unconfirmed. Reconnect and check before trying again.")
            NSWorkspace.shared.activateFileViewerSelecting([folder])
          case Backup.Failure.partial:
            slot = -1
            message = StatusText(
              "一部反映の可能性があります。再接続して確認してください。",
              "Some changes may have been applied. Reconnect to check.")
            NSWorkspace.shared.activateFileViewerSelecting([folder])
          case Backup.Failure.invalid:
            message = StatusText(
              "Note以外の設定があります。バックアップのみ完了しました。",
              "Non-Note settings detected. Backup completed without overwriting.")
            NSWorkspace.shared.activateFileViewerSelecting([folder])
          default:
            message = StatusText(
              "バックアップに失敗しました。本体への送信は行っていません。", "Backup failed. No changes sent to the device.")
          }
        }
      }
    }
  }

  @State private var presetDialogActive = false

  @MainActor
  private func presentPresetDialog(_ action: @escaping @MainActor () -> Void) {
    guard !busy, slot >= 0, viewed >= 0 else { return }
    let target = viewed
    PresetDialog.present($presetDialogActive) {
      guard !busy, slot >= 0, target == viewed else { return }
      action()
    }
  }

  private var presetMenu: some View {
    Menu(locale.ui("プリセット管理", "Presets")) {
      Button(locale.ui("本体に全4件を永続保存…", "Save All Four Presets to Device…")) {
        presentPresetDialog { manage(persist: true) }
      }
      Button(locale.ui("全4件をバックアップ…", "Back Up All Four Presets…")) { presentPresetDialog { manage() } }
      Button(
        locale.ui("Preset \(viewed/7+1) を書き出す…", "Export Preset \(viewed/7+1)…"),
        action: { presentPresetDialog(exportPreset) })
      Divider()
      Button(
        locale.ui(".spp を Preset \(viewed/7+1) に読み込む…", "Import .spp into Preset \(viewed/7+1)…"),
        action: { presentPresetDialog(importFile) })
      Menu(locale.ui("Preset \(viewed/7+1) のパッドを複製", "Copy Pads from Preset \(viewed/7+1)")) {
        ForEach(0..<4, id: \.self) { p in
          Button(locale.ui("Preset \(p+1) へ…", "To Preset \(p+1)…")) { presentPresetDialog { manage(destination: p) } }
            .disabled(p == viewed / 7)
        }
      }
    }.fixedSize().disabled(slot < 0 || busy)
  }

  private func exportPreset() {
    guard !busy, viewed >= 0 else { return }
    let p = viewed / 7
    let panel = NSSavePanel()
    panel.nameFieldStringValue = "Pocket-Preset-\(p+1).spp"
    guard panel.runModal() == .OK, slot >= 0, pad_disconnected() == 0, let url = panel.url else { return }
    busy = true
    message = StatusText("Preset \(p+1) を読み取り、照合しています…", "Reading and verifying Preset \(p+1)…")
    Self.worker.async {
      var bytes = [UInt8](repeating: 0, count: 2931)
      let result = pad_export(Int32(p), &bytes, 2931)
      let status: StatusText
      if result == 2931 {
        do {
          try Data(bytes).write(to: url, options: .atomic)
          status = StatusText("Preset \(p+1) をMacに書き出しました。", "Exported Preset \(p+1) to your Mac.")
        } catch {
          status = StatusText(
            "書き出せませんでした。保存先を確認してください。", "Export failed. Check the destination folder.")
        }
      } else {
        status = StatusText("データを確認できません。再読み込みしてください。", "Could not verify data. Reload the device.")
      }
      DispatchQueue.main.async {
        busy = false
        message = status
      }
    }
  }

  private func load(
    _ target: Int = -1, activate: Bool = false, preset: Int? = nil, completion: StatusText? = nil
  ) {
    guard !busy, !presetDialogActive else { return }
    if target < 0 && preset == nil && pad_prepare() != 0 {
      message = StatusText("CoreMIDIを開始できません。", "Could not start CoreMIDI.")
      return
    }
    let slotBeforeLoad = slot
    busy = true
    message = StatusText("本体から配色を読み込んでいます…", "Reading pad colors from the device…")
    Self.worker.async {
      let destination: Int
      let s: Int
      if let p = preset {
        let bank = Int(pad_bank(Int32(p)))
        destination = p * 7 + bank
        s = bank < 0 ? -1 : Int(pad_preview(Int32(destination)))
      } else {
        destination = target
        if activate {
          s = Int(pad_activate(Int32(target)))
        } else {
          s = Int(target < 0 ? pad_connect() : pad_preview(Int32(target)))
        }
      }
      let details = s >= 0 ? (0..<16).map(Pad.init) : []
      let values = (0..<16).map { Int(pad_color(Int32($0))) }
      DispatchQueue.main.async {
        busy = false
        slot = s
        pads = details
        viewed = s < 0 || destination < 0 ? s : destination
        if s >= 0 {
          colors = values
          if !live && slotBeforeLoad != s { original = [] }
          else if live && (destination < 0 || slotBeforeLoad != s || original.isEmpty) { original = values }
          if let completion {
            message = completion
          } else {
            message =
              !live
              ? StatusText(
                "閲覧中 · 演奏先を変えるには「本体に切替」を押してください。",
                "Previewing a bank. Click Activate to switch the device.")
              : StatusText(
                "パッドを選び、色をクリックすると本体に送信します。",
                "Select a pad. Clicking a color sends it to the device immediately.")
          }
        } else {
          colors = Array(repeating: 0x383942, count: 16)
          message =
            activate
            ? StatusText(
              "切替結果が不明です。再接続して本体の状態を確認してください。",
              "Switch unconfirmed. Reconnect to check the active bank.")
            : StatusText(
              "読み込めませんでした。Pocketを1台だけUSB接続し、他のMIDIアプリを閉じてください。",
              "Read failed. Connect one Pocket via USB and close other MIDI editors.")
        }
      }
    }
  }

  private func apply(_ rgb: Int) {
    guard !busy, live, notePad != nil, colors[selected] != rgb else { return }
    let i = selected
    busy = true
    message = StatusText("本体を確認中…", "Checking the device…")
    Self.worker.async {
      let result = Int(pad_apply(Int32(i), Int32(rgb)))
      DispatchQueue.main.async {
        busy = false
        if result == rgb {
          colors[i] = rgb
          message = StatusText(
            "PAD \(i+1) の色を本体から読み返しました。", "Verified the color of PAD \(i+1) on the device.")
        } else {
          slot = -1
          message = StatusText(
            "変更を確認できません。送信を停止しました。再接続してください。",
            "Change unconfirmed. Sending stopped. Please reconnect.")
        }
      }
    }
  }

  var accentGreen: Color { rgb(dark ? 0x42e58b : 0x00894b) }
  @State private var page = 0
  private let capacity = 11
  var pageCount: Int { max(1, (palette.count + capacity - 1) / capacity) }
  var paper: Color { rgb(dark ? 0x232425 : 0xebeae6) }
  var ink: Color { rgb(dark ? 0xf0efe9 : 0x20211f) }
  var muted: Color { rgb(dark ? 0xb1b2ae : 0x64645e) }
  func panelCaption(_ text: String) -> some View {
    Text(text).font(mono(10)).tracking(1).foregroundStyle(muted)
  }

  private var currentPad: Pad? { pads.indices.contains(selected) ? pads[selected] : nil }
  private var notePad: Pad? { currentPad?.isNote == true ? currentPad : nil }
  var divider: some View { Rectangle().fill(ink.opacity(0.22)).frame(height: 1) }
  func chooser(_ title: String, _ count: Int, _ value: Binding<Int>) -> some View {
    HStack(spacing: 5) {
      panelCaption(title).fixedSize().padding(.trailing, 7)
      ForEach(0..<count, id: \.self) { i in
        Button {
          if value.wrappedValue != i { value.wrappedValue = i }
        } label: {
          Text("\(i+1)").font(mono(13)).frame(width: 32, height: 28)
            .foregroundStyle(value.wrappedValue == i ? paper : ink)
            .background(
              value.wrappedValue == i ? ink : rgb(dark ? 0x38393a : 0xdeddd8),
              in: RoundedRectangle(cornerRadius: 4))
        }.accessibilityLabel("\(title) \(i+1)")
          .help(
            title == "BANK" ? (names.name(viewed / 7 * 7 + i) ?? "Bank \(i+1)") : "Preset \(i+1)")
      }
    }
  }
  func tile(_ i: Int) -> some View {
    let pad = pads.indices.contains(i) && pads[i].isNote ? pads[i] : nil
    let title = names.name(viewed, pad: i)
    let n = colors[i]
    let r = n >> 16
    let g = n >> 8 & 255
    let b = n & 255
    let glow = Double(max(r, g, b)) / 255
    let tone: Color =
      Double(299 * r + 587 * g + 114 * b) * (1 - 0.23 * glow) + 58650 * glow > 119000
      ? rgb(0x20211f) : .white
    let shape = RoundedRectangle(cornerRadius: 6, style: .circular)
    return Button {
      selected = i
    } label: {
      shape.fill(rgb(n)).frame(width: 96, height: 96)
        .overlay(
          shape.fill(
            RadialGradient(
              colors: [
                .white.opacity(0.39 * glow), .white.opacity(0.31 * glow),
                .white.opacity(0.23 * glow),
              ], center: .center, startRadius: 0, endRadius: 68))
        )
        .overlay(shape.strokeBorder(Color.black.opacity(0.17), lineWidth: 1))
        .overlay {
          VStack(alignment: .leading) {
            HStack {
              Text(title == nil ? "PAD" : number(i + 1)).font(mono(11))
              Spacer()
              if selected == i { Circle().fill(tone).frame(width: 6, height: 6) }
            }
            Spacer()
            Text(verbatim: title ?? number(i + 1))
              .font(.system(size: title == nil ? 27 : 18, weight: .medium))
              .lineLimit(2).minimumScaleFactor(0.68).multilineTextAlignment(.leading)
          }.padding(10).foregroundStyle(tone)
        }
        .overlay(shape.inset(by: -4).stroke(ink, lineWidth: selected == i ? 2 : 0))
        .contentShape(shape)
    }
    .simultaneousGesture(
      TapGesture(count: 2).onEnded {
        guard slot >= 0, !busy else { return }
        selected = i
        renaming = NameTarget(slot: viewed, pad: i)
      }
    )
    .disabled(slot < 0 || busy)
    .help(
      (title.map { $0 + "  /  " } ?? "")
        + (pad.map { "PAD \(i+1)   /   Note \($0.note)   /   Ch \($0.channel)" } ?? "PAD \(i+1)")
        + locale.ui("  ·  ダブルクリックで名前を編集", "  ·  Double-click to rename"))
  }
  func parameter(_ title: String, _ value: Int?) -> some View {
    VStack(alignment: .leading, spacing: 3) {
      panelCaption(title)
      Text(value.map(String.init) ?? "—").font(.system(size: 24, weight: .medium)).monospacedDigit()
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
  private var bankTitle: some View {
    HStack(spacing: 10) {
      panelCaption(viewed < 0 ? "BANK —" : "BANK " + number(viewed % 7 + 1))
      Text(verbatim: names.name(viewed) ?? locale.ui("バンク名を追加", "Add Bank Name"))
        .font(.system(size: 14, weight: .medium)).foregroundStyle(
          names.name(viewed) == nil ? muted : ink
        )
        .lineLimit(1).onTapGesture(count: 2) { renaming = NameTarget(slot: viewed, pad: nil) }
      Button {
        renaming = NameTarget(slot: viewed, pad: nil)
      } label: {
        Image(systemName: "pencil").frame(width: 24, height: 24).contentShape(Rectangle())
      }.accessibilityLabel(locale.ui("バンク名を編集", "Edit Bank Name"))
      Spacer(minLength: 0)
    }.disabled(viewed < 0 || slot < 0 || busy)
      .help(names.name(viewed) ?? locale.ui("このMacにバンク名を保存", "Save the bank name on this Mac"))
  }

  var details: some View {
    let pad = notePad
    return VStack(alignment: .leading, spacing: 0) {
      HStack {
        Text("PAD  " + number(selected + 1)).font(mono(13))
        Button {
          renaming = NameTarget(slot: viewed, pad: selected)
        } label: {
          Image(systemName: "pencil").frame(width: 24, height: 24).contentShape(Rectangle())
        }.disabled(slot < 0 || busy).accessibilityLabel(locale.ui("パッド名を編集", "Edit Pad Name"))
        Spacer()
        Button(locale.ui("MIDI編集…", "Edit MIDI…")) { editing = true }.disabled(
          !live || busy || pad == nil)
        Circle().fill(live ? accentGreen : muted).frame(width: 8, height: 8)
      }
      VStack(alignment: .leading, spacing: 4) {
        Text(verbatim: names.name(viewed, pad: selected) ?? "PAD " + number(selected + 1))
          .font(.system(size: 40, weight: .medium)).tracking(-1)
          .lineLimit(1).minimumScaleFactor(0.42).frame(maxWidth: .infinity, alignment: .leading)
          .contentShape(Rectangle()).onTapGesture(count: 2) {
            if slot >= 0 && !busy { renaming = NameTarget(slot: viewed, pad: selected) }
          }.help(
            names.name(viewed, pad: selected)
              ?? locale.ui("ダブルクリックで名前を編集", "Double-click to rename"))
        Text(pad.map { "MIDI  \($0.note)  ·  \($0.name)" } ?? (slot < 0 ? "OFFLINE" : "TYPE —"))
          .font(mono(12)).foregroundStyle(muted)
      }.frame(height: 86)
      divider
      HStack(spacing: 0) {
        parameter("CH", pad?.channel)
        parameter("MIN", pad?.low)
        parameter("MAX", pad?.high)
        parameter("LED", currentPad?.led)
      }.padding(.vertical, 19)
      divider
      Spacer()
      HStack {
        panelCaption("COLOR")
        Spacer()
        Text(String(format: "#%06X", colors[selected])).font(mono(14))
      }
      VStack(spacing: 10) {
        ForEach(0..<2, id: \.self) { row in
          HStack(spacing: 10) {
            ForEach(0..<6, id: \.self) { col in
              let cell = row * 6 + col
              swatch(cell == capacity ? -1 : page * capacity + cell)
            }
          }
        }
      }.disabled(!live || busy || notePad == nil).frame(width: 242, height: 74).padding(.vertical, 17)
      HStack {
        Button {
          if original.indices.contains(selected) { apply(original[selected]) }
        } label: {
          Label(locale.ui("元の色に戻す", "Reset Color"), systemImage: "arrow.uturn.backward").font(
            .system(size: 12))
        }.disabled(
          !live || busy || notePad == nil || !original.indices.contains(selected)
            || original[selected] == colors[selected])
        Spacer()
        if pageCount > 1 {
          HStack(spacing: 2) {
            Button {
              page = max(0, page - 1)
            } label: {
              Image(systemName: "chevron.left").frame(width: 26, height: 28).contentShape(
                Rectangle())
            }.disabled(page == 0).accessibilityLabel(locale.ui("前の色", "Previous colors"))
            Text("\(page+1) / \(pageCount)").font(mono(11)).lineLimit(1)
              .minimumScaleFactor(0.65).frame(width: 62)
            Button {
              page = min(pageCount - 1, page + 1)
            } label: {
              Image(systemName: "chevron.right").frame(width: 26, height: 28).contentShape(
                Rectangle())
            }.disabled(page == pageCount - 1).accessibilityLabel(locale.ui("次の色", "Next colors"))
          }
        }
      }.frame(height: 32)
    }.frame(width: 242, height: 432)
  }
  @ViewBuilder func swatch(_ i: Int) -> some View {
    if i == -1 {
      Button {
        custom = rgb(colors[selected])
        picking = true
      } label: {
        RoundedRectangle(cornerRadius: 3).fill(paper)
          .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(ink.opacity(0.45)))
          .overlay(Image(systemName: "plus").font(.system(size: 15, weight: .medium)))
          .frame(width: 32, height: 32)
      }.help(locale.ui("任意色", "Custom Color")).accessibilityLabel(locale.ui("任意色", "Custom Color"))
    } else if !palette.indices.contains(i) {
      Color.clear.frame(width: 32, height: 32).accessibilityHidden(true)
    } else {
      let value = palette[i]
      Button {
        apply(value)
      } label: {
        let shape = RoundedRectangle(cornerRadius: 3)
        shape.fill(rgb(value)).frame(width: 32, height: 32)
          .overlay(shape.strokeBorder(ink.opacity(0.15)))
          .overlay {
            if value == colors[selected] {
              shape.inset(by: -3).stroke(ink, lineWidth: 1.5)
            }
          }
      }.help(String(format: "#%06X", value))
    }
  }
  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 12) {
        Grid(horizontalSpacing: 3, verticalSpacing: 3) {
          ForEach(0..<2, id: \.self) { row in
            GridRow {
              ForEach(0..<2, id: \.self) { col in
                RoundedRectangle(cornerRadius: 1.5).fill(
                  row + col == 1 && row == 0 ? accentGreen : ink
                ).frame(width: 11, height: 11)
              }
            }
          }
        }
        Text("Pocket Palette").font(.system(size: 26, weight: .semibold)).tracking(-1)
        Spacer()
        if busy { ProgressView().controlSize(.small) }
        panelCaption(slot < 0 ? "SMC-PAD POCKET" : "USB   P\(slot/7+1)  B\(slot%7+1)")
        presetMenu.menuStyle(.borderlessButton)
        Button {
          reloadFocused = false
          load()
        } label: {
          Label(
            slot < 0 ? locale.ui("接続して読み込む", "Connect & Read") : locale.ui("再読み込み", "Reload"),
            systemImage: slot < 0 ? "cable.connector" : "arrow.clockwise"
          )
          .font(.system(size: 12, weight: .medium))
          .padding(.horizontal, 4)
        }
        .buttonStyle(.bordered)
        .fixedSize()
        .focused($reloadFocused)
        .keyboardShortcut("r", modifiers: .command)
        .disabled(busy)
        .onAppear { DispatchQueue.main.async { reloadFocused = false } }
      }.padding(.bottom, 20)
      divider
      HStack {
        chooser(
          "PRESET", 4, Binding(get: { viewed < 0 ? -1 : viewed / 7 }, set: { load(preset: $0) }))
        Spacer()
        chooser("BANK", 7, Binding(get: { viewed % 7 }, set: { load(max(0, viewed) / 7 * 7 + $0) }))
        Spacer()
        Button(locale.ui("戻る", "Back")) { load(slot) }.disabled(live)
        Button(locale.ui("本体に切替", "Activate")) { confirming = true }.disabled(live)

          .alert(
            locale.ui("本体の演奏先を切り替えますか？", "Switch the active preset and bank?"),
            isPresented: $confirming
          ) {
            Button(locale.ui("キャンセル", "Cancel"), role: .cancel) {}
            Button(locale.ui("切り替える", "Activate")) { load(viewed, activate: true) }
          } message: {
            Text(
              locale.ui(
                "Preset \(viewed/7+1) · Bank \(viewed%7+1) に切り替えます。全プリセットの永続保存は行いません。",
                "Switch to Preset \(viewed/7+1) · Bank \(viewed%7+1). This does not save the presets to permanent memory."
              ))
          }
      }.disabled(slot < 0 || busy).padding(.top, 14).padding(.bottom, 6)
      bankTitle
      HStack(spacing: 29) {
        VStack(spacing: 16) {
          ForEach(0..<4, id: \.self) { row in
            HStack(spacing: 16) {
              ForEach(0..<4, id: \.self) { col in AnyView(tile((3 - row) * 4 + col)) }
            }
          }
        }
        Rectangle().fill(ink.opacity(0.22)).frame(width: 1, height: 432)
        AnyView(details)
      }.padding(.vertical, 8)
      divider.padding(.top, 23)
      HStack {
        Text(locale.ui(message.ja, message.en)).font(.system(size: 11)).lineLimit(2).fixedSize(
          horizontal: false, vertical: true)
        Spacer()
        Toggle(locale.ui("打鍵で選択", "Follow Pads"), isOn: $follow).toggleStyle(.switch).controlSize(
          .small
        ).disabled(
          !live || busy
        ).fixedSize()
      }.foregroundStyle(muted).padding(.top, 14)
    }.frame(width: 733).padding(.horizontal, 32).padding(.vertical, 24)
      .foregroundStyle(ink).tint(accentGreen).buttonStyle(.plain).background(paper)
      .disabled(presetDialogActive)
       .task(id: slot) {
        while slot >= 0 && !Task.isCancelled {
          do { try await Task.sleep(nanoseconds: 500_000_000) } catch { return }
          checkConnection()
        }
      }
      .onReceive(clock) { _ in followHit() }
      .sheet(item: $renaming) { target in
        NameEditor(target: target, text: names.name(target.slot, pad: target.pad) ?? "") {
          names.save($0, for: target)
        }
      }
      .sheet(isPresented: $editing) {
        if let pad = notePad {
          MIDISettings(index: selected, initial: pad, draft: pad, send: submit)
        }
      }
      .sheet(isPresented: $picking) {
        VStack(alignment: .leading, spacing: 18) {
          Text("PAD " + number(selected + 1)).font(.headline)
          ColorPicker(locale.ui("任意色", "Custom Color"), selection: $custom, supportsOpacity: false)
          HStack {
            Spacer()
            Button(locale.ui("キャンセル", "Cancel")) { picking = false }.keyboardShortcut(.cancelAction)
            Button(locale.ui("送信", "Send")) {
              guard let c = NSColor(custom).usingColorSpace(.sRGB) else { return }
              let bytes = [c.redComponent, c.greenComponent, c.blueComponent]
              picking = false
              apply(bytes.reduce(0) { $0 * 256 + min(255, max(0, Int(($1 * 255).rounded()))) })
            }.disabled(!live || busy)
          }
        }.frame(width: 260).padding(24)
      }
  }
}
