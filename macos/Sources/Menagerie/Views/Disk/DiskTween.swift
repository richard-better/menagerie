import Foundation
import SwiftUI

/// Moves a disk view from what it drew to a new layout. Entries are matched by
/// their path from the scan's root, so a live scan's folders grow in place and
/// an opened folder's entries grow out of it; one that appears or goes fades,
/// from or into the nearest folder above it on both sides. A new layout midway
/// starts from what is on screen, so a scan's updates never jump.
@MainActor final class DiskTween<Item: DiskTweening> {
  struct Drawn {
    var item: Item
    var opacity: Double
  }
  /// Moving on screen: a strong ease-in-out, short enough to settle well
  /// before a live scan's next update a second later.
  static var duration: Double { 0.35 }
  private static var curve: UnitCurve {
    .bezier(startControlPoint: UnitPoint(x: 0.77, y: 0), endControlPoint: UnitPoint(x: 0.175, y: 1))
  }
  /// Bumped on every new layout, to start the clock.
  private(set) var generation = 0
  /// The layout being moved to, for hit testing.
  private(set) var targets: [Item] = []
  private var content: AnyHashable?
  private var size: CGSize?
  private var start = Date.distantPast
  private var tracks: [Track] = []
  private struct Track {
    var key: String
    var from, to: Item
    var fromOpacity, toOpacity: Double
  }
  /// Moves to the layout `items` builds, keyed by path from the scan's root,
  /// when `content` or `size` changes. A new size snaps, as the view follows
  /// the window; new content moves when `animated`, and fades in the first
  /// time.
  func update(
    content: AnyHashable, size: CGSize, animated: Bool, _ items: () -> [(String, Item)]
  ) {
    guard content != self.content || size != self.size else { return }
    let moves = animated && content != self.content
    self.content = content
    self.size = size
    let new = items()
    targets = new.map(\.1)
    let now = Date()
    let shown = moves ? frame(at: now) : []
    generation += 1
    start = now
    guard moves else {
      tracks = new.map { Track(key: $0.0, from: $0.1, to: $0.1, fromOpacity: 1, toOpacity: 1) }
      return
    }
    var before: [String: Drawn] = [:]
    for (key, drawn) in shown where before[key] == nil { before[key] = drawn }
    let after = Dictionary(new, uniquingKeysWith: { first, _ in first })
    /// The nearest folder above `key` drawn in both layouts.
    func anchor(_ key: String) -> (before: Item, after: Item)? {
      var parts = key.split(separator: "/", omittingEmptySubsequences: false)
      while parts.count > 1 {
        parts.removeLast()
        let up = parts.joined(separator: "/")
        if let then = before[up]?.item, let now = after[up] { return (then, now) }
      }
      return nil
    }
    var exits: [Track] = []
    for (key, drawn) in shown where after[key] == nil && drawn.opacity > 0.01 {
      let to = anchor(key).map { drawn.item.mapped(from: $0.before, to: $0.after) } ?? drawn.item
      exits.append(
        Track(key: key, from: drawn.item, to: to, fromOpacity: drawn.opacity, toOpacity: 0))
    }
    tracks =
      exits
      + new.map { key, item in
        if let drawn = before[key] {
          return Track(
            key: key, from: drawn.item, to: item, fromOpacity: drawn.opacity, toOpacity: 1)
        }
        let from = anchor(key).map { item.mapped(from: $0.after, to: $0.before) } ?? item
        return Track(key: key, from: from, to: item, fromOpacity: 0, toOpacity: 1)
      }
  }
  /// Whether the clock has run out at `date`.
  func settled(at date: Date) -> Bool { date.timeIntervalSince(start) >= Self.duration }
  /// What to draw at `date`, the ones on their way out first.
  func frame(at date: Date) -> [(String, Drawn)] {
    let linear = min(max(date.timeIntervalSince(start) / Self.duration, 0), 1)
    let t = Self.curve.value(at: linear)
    return tracks.map { track in
      (
        track.key,
        Drawn(
          item: t >= 1 ? track.to : track.from.interpolated(to: track.to, t),
          opacity: track.fromOpacity + (track.toOpacity - track.fromOpacity) * t)
      )
    }
  }
}
