import FleetKit
import SwiftUI

/// What the colours on show mean: the kinds of data drawn, biggest first, and
/// the hatch, when something on show can go.
struct DiskLegend: View {
  var node: DiskNode
  var category: DiskCategory
  var reclaim: DiskReclaim?
  /// How the swatches sit: in a row beside the Mac's crumbs, wrapping under an
  /// iPhone's treemap.
  var layout = AnyLayout(HStackLayout(spacing: 12))
  var body: some View {
    let (kinds, hatched) = shown
    layout {
      if hatched {
        HStack(spacing: 5) {
          Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Palette.raised))
            var hatch = Path()
            for x in stride(from: -size.height, to: size.width, by: 3) {
              hatch.move(to: CGPoint(x: x, y: size.height))
              hatch.addLine(to: CGPoint(x: x + size.height, y: 0))
            }
            context.stroke(hatch, with: .color(Palette.muted), lineWidth: 1)
          }
          .frame(width: 10, height: 10).clipShape(RoundedRectangle(cornerRadius: 2))
          Text("Can go")
        }
      }
      ForEach(kinds, id: \.self) { kind in
        HStack(spacing: 5) {
          RoundedRectangle(cornerRadius: 2).fill(Palette.diskAccent(kind))
            .frame(width: 10, height: 10)
          Text(kind.label)
        }
      }
    }
    .font(.caption).foregroundStyle(Palette.muted).lineLimit(1)
    .accessibilityElement(children: .combine)
  }
  /// The kinds of the entries drawn, as deep as the treemap goes, by the space
  /// each fills, and whether any of them can go.
  private var shown: ([DiskCategory], Bool) {
    var bytes: [DiskCategory: UInt64] = [:]
    var hatched = reclaim != nil
    func visit(_ node: DiskNode, _ category: DiskCategory, _ depth: Int) {
      for child in node.children {
        let kind = DiskCategory.of(child, in: category)
        if DiskReclaim.of(child, in: category) != nil { hatched = true }
        if child.children.isEmpty || depth + 1 == DiskMosaic.Options().depth {
          bytes[kind, default: 0] += child.bytes
        } else {
          visit(child, kind, depth + 1)
        }
      }
    }
    visit(node, category, 0)
    let total = bytes.values.reduce(0, +)
    let kinds = bytes.filter { total > 0 && Double($0.value) / Double(total) > 0.002 }
      .sorted { $0.value > $1.value }.map(\.key)
    return (kinds, hatched)
  }
}
