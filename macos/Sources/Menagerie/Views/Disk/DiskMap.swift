import FleetKit
import SwiftUI

/// A folder's entries as a treemap four levels deep, after disktree's: each
/// tile's area its share, its colour its kind of data, a hatch over what can
/// go, and each folder with room named in a band above its own entries.
/// Hovering names a tile; clicking opens the folder under the pointer, unless a
/// scan is still running. On iPhone a tap names a tile and a second opens it. Tiles move to a live scan's new sizes, and an opened
/// folder's entries grow out of its tile.
struct DiskMap: View {
  var node: DiskNode
  /// Where the folder on show is, from the scan's root.
  var base: [String]
  /// The kind of the folder on show, which its entries take unless they name
  /// their own, and why it can go, if it can.
  var category: DiskCategory
  var reclaim: DiskReclaim?
  @Binding var hovered: DiskMosaic.Tile?
  /// Opens the folder at a path from the one on show; nil while a scan runs.
  var open: (([String]) -> Void)?
  @State private var tween = DiskTween<DiskMosaic.Tile>()
  @State private var moving = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
        let tiles = layout(geometry.size)
        TimelineView(.animation(paused: !moving)) { timeline in
          let settled = tween.settled(at: timeline.date)
          DiskMosaicCanvas(
            drawn: tween.frame(at: timeline.date).map(\.1),
            stamp: settled
              ? [tween.generation]
              : [tween.generation, Int(timeline.date.timeIntervalSinceReferenceDate * 1000)]
          )
          .equatable()
        }
        .task(id: tween.generation) {
          moving = true
          try? await Task.sleep(for: .seconds(DiskTween<DiskMosaic.Tile>.duration + 0.05))
          if !Task.isCancelled { moving = false }
        }
        .overlay(alignment: .topLeading) {
          if let lit = hovered.flatMap({ Self.same($0, in: tiles) }) {
            Rectangle().strokeBorder(Palette.ink.opacity(0.6), lineWidth: 1)
              .frame(width: lit.rect.width, height: lit.rect.height)
              .offset(x: lit.rect.minX, y: lit.rect.minY)
              .allowsHitTesting(false)
          }
        }
        .contentShape(Rectangle())
        #if os(macOS)
          .onContinuousHover { phase in
            switch phase {
            case .active(let point): hovered = DiskMosaic.tile(at: point, in: tiles)
            case .ended: hovered = nil
            }
          }
          .onTapGesture { point in
            guard let open, let path = Self.opening(at: point, in: tiles) else { return }
            hovered = nil
            open(path)
          }
          .pointerStyle(
            open != nil && hovered.map { $0.opens || $0.depth > 0 } == true ? .link : nil)
        #else
          // No pointer to name a tile, so a tap picks it and a second opens it.
          .onTapGesture { point in
            let tile = DiskMosaic.tile(at: point, in: tiles)
            if let tile, let hovered, Self.same(hovered, in: [tile]) != nil, let open,
              let path = Self.opening(at: point, in: tiles)
            {
              self.hovered = nil
              open(path)
            } else {
              hovered = tile
            }
          }
        #endif
      }
      .background(Palette.background)
      .clipShape(RoundedRectangle(cornerRadius: 6))
      .accessibilityElement(children: .ignore)
      .accessibilityLabel("Treemap of \(node.name)")
      .accessibilityValue(
        node.children.prefix(8).map {
          "\($0.kind == .rest ? "the rest" : $0.name), \(bytesText($0.bytes))"
        }
        .joined(separator: "; "))
    }
  }
  /// The tiles for `size`, moving there from what is drawn. Reduced motion
  /// keeps them still.
  private func layout(_ size: CGSize) -> [DiskMosaic.Tile] {
    let content: [AnyHashable] = [
      base, node.name, node.bytes, node.children.count, category.rawValue,
    ]
    tween.update(content: content, size: size, animated: !reduceMotion) {
      DiskMosaic.layout(
        node, category: category, reclaim: reclaim, in: CGRect(origin: .zero, size: size)
      ).map { (DiskTweenKey.of(base + $0.path, rest: $0.node.kind == .rest), $0) }
    }
    return tween.targets
  }
  /// `tile` as it is laid out now, if it still is: a live scan moves tiles
  /// under one picked earlier.
  static func same(_ tile: DiskMosaic.Tile, in tiles: [DiskMosaic.Tile]) -> DiskMosaic.Tile? {
    tiles.first { $0.path == tile.path && $0.node.kind == tile.node.kind }
  }
  /// The deepest folder the scan broke down under `point`: what a click opens.
  static func opening(at point: CGPoint, in tiles: [DiskMosaic.Tile]) -> [String]? {
    tiles.last { $0.opens && $0.rect.contains(point) }?.path
  }
}

