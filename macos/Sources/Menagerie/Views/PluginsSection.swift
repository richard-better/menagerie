import AppKit
import MenagerieCore
import SwiftUI

/// Settings: how to get a plugin, the parts of Menagerie that are plugins, and
/// what other machines report of theirs, which are turned on there. This Mac's
/// have pages of their own.
struct PluginsSection: View {
  var model: Model
  @State private var copied = false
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
      if let problem = model.pluginProblem {
        Text(problem).foregroundStyle(Palette.amber).textSelection(.enabled)
      }
    }
    Section("Built In") {
      ForEach(model.plugins.filter(\.info.builtIn)) { plugin in
        Toggle(
          isOn: Binding(
            get: { plugin.info.on }, set: { on in Task { await model.turn(plugin, on: on) } })
        ) {
          Text("Deployed commit")
          Text("Finds which commit this Mac runs")
          if let problem = model.live(plugin).problem {
            Text(problem).foregroundStyle(Palette.amber)
          }
        }
      }
      ForEach(syncs, id: \.id) { sync in
        LabeledContent(sync.id, value: "Syncs \(sync.machines.formatted(.list(type: .and)))")
      }
    }
    if !others.isEmpty {
      Section {
        ForEach(others, id: \.name) { OtherPlugins(machine: $0.name, plugins: $0.plugins) }
      } header: {
        Text("Other Machines")
      } footer: {
        Text("Turned on and off on the machine itself, with menagerie-agent.")
          .foregroundStyle(.secondary)
      }
    }
  }
  /// Menagerie's own ways to sync that the fleet uses.
  private var syncs: [(id: String, machines: [String])] {
    SyncPlugin.builtIn.keys.sorted().compactMap { id in
      let machines = (model.fleet?.order ?? []).filter {
        model.fleet?.machines[$0]?.sync?.preset.rawValue == id
      }
      return machines.isEmpty ? nil : (id, machines)
    }
  }
  private var others: [(name: String, plugins: [CustomReadings.Plugin])] {
    (model.fleet?.order ?? []).compactMap { name in
      guard name != model.localName, let live = model.observations[name], live.freshReport() != nil,
        let plugins = live.readings?.plugins, case let own = plugins.filter({ !$0.builtIn }),
        !own.isEmpty
      else { return nil }
      return (name, own)
    }
  }
  private var guide: URL? { Bundle.main.url(forResource: "extending", withExtension: "md") }
  private func showFolder() {
    do {
      try FileManager.default.createDirectory(
        atPath: LocalPlugins.folder, withIntermediateDirectories: true)
      NSWorkspace.shared.open(URL(fileURLWithPath: LocalPlugins.folder))
    } catch {
      model.pluginProblem = error.localizedDescription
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
      Do not turn the plugin on: I look at it first and do that in Settings.

      What I want: 
      """, forType: .string)
  }
}
