import SwiftUI

/// One row of the commit graph, drawn as the Mac app draws it with Xit's line
/// geometry: lines between outlets at the row's top and bottom edges, bent into
/// curves, each branch line in its own colour, then the commit's dot. Marked
/// commits get a ringed dot; commits the machine is missing are amber.
struct GraphCell: View {
  static let geometry = HistoryLinePath(columnWidth: 16, lineWidth: 2, leftMargin: 4)
  /// The width that fits `lanes` lanes.
  static func width(lanes: UInt) -> CGFloat {
    geometry.leftMargin * 2 + geometry.columnWidth * CGFloat(max(1, lanes))
  }
  var lines: [HistoryLine]
  var dotOffset: UInt?
  var dotColorIndex: UInt?
  var missing: Bool
  var marked: Bool
  var body: some View {
    Canvas { context, size in
      let geometry = Self.geometry
      guard let dotOffset else { return }
      for line in lines {
        guard let path = geometry.path(for: line, dotOffset: dotOffset, height: size.height)
        else { continue }
        context.stroke(
          path.roundingDiagonals(), with: .color(Self.color(line.colorIndex)),
          style: StrokeStyle(lineWidth: geometry.lineWidth, lineCap: .round, lineJoin: .round))
      }
      let center = CGPoint(x: geometry.columnCenter(dotOffset), y: size.height / 2)
      let radius: CGFloat = marked ? 6 : 4.5
      let circle = Path(
        ellipseIn: CGRect(
          x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
      let fill = missing ? Palette.amber : Self.color(dotColorIndex ?? 0)
      if marked {
        context.fill(circle, with: .color(Palette.panel))
        context.stroke(circle, with: .color(fill), lineWidth: 2.5)
      } else {
        context.fill(circle, with: .color(fill))
      }
    }
    .accessibilityHidden(true)
  }
  private static func color(_ index: UInt) -> Color {
    Palette.graphLines[Int(index % UInt(Palette.graphLines.count))]
  }
}
