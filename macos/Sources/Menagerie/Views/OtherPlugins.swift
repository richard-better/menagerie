import MenagerieCore
import SwiftUI

/// Another machine's plugins in Settings: their names, and more only of one that
/// needs its owner.
struct OtherPlugins: View {
  var machine: String
  var plugins: [CustomReadings.Plugin]
  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(machine)
      Text(on.isEmpty ? "None on" : on.map(\.id).formatted(.list(type: .and)))
        .font(.callout).foregroundStyle(Palette.muted)
      ForEach(plugins.filter { $0.changed || $0.on && $0.problem != nil }) { plugin in
        Text("\(plugin.id): \(plugin.changed ? "changed, so it is off" : plugin.problem ?? "")")
          .font(.callout).foregroundStyle(Palette.amber).textSelection(.enabled)
      }
    }
  }
  private var on: [CustomReadings.Plugin] { plugins.filter(\.on) }
}
