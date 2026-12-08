import MenagerieCore
import SwiftUI

/// What the colours on show mean: the kinds of data of the folder's entries
/// and of theirs drawn inside them, biggest first.
struct DiskLegend: View {
  var node: DiskNode
  var category: DiskCategory
  var body: some View {
    HStack(spacing: 12) {
      ForEach(kinds, id: \.self) { kind in
        HStack(spacing: 5) {
          RoundedRectangle(cornerRadius: 2).fill(Palette.disk(kind).opacity(0.7))
            .frame(width: 10, height: 10)
          Text(kind.label)
        }
      }
    }
    .font(.caption).foregroundStyle(Palette.muted).lineLimit(1)
    .accessibilityElement(children: .combine)
  }
  private var kinds: [DiskCategory] {
    var bytes: [DiskCategory: UInt64] = [:]
    for child in node.children {
      let kind = DiskCategory.of(child, in: category)
      if child.children.isEmpty {
        bytes[kind, default: 0] += child.bytes
      }
      for inner in child.children {
        bytes[DiskCategory.of(inner, in: kind), default: 0] += inner.bytes
      }
    }
    return bytes.sorted { $0.value > $1.value }.map(\.key)
  }
}
