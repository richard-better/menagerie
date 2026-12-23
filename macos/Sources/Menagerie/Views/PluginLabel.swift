import AppKit
import MenagerieCore
import SwiftUI

/// A plugin in the sidebar of Settings: faint while it is off, with a mark when
/// it needs its owner.
struct PluginLabel: View {
  var plugin: LocalPlugin
  var problem: Bool
  var selected: Bool
  var body: some View {
    HStack(spacing: 4) {
      Label(plugin.title, systemImage: Self.symbol(plugin)).lineLimit(1)
        .opacity(plugin.info.on || selected ? 1 : 0.55)
      Spacer(minLength: 0)
      if problem || plugin.info.changed {
        Circle().fill(Palette.amber).frame(width: 6, height: 6).accessibilityHidden(true)
      }
    }
    .accessibilityElement(children: .combine)
    .accessibilityValue(
      problem || plugin.info.changed ? "Needs attention" : plugin.info.on ? "On" : "Off")
  }
  /// The plugin's own symbol, if macOS has it.
  static func symbol(_ plugin: LocalPlugin) -> String {
    plugin.icon.flatMap { icon in
      NSImage(systemSymbolName: icon, accessibilityDescription: nil).map { _ in icon }
    } ?? "puzzlepiece.extension"
  }
}
