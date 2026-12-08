import MenagerieCore
import SwiftUI

/// One entry of a folder in its treemap, in its kind of data's colour: named
/// while there is room, and a folder shows its own biggest entries inside it.
/// A folder that was broken down opens on click.
struct DiskTile: View {
  var node: DiskNode
  var category: DiskCategory
  /// Its share of the folder it is in.
  var share: Double
  var open: (() -> Void)?
  @State private var hovering = false
  private static let radius: CGFloat = 4
  /// Room left at the top of a folder for its name, above its entries.
  private static let header: CGFloat = 34
  var body: some View {
    let shape = RoundedRectangle(cornerRadius: Self.radius)
    GeometryReader { geometry in
      let size = geometry.size
      ZStack(alignment: .topLeading) {
        if node.kind == .directory, size.width > 48, size.height > Self.header + 24 {
          inside.frame(width: size.width - 8, height: size.height - Self.header - 4)
            .offset(x: 4, y: Self.header)
        }
        if size.width > 44, size.height > 30 {
          VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.caption.weight(.medium)).lineLimit(1)
            Text(bytesText(node.bytes)).font(.caption2).monospacedDigit()
              .foregroundStyle(Palette.muted).lineLimit(1)
          }
          .padding(.horizontal, 6).padding(.vertical, 4)
        }
      }
    }
    .background {
      shape.fill(Palette.panel)
      shape.fill(Palette.disk(category).opacity(node.kind == .rest ? 0.12 : 0.3))
    }
    .overlay {
      shape.strokeBorder(Palette.disk(category).opacity(0.7), lineWidth: 1)
      shape.strokeBorder(Palette.tint, lineWidth: 2).opacity(hovering && open != nil ? 1 : 0)
    }
    .contentShape(shape)
    .onHover { hovering = $0 }
    .onTapGesture { open?() }
    .animation(.easeOut(duration: 0.12), value: hovering)
    .help(help)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(title)
    .accessibilityValue(help)
    .accessibilityAddTraits(open == nil ? [] : .isButton)
    .accessibilityAction { open?() }
  }
  /// The folder's own entries, each in its kind's colour, without names or
  /// hit areas.
  private var inside: some View {
    Canvas { context, size in
      let frames = Treemap.layout(
        node.children.map { Double($0.bytes) }, in: CGRect(origin: .zero, size: size))
      for (child, frame) in zip(node.children, frames)
      where frame.width > 2 && frame.height > 2 {
        let kind = DiskCategory.of(child, in: category)
        context.fill(
          Path(roundedRect: frame.insetBy(dx: 0.5, dy: 0.5), cornerRadius: 2),
          with: .color(Palette.disk(kind).opacity(child.kind == .rest ? 0.2 : 0.6)))
      }
    }
    .allowsHitTesting(false)
  }
  private var title: String {
    node.kind == .rest
      ? "\(node.count.formatted()) smaller \(node.count == 1 ? "item" : "items")" : node.name
  }
  private var help: String {
    let percent = share.formatted(.percent.precision(.fractionLength(share < 0.01 ? 1 : 0)))
    return "\(title): \(bytesText(node.bytes)), \(percent) of the folder · \(category.label)"
  }
}
