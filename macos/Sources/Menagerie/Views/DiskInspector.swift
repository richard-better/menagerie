import MenagerieCore
import SwiftUI

/// Beside the treemap: the entry under the pointer, else the folder on show;
/// the biggest folders that can go; and the disk's free space.
struct DiskInspector: View {
  var entry: DiskEntrySummary.Entry
  /// The scan's whole tree, for shares and what can go.
  var tree: DiskNode
  var disk: Usage?
  /// Opens a folder at a path from the scan's root; nil while a scan runs.
  var open: (([String]) -> Void)?
  static let width: CGFloat = 248
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      ScrollView {
        VStack(alignment: .leading, spacing: 24) {
          DiskEntrySummary(entry: entry, tree: tree)
          DiskCanGo(tree: tree, open: open)
        }
        .padding(16)
      }
      .scrollIndicators(.never)
      if let disk { DiskFreeSpace(disk: disk).padding(16) }
    }
    .frame(width: Self.width, alignment: .topLeading)
    .frame(maxHeight: .infinity, alignment: .topLeading)
    .background(Palette.raised.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
  }
}
