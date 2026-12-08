import MenagerieCore
import SwiftUI

/// A folder's entries as a treemap, each tile's area its share of the folder
/// and its colour its kind of data. While a scan runs, its tiles move as the
/// folders fill, and none opens.
struct DiskMap: View {
  var node: DiskNode
  /// The kind of the folder on show, which its entries take unless they name
  /// their own.
  var category: DiskCategory
  /// Opens the child folder of that name; nil while a scan runs.
  var open: ((String) -> Void)?
  static let gap: CGFloat = 2
  var body: some View {
    if node.children.isEmpty {
      ContentUnavailableView(
        "Not Broken Down", systemImage: "square.grid.3x3",
        description: Text(
          "\(node.name) is small beside the rest of the disk, so the scan kept it whole.")
      )
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else {
      GeometryReader { geometry in
        let frames = Treemap.layout(
          node.children.map { Double($0.bytes) }, in: CGRect(origin: .zero, size: geometry.size))
        let total = Double(node.children.reduce(0) { $0 + $1.bytes })
        ZStack(alignment: .topLeading) {
          ForEach(Array(zip(node.children, frames)), id: \.0.id) { child, frame in
            if frame.width > Self.gap * 2, frame.height > Self.gap * 2 {
              DiskTile(
                node: child, category: DiskCategory.of(child, in: category),
                share: total > 0 ? Double(child.bytes) / total : 0,
                open: open.flatMap { open in
                  child.kind == .directory && !child.children.isEmpty
                    ? { open(child.name) } : nil
                }
              )
              .frame(width: frame.width - Self.gap, height: frame.height - Self.gap)
              .offset(x: frame.minX, y: frame.minY)
            }
          }
        }
        .animation(.smooth(duration: 0.8), value: frames)
      }
      .id(node.name)
      .transition(.opacity)
    }
  }
}
