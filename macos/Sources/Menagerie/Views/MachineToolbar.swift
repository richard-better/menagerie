import MenagerieCore
import SwiftUI

struct MachineToolbar: ToolbarContent {
  @Bindable var model: Model
  let compact: Bool
  private var narrow: Bool { compact && !model.singleMachine }
  private var actionWidth: CGFloat { narrow ? 64 : 104 }
  var openTerminal: (String?) -> Void
  var openTerminalWindow: () -> Void
  var body: some ToolbarContent {
    if let focus = model.focus {
      ToolbarItem(placement: .navigation) {
        switch focus {
        case .trace, .generations:
          Button("Back", systemImage: "chevron.left") { model.focus = .history }
            .help("Back to the history").keyboardShortcut(.cancelAction)
        default:
          Button("Back", systemImage: "chevron.left") { model.focus = nil }
            .help("Back to \(model.selected)")
            // Escape belongs to the shell while the terminal is in focus.
            .keyboardShortcut(focus == .terminal ? nil : .cancelAction)
        }
      }
      if focus == .history, model.nixProfile != nil {
        ToolbarItem(placement: .primaryAction) {
          Button("Nix Generations", systemImage: "square.stack.3d.up") {
            model.focus = .generations
          }.labelStyle(.titleAndIcon).help("Compare generations and inspect dependencies")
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
      ToolbarItem(placement: model.singleMachine ? .navigation : .primaryAction) {
        HStack(spacing: 0) {
          Group {
            if model.isRemote && !model.additionalLogins.isEmpty {
              SSHAccounts(model: model, open: openTerminal).menuStyle(.borderlessButton)
            } else {
              Button {
                openTerminal(nil)
              } label: {
                action(model.isRemote ? "SSH" : "Terminal", icon: "terminal")
              }
            }
          }
          .frame(width: actionWidth, height: 36)
          .disabled(!model.canOpenTerminal)
          .help("Open a shell on \(model.selected)")
          .contextMenu {
            Button("Open in New Window", action: openTerminalWindow)
            if model.isRemote { SSHAccounts(model: model, open: openTerminal) }
          }
          Button {
            model.focus = .history
          } label: {
            action("History", icon: "clock.arrow.trianglehead.counterclockwise.rotate.90")
          }
          .overlay(alignment: .leading) { Divider().frame(height: 16) }
          .help("Show the checkout's history, where each machine is, and roll back")
        }.buttonStyle(.plain)
          .glassEffect(.regular.interactive(), in: .capsule)
          .overlay { Capsule().strokeBorder(Palette.ink.opacity(0.12)).allowsHitTesting(false) }
          .padding(.leading, model.singleMachine ? 16 : 0)
          .padding(.trailing, 10)
      }.sharedBackgroundVisibility(.hidden)
      if model.fleet?.machines[model.selected]?.sync != nil {
        ToolbarItem(placement: .primaryAction) { sync.padding(.trailing, 16) }
          .sharedBackgroundVisibility(.hidden)
      }
    }
  }

  private func action(_ title: String, icon: String) -> some View {
    HStack(spacing: 6) {
      Image(systemName: icon).font(.system(size: 16))
      if !narrow { Text(title) }
    }.fontWeight(.medium).frame(width: actionWidth, height: 36).contentShape(.rect)
      .accessibilityLabel(title)
  }

  private var sync: some View {
    let job = model.jobs[model.selected]
    let running = job?.running == true
    let status = model.status(model.selected)
    let drift = driftDescription(status)
    let help =
      running
      ? "Show the log"
      : [drift, "Push commits, then build and switch \(model.selected)"].compactMap { $0 }.joined(
        separator: "\n")
    return Button {
      if running { model.focus = .sync } else { model.syncSelected() }
    } label: {
      HStack(spacing: 6) {
        if running {
          ProgressView().controlSize(.small)
        } else if drift != nil {
          Text(status.label).monospacedDigit()
        } else {
          Image(systemName: "arrow.trianglehead.2.clockwise").font(.system(size: 16))
        }
        Text(running ? job?.action.running ?? "Syncing" : "Sync")
      }
      .lineLimit(1).fontWeight(.semibold).foregroundStyle(.white)
      .padding(.horizontal, 10).frame(minWidth: 104, minHeight: 36)
      .fixedSize().contentShape(.capsule)
    }
    .buttonStyle(.plain)
    .glassEffect(.regular.tint(Palette.tint).interactive(), in: .capsule)
    .disabled(!running && !model.canDeploySelected)
    .accessibilityLabel(running ? "Show the log" : "Sync")
    .accessibilityValue(running ? "" : drift ?? "")
    .help(help)
  }
}
