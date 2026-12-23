import AppKit
import SwiftUI

struct SettingsView: View {
  var model: Model
  @AppStorage(TerminalGridView.optionAsMetaKey) private var optionAsMeta = false
  @AppStorage("settingsPane") private var pane = SettingsPane.fleet
  private var panes: [SettingsPane] {
    SettingsPane.allCases.filter { $0 != .agent || model.sharing.agent != nil }
  }
  var body: some View {
    NavigationSplitView(columnVisibility: .constant(.all)) {
      List(panes, selection: Binding(get: { pane }, set: { pane = $0 ?? pane })) { pane in
        Label(pane.title, systemImage: pane.icon)
      }
      .navigationSplitViewColumnWidth(190)
      .toolbar(removing: .sidebarToggle)
    } detail: {
      Form {
        switch pane {
        case .fleet: fleet
        case .agent: AgentSection(sharing: model.sharing)
        case .iPhones: PhonesSection(model: model)
        case .plugins: PluginsSection(model: model)
        case .terminal: terminal
        }
      }
      .formStyle(.grouped)
      .navigationTitle(pane.title)
    }
    .tint(Palette.tint)
    .frame(width: 720, height: 460)
  }
  private var fleet: some View {
    Section {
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
  }
  private var terminal: some View {
    Section {
      Toggle("Use Option as Meta key", isOn: $optionAsMeta)
    } footer: {
      Text(
        "When on, Option sends Escape before the key, for shell and editor shortcuts. When off, Option types your keyboard layout's characters, such as @ or {."
      ).foregroundStyle(.secondary)
    }
  }
  private func revealFleet() {
    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: model.fleetPath)])
  }
}
