import AppKit
import SwiftUI

/// A popover has no title bar to host the native segmented toolbar group.
final class MeshExitWindow: NSPanel, NSToolbarDelegate {
  typealias Mode = MeshExitPanel.Mode
  private static let modeID = NSToolbarItem.Identifier("exitMode")
  private weak var anchor: NSView?
  private var onDismiss: (() -> Void)?
  private let hosting: NSHostingView<MeshExitPanel>
  private let group: NSToolbarItemGroup

  init(
    mesh: MeshPreview, name: String, anchor: NSView,
    select: @escaping @MainActor (MeshPreview.Node, [String]) -> Void,
    onDismiss: @escaping () -> Void
  ) {
    self.anchor = anchor
    self.onDismiss = onDismiss
    let mode = Mode(mesh.routes[name] ?? mesh.direct(name))
    hosting = NSHostingView(
      rootView: MeshExitPanel(
        mesh: mesh, name: name, toolbarMode: mode,
        close: onDismiss, select: select))
    group = NSToolbarItemGroup(
      itemIdentifier: Self.modeID, titles: Mode.allCases.map(\.rawValue),
      selectionMode: .selectOne, labels: nil, target: nil, action: nil)
    let initialSize = hosting.fittingSize
    super.init(
      contentRect: CGRect(origin: .zero, size: initialSize),
      styleMask: [.titled, .nonactivatingPanel],
      backing: .buffered, defer: false)
    isReleasedWhenClosed = false
    isMovable = false
    hidesOnDeactivate = false
    title = "Internet exit for \(name)"
    titleVisibility = .hidden
    titlebarAppearsTransparent = true
    backgroundColor = NSColor(Palette.panel)
    group.controlRepresentation = .expanded
    group.selectedIndex = Mode.allCases.firstIndex(of: mode) ?? 0
    group.target = self
    group.action = #selector(changeExitMode)
    let bar = NSToolbar(identifier: "MeshExit")
    bar.delegate = self
    bar.centeredItemIdentifiers = [Self.modeID]
    toolbarStyle = .unified
    toolbar = bar
    hosting.sizingOptions = []
    contentView = hosting
    hosting.rootView.close = { [weak self] in self?.finish() }
    hosting.rootView.resize = { [weak self] size in self?.place(size) }
    place(initialSize)
  }

  func update(mesh: MeshPreview, select: @escaping @MainActor (MeshPreview.Node, [String]) -> Void)
  {
    var content = hosting.rootView
    content.mesh = mesh
    content.select = select
    hosting.rootView = content
  }

  @objc private func changeExitMode() {
    guard Mode.allCases.indices.contains(group.selectedIndex) else { return }
    hosting.rootView.toolbarMode = Mode.allCases[group.selectedIndex]
  }

  func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
    [Self.modeID]
  }
  func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
    [Self.modeID]
  }
  func toolbar(
    _ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier,
    willBeInsertedIntoToolbar flag: Bool
  ) -> NSToolbarItem? {
    id == Self.modeID ? group : nil
  }

  private func place(_ size: CGSize) {
    guard let anchor, let window = anchor.window, let screen = window.screen else { return }
    let button = window.convertToScreen(anchor.convert(anchor.bounds, to: nil))
    let visible = screen.visibleFrame.insetBy(dx: 6, dy: 6)
    let size = frameRect(forContentRect: CGRect(origin: .zero, size: size)).size
    let target = Self.placement(size: size, button: button, visible: visible)
    if frame != target { setFrame(target, display: true) }
  }

  static func placement(size: CGSize, button: CGRect, visible: CGRect) -> CGRect {
    let bottom = button.minY - 6 - size.height
    let top = button.maxY + 6
    let y = button.midY >= visible.midY ? bottom : top
    return CGRect(
      x: max(visible.minX, min(button.midX - size.width / 2, visible.maxX - size.width)),
      y: max(visible.minY, min(y, visible.maxY - size.height)), width: size.width,
      height: size.height
    ).integral
  }

  override func cancelOperation(_ sender: Any?) { finish() }

  override func resignKey() {
    super.resignKey()
    DispatchQueue.main.async { [weak self] in
      guard let self, !isKeyWindow, attachedSheet == nil else { return }
      finish()
    }
  }

  private func finish() {
    let notify = onDismiss
    dismiss()
    notify?()
  }

  func dismiss() {
    onDismiss = nil
    parent?.removeChildWindow(self)
    orderOut(nil)
  }
}
