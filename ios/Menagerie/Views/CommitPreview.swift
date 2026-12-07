import SwiftUI

/// A commit's details, shown when it is pressed and held.
struct CommitPreview: View {
  var item: HistoryItem
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(item.commit.subject).font(.headline)
      Text(item.commit.hash).font(.caption.monospaced()).foregroundStyle(Palette.muted)
      Text(item.commit.date.formatted(date: .abbreviated, time: .shortened))
        .font(.subheadline).foregroundStyle(Palette.muted)
      if item.running {
        Label("Running", systemImage: "checkmark.circle.fill").foregroundStyle(Palette.green)
      } else if item.missing {
        Label("Not on this machine yet", systemImage: "circle.dashed")
          .foregroundStyle(Palette.amber)
      }
    }
    .font(.subheadline)
    .padding(20)
    .frame(width: 320, alignment: .leading)
    .background(Palette.panel)
  }
}
