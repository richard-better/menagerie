import MenagerieCore
import SwiftUI

struct PluginSettingField: View {
  var setting: LocalPlugin.Setting
  /// What it is now, the default included.
  var value: String
  var save: (String?) -> Void
  @State private var text = ""
  @FocusState private var editing: Bool
  var body: some View {
    LabeledContent {
      TextField(setting.label, text: $text, prompt: Text(setting.defaultValue ?? "Required"))
        .labelsHidden().multilineTextAlignment(.trailing)
        .focused($editing).onSubmit(keep)
    } label: {
      Text(setting.label)
      if let help = setting.help { Text(help) }
    }
    .onAppear { text = value }
    // Not under the owner's fingers.
    .onChange(of: value) { if !editing { text = value } }
    .onChange(of: editing) { if !editing { keep() } }
  }
  private func keep() {
    let new = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard new != value else { return }
    save(new.isEmpty || new == setting.defaultValue ? nil : new)
  }
}
