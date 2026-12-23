import AppKit
import MenagerieCore
import SwiftUI

/// Settings: the plugins of every machine that reports them. This Mac's can be
/// turned off here; another machine's are changed on that machine.
struct PluginsSection: View {
  var model: Model
  @State private var off: Set<String> = []
  @State private var problem: String?
  @State private var copied = false
  private let switches = PluginSwitches()
  var body: some View {
    Section {
      LabeledContent {
        Button(copied ? "Copied" : "Copy Prompt", action: copyPrompt).disabled(guide == nil)
      } label: {
        Text("Make a plugin")
        Text("Paste the prompt into a coding agent and say what you want to see.")
      }
      LabeledContent("This Mac’s plugins") { Button("Show in Finder", action: showFolder) }
    } footer: {
      if let problem { Text(problem).foregroundStyle(Palette.amber) }
    }
    .onAppear(perform: look)
    ForEach(machines, id: \.name) { machine in
      Section(machine.name) {
        ForEach(machine.plugins) { plugin in
          PluginRow(
            plugin: plugin,
            isOn: machine.local
              ? Binding(
                get: { !off.contains(plugin.id) }, set: { turn(plugin.id, on: $0) }) : nil)
        }
      }
    }
    if machines.isEmpty {
      Section {
        Text("No machine reports its plugins. They need a newer agent.")
          .foregroundStyle(.secondary)
      }
    }
  }
  private var machines: [(name: String, local: Bool, plugins: [CustomReadings.Plugin])] {
    (model.fleet?.order ?? []).compactMap { name in
      guard let machine = model.fleet?.machines[name], let live = model.observations[name],
        live.freshReport() != nil, let plugins = live.readings?.plugins, !plugins.isEmpty
      else { return nil }
      return (name, Deployment.isLocal(name, machine), plugins)
    }
  }
  private var guide: URL? { Bundle.main.url(forResource: "extending", withExtension: "md") }

  private func look() { attempt { off = try switches.off() } }
  private func turn(_ id: String, on: Bool) {
    attempt {
      try switches.turn(id, on: on)
      off = try switches.off()
    }
  }
  private func showFolder() {
    attempt {
      try FileManager.default.createDirectory(
        atPath: PluginSwitches.folder, withIntermediateDirectories: true)
      NSWorkspace.shared.open(URL(fileURLWithPath: PluginSwitches.folder))
    }
  }
  private func copyPrompt() {
    guard let guide else { return }
    let agent = Bundle.main.bundleURL.appending(path: "Contents/MacOS/menagerie-agent").path
    NSPasteboard.general.clearContents()
    copied = NSPasteboard.general.setString(
      """
      Write a Menagerie plugin for this Mac. Read \(guide.path) first and follow it; it is \
      all you need. Check your work with: "\(agent)" --check-plugin <folder>

      What I want to see: 
      """, forType: .string)
  }
  private func attempt(_ action: () throws -> Void) {
    do {
      try action()
      problem = nil
    } catch {
      problem = (error as? FleetError)?.description ?? error.localizedDescription
    }
  }
}
