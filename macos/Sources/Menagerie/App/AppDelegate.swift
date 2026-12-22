import AppKit
import MenagerieCore
import SwiftUI

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
  let model = Model(store: .standard, traces: .standard)
  private var item: NSStatusItem!
  private let popover = NSPopover()
  #if MENAGERIE_MESH
    private var exitPanel: MeshExitWindow?
  #endif
  private var terminating = false
  /// Opens the fleet window and settings. Only SwiftUI views can open scenes, so
  /// the popover hands these over when it first appears; until then the menu's
  /// items show the popover once to get them.
  private var actions: SceneActions?
  private var pending: ((SceneActions) -> Void)?
  /// Closes the popover on a click in another app, which a transient popover
  /// misses while macOS has yet to activate this one.
  private var outsideClicks: Any?
  #if MENAGERIE_BENCHMARK
    private var benchmarkSource: DispatchSourceSignal?
    private var benchmarkAnchor: NSWindow?
  #endif
  func applicationDidFinishLaunching(_ notification: Notification) {
    NSApp.setActivationPolicy(.accessory)
    // For inspecting both appearances without changing the system's setting.
    switch ProcessInfo.processInfo.environment["MENAGERIE_APPEARANCE"] {
    case "light": NSApp.appearance = NSAppearance(named: .aqua)
    case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
    default: break
    }
    // A menu bar app while windowless; a regular app, with a menu bar and Dock
    // icon, while any of its windows is open.
    for name in [
      NSWindow.didChangeOcclusionStateNotification, NSWindow.didBecomeKeyNotification,
      NSWindow.didDeminiaturizeNotification,
    ] {
      NotificationCenter.default.addObserver(
        forName: name, object: nil, queue: .main
      ) { _ in MainActor.assumeIsolated { self.updateActivationPolicy() } }
    }
    NotificationCenter.default.addObserver(
      forName: NSWindow.willCloseNotification, object: nil, queue: .main
    ) { note in
      let closing = note.object as? NSWindow
      MainActor.assumeIsolated { self.updateActivationPolicy(closing: closing) }
    }
    item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    item.button?.image =
      NSImage(contentsOfFile: Bundle.main.resourcePath!.appending("/menubar.png"))
      ?? NSImage(systemSymbolName: "diamond.fill", accessibilityDescription: "Menagerie")
    item.button?.image?.isTemplate = true
    if let image = item.button?.image {
      image.size = NSSize(width: image.size.width / max(1, image.size.height) * 18, height: 18)
    }
    item.button?.setAccessibilityLabel("Menagerie status")
    item.button?.target = self
    item.button?.action = #selector(click)
    item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
    popover.behavior = .transient
    popover.delegate = self
    model.start()
    if ProcessInfo.processInfo.arguments.contains("--show-window") { NSApp.activate() }
    observeStatus()
    #if MENAGERIE_BENCHMARK
      if ProcessInfo.processInfo.environment["MENAGERIE_WINDOW_TRACE"] != nil {
        signal(SIGUSR1, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGUSR1, queue: .main)
        source.setEventHandler { [weak self] in
          MainActor.assumeIsolated {
            guard let path = ProcessInfo.processInfo.environment["MENAGERIE_WINDOW_TRACE"],
              let command = try? String(contentsOfFile: path + ".command", encoding: .utf8)
            else { return }
            if command == "open" {
              if let self {
                NSApp.activate()
                if self.benchmarkAnchor == nil {
                  let anchor = NSWindow(
                    contentRect: NSRect(x: 20, y: 20, width: 1, height: 1), styleMask: .borderless,
                    backing: .buffered, defer: false)
                  anchor.isOpaque = false
                  anchor.backgroundColor = .clear
                  anchor.isReleasedWhenClosed = false
                  anchor.orderFront(nil)
                  self.benchmarkAnchor = anchor
                }
                self.preparePopover()
                if let view = self.benchmarkAnchor?.contentView {
                  self.popover.behavior = .applicationDefined
                  self.popover.show(relativeTo: view.bounds, of: view, preferredEdge: .maxY)
                  WindowTiming.shared.record("popover-shown \(self.popover.isShown)")
                  precondition(self.popover.isShown, "Benchmark requires a visible popover")
                }
              }
              DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                NotificationCenter.default.post(name: .init("MenagerieBenchmarkOpen"), object: nil)
              }
            } else if command == "close" {
              if let window = FleetWindow.current {
                if ProcessInfo.processInfo.environment["MENAGERIE_KEEP_WINDOW"] == "1" {
                  window.orderOut(nil)
                  WindowTiming.shared.record("window-hidden")
                } else {
                  window.performClose(nil)
                }
              }
            }
            _ = self
          }
        }
        benchmarkSource = source
        source.resume()
      }
    #endif
    if ProcessInfo.processInfo.arguments.contains("--show-popover") {
      Task { @MainActor [weak self] in
        try? await Task.sleep(for: .milliseconds(500))
        guard let self, let button = self.item.button else { return }
        self.showPopover(from: button)
      }
    }
  }
  private func preparePopover() {
    guard popover.contentViewController == nil else { return }
    let hosting = NSHostingController(
      rootView: PopoverRoot(
        model: model, dismiss: { [weak self] in self?.popover.performClose(nil) },
        chooseExit: { [weak self] name in self?.showExit(for: name) },
        register: { [weak self] actions in
          guard let self else { return }
          self.actions = actions
          if let pending = self.pending {
            self.pending = nil
            pending(actions)
          }
        }))
    hosting.sizingOptions = .preferredContentSize
    popover.contentViewController = hosting
  }
  private func showExit(for name: String) {
    #if MENAGERIE_MESH
      guard let button = item.button, let mesh = model.mesh else { return }
      let panel = MeshExitWindow(
        mesh: mesh, name: name, anchor: button,
        onBack: { [weak self] in
          guard let self, let button = item.button else { return }
          popover.animates = false
          showPopover(from: button)
          popover.animates = true
          push(popover.contentViewController?.view, from: .fromLeft)
        },
        select: { [weak self] in self?.model.mesh?.select($0, for: name, releasing: $1) },
        onDismiss: { [weak self] in self?.exitPanel = nil })
      panel.appearance = popover.contentViewController?.view.effectiveAppearance
      panel.level = .popUpMenu
      exitPanel = panel
      popover.animates = false
      popover.close()
      popover.animates = true
      panel.makeKeyAndOrderFront(nil)
      push(panel.contentView, from: .fromRight)
    #endif
  }

  #if MENAGERIE_MESH
    private func push(_ view: NSView?, from edge: CATransitionSubtype) {
      guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
      let transition = CATransition()
      transition.type = .push
      transition.subtype = edge
      transition.duration = 0.22
      transition.timingFunction = CAMediaTimingFunction(name: .easeOut)
      view?.layer?.add(transition, forKey: "exitNavigation")
    }

  #endif
  /// Shows the popover already key, so its controls look and respond as active
  /// from the first frame, prominent Sync buttons and keyboard focus included.
  /// macOS grants a status item's activation late, after the frontmost app
  /// yields, so the popover is a non-activating panel that is key without it.
  private func showPopover(from button: NSStatusBarButton) {
    NSApp.activate()
    preparePopover()
    popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    let window = popover.contentViewController?.view.window
    (window as? NSPanel)?.styleMask.insert(.nonactivatingPanel)
    window?.makeKey()
    guard outsideClicks == nil else { return }
    outsideClicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) {
      [weak self] _ in
      MainActor.assumeIsolated {
        // A click on the status item toggles the popover itself.
        guard let self, self.item.button?.window?.frame.contains(NSEvent.mouseLocation) != true
        else { return }
        self.popover.performClose(nil)
      }
    }
  }
  func popoverDidClose(_ notification: Notification) {
    if let outsideClicks { NSEvent.removeMonitor(outsideClicks) }
    outsideClicks = nil
    popover.contentViewController = nil
    if !FleetWindow.isVisible {
      ServiceIcon.releaseImages()
    }
    WindowTiming.shared.record("popover-released")
  }
  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    guard !terminating else { return .terminateLater }
    // Quitting stops a rebuild part-way through switching this Mac. One on
    // another machine carries on there and is followed again at the next launch.
    let running = model.jobs.filter { $0.value.running && $0.value.remote == nil }.keys.sorted()
    if !running.isEmpty {
      let alert = NSAlert()
      alert.messageText = "Stop the work on \(running.formatted(.list(type: .and))) and quit?"
      alert.informativeText =
        "A build that is stopped part-way leaves the machine on its current configuration."
      alert.addButton(withTitle: "Stop and Quit")
      alert.addButton(withTitle: "Cancel")
      NSApp.activate()
      guard alert.runModal() == .alertFirstButtonReturn else { return .terminateCancel }
    }
    terminating = true
    for job in model.jobs.values { job.cancel.leave() }
    PTYSession.killAll()
    Task {
      try? await Task.sleep(for: .milliseconds(1200))
      let deadline = Date().addingTimeInterval(3)
      while model.jobs.values.contains(where: \.running), Date() < deadline {
        try? await Task.sleep(for: .milliseconds(100))
      }
      sender.reply(toApplicationShouldTerminate: true)
    }
    return .terminateLater
  }
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
  private func observeStatus() {
    withObservationTracking {
      #if MENAGERIE_BENCHMARK
        item.button?.title =
          (ProcessInfo.processInfo.environment["MENAGERIE_TEST_TITLE"] ?? "")
          + (model.attention > 0 ? " \(model.attention)" : "")
      #else
        // The mark alone: what needs attention shows in the popover.
        item.button?.title = ""
      #endif
    } onChange: { [weak self] in
      Task { @MainActor in self?.observeStatus() }
    }
  }
  private func perform(_ action: @escaping (SceneActions) -> Void) {
    if let actions {
      action(actions)
    } else if let button = item.button {
      pending = action
      showPopover(from: button)
    }
  }
  private func updateActivationPolicy(closing: NSWindow? = nil) {
    let windowed = NSApp.windows.contains {
      $0 !== closing && $0.canBecomeMain && ($0.isVisible || $0.isMiniaturized)
    }
    let policy: NSApplication.ActivationPolicy = windowed ? .regular : .accessory
    guard NSApp.activationPolicy() != policy else { return }
    NSApp.setActivationPolicy(policy)
    if windowed { NSApp.activate() }
  }
  @objc private func openWindow() { perform { $0.openFleet() } }
  @objc private func openSettings() { perform { $0.openSettings() } }
  @objc private func editFleet() { model.editFleet() }
  @objc private func pairPhone() {
    perform {
      $0.openFleet()
      self.model.isPairing = true
    }
  }
  @objc private func click() {
    #if MENAGERIE_MESH
      if let exitPanel {
        exitPanel.dismiss()
        self.exitPanel = nil
        if NSApp.currentEvent?.type != .rightMouseUp { return }
      }
    #endif
    if NSApp.currentEvent?.type == .rightMouseUp {
      let menu = NSMenu()
      menu.addItem(withTitle: "Open Menagerie", action: #selector(openWindow), keyEquivalent: "o")
        .target = self
      menu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        .target = self
      menu.addItem(withTitle: "Edit Fleet File…", action: #selector(editFleet), keyEquivalent: "")
        .target = self
      if model.canPair {
        menu.addItem(withTitle: "Pair iPhone…", action: #selector(pairPhone), keyEquivalent: "")
          .target = self
      }
      menu.addItem(.separator())
      let quit = menu.addItem(
        withTitle: "Quit Menagerie", action: #selector(NSApplication.terminate(_:)),
        keyEquivalent: "q")
      quit.target = NSApp
      item.menu = menu
      item.button?.performClick(nil)
      item.menu = nil
    } else if popover.isShown {
      popover.performClose(nil)
    } else if let button = item.button {
      showPopover(from: button)
    }
  }
}
