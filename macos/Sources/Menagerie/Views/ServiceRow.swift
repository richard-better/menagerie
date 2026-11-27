import MenagerieCore
import SwiftUI

/// One service: its tile and name open it in the browser; health sits next to it.
struct ServiceRow: View {
  var service: Service
  var url: URL
  var health: String?
  var body: some View {
    Link(destination: url) {
      HStack(spacing: 10) {
        ServiceIcon(service: service)
        Text(service.name).foregroundStyle(Palette.ink).lineLimit(1).truncationMode(.tail)
        Image(systemName: "arrow.up.right").font(.caption).foregroundStyle(Palette.muted)
          .accessibilityHidden(true)
        Spacer().frame(width: 6)
        if let health {
          Label(
            health,
            systemImage: serviceIsDown(health) ? "exclamationmark.triangle.fill" : "circle.fill"
          )
          .labelStyle(HealthLabelStyle(down: serviceIsDown(health)))
          .lineLimit(1).fixedSize()
        } else {
          Text("No health check").foregroundStyle(Palette.muted)
        }
      }
      .font(.callout)
      .padding(.horizontal, 8).padding(.vertical, 6)
      .frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
      .hoverHighlight()
    }
    .buttonStyle(.plain)
    .help(url.absoluteString)
  }
}
