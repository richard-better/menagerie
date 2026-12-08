import MenagerieCore
import SwiftUI

/// What fills the selected machine's disk: a treemap of its biggest entries,
/// coloured by kind of data, with crumbs above it back to the disk. Clicking a
/// folder opens it. A first scan draws what it has measured as it runs.
struct DiskPanel: View {
  var model: Model
  var body: some View {
    let name = model.selected
    let state = model.disks[name]
    Group {
      if let scan = state?.report?.last {
        let path = scan.tree.reachable(state?.path ?? [])
        let (folder, category) = Self.folder(path, in: scan.tree)
        VStack(alignment: .leading, spacing: 12) {
          HStack(alignment: .firstTextBaseline) {
            DiskCrumbs(root: scan.root, path: path) { model.disks[name]?.path = $0 }
            Spacer(minLength: 16)
            DiskLegend(node: folder, category: category)
          }
          notes(scan, state)
          DiskMap(node: folder, category: category) { model.disks[name]?.path = path + [$0] }
            .frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
        }
        .padding(.bottom, Metrics.panelPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      } else if let progress = state?.report?.scanning, let tree = progress.tree,
        !tree.children.isEmpty
      {
        VStack(alignment: .leading, spacing: 12) {
          HStack(alignment: .firstTextBaseline) {
            Text(tree.name).fontWeight(.semibold).lineLimit(1)
            Spacer(minLength: 16)
            DiskLegend(node: tree, category: .other)
          }
          HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text("Scanning… \(Self.progressText(progress)) so far. Folders grow until it’s done.")
              .foregroundStyle(Palette.muted)
          }
          DiskMap(node: tree, category: .other, open: nil)
            .frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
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
  /// The folder at `path` and its kind of data, which its entries take unless
  /// they name their own. The disk itself is of no one kind.
  static func folder(_ path: [String], in tree: DiskNode) -> (DiskNode, DiskCategory) {
    var node = tree
    var category = DiskCategory.other
    for name in path {
      guard let child = node.children.first(where: { $0.kind == .directory && $0.name == name })
      else { break }
      category = DiskCategory.of(child, in: category)
      node = child
    }
    return (node, category)
  }
  static let fullDiskAccess = URL(
    string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!
  static func progressText(_ progress: DiskReport.Progress) -> String {
    "\(progress.files.formatted()) files, \(bytesText(progress.bytes))"
  }
}
