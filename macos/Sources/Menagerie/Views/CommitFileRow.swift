import MenagerieCore
import SwiftUI

/// A changed file with a checkbox to include it, its kind and its line counts.
struct CommitFileRow: View {
  var change: Change
  @Binding var included: Bool
  var body: some View {
    Toggle(isOn: $included) {
      HStack {
        Text(change.path).truncationMode(.middle).lineLimit(1).textSelection(.enabled)
        Spacer()
        Text(change.kind).foregroundStyle(Palette.muted)
        if let lines = change.lines {
          HStack(spacing: 4) {
            Text("+\(lines.added)").foregroundStyle(Palette.green)
            Text("−\(lines.removed)").foregroundStyle(Palette.red)
          }
          .font(.callout.monospacedDigit())
          .accessibilityElement(children: .ignore)
          .accessibilityLabel("\(lines.added) added, \(lines.removed) removed")
        }
      }
    }
    .toggleStyle(.checkbox)
  }
}
