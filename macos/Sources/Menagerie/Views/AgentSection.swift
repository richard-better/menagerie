import MenagerieCore
import SwiftUI

/// Settings: the agent on this Mac, and whether other devices can read it.
struct AgentSection: View {
  var sharing: AgentSharing
  var body: some View {
    Section {
      if sharing.state == .elsewhere {
        LabeledContent("Agent", value: "Running, set up outside Menagerie")
      } else {
        Toggle(
          "Run the agent",
          isOn: Binding(
            get: { sharing.state != .off }, set: { on in Task { await sharing.run(on) } })
        )
        .disabled(sharing.busy)
      }
      if sharing.state == .needsApproval {
        LabeledContent("Turned off in System Settings") {
          Button("Open Login Items…", action: sharing.openLoginItems)
        }
      }
      Toggle(
        "Share on Tailscale",
        isOn: Binding(
          get: { sharing.published }, set: { on in Task { await sharing.publish(on) } })
      )
      .disabled(sharing.busy || !sharing.canPublish)
    } header: {
      Text("This Mac")
    } footer: {
      if let problem = sharing.problem {
        Text(problem).foregroundStyle(Palette.amber).textSelection(.enabled)
      } else {
        Text(
          "The agent reports this Mac’s load, memory and disk, and keeps running when Menagerie is closed. Share it to see this Mac from your iPhone and your other machines."
        ).foregroundStyle(.secondary)
      }
    }
    .task { await sharing.look() }
    // Back from System Settings, where it can be turned on or off too.
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification))
    { _ in Task { await sharing.look() } }
  }
}
