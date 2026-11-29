import AppKit
import MenagerieCore
import SwiftUI

/// A service's tile: its glyph or monogram, with its health as a badge when it
/// has a health check, green when up and amber when down.
struct ServiceIcon: View {
  let service: Service
  /// The health line, such as "up · 20 ms"; nil when the service has no check.
  var health: String?
  /// On glass the tile takes a translucent system fill, so it adapts to what
  /// shows through instead of sitting as an opaque block.
  var onGlass = false
  /// Leaves a service that is up unbadged, so only one that is down is marked.
  var problemsOnly = false
  private static let resources = Dictionary(
    uniqueKeysWithValues: (Bundle.main.urls(
      forResourcesWithExtension: "svg", subdirectory: "services") ?? []).map {
        ($0.deletingPathExtension().lastPathComponent, $0)
      })
  private static var glyphs: [String: NSImage] = [:]
  static func releaseImages() { glyphs.removeAll() }
  private static func glyph(_ name: String) -> NSImage? {
    if let cached = glyphs[name] { return cached }
    guard let url = resources[name], let image = NSImage(contentsOf: url) else { return nil }
    image.isTemplate = true
    glyphs[name] = image
    return image
  }
  var body: some View {
    Group {
      if let name = service.icon, let glyph = Self.glyph(name) {
        Image(nsImage: glyph).renderingMode(.template).resizable().scaledToFit()
          .frame(width: Metrics.serviceGlyph, height: Metrics.serviceGlyph)
      } else {
        Text(String(service.name.prefix(1)).uppercased()).font(.callout).bold()
      }
    }
    .foregroundStyle(onGlass ? AnyShapeStyle(.primary) : AnyShapeStyle(Palette.ink))
    .frame(width: Metrics.serviceTile, height: Metrics.serviceTile)
    .background(
      onGlass ? AnyShapeStyle(.fill.tertiary) : AnyShapeStyle(Palette.raised),
      in: .rect(cornerRadius: 6)
    )
    .cornerBadge(size: 7) {
      if let health, !(problemsOnly && !serviceIsDown(health)) {
        Circle().fill(serviceIsDown(health) ? Palette.amber : Palette.green)
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(service.name)
    .accessibilityValue(health.map { serviceIsDown($0) ? "Down" : "Up" } ?? "")
  }
}
