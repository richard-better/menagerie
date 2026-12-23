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
      VStack(alignment: .leading, spacing: 2) {
        // By its folder, which is checked, and not only by what it calls itself.
        Text("Turn on “\(plugin.id)”?").font(.title2).bold()
        if let called { Text(called).font(.callout).foregroundStyle(Palette.muted) }
      }
      Text(reach).fixedSize(horizontal: false, vertical: true)
      ScrollView {
        Text(plugin.commandsWithLabels).font(.callout.monospaced()).textSelection(.enabled)
          .frame(maxWidth: .infinity, alignment: .leading).padding(12)
      }
      .scrollBounceBehavior(.basedOnSize)
      .frame(minHeight: 44, maxHeight: 160).fixedSize(horizontal: false, vertical: true)
      .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: Metrics.cornerRadius))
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
      let who = sync.root ? "root" : "your account there"
      return "On the machines you sync with it, it can do everything \(who) can.\nA sync runs:"
    }
    if plugin.choice != nil {
      return
        "On the machine you pick, it can do everything your account there can.\nIt runs these when you look at the choice and when you choose:"
    }
    let when = plugin.info.everyS == nil ? "It stays running" : pluginSchedule(plugin.info)
    return
      "It can do everything your account can on this Mac.\n\(when ?? "It runs")\(plugin.info.everyS == nil ? ":" : ", it runs:")"
  }
  private var later: String {
    let settings = (plugin.choice == nil ? [] : ["Machine"]) + plugin.settings.map(\.label)
    let files = "If its files change, it turns off until you turn it on again."
    guard !settings.isEmpty else { return files }
    return files + " Changing \(settings.formatted(.list(type: .or))) does not turn it off."
  }
}
