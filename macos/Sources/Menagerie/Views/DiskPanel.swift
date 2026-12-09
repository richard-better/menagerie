import MenagerieCore
import SwiftUI

/// What fills the selected machine's disk: a treemap of its biggest entries,
/// coloured by kind of data, or rings around their total, with crumbs above it
/// back to the disk and, beside it, the entry under the pointer and what could
/// go. Clicking a folder opens it. A first scan draws what it has measured as
/// it runs.
struct DiskPanel: View {
  var model: Model
  @State private var hovered: DiskMosaic.Tile?
  @State private var hoveredArc: DiskRings.Arc?
  @AppStorage("diskStyle") private var style = Style.treemap
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  enum Style: String {
    case treemap, rings
  }
  var body: some View {
    let name = model.selected
    let state = model.disks[name]
    Group {
      if let scan = state?.report?.last {
        let path = scan.tree.reachable(state?.path ?? [])
        let shown = Self.folder(path, in: scan.tree)
        VStack(alignment: .leading, spacing: 10) {
          DiskCrumbs(root: scan.root, path: path) { model.disks[name]?.path = $0 }
          HStack(alignment: .firstTextBaseline) {
            Text(
              "\(bytesText(shown.node.bytes)) · \(scan.files.formatted(.number.notation(.compactName))) files scanned"
            )
            .font(.caption).monospacedDigit().foregroundStyle(Palette.muted)
            Spacer(minLength: 16)
            if style == .treemap {
              DiskLegend(node: shown.node, category: shown.category, reclaim: shown.reclaim)
            }
            picker
          }
          notes(scan, state)
          explorer(scan.tree, path: path, shown: shown, disk: scan.disk) {
            model.disks[name]?.path = $0
          }
        }
        .padding(.bottom, Metrics.panelPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      } else if let progress = state?.report?.scanning, let tree = progress.tree,
        !tree.children.isEmpty
      {
        let shown = Self.folder([], in: tree)
        VStack(alignment: .leading, spacing: 10) {
          Text(tree.name).fontWeight(.semibold).lineLimit(1)
          HStack(alignment: .firstTextBaseline) {
            HStack(spacing: 6) {
              ProgressView().controlSize(.mini)
              Text("Scanning… \(Self.progressText(progress)) so far. Folders grow until it’s done.")
            }
            .font(.caption).monospacedDigit().foregroundStyle(Palette.muted)
            Spacer(minLength: 16)
            if style == .treemap { DiskLegend(node: tree, category: .other) }
            picker
          }
          explorer(tree, path: [], shown: shown, disk: nil, open: nil)
        }
        .padding(.bottom, Metrics.panelPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      } else if let progress = state?.report?.scanning {
        ProgressView {
          VStack {
            Text("Scanning the disk…")
            Text(Self.progressText(progress)).monospacedDigit().foregroundStyle(Palette.muted)
          }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else if let error = state?.error ?? state?.report?.error {
        ContentUnavailableView(
          "Can’t Scan the Disk", systemImage: "exclamationmark.triangle",
          description: Text(error)
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        ProgressView("Asking \(name)…").frame(maxWidth: .infinity, maxHeight: .infinity)
      }
    }
    .onChange(of: state?.path ?? []) {
      hovered = nil
      hoveredArc = nil
    }
  }
  private var picker: some View {
    Picker("Style", selection: $style) {
      Image(systemName: "square.grid.2x2").tag(Style.treemap).help("Treemap")
      Image(systemName: "circle.circle").tag(Style.rings).help("Rings")
    }
    .pickerStyle(.segmented).labelsHidden().fixedSize().controlSize(.small)
  }
  /// The treemap of the folder on show, and beside it the entry under the
  /// pointer, else that folder.
  private func explorer(
    _ tree: DiskNode, path: [String], shown: Shown, disk: Usage?, open: (([String]) -> Void)?
  ) -> some View {
    let arc = style == .rings ? hoveredArc : nil
    let tile = style == .treemap ? hovered : nil
    let entry =
      arc.map {
        DiskInspector.Entry(
          path: path + $0.path, node: $0.node, category: $0.category, reclaim: $0.reclaim)
      }
      ?? tile.map {
        DiskInspector.Entry(
          path: path + $0.path, node: $0.node, category: $0.category, reclaim: $0.reclaim)
      }
      ?? DiskInspector.Entry(
        path: path, node: shown.node, category: shown.category, reclaim: shown.reclaim)
    return HStack(alignment: .top, spacing: 12) {
      Group {
        switch style {
        case .treemap:
          DiskMap(
            node: shown.node, base: path, category: shown.category, reclaim: shown.reclaim,
            hovered: $hovered, open: open.map { open in { open(path + $0) } }
          )
          .transition(.opacity)
        case .rings:
          DiskSunburst(
            node: shown.node, base: path, category: shown.category, reclaim: shown.reclaim,
            hovered: $hoveredArc, open: open.map { open in { open(path + $0) } },
            up: path.isEmpty ? nil : open.map { open in { open(Array(path.dropLast())) } }
          )
          .transition(.opacity)
        }
      }
      .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: style)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      DiskInspector(entry: entry, tree: tree, disk: disk, open: open)
    }
  }
  /// A scan running over the last one, the last attempt's failure, and what the
  /// scan left out.
  @ViewBuilder private func notes(_ scan: DiskScan, _ state: DiskState?) -> some View {
    if let progress = state?.report?.scanning {
      HStack(spacing: 8) {
        ProgressView().controlSize(.small)
        Text("Scanning again… \(Self.progressText(progress))").foregroundStyle(Palette.muted)
      }
    }
    if let error = state?.error ?? state?.report?.error {
      Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(Palette.amber)
        .textSelection(.enabled)
    }
    if !scan.excluded.isEmpty {
      HStack(alignment: .firstTextBaseline) {
        Text(
          "\(scan.excluded.formatted(.list(type: .and))) isn’t included: macOS asks before a background agent reads a home folder. Give menagerie-agent Full Disk Access, then scan again."
        )
        .foregroundStyle(Palette.muted).frame(maxWidth: .infinity, alignment: .leading)
        if let machine = model.fleet?.machines[model.selected],
          Deployment.isLocal(model.selected, machine)
        {
          Link("Open Privacy Settings", destination: Self.fullDiskAccess).foregroundStyle(
            Palette.accent)
        }
      }
    }
  }
  /// A folder on show, its kind of data, which its entries take unless they
  /// name their own, and why it can go, if it can.
  struct Shown {
    var node: DiskNode
    var category = DiskCategory.other
    var reclaim: DiskReclaim?
  }
  /// The folder at `path`. The disk itself is of no one kind.
  static func folder(_ path: [String], in tree: DiskNode) -> Shown {
    var shown = Shown(node: tree)
    for name in path {
      guard
        let child = shown.node.children.first(where: { $0.kind == .directory && $0.name == name })
      else { break }
      shown.reclaim = shown.reclaim ?? DiskReclaim.of(child, in: shown.category)
      shown.category = DiskCategory.of(child, in: shown.category)
      shown.node = child
    }
    return shown
  }
  static let fullDiskAccess = URL(
    string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!
  static func progressText(_ progress: DiskReport.Progress) -> String {
    "\(progress.files.formatted()) files, \(bytesText(progress.bytes))"
  }
}
