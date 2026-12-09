import CoreGraphics
import MenagerieCore

/// Something a disk view draws that can move between two layouts: a treemap's
/// tile, or an arc of the rings.
protocol DiskTweening {
  /// Partway from `self` to `other`, `t` from 0 to 1.
  func interpolated(to other: Self, _ t: Double) -> Self
  /// Placed where it would be inside `after` if it sits inside `before` now:
  /// how an entry grows out of the folder that was opened, or shrinks back.
  func mapped(from before: Self, to after: Self) -> Self
}

extension DiskMosaic.Tile: DiskTweening {
  func interpolated(to other: Self, _ t: Double) -> Self {
    var tile = other
    tile.rect = Self.mix(rect, other.rect, t)
    if let to = other.header {
      tile.header = Self.mix(header ?? CGRect(origin: rect.origin, size: to.size), to, t)
    }
    return tile
  }
  func mapped(from before: Self, to after: Self) -> Self {
    var tile = self
    tile.rect = Self.map(rect, before.rect, after.rect)
    tile.header = header.map { Self.map($0, before.rect, after.rect) }
    return tile
  }
  private static func mix(_ a: CGRect, _ b: CGRect, _ t: Double) -> CGRect {
    let t = CGFloat(t)
    return CGRect(
      x: a.minX + (b.minX - a.minX) * t, y: a.minY + (b.minY - a.minY) * t,
      width: a.width + (b.width - a.width) * t, height: a.height + (b.height - a.height) * t)
  }
  private static func map(_ rect: CGRect, _ from: CGRect, _ to: CGRect) -> CGRect {
    guard from.width > 0, from.height > 0 else { return CGRect(origin: to.origin, size: .zero) }
    let sx = to.width / from.width
    let sy = to.height / from.height
    return CGRect(
      x: to.minX + (rect.minX - from.minX) * sx, y: to.minY + (rect.minY - from.minY) * sy,
      width: rect.width * sx, height: rect.height * sy)
  }
}

extension DiskSunburst.Drawn: DiskTweening {
  func interpolated(to other: Self, _ t: Double) -> Self {
    var drawn = other
    drawn.start = start + (other.start - start) * t
    drawn.end = end + (other.end - end) * t
    drawn.ring = ring + (other.ring - ring) * t
    return drawn
  }
  func mapped(from before: Self, to after: Self) -> Self {
    var drawn = self
    let sweep = before.end - before.start
    let scale = sweep > 0 ? (after.end - after.start) / sweep : 0
    drawn.start = after.start + (start - before.start) * scale
    drawn.end = after.start + (end - before.start) * scale
    drawn.ring = ring - before.ring + after.ring
    return drawn
  }
}
