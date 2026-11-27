import MenagerieCore
import SwiftUI

/// One commit: its place in the graph, its badges, its subject with the
/// conventional-commit type in bold, and its age.
struct HistoryRow: View {
  var entry: CommitEntry<GitHistory.Commit>
  var columns: UInt
  var refs: [RefBadge.Kind]
  var missing: Bool
  var body: some View {
    HStack(spacing: 8) {
      GraphCell(
        lines: entry.lines, dotOffset: entry.dotOffset, dotColorIndex: entry.dotColorIndex,
        missing: missing, marked: !refs.isEmpty
      )
      .frame(width: GraphCell.width(columns: columns))
      ForEach(Array(refs.enumerated()), id: \.offset) { _, kind in
        RefBadge(kind: kind, compact: refs.count > 2)
      }
      subject.lineLimit(1).truncationMode(.tail).layoutPriority(-1)
      Spacer(minLength: 8)
      Text(commit.date, format: .relative(presentation: .numeric, unitsStyle: .narrow))
        .font(.callout).monospacedDigit().foregroundStyle(Palette.muted).fixedSize()
    }
    .frame(height: GraphCell.rowHeight)
    .padding(.trailing, 14)
    .contentShape(.rect)
    .help(
      "\(commit.hash.prefix(7))  \(commit.subject)\n\(commit.date.formatted(date: .abbreviated, time: .shortened))"
    )
    .contextMenu {
      Button("Copy Commit Hash") {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(commit.hash, forType: .string)
      }
    }
    .accessibilityElement(children: .combine)
    .accessibilityValue(missing ? "Not on the selected machine" : "")
  }
  private var commit: GitHistory.Commit { entry.commit }
  /// "feat(macos): add x" shows its type in bold, as Git clients do.
  private var subject: Text {
    let parts = commit.subject.split(separator: ":", maxSplits: 1)
    if parts.count == 2, parts[0].count <= 24, !parts[0].contains(" ") {
      return Text("\(Text(parts[0]).bold()):\(Text(parts[1]))")
    }
    return Text(commit.subject)
  }
}
