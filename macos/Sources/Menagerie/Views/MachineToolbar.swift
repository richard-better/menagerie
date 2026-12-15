import MenagerieCore
import SwiftUI

/// The detail's toolbar. Over the machine it holds the drift beside the Sync it
/// calls for and the views a machine opens into; over a focused view it holds
/// only the way back.
struct MachineToolbar: ToolbarContent {
  @Bindable var model: Model
  var openTerminal: (String?) -> Void
  var openTerminalWindow: () -> Void
  var body: some ToolbarContent {
    if let focus = model.focus {
      ToolbarItem(placement: .navigation) {
        // A saved trace opens from the history, and goes back to it.
        if case .trace = focus {
          Button("Back", systemImage: "chevron.left") { model.focus = .history }
            .help("Back to the history").keyboardShortcut(.cancelAction)
        } else {
          Button("Back", systemImage: "chevron.left") { model.focus = nil }
            .help("Back to \(model.selected)")
            // Escape belongs to the shell while the terminal is in focus.
            .keyboardShortcut(focus == .terminal ? nil : .cancelAction)
        }
      }
      if focus == .sync, model.jobs[model.selected] != nil {
        ToolbarItem(placement: .principal) {
          Picker("Show", selection: $model.showsTrace) {
            Text("Log").tag(false)
            Text("Trace").tag(true)
          }
          .pickerStyle(.segmented).labelsHidden()
          .help("Show the log, or where the time went")
        }
      }
      if focus == .terminal && model.isRemote {
        ToolbarItem(placement: .primaryAction) { SSHAccounts(model: model, open: openTerminal) }
      }
      if focus == .disk {
        ToolbarItem(placement: .primaryAction) {
          Button("Scan Again", systemImage: "arrow.clockwise", action: model.scanDisk)
            .disabled(model.disks[model.selected]?.report?.scanning != nil)
            .help("Scan \(model.selected)’s disk again")
        }
      }
      if focus == .sync, let job = model.jobs[model.selected] {
        if let signIn = job.signIn {
          ToolbarItem(placement: .primaryAction) {
            Link(destination: signIn) {
              Label("Sign In to Tailscale", systemImage: "person.badge.key")
            }
            .labelStyle(.titleAndIcon).buttonStyle(.glassProminent).tint(Palette.tint)
            .help("Tailscale holds this \(job.action.noun) until you sign in; then it carries on")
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
      if let drift = driftDescription(model.status(model.selected)) {
        ToolbarItem(placement: .primaryAction) {
          Text(model.status(model.selected).label).font(.title3).monospacedDigit()
            .foregroundStyle(Palette.amber).help(drift).accessibilityLabel(drift)
            .padding(.horizontal, 6)
        }
        .sharedBackgroundVisibility(.hidden)
      }
      // With one machine the window has no device column, so the column's
      // fleet actions join the machine's, in a capsule of their own.
      if model.fleet?.machines.count == 1 {
        ToolbarItemGroup(placement: .primaryAction) {
          Button("Refresh", systemImage: "arrow.clockwise", action: model.refresh)
            .help("Check the fleet again now")
          if model.fleet?.repoPath != nil {
            Button("Flake Updates", systemImage: "shippingbox") { model.focus = .inputs }
              .help("Check for flake input updates")
          }
          Button("Edit Fleet File", systemImage: "list.bullet.rectangle", action: model.editFleet)
            .help("Edit the fleet file")
        }
        ToolbarSpacer(.fixed, placement: .primaryAction)
      }
      ToolbarItemGroup(placement: .primaryAction) {
        Group {
          if model.isRemote && !model.additionalLogins.isEmpty {
            SSHAccounts(model: model, open: openTerminal)
          } else {
            Button(model.isRemote ? "SSH" : "Terminal", systemImage: "terminal") {
              openTerminal(nil)
            }
            .labelStyle(.titleAndIcon)
          }
        }
        .disabled(!model.canOpenTerminal)
        .help("Open a shell on \(model.selected)")
        .contextMenu {
          Button("Open in New Window", action: openTerminalWindow)
          if model.isRemote { SSHAccounts(model: model, open: openTerminal) }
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
