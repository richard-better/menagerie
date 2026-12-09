import FleetKit
import SwiftUI

/// One entry of a scan: its name and where it is, its size and share of the
/// scan, its kind, and why it can go, if it can.
struct DiskEntrySummary: View {
  var entry: Entry
  /// The scan's whole tree, for the entry's share.
  var tree: DiskNode
  struct Entry {
    /// From the scan's root.
    var path: [String]
    var node: DiskNode
    var category: DiskCategory
    var reclaim: DiskReclaim?
  }
  var body: some View {
    let node = entry.node
    let share = tree.bytes == 0 ? 0 : Double(node.bytes) / Double(tree.bytes)
    VStack(alignment: .leading, spacing: 10) {
      HStack(spacing: 8) {
        RoundedRectangle(cornerRadius: 1.5).fill(Palette.diskAccent(entry.category))
          .frame(width: 3, height: 20)
        Text(title).font(.title3.weight(.semibold)).lineLimit(1).truncationMode(.middle)
      }
      .help(title)
      if !entry.path.isEmpty {
        Text(entry.path.dropLast().joined(separator: "/").ifEmpty(tree.name))
          .font(.caption).foregroundStyle(Palette.muted).lineLimit(1).truncationMode(.head)
      }
      DiskAmount(bytes: node.bytes, size: 40)
      Capsule().fill(Palette.track).frame(height: 4)
        .overlay(alignment: .leading) {
          GeometryReader { geometry in
            Capsule().fill(Palette.diskAccent(entry.category))
              .frame(width: max(4, geometry.size.width * share))
          }
        }
      VStack(alignment: .leading, spacing: 4) {
        Text(
          "\(share.formatted(.percent.precision(.fractionLength(share < 0.1 ? 1 : 0)))) of the scan · \(entry.category.label)"
        )
        if node.kind == .rest {
          Text("\(node.count.formatted()) entries, each too small to show")
        }
        if let reclaim = entry.reclaim { Text("Can go: \(reclaim.label)") }
      }
      .font(.callout).foregroundStyle(Palette.muted)
    }
  }
  private var title: String {
    switch entry.node.kind {
    case .rest: "\(entry.node.count.formatted()) smaller items"
    default: entry.path.last ?? entry.node.name
    }
  }
}

extension String {
  fileprivate func ifEmpty(_ other: String) -> String { isEmpty ? other : self }
}
