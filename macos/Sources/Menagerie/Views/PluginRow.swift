import MenagerieCore
import SwiftUI

/// A plugin in Settings: when it runs and what is wrong with it, with a switch
/// if it is this Mac's.
struct PluginRow: View {
  var plugin: CustomReadings.Plugin
  var isOn: Binding<Bool>?
  var body: some View {
    if let isOn {
      Toggle(isOn: isOn) { label }
    } else {
      LabeledContent {
        if !plugin.on { Text(plugin.changed ? "Off since it changed" : "Off") }
      } label: {
        label
      }
    }
  }
  @ViewBuilder private var label: some View {
    Text(plugin.id)
    Text(does)
    if let problem = plugin.problem {
      Text(problem).foregroundStyle(Palette.amber).textSelection(.enabled)
    } else if plugin.changed, isOn != nil {
      Text("Its files changed after you turned it on.").foregroundStyle(Palette.amber)
    }
  }
  private var does: String {
    [
      plugin.builtIn && isOn == nil ? "Built in" : nil, Self.schedule(plugin),
      plugin.syncs ? "Syncs machines" : nil, plugin.chooses ? "Offers a choice" : nil,
    ].compactMap(\.self).joined(separator: " · ")
  }
  /// When the agent runs it, if it does.
  static func schedule(_ plugin: CustomReadings.Plugin) -> String? {
    plugin.everyS.map {
      "Every "
        + Duration.seconds(Int64(min($0, 31_536_000))).formatted(
          .units(allowed: [.days, .hours, .minutes, .seconds], width: .wide))
    } ?? (plugin.stays ? "Stays running" : nil)
  }
}
