import MenagerieCore
import SwiftUI

/// Why a choice has nothing to pick from, or did not go through.
struct ChoiceNote: View {
  var state: ChoiceState
  var machine: String
  var isEmpty: Bool
  var body: some View {
    if let problem = state.problem {
      Text(problem).foregroundStyle(Palette.amber).textSelection(.enabled)
        .fixedSize(horizontal: false, vertical: true)
    } else if state.list == nil {
      Text("Asking \(machine)…").foregroundStyle(Palette.muted)
    } else if isEmpty {
      Text("Nothing to choose for").foregroundStyle(Palette.muted)
    }
  }
}
