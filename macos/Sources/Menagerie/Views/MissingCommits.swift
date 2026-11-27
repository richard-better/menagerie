import SwiftUI

/// The commits in your checkout that the selected machine was not built from,
/// one line each, shown under the header when the machine is behind.
struct MissingCommits: View {
  /// One commit per line, such as "a5187b0 chore: update settings".
  var text: String
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text("Not on this machine yet").font(.headline)
      ForEach(text.split(separator: "\n").enumerated(), id: \.offset) { _, line in
        let parts = line.split(separator: " ", maxSplits: 1)
        HStack(alignment: .firstTextBaseline, spacing: 8) {
          Text(parts.first ?? "").font(.callout.monospaced()).foregroundStyle(Palette.muted)
          Text(parts.count > 1 ? parts[1] : "").font(.callout)
        }
        .textSelection(.enabled)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(Metrics.rowPadding)
    .background(Palette.raised.opacity(0.5), in: .rect(cornerRadius: Metrics.cornerRadius))
  }
}
