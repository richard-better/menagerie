import MenagerieCore
import SwiftUI

/// A folder's entries as a treemap, each tile's area its share of the folder.
struct DiskMap: View {
  var node: DiskNode
  /// Opens the child folder of that name.
  var open: (String) -> Void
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
                node: child, share: total > 0 ? Double(child.bytes) / total : 0,
                open: child.kind == .directory && !child.children.isEmpty
                  ? { open(child.name) } : nil
              )
              .frame(width: frame.width - Self.gap, height: frame.height - Self.gap)
              .offset(x: frame.minX, y: frame.minY)
            }
          }
        }
      }
      .id(node.name)
      .transition(.opacity)
    }
  }
}
