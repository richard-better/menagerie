import AppKit
import MenagerieCore
import SwiftUI

struct ServiceIcon: View {
  let service: Service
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
          .frame(width: 13.2, height: 13.2)
      } else {
        Text(String(service.name.prefix(1)).uppercased()).font(.system(size: 14, weight: .bold))
      }
    }.foregroundStyle(Palette.ink).frame(width: 24, height: 24)
      .background(Palette.raised, in: RoundedRectangle(cornerRadius: 6))
      .accessibilityLabel(service.name)
  }
}
