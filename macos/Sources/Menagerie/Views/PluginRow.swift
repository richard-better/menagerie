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
        if !plugin.on { Text("Off") }
      } label: {
        label
      }
    }
  }
  @ViewBuilder private var label: some View {
    Text(plugin.id)
    Text(schedule)
    if let problem = plugin.problem, plugin.on {
      Text(problem).foregroundStyle(Palette.amber).textSelection(.enabled)
    }
  }
  private var schedule: String {
    let runs =
      plugin.everyS.map {
        "Every "
          + Duration.seconds(Int64(min($0, 31_536_000))).formatted(
            .units(allowed: [.days, .hours, .minutes, .seconds], width: .wide))
      } ?? (plugin.problem == nil ? "Stays running" : nil)
    return [plugin.builtIn ? "Built in" : nil, runs].compactMap(\.self).joined(separator: " · ")
  }
}
