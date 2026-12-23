import AppKit
import MenagerieCore
import SwiftUI

/// Asks before a plugin is turned on, with what it runs. It has the plugin as it
/// was when its switch was pressed, and that is what is approved, even if its
/// files change while this is open.
struct PluginApproval: View {
  var plugin: LocalPlugin
  var turnOn: () -> Void
  @Environment(\.dismiss) private var dismiss
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack(alignment: .firstTextBaseline, spacing: 10) {
        Image(systemName: PluginLabel.symbol(plugin)).font(.title2)
          .foregroundStyle(Palette.muted).accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 2) {
          // By its folder, which is checked, and not only by what it calls itself.
          Text("Turn on “\(plugin.id)”?").font(.title2).bold()
          if let called { Text(called).font(.callout).foregroundStyle(Palette.muted) }
        }
      }
      Text(reach).fixedSize(horizontal: false, vertical: true)
      ScrollView {
        Text(plugin.commandText).font(.callout.monospaced()).textSelection(.enabled)
          .frame(maxWidth: .infinity, alignment: .leading).padding(12)
      }
      .scrollBounceBehavior(.basedOnSize)
      .frame(minHeight: 44, maxHeight: 160).fixedSize(horizontal: false, vertical: true)
      .background(Palette.raised, in: .rect(cornerRadius: Metrics.cornerRadius))
      .accessibilityLabel("Commands")
      Text(later).font(.callout).foregroundStyle(Palette.muted)
        .fixedSize(horizontal: false, vertical: true)
      HStack {
        Button("Show in Finder", action: plugin.showInFinder)
        Spacer()
        Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
        // Return does not approve it: that takes a look, and a click.
        Button("Turn On") {
          turnOn()
          dismiss()
        }
        .buttonStyle(.glassProminent).tint(Palette.tint)
      }
      .buttonStyle(.glass).controlSize(.large)
    }
    .padding(20).frame(width: 460)
  }
  private var called: String? {
    plugin.title == plugin.id ? nil : "Calls itself “\(plugin.title)”"
  }
  private var reach: String {
    if let sync = plugin.sync {
      return "It changes the machines you sync with it"
        + (sync.root ? ", as root, by running:" : ", by running:")
    }
    if plugin.choice != nil {
      return "On the machine you pick, it looks when this is on screen and changes what you choose:"
    }
    return "It can do everything your account can on this Mac, and runs:"
  }
  private var later: String {
    let settings = (plugin.choice == nil ? [] : ["Machine"]) + plugin.settings.map(\.label)
    let files = "If its files change, it turns off until you turn it on again."
    guard !settings.isEmpty else { return files }
    return files
      + " Its settings can change without that: \(settings.formatted(.list(type: .and)))."
  }
}
