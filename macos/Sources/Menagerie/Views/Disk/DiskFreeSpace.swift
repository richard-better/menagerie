import FleetKit
import SwiftUI

/// A disk's free space, set large, over how much is used of how much.
struct DiskFreeSpace: View {
  var disk: Usage
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(alignment: .firstTextBaseline, spacing: 6) {
        DiskAmount(bytes: disk.totalBytes - min(disk.usedBytes, disk.totalBytes), size: 28)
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
}