/// The tiles painted: fills, hatches, the strip over the first level, and the
/// names, each clipped to its own tile. Painted rather than one view a tile, as
/// thousands of views would spend the frame in layout.
struct DiskMosaicCanvas: View, Equatable {
  var drawn: [DiskTween<DiskMosaic.Tile>.Drawn]
  /// Which frame this is: the layout's generation, and the moment while it
  /// moves, so the pointer moving alone paints nothing.
  var stamp: [Int]
  nonisolated static func == (lhs: Self, rhs: Self) -> Bool { lhs.stamp == rhs.stamp }
  var body: some View {
    Canvas { context, _ in
      for each in drawn where each.opacity > 0 {
        var faded = context
        faded.opacity = each.opacity
        paint(each.item, in: &faded)
      }
      for each in drawn where each.opacity > 0.3 {
        var faded = context
        faded.opacity = each.opacity
        label(each.item, in: &faded)
      }
    }
  }
  private func paint(_ tile: DiskMosaic.Tile, in context: inout GraphicsContext) {
    let rect = tile.rect
    var fill = Palette.diskFill(tile.category, depth: tile.depth)
    if tile.node.kind == .rest { fill = fill.mix(with: Palette.background, by: 0.45) }
    context.fill(Path(rect), with: .color(fill))
    if tile.reclaim != nil {
      var hatch = Path()
      var x = rect.minX - rect.height
      while x < rect.maxX {
        hatch.move(to: CGPoint(x: x, y: rect.maxY))
        hatch.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
        x += 6
      }
      var clipped = context
      clipped.clip(to: Path(rect))
      clipped.stroke(hatch, with: .color(Palette.diskHatch), lineWidth: 1)
    }
    if tile.depth == 0 {
      context.fill(
        Path(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: min(2, rect.height))),
        with: .color(Palette.diskAccent(tile.category)))
    }
  }
  private func label(_ tile: DiskMosaic.Tile, in context: inout GraphicsContext) {
    let owned = tile.header ?? tile.rect
    let small = tile.depth > 0 && tile.header != nil
    let nameSize: CGFloat = small ? 11 : 12
    guard owned.width >= 40, owned.height >= nameSize + 2 else { return }
    let rest = tile.node.kind == .rest
    let ink = tile.depth == 0 ? Palette.ink : Palette.ink.opacity(0.88)
    let title =
      rest
      ? "\(tile.node.count.formatted()) smaller \(tile.node.count == 1 ? "item" : "items")"
      : tile.node.name
    let name = context.resolve(
      Text(title).font(
        .system(
          size: nameSize, weight: tile.depth == 0 && tile.header != nil ? .semibold : .regular)
      )
      .foregroundStyle(rest ? ink.opacity(0.6) : ink))
    let size = context.resolve(
      Text(bytesText(tile.node.bytes)).font(.system(size: nameSize - 1)).monospacedDigit()
        .foregroundStyle(Palette.ink.opacity(0.5)))
    var clipped = context
    clipped.clip(to: Path(owned))
    let padding: CGFloat = 5
    let origin = CGPoint(x: owned.minX + padding, y: owned.minY + (small ? 1 : 3))
    let nameWidth = name.measure(in: owned.size).width
    let sizeWidth = size.measure(in: owned.size).width
    clipped.draw(name, at: origin, anchor: .topLeading)
    let line = nameSize * 1.3
    if tile.header == nil, owned.height >= line * 2 + 4 {
      clipped.draw(size, at: CGPoint(x: origin.x, y: origin.y + line), anchor: .topLeading)
    } else if tile.header != nil, tile.depth == 0 {
      let x = owned.maxX - padding - sizeWidth
      if x > origin.x + nameWidth + padding {
        clipped.draw(size, at: CGPoint(x: x, y: origin.y + 1), anchor: .topLeading)
      }
    } else if owned.width - 2 * padding - nameWidth > sizeWidth + 8 {
      clipped.draw(
        size, at: CGPoint(x: origin.x + nameWidth + 6, y: origin.y + 1), anchor: .topLeading)
    }
  }
}
