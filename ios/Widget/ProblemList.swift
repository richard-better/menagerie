import FleetKit
import SwiftUI

/// The Lock Screen's line or three: what is wrong first, then what is behind.
struct ProblemList: View {
  var snapshot: FleetSnapshot
  var body: some View {
    let lines = self.lines
    VStack(alignment: .leading, spacing: 1) {
      Text("Fleet").font(.headline)
      if lines.isEmpty {
        Text("Every machine is up").font(.caption)
      }
      ForEach(lines.prefix(2), id: \.self) { Text($0).font(.caption).lineLimit(1) }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
  private var lines: [String] {
    var problems: [String] = []
    var behind: [String] = []
    for name in snapshot.fleet.order {
      let status = snapshot.status(name)
      if status == .offline { problems.append("\(name) offline") }
      for (index, service) in (snapshot.fleet.machines[name]?.services ?? []).enumerated()
      where snapshot.health["\(name)/\(index)"].map(serviceIsDown) ?? false {
        problems.append("\(service.name) down on \(name)")
      }
      if driftDescription(status) != nil { behind.append("\(name) \(status.label)") }
    }
    return problems + behind
  }
}
