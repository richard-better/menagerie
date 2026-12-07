import SwiftUI

/// Above the machines when the fleet file stops reading: why, while the last
/// fleet that read stays.
struct FleetProblem: View {
  var text: String
  var body: some View {
    Label {
      VStack(alignment: .leading, spacing: 2) {
        Text("The fleet file does not read").font(.headline)
        Text(text).font(.subheadline).foregroundStyle(Palette.muted)
      }
    } icon: {
      Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Palette.amber)
    }
    .card()
  }
}
