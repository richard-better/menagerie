import SwiftUI

struct BranchLink: View {
  let last: Bool
  var body: some View {
    Canvas { context, size in
      let mid = size.height / 2
      var path = Path()
      path.move(to: CGPoint(x: 6, y: 0))
      path.addLine(to: CGPoint(x: 6, y: mid - 6))
      path.addQuadCurve(to: CGPoint(x: 12, y: mid), control: CGPoint(x: 6, y: mid))
      path.addLine(to: CGPoint(x: size.width, y: mid))
      if !last {
        path.move(to: CGPoint(x: 6, y: mid - 6))
        path.addLine(to: CGPoint(x: 6, y: size.height))
      }
      context.stroke(path, with: .color(Palette.graphLines[0]), lineWidth: 1.5)
      context.fill(
        Path(ellipseIn: CGRect(x: size.width - 5, y: mid - 3, width: 6, height: 6)),
        with: .color(Palette.graphLines[0]))
    }.frame(width: 24).accessibilityHidden(true)
  }
}
