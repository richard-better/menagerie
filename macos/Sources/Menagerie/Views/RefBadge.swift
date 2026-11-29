import MenagerieCore
import SwiftUI

/// A label on a commit in the history: your checkout's branch, origin's branch,
/// a machine built from that commit, or the selected machine's generation built
/// from it. The selected machine's badge is filled.
struct RefBadge: View {
  enum Kind {
    case checkout(String)
    case upstream(String)
    case machine(String, Machine, selected: Bool)
    /// A generation of the selected machine that this commit built.
    case generation(UInt64, machine: String, running: Bool)
  }
  var kind: Kind
  var body: some View {
    Group {
      switch kind {
      case .checkout(let branch):
        Label(branch, systemImage: "checkmark").help("Your checkout")
      case .upstream(let name):
        Label(name, systemImage: "icloud").help("Origin")
      case .machine(let name, let machine, _):
        Label {
          Text(name)
        } icon: {
          deviceGlyph(machine)
        }
        .help("\(name) runs this commit")
      case .generation(let number, let machine, let running):
        Text("#\(number)").monospacedDigit()
          .help(
            running
              ? "\(machine) runs generation \(number), built from this commit"
              : "\(machine) can roll back to generation \(number), built from this commit")
      }
    }
    .labelStyle(BadgeLabelStyle())
    .font(.caption.bold())
    .foregroundStyle(selected ? Palette.panel : Palette.ink)
    .padding(.horizontal, 6).padding(.vertical, 2)
    .background(fill, in: .capsule)
    .overlay { Capsule().strokeBorder(stroke, lineWidth: 1) }
    .fixedSize()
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
    case .upstream, .generation: Palette.muted.opacity(0.6)
    case .machine: .clear
    }
  }
}
