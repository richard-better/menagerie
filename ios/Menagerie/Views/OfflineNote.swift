import SwiftUI

/// In place of load and resources while a machine is unreachable: when it was
/// last heard from.
struct OfflineNote: View {
  var received: Date?
  var body: some View {
    HStack(spacing: 12) {
      Circle().strokeBorder(Palette.muted, lineWidth: 2.5).frame(width: 14, height: 14)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 2) {
        Text("Offline").font(.headline)
        if let received {
          Text("Last report \(received, format: .relative(presentation: .named))")
            .font(.subheadline).foregroundStyle(Palette.muted)
        }
      }
    }
    .accessibilityElement(children: .combine)
    .card()
  }
}
