import MenagerieCore
import SwiftUI

/// A label on a commit in the history: your checkout's branch, origin's branch,
/// or a machine built from that commit. The selected machine's badge is filled.
struct RefBadge: View {
  enum Kind {
    case checkout(String)
    case upstream(String)
    case machine(String, Machine, selected: Bool)
  }
  var kind: Kind
  /// Machines show only their device icon, for rows crowded with badges.
  var compact = false
  var body: some View {
    Group {
      switch kind {
      case .checkout(let branch):
        Label(branch, systemImage: "checkmark").help("Your checkout")
      case .upstream(let name):
        Label(name, systemImage: "icloud").help("Origin")
      case .machine(let name, let machine, _):
        Label(name, systemImage: symbol(machine)).help("\(name) runs this commit")
      }
    }
    .labelStyle(BadgeLabelStyle(iconOnly: compact && isMachine))
    .font(.caption.bold())
    .foregroundStyle(selected ? Palette.panel : Palette.ink)
    .padding(.horizontal, 6).padding(.vertical, 2)
    .background(fill, in: .capsule)
    .overlay { Capsule().strokeBorder(stroke, lineWidth: 1) }
    .fixedSize()
  }
  private var isMachine: Bool {
    if case .machine = kind { return true }
    return false
  }
  private var selected: Bool {
    if case .machine(_, _, let selected) = kind { return selected }
    return false
  }
  private var fill: Color {
    switch kind {
    case .machine: selected ? Palette.accent : Palette.raised
    default: .clear
    }
  }
  private var stroke: Color {
    switch kind {
    case .checkout: Palette.ink.opacity(0.5)
    case .upstream: Palette.muted.opacity(0.6)
    case .machine: .clear
    }
  }
}
