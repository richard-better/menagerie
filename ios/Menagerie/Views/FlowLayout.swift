import SwiftUI

/// Views in a row that wraps onto the next line when it runs out of width.
struct FlowLayout: Layout {
  var spacing: CGFloat = 12
  var lineSpacing: CGFloat = 6
  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let lines = lines(subviews, width: proposal.width ?? .infinity)
    let width = lines.map(\.width).max() ?? 0
    let height = lines.map(\.height).reduce(0, +) + lineSpacing * CGFloat(max(lines.count - 1, 0))
    return CGSize(width: width, height: height)
  }
  func placeSubviews(
    in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) {
    var y = bounds.minY
    for line in lines(subviews, width: bounds.width) {
      var x = bounds.minX
      for index in line.indices {
        let size = subviews[index].sizeThatFits(.unspecified)
        subviews[index].place(
          at: CGPoint(x: x, y: y + (line.height - size.height) / 2), proposal: .unspecified)
        x += size.width + spacing
      }
      y += line.height + lineSpacing
    }
  }
  private struct Line {
    var indices: [Int] = []
    var width: CGFloat = 0
    var height: CGFloat = 0
  }
  private func lines(_ subviews: Subviews, width: CGFloat) -> [Line] {
    var lines = [Line()]
    for index in subviews.indices {
      let size = subviews[index].sizeThatFits(.unspecified)
      let needed = lines[lines.count - 1].indices.isEmpty ? size.width : size.width + spacing
      if !lines[lines.count - 1].indices.isEmpty, lines[lines.count - 1].width + needed > width {
        lines.append(Line())
      }
      let added = lines[lines.count - 1].indices.isEmpty ? size.width : size.width + spacing
      lines[lines.count - 1].indices.append(index)
      lines[lines.count - 1].width += added
      lines[lines.count - 1].height = max(lines[lines.count - 1].height, size.height)
    }
    return lines
  }
}
