import MenagerieCore
import SwiftUI

struct MachineToolbar: ToolbarContent {
  @Bindable var model: Model
  let compact: Bool
  private var narrow: Bool {
    // Two actions fit beside one machine's wide column; the screen's is a third.
    compact && (!model.singleMachine || model.screenAddress != nil)
  }
  private var actionWidth: CGFloat { narrow ? 64 : 104 }
  var openTerminal: (String?) -> Void
  var openTerminalWindow: () -> Void
  var body: some ToolbarContent {
    if model.showsTailnet {
      if model.focus == .tailnet {
        ToolbarItem(placement: .navigation) {
          Button("Back", systemImage: "chevron.left", action: model.goBack)
            .keyboardShortcut(.cancelAction)
        }
      } else {
        ToolbarItem(placement: .primaryAction) {
          Button("Create Fleet File…", systemImage: "doc.badge.plus", action: model.editFleet)
            .labelStyle(.titleAndIcon)
        }
      }
    } else if let focus = model.focus {
      ToolbarItem(placement: .navigation) {
        Button("Back", systemImage: "chevron.left", action: model.goBack)
          // Escape belongs to the shell or the other screen.
          .keyboardShortcut(model.isShell || focus == .screen ? nil : .cancelAction)
      }
      if focus == .history {
        ToolbarItem(placement: .primaryAction) {
          Button("Builds", systemImage: "hammer") { model.explore(.builds) }
            .labelStyle(.titleAndIcon).help("Show saved builds and failures")
        }
      }
      if focus == .disk, model.nixProfile != nil {
        ToolbarItem(placement: .primaryAction) {
          Button("Nix Store", systemImage: "shippingbox") { model.explore(.store) }
            .labelStyle(.titleAndIcon).help("Preview space held by generations")
        }
      }
      if focus == .history, model.nixProfile != nil {
        ToolbarItem(placement: .primaryAction) {
          Button("Nix Generations", systemImage: "square.stack.3d.up") {
            model.explore(.generations)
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
      if focus == .screen, let screen = model.screen, screen.phase == .showing,
        screen.session.serverUsesAppleModifierConvention
      {
        ToolbarItem(placement: .primaryAction) {
          Toggle(
            "High Performance", systemImage: "bolt",
            isOn: Binding(
              get: { screen.highPerformance }, set: { screen.highPerformance = $0 })
          )
          .help("Apple’s video mode, for a Mac over a fast network")
        }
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
          .accessibilityLabel("History").help(
            "Show the checkout's history, where each machine is, and roll back")
          if model.screenAddress != nil {
            Button(action: model.showScreen) {
              action("Screen", icon: "display")
            }
            .overlay(alignment: .leading) { Divider().frame(height: 16) }
            .help("Show and control \(model.selected)’s screen")
          }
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
    return HStack(spacing: 0) {
      Button {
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
      .disabled(!running && !model.canDeploySelected)
      .accessibilityLabel(running ? "Show the log" : "Sync")
      .accessibilityValue(running ? "" : drift ?? "")
      .help(help)
      if !running && (model.canPreviewSync || job != nil) {
        Divider().frame(height: 16).overlay(.white.opacity(0.35))
        Menu {
          if model.canPreviewSync {
            Button("Preview Sync", systemImage: "list.bullet.rectangle") { model.explore(.preview) }
          }
          if job != nil {
            Button("Show Last Log", systemImage: "text.alignleft") { model.focus = .sync }
          }
        } label: {
          Image(systemName: "chevron.down").font(.caption.bold()).foregroundStyle(.white)
            .frame(width: 30, height: 36).contentShape(.rect)
        }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
          .accessibilityLabel("Sync options").help(
            "Preview builds and downloads, or see the last log")
      }
    }.glassEffect(.regular.tint(Palette.tint).interactive(), in: .capsule)
  }
}
