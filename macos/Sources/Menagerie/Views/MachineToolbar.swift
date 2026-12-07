import MenagerieCore
import SwiftUI

/// The detail's toolbar. Over the machine it holds the drift beside the Sync it
/// calls for and the views a machine opens into; over a focused view it holds
/// only the way back.
struct MachineToolbar: ToolbarContent {
  @Bindable var model: Model
  var openTerminal: () -> Void
  var openTerminalWindow: () -> Void
  @Environment(\.openURL) private var openURL
  var body: some ToolbarContent {
    if let focus = model.focus {
      ToolbarItem(placement: .navigation) {
        Button("Back", systemImage: "chevron.left") { model.focus = nil }
          .help("Back to \(model.selected)")
          // Escape belongs to the shell while the terminal is in focus.
          .keyboardShortcut(focus == .terminal ? nil : .cancelAction)
      }
      if focus == .sync, let job = model.jobs[model.selected] {
        if let signIn = job.signIn, !job.running {
          ToolbarItem(placement: .primaryAction) {
            // Signing in happens in the browser; the job then runs again from here.
            if job.signInOpened {
              Button("\(job.action.title) Again", systemImage: "arrow.trianglehead.2.clockwise") {
                model.deploy(model.selected, action: job.action)
              }
              .labelStyle(.titleAndIcon).buttonStyle(.glassProminent).tint(Palette.tint)
              .help("Run this \(job.action.noun) again now that you have signed in")
              .contextMenu {
                Button("Open Sign-In Page Again") { openURL(signIn) }
              }
            } else {
              Button("Sign In to Tailscale", systemImage: "person.badge.key") {
                openURL(signIn)
                job.signInOpened = true
              }
              .labelStyle(.titleAndIcon).buttonStyle(.glassProminent).tint(Palette.tint)
              .help("Tailscale holds this \(job.action.noun) until you sign in in the browser")
            }
          }
        }
        if job.running {
          ToolbarItem(placement: .primaryAction) {
            Button("Cancel", systemImage: "stop.fill", action: job.cancel.cancel)
              .help("Stop this \(job.action.noun)")
          }
        }
      }
    } else if model.fleet?.machines[model.selected] != nil {
      if model.fleet?.machines.count == 1 {
        ToolbarItem(placement: .navigation) {
          Menu("Fleet Actions", systemImage: "ellipsis.circle") {
            Button("Refresh", systemImage: "arrow.clockwise", action: model.refresh)
            Button("Edit Fleet File", systemImage: "list.bullet.rectangle", action: model.editFleet)
          }
          .help("Fleet Actions")
        }
      }
      if let drift = driftDescription(model.status(model.selected)) {
        ToolbarItem(placement: .primaryAction) {
          Text(model.status(model.selected).label).font(.title3).monospacedDigit()
            .foregroundStyle(Palette.amber).help(drift).accessibilityLabel(drift)
            .padding(.horizontal, 6)
        }
        .sharedBackgroundVisibility(.hidden)
      }
      ToolbarItemGroup(placement: .primaryAction) {
        Button("Terminal", systemImage: "terminal", action: openTerminal)
          .disabled(!model.canOpenTerminal)
          .help("Open a shell on \(model.selected)")
          .contextMenu {
            Button("Open in New Window", action: openTerminalWindow)
              .disabled(!model.canOpenTerminal)
          }
        Button("History", systemImage: "clock.arrow.trianglehead.counterclockwise.rotate.90") {
          model.focus = .history
        }
        .help("Show the checkout's history, where each machine is, and roll back")
      }
      // A machine with no sync configured has nothing to sync.
      if model.fleet?.machines[model.selected]?.sync != nil {
        ToolbarSpacer(.fixed, placement: .primaryAction)
        ToolbarItem(placement: .primaryAction) { sync }
      }
    }
  }
  @ViewBuilder private var sync: some View {
    let job = model.jobs[model.selected]
    if job?.running == true {
      Button {
        model.focus = .sync
      } label: {
        Label {
          Text(job?.action.running ?? "Syncing")
        } icon: {
          ProgressView().controlSize(.small)
        }
      }
      .labelStyle(.titleAndIcon)
      .buttonStyle(.glassProminent).tint(Palette.tint)
      .help("Show the log")
    } else {
      Button("Sync", systemImage: "arrow.trianglehead.2.clockwise", action: model.syncSelected)
        .labelStyle(.titleAndIcon)
        .buttonStyle(.glassProminent).tint(Palette.tint)
        .disabled(!model.canDeploySelected)
        .help("Push your checkout’s commits, then build and switch \(model.selected) to them")
    }
  }
}
