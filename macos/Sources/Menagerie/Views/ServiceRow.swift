import MenagerieCore
import SwiftUI

/// One service: its tile and name open it in the browser. Health is the badge on
/// the tile; a service that is down also says why, in amber.
struct ServiceRow: View {
  var service: Service
  var url: URL
  var health: String?
  var body: some View {
    Link(destination: url) {
      HStack(spacing: 10) {
        ServiceIcon(service: service, health: health)
        Text(service.name).foregroundStyle(Palette.ink).lineLimit(1).truncationMode(.tail)
        Image(systemName: "arrow.up.right").font(.caption).foregroundStyle(Palette.muted)
          .accessibilityHidden(true)
        if let reason = downReason {
          Text(reason).foregroundStyle(Palette.amber).lineLimit(1).truncationMode(.tail)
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
  /// Why a down service is down, such as "connection refused".
  private var downReason: String? {
    guard let health, serviceIsDown(health) else { return nil }
    let reason = health.drop { $0 != "·" }.dropFirst().trimmingCharacters(in: .whitespaces)
    return reason.isEmpty ? "Down" : reason
  }
}
