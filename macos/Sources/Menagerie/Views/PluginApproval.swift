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
        Group {
          if let called { Text(called) }
          // Whole, since it is what to check.
          Text(plugin.folder).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
        }
        .font(.callout).foregroundStyle(Palette.muted)
      }
      VStack(alignment: .leading, spacing: 8) {
        Text(reach).fontWeight(.semibold)
        Text(when)
      }
      .fixedSize(horizontal: false, vertical: true)
      ScrollView {
        Text(plugin.commandsAsSet).font(.callout.monospaced()).textSelection(.enabled)
          .frame(maxWidth: .infinity, alignment: .leading).padding(12)
      }
      .scrollBounceBehavior(.basedOnSize)
      .frame(maxHeight: 160).fixedSize(horizontal: false, vertical: true)
      .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: Metrics.cornerRadius))
      .accessibilityLabel("Commands")
      VStack(alignment: .leading, spacing: 4) {
        Text("If its files change, it turns off until you turn it on again.")
        if let free { Text(free) }
      }
      .font(.callout).foregroundStyle(Palette.muted)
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
    let title = plugin.title == plugin.id ? nil : "Calls itself “\(plugin.title)”"
    guard let does = plugin.description else { return title }
    return title.map { "\($0): “\(does)”" } ?? "Says of itself: “\(does)”"
  }
  private var reach: String {
    if let sync = plugin.sync {
      return
        "It can do everything \(sync.root ? "root" : "your account") can on the machines you sync with it."
    }
    if plugin.choice != nil {
      return "It can do everything your account can on \(plugin.machine ?? "the machine you pick")."
    }
    return "It can do everything your account can on this Mac."
  }
  private var when: String {
    if plugin.sync != nil { return "A sync runs:" }
    if plugin.choice != nil { return "When you look at the choice, and when you choose, it runs:" }
    guard plugin.info.everyS != nil, let every = pluginSchedule(plugin.info) else {
      return "It stays running:"
    }
    return "\(every), it runs:"
  }
  /// What can change without asking again.
  private var free: String? {
    let settings =
      ((plugin.choice == nil ? [] : ["Machine"]) + plugin.settings.map(\.label)).map { "“\($0)”" }
    guard !settings.isEmpty else { return nil }
    let which = settings.formatted(.list(type: .or))
    return "Changing the \(which) setting does not turn it off."
  }
}
