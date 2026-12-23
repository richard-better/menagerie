import MenagerieCore
import SwiftUI

struct PluginSettingField: View {
  var setting: LocalPlugin.Setting
  /// What it is now, the default included.
  var value: String
  var save: (String?) -> Void
  @State private var text = ""
  @State private var picking = false
  @FocusState private var editing: Bool
  var body: some View {
    LabeledContent {
      switch setting.kind {
      case .text:
        TextField(setting.label, text: $text, prompt: prompt)
          .labelsHidden().textFieldStyle(.roundedBorder).frame(width: 200)
          .focused($editing).onSubmit(keep)
      case .folder:
        HStack(spacing: 10) {
          if value.isEmpty {
            prompt
          } else {
            Text((value as NSString).abbreviatingWithTildeInPath).foregroundStyle(Palette.muted)
              .lineLimit(1).truncationMode(.middle).help(value)
          }
          Button("Choose…") { picking = true }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.folder]) { picked in
          if case .success(let folder) = picked { save(folder.path(percentEncoded: false)) }
        }
      case .switch:
        Toggle(
          setting.label, isOn: Binding(get: { value == "on" }, set: { save($0 ? "on" : "off") })
        ).toggleStyle(.switch).labelsHidden()
      case .list:
        Picker(
          setting.label,
          selection: Binding(get: { value }, set: { if !$0.isEmpty { save($0) } })
        ) {
          if value.isEmpty { Text("Choose…").tag("") }
          ForEach(setting.options, id: \.value) { Text($0.label).tag($0.value) }
        }.labelsHidden().fixedSize().tint(Palette.ink)
      }
    } label: {
      Text(setting.label)
      if let help = setting.help { Text(help) }
    }
    .onAppear { text = value }
    // Not under the owner's fingers.
    .onChange(of: value) { if !editing { text = value } }
    .onChange(of: editing) { if !editing { keep() } }
  }
  /// What an empty field says; amber when the plugin waits for it.
  private var prompt: Text {
    setting.defaultValue.map { Text($0) } ?? Text("Required").foregroundStyle(Palette.amber)
  }
  private func keep() {
    let new = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard new != value else { return }
    save(new.isEmpty || new == setting.defaultValue ? nil : new)
  }
}
