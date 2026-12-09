import FleetKit
import SwiftUI

/// A folder as rings around its total, after DaisyDisk: each ring one level
/// deeper, each arc's sweep its share, and its colour where it sits around the
/// circle, paler further out, so a folder and what is in it share a hue.
/// Hovering names an arc; clicking opens the folder under the pointer, and
/// clicking the middle goes back up. On iPhone a tap names an arc and a second
/// opens it. Arcs sweep to a live scan's new sizes, and
/// an opened folder spreads round the circle.
struct DiskSunburst: View {
  var node: DiskNode
  /// Where the folder on show is, from the scan's root.
  var base: [String]
  var category: DiskCategory
  var reclaim: DiskReclaim?
  @Binding var hovered: DiskRings.Arc?
  /// Opens the folder at a path from the one on show; nil while a scan runs.
  var open: (([String]) -> Void)?
  /// Goes up a folder; nil at the top.
  var up: (() -> Void)?
  nonisolated static let rings = 5
  @State private var tween = DiskTween<Drawn>()
  @State private var moving = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  /// An arc as drawn, its place free to move between rings.
  struct Drawn {
    var arc: DiskRings.Arc
    var start, end, ring: Double
  }
  var body: some View {
    GeometryReader { geometry in
      let arcs = layout(geometry.size)
      let shape = Geometry(size: geometry.size)
      ZStack {
        TimelineView(.animation(paused: !moving)) { timeline in
          let settled = tween.settled(at: timeline.date)
          DiskRingsCanvas(
            drawn: tween.frame(at: timeline.date), shape: shape,
            hovered: hovered.map { DiskTweenKey.of(base + $0.path, rest: $0.node.kind == .rest) },
            stamp: settled
              ? [tween.generation]
              : [tween.generation, Int(timeline.date.timeIntervalSinceReferenceDate * 1000)]
          )
          .equatable()
        }
        .task(id: tween.generation) {
          moving = true
          try? await Task.sleep(for: .seconds(DiskTween<Drawn>.duration + 0.05))
          if !Task.isCancelled { moving = false }
        }
        middle(shape)
      }
      .contentShape(Rectangle())
      #if os(macOS)
        .onContinuousHover { phase in
          switch phase {
          case .active(let point): hovered = shape.arc(at: point, in: arcs)
          case .ended: hovered = nil
          }
        }
        .onTapGesture { point in
          if shape.inMiddle(point) {
            up?()
          } else if let arc = shape.arc(at: point, in: arcs) {
            open(arc)
          }
        }
        .pointerStyle(
          open != nil && hovered.map { $0.opens || $0.depth > 0 } == true ? .link : nil)
      #else
        // No pointer to name an arc, so a tap picks it and a second opens it.
        .onTapGesture { point in
          if shape.inMiddle(point) {
            hovered = nil
            up?()
          } else if let arc = shape.arc(at: point, in: arcs) {
            if let hovered, hovered.path == arc.path, hovered.node.kind == arc.node.kind {
              open(arc)
            } else {
              hovered = arc
            }
          } else {
            hovered = nil
          }
        }
      #endif
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("Rings of \(node.name)")
    .accessibilityValue(
      node.children.prefix(8).map {
        "\($0.kind == .rest ? "the rest" : $0.name), \(bytesText($0.bytes))"
      }
      .joined(separator: "; "))
  }
  /// Opens the folder `arc` is, or the one it is in.
  private func open(_ arc: DiskRings.Arc) {
    guard let open else { return }
    let path = arc.opens ? arc.path : Array(arc.path.dropLast())
    if !path.isEmpty {
      hovered = nil
      open(path)
    }
  }
  /// The arcs, moving there from what is drawn. Reduced motion keeps them
  /// still.
  private func layout(_ size: CGSize) -> [DiskRings.Arc] {
    let content: [AnyHashable] = [
      base, node.name, node.bytes, node.children.count, category.rawValue,
    ]
    tween.update(content: content, size: size, animated: !reduceMotion) {
      DiskRings.layout(node, category: category, reclaim: reclaim, depth: Self.rings).map {
        (
          DiskTweenKey.of(base + $0.path, rest: $0.node.kind == .rest),
          Drawn(arc: $0, start: $0.start, end: $0.end, ring: Double($0.depth))
        )
      }
    }
    return tween.targets.map(\.arc)
  }
  /// The total in the middle, or the hovered arc's.
  private func middle(_ shape: Geometry) -> some View {
    let name = hovered.map { $0.node.kind == .rest ? "Smaller items" : $0.node.name } ?? node.name
    let bytes = hovered?.node.bytes ?? node.bytes
    return VStack(spacing: 2) {
      Text(bytesText(bytes)).font(.system(size: shape.inner * 0.3, weight: .medium))
        .monospacedDigit().foregroundStyle(Palette.ink)
      Text(name).font(.caption).foregroundStyle(Palette.muted).lineLimit(1)
        .truncationMode(.middle)
      if up != nil, hovered == nil {
        Image(systemName: "chevron.up").font(.caption2).foregroundStyle(Palette.muted)
          .padding(.top, 2)
      }
    }
    .frame(width: shape.inner * 1.7)
    .position(shape.center)
    .allowsHitTesting(false)
  }
  /// Where the rings sit in the view.
  struct Geometry: Equatable {
    var center: CGPoint
    var outer: CGFloat
    /// The middle's radius, inside the first ring.
    var inner: CGFloat
    var ring: CGFloat
    init(size: CGSize) {
      center = CGPoint(x: size.width / 2, y: size.height / 2)
      outer = max(min(size.width, size.height) / 2 - 8, 40)
      inner = outer * 0.26
      ring = (outer - inner) / CGFloat(DiskSunburst.rings)
    }
    func inMiddle(_ point: CGPoint) -> Bool {
      hypot(point.x - center.x, point.y - center.y) < inner
    }
    func arc(at point: CGPoint, in arcs: [DiskRings.Arc]) -> DiskRings.Arc? {
      let dx = point.x - center.x
      let dy = point.y - center.y
      let radius = hypot(dx, dy)
      guard radius >= inner, radius < outer else { return nil }
      var turn = atan2(Double(dx), Double(-dy)) / (2 * .pi)
      if turn < 0 { turn += 1 }
      return DiskRings.arc(ring: Int((radius - inner) / ring), turn: turn, in: arcs)
    }
    func path(_ arc: Drawn) -> Path {
      let from = inner + CGFloat(arc.ring) * ring + 1
      let to = from + ring - 1
      let start = Angle.radians(arc.start * 2 * .pi - .pi / 2)
      let end = Angle.radians(arc.end * 2 * .pi - .pi / 2)
      var path = Path()
      path.addArc(center: center, radius: to, startAngle: start, endAngle: end, clockwise: false)
      path.addArc(center: center, radius: from, startAngle: end, endAngle: start, clockwise: true)
      path.closeSubpath()
      return path
    }
  }
}

/// The arcs painted, each in the hue of where it sits, the hovered one lit.
struct DiskRingsCanvas: View, Equatable {
  /// Each arc keyed by its path from the scan's root.
  var drawn: [(String, DiskTween<DiskSunburst.Drawn>.Drawn)]
  var shape: DiskSunburst.Geometry
  var hovered: String?
  /// Which frame this is: the layout's generation, and the moment while it
  /// moves.
  var stamp: [Int]
  @Environment(\.colorScheme) private var scheme
  nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
    lhs.stamp == rhs.stamp && lhs.hovered == rhs.hovered && lhs.shape == rhs.shape
  }
  var body: some View {
    Canvas { context, _ in
      for (key, each) in drawn where each.opacity > 0 && each.item.ring > -0.99 {
        let arc = each.item
        let path = shape.path(arc)
        let lit = hovered == key
        var faded = context
        faded.opacity = each.opacity
        faded.fill(path, with: .color(colour(arc, lit: lit)))
        faded.stroke(path, with: .color(Palette.panel), lineWidth: 1)
      }
      let middle = Path(
        ellipseIn: CGRect(
          x: shape.center.x - shape.inner + 2, y: shape.center.y - shape.inner + 2,
          width: shape.inner * 2 - 4, height: shape.inner * 2 - 4))
      context.fill(middle, with: .color(Palette.raised))
    }
  }
  private func colour(_ drawn: DiskSunburst.Drawn, lit: Bool) -> Color {
    let arc = drawn.arc
    if arc.node.kind == .rest
      || arc.node.kind == .file && arc.depth > 0 && arc.end - arc.start < 0.01
    {
      return Palette.muted.opacity(lit ? 0.7 : 0.35)
    }
    let middle = (drawn.start + drawn.end) / 2
    let hue = (0.42 + middle * 0.78).truncatingRemainder(dividingBy: 1)
    let depth = max(drawn.ring, 0)
    let dark = scheme == .dark
    let saturation = (dark ? 0.62 : 0.55) - 0.08 * depth
    let brightness = min((dark ? 0.82 : 0.86) + 0.035 * depth + (lit ? 0.12 : 0), 1)
    return Color(
      hue: hue, saturation: max(saturation * (lit ? 0.8 : 1), 0.12), brightness: brightness)
  }
}
