import MenagerieCore
import SwiftUI

/// Beside the treemap, after disktree's: the entry under the pointer, else the
/// folder on show; the biggest folders that could go; and the disk's free
/// space.
struct DiskInspector: View {
  /// The entry described, with its path from the scan's root.
  var entry: Entry
  /// The scan's whole tree, for shares and Worth a Look.
  var tree: DiskNode
  var disk: Usage?
  /// Opens a folder at a path from the scan's root; nil while a scan runs.
  var open: (([String]) -> Void)?
  struct Entry {
    var path: [String]
    var node: DiskNode
    var category: DiskCategory
    var reclaim: DiskReclaim?
  }
  static let width: CGFloat = 248
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      ScrollView {
        VStack(alignment: .leading, spacing: 24) {
          selection
          worthALook
        }
        .padding(16)
      }
      .scrollIndicators(.never)
      if let disk { space(disk).padding(16) }
    }
    .frame(width: Self.width, alignment: .topLeading)
    .frame(maxHeight: .infinity, alignment: .topLeading)
    .background(Palette.raised.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
  }
  private var selection: some View {
    let node = entry.node
    let share = tree.bytes == 0 ? 0 : Double(node.bytes) / Double(tree.bytes)
    return VStack(alignment: .leading, spacing: 10) {
      Self.heading("Selection")
      HStack(spacing: 8) {
        RoundedRectangle(cornerRadius: 1.5).fill(Palette.diskAccent(entry.category))
          .frame(width: 3, height: 20)
        Text(title).font(.title3.weight(.semibold)).lineLimit(1).truncationMode(.middle)
      }
      .help(title)
      if !entry.path.isEmpty {
        Text(entry.path.dropLast().joined(separator: "/").ifEmpty(tree.name))
          .font(.caption).foregroundStyle(Palette.muted).lineLimit(1).truncationMode(.head)
      }
      Self.amount(node.bytes, size: 40)
      Capsule().fill(Palette.track).frame(height: 4)
        .overlay(alignment: .leading) {
          GeometryReader { geometry in
            Capsule().fill(Palette.diskAccent(entry.category))
              .frame(width: max(4, geometry.size.width * share))
          }
        }
      Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: 8) {
        GridRow {
          Self.fact(
            "Of scan", share.formatted(.percent.precision(.fractionLength(share < 0.1 ? 1 : 0))))
          Self.fact("Kind", entry.category.label)
        }
        if node.kind == .rest || entry.reclaim != nil {
          GridRow {
            if node.kind == .rest { Self.fact("Entries", node.count.formatted()) }
            if let reclaim = entry.reclaim { Self.fact("Can go", reclaim.label.capitalized) }
          }
        }
      }
    }
  }
  private var title: String {
    switch entry.node.kind {
    case .rest: "\(entry.node.count.formatted()) smaller items"
    default: entry.path.last ?? entry.node.name
    }
  }
  @ViewBuilder private var worthALook: some View {
    let found = DiskReclaim.worthALook(tree)
    if let biggest = found.first?.bytes {
      VStack(alignment: .leading, spacing: 10) {
        HStack {
          Self.heading("Worth a look")
          Spacer()
          Text(bytesText(found.reduce(0) { $0 + $1.bytes })).font(.caption).monospacedDigit()
            .foregroundStyle(Palette.muted)
        }
        ForEach(found, id: \.path) { finding in
          Button {
            open?(finding.path)
          } label: {
            row(finding, biggest)
          }
          .buttonStyle(.plain).allowsHitTesting(open != nil)
          .help(finding.path.joined(separator: "/"))
        }
      }
    }
  }
  private func row(_ finding: DiskReclaim.Finding, _ biggest: UInt64) -> some View {
    VStack(alignment: .leading, spacing: 3) {
      HStack(alignment: .firstTextBaseline) {
        Text(finding.path.suffix(2).joined(separator: "/")).lineLimit(1).truncationMode(.head)
        Spacer(minLength: 8)
        Text(bytesText(finding.bytes)).monospacedDigit().foregroundStyle(Palette.muted)
      }
      .font(.callout)
      HStack(spacing: 8) {
        Text(
          ([finding.reason.label]
            + [finding.path.dropLast(2).joined(separator: "/")].filter {
              !$0.isEmpty
            }).joined(separator: " · in ")
        )
        .font(.caption).foregroundStyle(Palette.muted).lineLimit(1).truncationMode(.middle)
        Spacer(minLength: 0)
        Capsule().fill(Palette.track).frame(width: 56, height: 3)
          .overlay(alignment: .leading) {
            Capsule().fill(Palette.muted)
              .frame(width: max(3, 56 * Double(finding.bytes) / Double(biggest)), height: 3)
          }
      }
    }
    .contentShape(Rectangle())
  }
  private func space(_ disk: Usage) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Self.heading("Disk")
      HStack(alignment: .firstTextBaseline, spacing: 6) {
        Self.amount(disk.totalBytes - min(disk.usedBytes, disk.totalBytes), size: 28)
        Text("free").foregroundStyle(Palette.muted)
      }
      Capsule().fill(Palette.track).frame(height: 4)
        .overlay(alignment: .leading) {
          GeometryReader { geometry in
            Capsule().fill(Palette.muted).frame(width: geometry.size.width * disk.fraction)
          }
        }
      HStack {
        Text("\(bytesText(disk.usedBytes)) used")
        Spacer()
        Text("\(bytesText(disk.totalBytes)) total")
      }
      .font(.caption).monospacedDigit().foregroundStyle(Palette.muted)
    }
  }
  private static func heading(_ text: String) -> some View {
    Text(text.uppercased()).font(.caption.weight(.medium)).kerning(0.6)
      .foregroundStyle(Palette.muted)
  }
  private static func fact(_ label: String, _ value: String) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(label.uppercased()).font(.caption2.weight(.medium)).kerning(0.5)
        .foregroundStyle(Palette.muted)
      Text(value).lineLimit(1)
    }
  }
  /// A size set large, its unit small beside it.
  private static func amount(_ bytes: UInt64, size: CGFloat) -> some View {
    let text = bytesText(bytes)
    let split = text.lastIndex(where: \.isWhitespace)
    let number = split.map { String(text[..<$0]) } ?? text
    let unit = split.map { String(text[text.index(after: $0)...]) } ?? ""
    return HStack(alignment: .firstTextBaseline, spacing: 4) {
      Text(number).font(.system(size: size, weight: .light)).monospacedDigit()
      Text(unit).font(.system(size: size * 0.42)).foregroundStyle(Palette.muted)
    }
    .lineLimit(1).minimumScaleFactor(0.6)
  }
}

extension String {
  fileprivate func ifEmpty(_ other: String) -> String { isEmpty ? other : self }
}
