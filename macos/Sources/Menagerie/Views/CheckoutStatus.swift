import MenagerieCore
import SwiftUI

/// Your configuration checkout's state, with a way to commit what is uncommitted.
/// Uncommitted changes show in amber.
struct CheckoutStatus: View {
  var checkout: Checkout
  var commit: () -> Void
  var body: some View {
    HStack(spacing: 10) {
      Image(systemName: checkout.dirty ? "square.and.pencil" : "arrow.up.arrow.down")
        .foregroundStyle(checkout.dirty ? Palette.amber : Palette.muted).accessibilityHidden(true)
      Text(summary).foregroundStyle(checkout.dirty ? Palette.ink : Palette.muted)
      Spacer()
      if checkout.dirty {
        Button("Commit Changes…", action: commit).buttonStyle(.glass)
      }
    }
    .font(.callout)
    .padding(Metrics.rowPadding)
    // Uncommitted changes need attention, so they take amber; a clean checkout
    // sits quietly on the raised colour.
    .background(
      checkout.dirty ? AnyShapeStyle(Palette.amber.opacity(0.14)) : AnyShapeStyle(Palette.raised),
      in: .rect(cornerRadius: Metrics.cornerRadius)
    )
    .overlay {
      if checkout.dirty {
        RoundedRectangle(cornerRadius: Metrics.cornerRadius)
          .strokeBorder(Palette.amber.opacity(0.35), lineWidth: 1)
      }
    }
  }
  private var summary: String {
    if checkout.dirty { return "Your checkout has uncommitted changes" }
    let ahead = checkout.counts.ahead
    let behind = checkout.counts.behind
    if ahead == 0 && behind == 0 { return "Your checkout matches its remote" }
    return "Your checkout has \(ahead) unpushed and \(behind) unpulled commits"
  }
}
