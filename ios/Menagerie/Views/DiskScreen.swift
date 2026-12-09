import FleetKit
import SwiftUI

/// Where a machine's disk opens in the navigation stack.
struct DiskRoute: Hashable {
  var machine: String
}

/// What fills a machine's disk, as on the Mac: a treemap of its biggest entries,
/// coloured by kind of data, or rings around their total; under it the entry
/// picked, else the folder on show, then what could go and the free space. A
/// tap names an entry and a second opens its folder; the title's menu goes back
/// up. A first scan draws what it has measured as it runs.
struct DiskScreen: View {
  @Environment(FleetStore.self) private var store
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  var name: String
  /// The folder on show, as names from the scan's root down.
  @State private var path: [String] = []
  @State private var tile: DiskMosaic.Tile?
  @State private var arc: DiskRings.Arc?
  /// Bumped by Scan Again, to follow a new scan.
  @State private var scans = 0
  @AppStorage("diskStyle") private var style = Style.treemap
  enum Style: String {
    case treemap, rings
  }
  var body: some View {
    let state = store.disks[name]
    let report = state?.report
    let scan = report?.last
    let path = scan?.tree.reachable(path) ?? []
    content(state, path: path)
      .background(Palette.background)
      .navigationTitle(path.last ?? "Disk")
      .navigationSubtitle(
        report.flatMap { report in
          report.last.map { "\(name) · \(diskScannedText($0, report: report))" }
        }
          ?? name
      )
      .navigationBarTitleDisplayMode(.inline)
      .toolbarTitleMenu {
        if let scan {
          ForEach(Array(path.indices.reversed()), id: \.self) { depth in
            Button(depth == 0 ? scan.root : path[depth - 1], systemImage: "folder") {
              self.path = Array(path.prefix(depth))
            }
          }
        }
      }
      .toolbar {
        if store.canShowDisk(name) {
          ToolbarItem(placement: .topBarTrailing) {
            Button("Scan Again", systemImage: "arrow.clockwise") { scans += 1 }
              .disabled(state?.report?.scanning != nil)
          }
        }
      }
      .task(id: scans) { await store.followDisk(name, scan: scans > 0) }
      .onChange(of: path) {
        tile = nil
        arc = nil
      }
  }
  /// Shows the folder at `path`, from the scan's root.
  private func show(_ path: [String]) { self.path = path }
  @ViewBuilder private func content(_ state: DiskState?, path: [String]) -> some View {
    if let scan = state?.report?.last {
      explorer(scan.tree, path: path, disk: scan.disk, open: show) {
        notes(scan, state)
      }
    } else if let progress = state?.report?.scanning, let tree = progress.tree,
      !tree.children.isEmpty
    {
      explorer(tree, path: [], disk: nil, open: nil) {
        HStack(spacing: 8) {
          ProgressView()
          Text("Scanning… \(diskProgressText(progress)) so far").monospacedDigit()
        }
        .font(.footnote).foregroundStyle(Palette.muted)
        .frame(maxWidth: .infinity, alignment: .leading)
      }
    } else if let progress = state?.report?.scanning {
      ProgressView {
        VStack {
          Text("Scanning the disk…")
          Text(diskProgressText(progress)).monospacedDigit().foregroundStyle(Palette.muted)
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else if let error = state?.error ?? state?.report?.error {
      ContentUnavailableView(
        "Can’t Scan the Disk", systemImage: "exclamationmark.triangle",
        description: Text(error))
    } else {
      ProgressView("Asking \(name)…").frame(maxWidth: .infinity, maxHeight: .infinity)
    }
  }
  /// The map of the folder on show, and under it the entry picked, else that
  /// folder, what could go, and the free space.
  private func explorer(
    _ tree: DiskNode, path: [String], disk: Usage?, open: (([String]) -> Void)?,
    @ViewBuilder notes: () -> some View
  ) -> some View {
    let shown = DiskFolder(path, in: tree)
    let picked:
      (path: [String], node: DiskNode, category: DiskCategory, reclaim: DiskReclaim?, opens: Bool)? =
        switch style {
        case .treemap: tile.map { ($0.path, $0.node, $0.category, $0.reclaim, $0.opens) }
        case .rings: arc.map { ($0.path, $0.node, $0.category, $0.reclaim, $0.opens) }
        }
    let entry =
      picked.map {
        DiskEntrySummary.Entry(
          path: path + $0.path, node: $0.node, category: $0.category, reclaim: $0.reclaim)
      }
      ?? DiskEntrySummary.Entry(
        path: path, node: shown.node, category: shown.category, reclaim: shown.reclaim)
    return ScrollView {
      VStack(spacing: 12) {
        notes()
        VStack(spacing: 12) {
          Picker("Style", selection: $style) {
            Text("Treemap").tag(Style.treemap)
            Text("Rings").tag(Style.rings)
          }
          .pickerStyle(.segmented)
          map(shown, path: path, open: open)
          if style == .treemap {
            DiskLegend(
              node: shown.node, category: shown.category, reclaim: shown.reclaim,
              layout: AnyLayout(FlowLayout())
            )
            .frame(maxWidth: .infinity, alignment: .leading)
          }
        }
        .card(padding: 12)
        VStack(alignment: .leading, spacing: 14) {
          DiskEntrySummary(entry: entry, tree: tree)
          if let open, let picked, picked.opens {
            Button("Open", systemImage: "folder") { open(path + picked.path) }
              .buttonStyle(.bordered)
          }
        }
        .card()
        if !DiskReclaim.biggest(tree).isEmpty {
          DiskCanGo(tree: tree, open: open).card()
        }
        if let disk { DiskFreeSpace(disk: disk).card() }
      }
      .padding(.horizontal, 16).padding(.bottom, 24)
    }
  }
  private func map(_ shown: DiskFolder, path: [String], open: (([String]) -> Void)?)
    -> some View
  {
    Group {
      switch style {
      case .treemap:
        DiskMap(
          node: shown.node, base: path, category: shown.category, reclaim: shown.reclaim,
          hovered: $tile, open: open.map { open in { open(path + $0) } }
        )
        .aspectRatio(0.9, contentMode: .fit)
        .transition(.opacity)
      case .rings:
        DiskSunburst(
          node: shown.node, base: path, category: shown.category, reclaim: shown.reclaim,
          hovered: $arc, open: open.map { open in { open(path + $0) } },
          up: path.isEmpty ? nil : open.map { open in { open(Array(path.dropLast())) } }
        )
        .aspectRatio(1, contentMode: .fit)
        .transition(.opacity)
      }
    }
    .frame(maxWidth: .infinity)
    .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: style)
  }
  /// A scan running over the last one, the last attempt's failure, and what the
  /// scan left out.
  @ViewBuilder private func notes(_ scan: DiskScan, _ state: DiskState?) -> some View {
    Group {
      if let progress = state?.report?.scanning {
        HStack(spacing: 8) {
          ProgressView()
          Text("Scanning again… \(diskProgressText(progress))").monospacedDigit()
        }
        .foregroundStyle(Palette.muted)
      }
      if let error = state?.error ?? state?.report?.error {
        Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(Palette.amber)
      }
      if !scan.excluded.isEmpty {
        Text(
          "\(scan.excluded.formatted(.list(type: .and))) isn’t included: macOS asks before a background agent reads a home folder. Give menagerie-agent Full Disk Access on \(name), then scan again."
        )
        .foregroundStyle(Palette.muted)
      }
    }
    .font(.footnote)
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}
