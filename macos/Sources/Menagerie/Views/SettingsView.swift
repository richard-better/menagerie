import AppKit
import SwiftUI

struct SettingsView: View {
  var model: Model
  @AppStorage(TerminalGridView.optionAsMetaKey) private var optionAsMeta = false
  var body: some View {
    Form {
      Section("Fleet") {
        LabeledContent("Fleet file") {
          Text(model.fleetPath).truncationMode(.middle).lineLimit(1).textSelection(.enabled)
            .help(model.fleetPath)
        }
        HStack {
          Spacer()
          Button("Show in Finder", action: revealFleet)
          Button("Edit Fleet File…", action: model.editFleet)
        }
      }
      if model.sharing.agent != nil { AgentSection(sharing: model.sharing) }
      PhonesSection(model: model)
      Section {
        Toggle("Use Option as Meta key", isOn: $optionAsMeta)
      } header: {
        Text("Terminal")
      } footer: {
        Text(
          "When on, Option sends Escape before the key, for shell and editor shortcuts. When off, Option types your keyboard layout's characters, such as @ or {."
        ).foregroundStyle(.secondary)
      }
    }
    .formStyle(.grouped)
    .tint(Palette.tint)
    .frame(width: 480)
    .fixedSize(horizontal: false, vertical: true)
  }
  private func revealFleet() {
    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: model.fleetPath)])
  }
}
