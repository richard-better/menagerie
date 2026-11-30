import FleetKit
import SwiftUI
import UIKit

/// A service's tile: its glyph from `assets/services`, or a monogram, with its
/// health as a badge, green when up and amber when down.
struct ServiceIcon: View {
  var service: Service
  /// The health line, such as "up · 20 ms"; nil when the service has no check.
  var health: String?
  var size: CGFloat = 32
  /// Leaves a service that is up unbadged, so only one that is down is marked.
  var problemsOnly = false
  var body: some View {
    Group {
      if let name = service.icon, UIImage(named: name) != nil {
        Image(name).renderingMode(.template).resizable().scaledToFit()
          .frame(width: size * 0.55, height: size * 0.55)
      } else {
        Text(String(service.name.prefix(1)).uppercased())
          .font(.system(size: size * 0.45, weight: .bold))
      }
    }
    .foregroundStyle(Palette.ink)
    .frame(width: size, height: size)
    .background(Palette.raised, in: .rect(cornerRadius: size * 0.25))
    .cornerBadge(size: size * 0.28) {
      if let health, !(problemsOnly && !serviceIsDown(health)) {
        Circle().fill(serviceIsDown(health) ? Palette.amber : Palette.green)
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(service.name)
    .accessibilityValue(health.map { serviceIsDown($0) ? "Down" : "Up" } ?? "")
  }
}
