import FleetKit
import SwiftUI

/// The biggest folders of a scan that can go, with their total; each one
/// opens.
struct DiskCanGo: View {
  var tree: DiskNode
  /// Opens a folder at a path from the scan's root; nil while a scan runs.
  var open: (([String]) -> Void)?
  var body: some View {
    let found = DiskReclaim.biggest(tree)
    if let biggest = found.first?.bytes {
      VStack(alignment: .leading, spacing: 10) {
        HStack {
          Text("Can go").font(.headline)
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
}
