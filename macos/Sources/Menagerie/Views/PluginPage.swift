import MenagerieCore
import SwiftUI

/// Settings: one of this Mac's plugins, with its switch, what it says now, what
/// can be set and what it runs.
struct PluginPage: View {
  var model: Model
  var plugin: LocalPlugin
  /// The plugin as it was when its switch was pressed.
  @State private var asking: LocalPlugin?
  var body: some View {
    let live = model.live(plugin)
    Section {
      Toggle(
        isOn: Binding(
          get: { plugin.info.on },
          set: { on in
            if on { asking = plugin } else { Task { await model.turn(plugin, on: false) } }
          })
      ) {
        // The window's title has its name.
        Label(plugin.description ?? "On this Mac", systemImage: PluginLabel.symbol(plugin))
          .foregroundStyle(blocked ? Palette.muted : Palette.ink)
      }
      .accessibilityLabel(plugin.title)
      // Nothing to approve yet: what it would run is not settled.
      .disabled(blocked)
    } footer: {
      if let problem = model.pluginProblem ?? (plugin.info.on ? live.problem : broken) {
        Text(problem).foregroundStyle(Palette.amber).textSelection(.enabled)
      } else if plugin.info.changed {
        Text("Its files changed after you turned it on. Look at them, then turn it on again.")
          .foregroundStyle(Palette.amber)
      } else if blocked {
        Text(
          "To turn it on, first set \(plugin.missing.map { "“\($0)”" }.formatted(.list(type: .and)))."
        )
        .foregroundStyle(.secondary)
      }
    }
    .sheet(item: $asking) { shown in
      PluginApproval(plugin: shown) { Task { await model.turn(shown, on: true) } }
    }
    if !lines.isEmpty {
      Section("Now") {
        ForEach(lines) { line in
          LabeledContent(line.label) {
            Text(line.value).foregroundStyle(line.needsAttention ? Palette.amber : Palette.ink)
          }
        }
      }
    }
    if let choice = plugin.choicePlugin {
      Section(choice.definition.title) {
        ChoiceRows(
          model: model, plugin: choice, subjects: model.choices[choice].list?.subjects ?? [])
      }
      .task(id: choice) { await model.readChoices([choice.id], again: true) }
    }
    if !plugin.settings.isEmpty || plugin.choice != nil {
      Section("Settings") {
        if plugin.choice != nil {
          Picker(
            "Machine",
            selection: Binding(
              get: { plugin.machine }, set: { set(machine: $0) })
          ) {
            if plugin.machine == nil { Text("Choose…").tag(String?.none) }
            ForEach(reachable, id: \.self) { Text($0).tag(Optional($0)) }
          }
          .tint(Palette.ink)
        }
        PluginSettings(model: model, plugin: plugin)
      }
    }
    Section("What It Does") {
      if let runs = pluginSchedule(plugin.info) { LabeledContent("Runs", value: runs) }
      if plugin.choice != nil { LabeledContent("Runs", value: "When you look or choose") }
      if plugin.sync != nil {
        LabeledContent(
          "Syncs",
          value: machines.isEmpty
            ? "No machine yet: use preset: \(plugin.id) in the fleet file"
            : machines.formatted(.list(type: .and)))
      }
      LabeledContent("Files") { Button("Show in Finder", action: plugin.showInFinder) }
      if !plugin.commandText.isEmpty {
        DisclosureGroup("Commands") {
          Text(plugin.commandText).font(.callout.monospaced()).textSelection(.enabled)
            .foregroundStyle(Palette.muted)
        }
      }
    }
  }
  private var blocked: Bool { !plugin.info.on && !plugin.missing.isEmpty }
  /// What stops one that is off from being turned on. That a setting has no value
  /// yet is no fault while it is off: the field says so.
  private var broken: String? {
    plugin.digest == nil || !plugin.isUsable ? plugin.info.problem : nil
  }
  private var lines: [CustomReadings.Line] {
    guard plugin.info.on, let live = model.localReport, live.freshReport() != nil else { return [] }
    return live.readings?.lines(of: plugin.id) ?? []
  }
  /// Machines a command can run on, and the one set even if it is none of them.
  private var reachable: [String] {
    let names = (model.fleet?.order ?? []).filter { name in
      model.fleet?.machines[name].map { $0.ssh != nil || Deployment.isLocal(name, $0) } ?? false
    }
    return names + [plugin.machine].compactMap(\.self).filter { !names.contains($0) }
  }
  private func set(machine: String?) {
    guard let machine else { return }
    Task { await model.set(plugin, "machine", to: machine) }
  }
  private var machines: [String] {
    (model.fleet?.order ?? []).filter {
      model.fleet?.machines[$0]?.sync?.preset.rawValue == plugin.id
    }
  }
}
