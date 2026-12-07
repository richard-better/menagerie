import MenagerieCore
import SwiftUI

/// One commit: its place in the graph, its badges, its subject with the
/// conventional-commit type in bold, and its age. Under the pointer, the age
/// gives way to what the selected machine can do with the commit: roll back
/// to a generation it built, or build it.
struct HistoryRow: View {
  var entry: CommitEntry<GitHistory.Commit>
  var columns: UInt
  var refs: [RefBadge.Kind]
  var missing: Bool
  /// What the selected machine can do with this commit.
  struct Action {
    var action: Deployment.Action
    /// The button's title, such as "Roll Back".
    var title: String
    /// The context menu's, such as "Roll Back to Generation 127".
    var menuTitle: String
    var help: String
  }
  var action: Action?
  var enabled: Bool
  var perform: (Deployment.Action) -> Void
  /// The saved trace of building this commit's generation, when there is one.
  var trace: TraceStore.Record.ID?
  var showTrace: (TraceStore.Record.ID) -> Void = { _ in }
  @State private var hovering = false
  var body: some View {
    HStack(spacing: 8) {
      GraphCell(
        lines: entry.lines, dotOffset: entry.dotOffset, dotColorIndex: entry.dotColorIndex,
        missing: missing, marked: !refs.isEmpty
      )
      .frame(width: GraphCell.width(columns: columns))
      ForEach(Array(refs.enumerated()), id: \.offset) { _, kind in
        RefBadge(kind: kind)
      }
      subject.lineLimit(1).truncationMode(.tail).layoutPriority(-1)
      Spacer(minLength: 8)
      if hovering, let action {
        Button(action.title) { perform(action.action) }
          .buttonStyle(.glass).controlSize(.small)
          .disabled(!enabled)
          .help(action.help)
      } else {
        Text(commit.date, format: .relative(presentation: .numeric, unitsStyle: .narrow))
          .font(.callout).monospacedDigit().foregroundStyle(Palette.muted).fixedSize()
      }
    }
    .frame(height: GraphCell.rowHeight)
    .padding(.trailing, 6)
    .background {
      // Out past the graph's edge, so the fill doesn't cut its first lane.
      Palette.ink.opacity(hovering ? Metrics.hoverOpacity : 0)
        .clipShape(.rect(cornerRadius: 6)).padding(.horizontal, -8)
    }
    .padding(.trailing, 8)
    .contentShape(.rect)
    .onHover { hovering = $0 }
    .help(
      "\(commit.hash.prefix(7))  \(commit.subject)\n\(commit.date.formatted(date: .abbreviated, time: .shortened))"
    )
    .contextMenu {
      if let action {
        Button(action.menuTitle) { perform(action.action) }.disabled(!enabled)
      }
      if let trace {
        Button("Show Build Trace") { showTrace(trace) }
      }
      if action != nil || trace != nil { Divider() }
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
