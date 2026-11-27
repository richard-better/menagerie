import SwiftUI

/// The fleet's state under the sidebar, such as "1 needs sync · 3/3 online",
/// and when it was last checked, or the fleet file's error.
struct FleetFooter: View {
  var model: Model
  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      if let error = model.error {
        Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(Palette.amber)
          .lineLimit(3).help(error)
      } else {
        Text(model.summary)
      }
      if let updated = model.updated {
        // Polls land every ten seconds; a clock ticking by the second is noise.
        TimelineView(.periodic(from: .now, by: 30)) { _ in
          Text("Updated \(updated, format: .relative(presentation: .named))")
        }
        .help(updated.formatted(date: .omitted, time: .standard))
      }
    }
    .font(.callout).foregroundStyle(Palette.muted)
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, 16).padding(.vertical, 10)
  }
}
