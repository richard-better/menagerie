import FleetKit
import SwiftUI

/// The machine's services; each opens in the browser. A service that is down
/// says why, in amber.
struct ServiceSection: View {
  @Environment(FleetStore.self) private var store
  var name: String
  var services: [Service]
  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text("Services").font(.title3.weight(.semibold)).padding(.bottom, 6)
      ForEach(services.enumerated(), id: \.offset) { index, service in
        if let url = URL(string: service.url) {
          let health = store.health(name, service: index)
          Link(destination: url) {
            HStack(spacing: 12) {
              ServiceIcon(service: service, health: health)
              VStack(alignment: .leading, spacing: 1) {
                Text(service.name).foregroundStyle(Palette.ink)
                if let reason = downReason(health) {
                  Text(reason).font(.footnote).foregroundStyle(Palette.amber)
                }
              }
              Spacer()
              Image(systemName: "arrow.up.right").font(.footnote)
                .foregroundStyle(Palette.muted).accessibilityHidden(true)
            }
            .padding(.vertical, 6).contentShape(.rect)
          }
          .buttonStyle(.plain)
        }
      }
    }
    .card()
  }
  /// Why a down service is down, such as "connection refused".
  private func downReason(_ health: String?) -> String? {
    guard let health, serviceIsDown(health) else { return nil }
    let reason = health.drop { $0 != "·" }.dropFirst().trimmingCharacters(in: .whitespaces)
    return reason.isEmpty ? "Down" : reason.prefix(1).uppercased() + reason.dropFirst()
  }
}
