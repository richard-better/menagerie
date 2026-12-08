import MenagerieCore
import SwiftUI

/// What fills the selected machine's disk: a treemap of its biggest entries,
/// with crumbs above it back to the disk. Clicking a folder opens it.
struct DiskPanel: View {
  var model: Model
  var body: some View {
    let name = model.selected
    let state = model.disks[name]
    Group {
      if let scan = state?.report?.last {
        let path = scan.tree.reachable(state?.path ?? [])
        VStack(alignment: .leading, spacing: 12) {
          DiskCrumbs(root: scan.root, path: path) { model.disks[name]?.path = $0 }
          notes(scan, state)
          DiskMap(node: scan.tree.descendant(path) ?? scan.tree) {
            model.disks[name]?.path = path + [$0]
          }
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
  static let fullDiskAccess = URL(
    string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!
  static func progressText(_ progress: DiskReport.Progress) -> String {
    "\(progress.files.formatted()) files, \(bytesText(progress.bytes))"
  }
}
