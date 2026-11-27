import SwiftUI

/// One row of the commit graph: lines passing through, joining and forking,
/// and the commit's dot. Commits with badges get a ringed dot; commits the
/// selected machine is missing are amber.
struct GraphCell: View {
  static let rowHeight: CGFloat = 26
  static let laneSpacing: CGFloat = 12
  static func width(lanes: Int) -> CGFloat { CGFloat(max(1, lanes)) * laneSpacing + 8 }
  var row: CommitGraph.Row
  var missing: Bool
  var marked: Bool
  var body: some View {
    Canvas { context, size in
      let mid = size.height / 2
      let x = { (lane: Int) in 10 + CGFloat(lane) * Self.laneSpacing }
      var lines = Path()
      for lane in row.through {
        lines.move(to: CGPoint(x: x(lane), y: 0))
        lines.addLine(to: CGPoint(x: x(lane), y: size.height))
      }
      let dot = CGPoint(x: x(row.lane), y: mid)
      if row.fromAbove {
        lines.move(to: CGPoint(x: dot.x, y: 0))
        lines.addLine(to: dot)
      }
      if row.toBelow {
        lines.move(to: dot)
        lines.addLine(to: CGPoint(x: dot.x, y: size.height))
      }
      for lane in row.joins {
        lines.move(to: CGPoint(x: x(lane), y: 0))
        lines.addQuadCurve(to: dot, control: CGPoint(x: x(lane), y: mid))
      }
      for lane in row.forks {
        lines.move(to: dot)
        lines.addQuadCurve(
          to: CGPoint(x: x(lane), y: size.height), control: CGPoint(x: x(lane), y: mid))
      }
      context.stroke(lines, with: .color(Palette.accent.opacity(0.7)), lineWidth: 1.5)
      let radius: CGFloat = marked ? 4.5 : 3.5
      let circle = Path(
        ellipseIn: CGRect(
          x: dot.x - radius, y: dot.y - radius, width: radius * 2, height: radius * 2))
      let fill = missing ? Palette.amber : Palette.accent
      if marked {
        context.fill(circle, with: .color(Palette.panel))
        context.stroke(circle, with: .color(fill), lineWidth: 2)
      } else {
        context.fill(circle, with: .color(fill))
      }
    }
    .accessibilityHidden(true)
  }
}
