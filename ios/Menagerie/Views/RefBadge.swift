import FleetKit
import SwiftUI

/// A label on a commit: the branch's tip, another machine that runs it, or a
/// generation of this machine built from it, filled when it is the one running.
struct RefBadge: View {
  enum Kind: Hashable {
    case branch(String)
    case machine(String)
    case generation(UInt64, running: Bool)
  }
  @Environment(FleetStore.self) private var store
  var kind: Kind
  /// Shows a machine by its icon alone.
  var compact = false
  var body: some View {
    Group {
      switch kind {
      case .branch(let name):
        Label(name, systemImage: "arrow.triangle.branch")
      case .machine(let name):
        if let machine = store.fleet.machines[name] {
          Label {
            if !compact { Text(name) }
          } icon: {
            DeviceIcon(machine: machine, status: .noAgent, size: 9, badge: 0)
          }
          .accessibilityLabel(name)
        }
      case .generation(let number, _):
        Text("#\(number)").monospacedDigit()
      }
    }
    .labelStyle(BadgeLabelStyle())
    .font(.caption2.weight(.semibold))
    .foregroundStyle(running ? Color.white : Palette.ink)
    .padding(.horizontal, 6).padding(.vertical, 2)
    .background(fill, in: .capsule)
    .overlay { Capsule().strokeBorder(stroke, lineWidth: 1) }
    .fixedSize()
  }
  private var running: Bool {
    if case .generation(_, let running) = kind { return running }
    return false
  }
  private var fill: Color {
    switch kind {
    case .machine: Palette.raised
    case .generation: running ? Palette.tint : .clear
    case .branch: .clear
    }
  }
  private var stroke: Color {
    switch kind {
    case .branch: Palette.ink.opacity(0.5)
    case .generation: running ? .clear : Palette.muted.opacity(0.6)
    case .machine: .clear
    }
  }
}
