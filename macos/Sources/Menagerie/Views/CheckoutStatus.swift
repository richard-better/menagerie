import MenagerieCore
import SwiftUI

/// Your configuration checkout's state, with a way to commit what is uncommitted.
struct CheckoutStatus: View {
  var checkout: Checkout
  var commit: () -> Void
  var body: some View {
    HStack(spacing: 10) {
      Image(systemName: checkout.dirty ? "square.and.pencil" : "arrow.up.arrow.down")
        .foregroundStyle(Palette.accent).accessibilityHidden(true)
      Text(summary).foregroundStyle(Palette.muted)
      Spacer()
      if checkout.dirty {
        Button("Commit Changes…", action: commit).buttonStyle(.glass)
      }
    }
    .font(.callout)
    .padding(Metrics.rowPadding)
    .background(Palette.raised.opacity(0.5), in: .rect(cornerRadius: Metrics.cornerRadius))
  }
  private var summary: String {
    if checkout.dirty { return "Your checkout has uncommitted changes" }
    let ahead = checkout.counts.ahead
    let behind = checkout.counts.behind
    if ahead == 0 && behind == 0 { return "Your checkout matches its remote" }
    return "Your checkout has \(ahead) unpushed and \(behind) unpulled commits"
  }
}
