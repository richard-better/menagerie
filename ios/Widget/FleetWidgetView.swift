import FleetKit
import SwiftUI
import WidgetKit

struct FleetWidgetView: View {
  @Environment(\.widgetFamily) private var family
  var entry: FleetEntry
  var body: some View {
    let names = Array(entry.snapshot.fleet.order.prefix(4))
    switch family {
    case .accessoryRectangular:
      ProblemList(snapshot: entry.snapshot)
    case .systemMedium:
      Grid(horizontalSpacing: 12, verticalSpacing: 12) {
        ForEach(Array(stride(from: 0, to: names.count, by: 2)), id: \.self) { start in
          GridRow {
            ForEach(names[start..<min(start + 2, names.count)], id: \.self) { name in
              Link(destination: URL(string: "menagerie://machine/\(name)")!) {
                MachineCell(snapshot: entry.snapshot, name: name, wide: true)
              }
            }
          }
        }
      }
    default:
      Grid(horizontalSpacing: 8, verticalSpacing: 14) {
        ForEach(Array(stride(from: 0, to: names.count, by: 2)), id: \.self) { start in
          GridRow {
            ForEach(names[start..<min(start + 2, names.count)], id: \.self) { name in
              MachineCell(snapshot: entry.snapshot, name: name, wide: false)
            }
          }
        }
      }
    }
  }
}
