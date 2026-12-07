import SwiftUI

/// One commit: its place in the graph, its subject with the conventional
/// commit type in bold, then its hash, age and badges. Tapping offers what the
/// machine can do with it: roll back to a generation it built, or build it.
struct HistoryRow: View {
  static let height: CGFloat = 60
  var item: HistoryItem
  var lanes: UInt
  var body: some View {
    HStack(spacing: 10) {
      GraphCell(
        lines: item.entry.lines, dotOffset: item.entry.dotOffset,
        dotColorIndex: item.entry.dotColorIndex, missing: item.missing, marked: !refs.isEmpty
      )
      .frame(width: GraphCell.width(lanes: lanes))
      VStack(alignment: .leading, spacing: 4) {
        subject.font(.callout).foregroundStyle(Palette.ink).lineLimit(1)
        HStack(spacing: 6) {
          Text(item.commit.hash.prefix(7)).font(.caption.monospaced()).fixedSize()
          Text(item.commit.date, format: .relative(presentation: .numeric, unitsStyle: .narrow))
            .font(.caption).monospacedDigit().fixedSize()
          // Machines give up their names before anything is cut.
          ViewThatFits(in: .horizontal) {
            badges(compact: false)
            badges(compact: true)
          }
        }
        .foregroundStyle(Palette.muted)
        .lineLimit(1)
      }
      Spacer(minLength: 0)
    }
    .frame(height: Self.height)
    .contentShape(.rect)
    .accessibilityElement(children: .combine)
    .accessibilityValue(
      item.missing ? "Not on this machine" : item.running ? "Running" : "")
  }
  private func badges(compact: Bool) -> some View {
    HStack(spacing: 4) {
      ForEach(refs, id: \.self) { RefBadge(kind: $0, compact: compact) }
    }
  }
  private var refs: [RefBadge.Kind] {
    (item.tip ? [.branch("main")] : [])
      + (item.generation.map { [.generation($0, running: item.running)] } ?? [])
      + item.machines.map { .machine($0) }
  }
  /// "feat(studio): add x" shows its type in bold, as Git clients do.
  private var subject: Text {
    let parts = item.commit.subject.split(separator: ":", maxSplits: 1)
    if parts.count == 2, parts[0].count <= 24, !parts[0].contains(" ") {
      return Text("\(Text(parts[0]).bold()):\(Text(parts[1]))")
    }
    return Text(item.commit.subject)
  }
}
