import AppKit
import MenagerieCore
import SwiftUI
import Testing

@testable import Menagerie

@MainActor
@Test func exitPanelKeepsItsAnchorAsItResizes() {
  let screen = CGRect(x: -1440, y: 30, width: 1440, height: 900)
  for height in [200, 485] {
    let size = CGSize(width: 396, height: height)
    let upper = CGRect(x: -1420, y: 790, width: 90, height: 24)
    let lower = CGRect(x: -120, y: 110, width: 90, height: 24)
    let below = MeshExitWindow.placement(size: size, button: upper, visible: screen)
    let above = MeshExitWindow.placement(size: size, button: lower, visible: screen)
    #expect(below.maxY == upper.minY - 6)
    #expect(above.minY == lower.maxY + 6)
    #expect(below.minX == screen.minX)
    #expect(above.maxX == screen.maxX)
    #expect(screen.contains(below))
    #expect(screen.contains(above))
  }
}

@MainActor
@Test func exitPanelStaysOnScreenWhenNeitherSideFits() {
  let screen = CGRect(x: 0, y: 0, width: 1024, height: 700)
  let button = CGRect(x: 480, y: 339, width: 80, height: 22)
  let panel = MeshExitWindow.placement(
    size: CGSize(width: 396, height: 485), button: button, visible: screen)
  #expect(screen.contains(panel))
  #expect(panel.midX == button.midX)
}

@MainActor
@Test func exitToolbarBrowsesWithoutApplyingAndEscapeDismissesOnce() throws {
  let mesh = MeshPreview(
    try Fleet.parse(
      """
      version: 1
      machines:
        laptop: {}
        server: {role: "exit node"}
      """))
  let parent = NSWindow(
    contentRect: CGRect(x: 0, y: 0, width: 720, height: 520),
    styleMask: .borderless, backing: .buffered, defer: true)
  let anchor = try #require(parent.contentView)
  var dismissed = 0
  let panel = MeshExitWindow(
    mesh: mesh, name: "laptop", anchor: anchor,
    select: { _, _ in Issue.record("Browsing changed the route") }, onDismiss: { dismissed += 1 })
  let group = try #require(panel.toolbar?.items.first as? NSToolbarItemGroup)
  let hosting = try #require(panel.contentView as? NSHostingView<MeshExitPanel>)
  #expect(group.selectedIndex == 2)
  #expect(hosting.rootView.toolbarMode == .vpn)
  for (index, mode) in MeshExitPanel.Mode.allCases.enumerated() {
    group.selectedIndex = index
    let action = try #require(group.action)
    #expect(NSApplication.shared.sendAction(action, to: group.target, from: group))
    #expect(hosting.rootView.toolbarMode == mode)
  }
  panel.cancelOperation(nil)
  panel.dismiss()
  #expect(dismissed == 1)
}

@MainActor
@Test func menuExitToolbarReturnsToFleetOnlyOnExplicitNavigation() throws {
  let mesh = MeshPreview(try Fleet.parse("version: 1\nmachines:\n  laptop: {}"))
  for action in ["back", "escape", "apply", "dismiss"] {
    var events: [String] = []
    let anchor = NSView()
    let panel = MeshExitWindow(
      mesh: mesh, name: "laptop", anchor: anchor,
      onBack: { events.append("fleet") },
      select: { _, _ in Issue.record("Unexpected route change") },
      onDismiss: { events.append("dismissed") })
    let bar = try #require(panel.toolbar)
    let back = try #require(bar.items.first)
    #expect(back.isNavigational)
    #expect(bar.items.last is NSToolbarItemGroup)
    switch action {
    case "back":
      let selector = try #require(back.action)
      #expect(NSApplication.shared.sendAction(selector, to: back.target, from: back))
    case "escape": panel.cancelOperation(nil)
    case "apply":
      let view = try #require(panel.contentView as? NSHostingView<MeshExitPanel>)
      view.rootView.close()
    default: panel.dismiss()
    }
    panel.cancelOperation(nil)
    #expect(events == (action == "dismiss" ? [] : ["dismissed", "fleet"]))
  }
}
