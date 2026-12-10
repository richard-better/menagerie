import FleetKit
import SwiftUI

/// Which machine's disk is open, as a sheet over the machine.
struct DiskRoute: Identifiable {
  var machine: String
  var id: String { machine }
}

/// What fills a machine's disk, as on the Mac: a treemap of its biggest entries,
/// coloured by kind of data, or rings around their total; under it the entry
/// picked, else the folder on show, then what could go and the free space. A
/// tap names an entry and a second opens its folder. After Files, back and
/// forward step through the folders seen, and the pill in the middle names the
/// machine and the folder and lists every folder above it. A first scan draws
/// what it has measured as it runs.
struct DiskScreen: View {
  @Environment(FleetStore.self) private var store
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  var name: String
  /// The folder on show, as names from the scan's root down.
  @State private var path: [String] = []
  /// The folders seen before the one on show, and after it once gone back.
  @State private var back: [[String]] = []
  @State private var forward: [[String]] = []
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
    let scan = state?.report?.last
    let path = scan?.tree.reachable(path) ?? []
    content(state, path: path)
      .background(Palette.background)
      .navigationTitle(path.last ?? name)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItemGroup(placement: .topBarLeading) { history }
        ToolbarItem(placement: .principal) { titlePill(path) }
        if store.canShowDisk(name) {
          ToolbarItem(placement: .bottomBar) {
            Button("Scan Again", systemImage: "arrow.clockwise") { scans += 1 }
              .disabled(state?.report?.scanning != nil)
          }
        }
        if scan != nil {
          ToolbarSpacer(.flexible, placement: .bottomBar)
          ToolbarItemGroup(placement: .bottomBar) { styleButtons }
        }
      }
      .task(id: scans) { await store.followDisk(name, scan: scans > 0) }
      .onChange(of: path) {
        tile = nil
        arc = nil
      }
  }
  /// Shows the folder at `path`, from the scan's root, as a step back can undo.
  private func show(_ path: [String]) {
    guard path != self.path else { return }
    back.append(self.path)
    forward = []
    self.path = path
  }
  /// The machine and under it the path to the folder on show, folded to fit,
  /// in a glass pill as tall as the buttons beside it; tapped, every folder
  /// above, up to the machine.
  @ViewBuilder private func titlePill(_ path: [String]) -> some View {
    let label = VStack(spacing: 0) {
      Text(name).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink)
      if !path.isEmpty {
        ViewThatFits(in: .horizontal) {
          ForEach(Self.foldings(path), id: \.self) { Text($0).fixedSize() }
          Text(path.last ?? "").truncationMode(.middle)
        }
        .font(.caption).foregroundStyle(Palette.muted)
      }
    }
    .lineLimit(1)
    .padding(.horizontal, 18)
    .frame(minHeight: 44)
    .frame(maxWidth: 220)
    if path.isEmpty {
      label.glassEffect(.regular, in: .capsule)
    } else {
      Menu {
        ForEach(Array(path.indices.reversed()), id: \.self) { depth in
          Button(
            depth == 0 ? name : path[depth - 1],
            systemImage: depth == 0 ? "internaldrive" : "folder"
          ) { show(Array(path.prefix(depth))) }
        }
      } label: {
        label
      }
      .glassEffect(.regular.interactive(), in: .capsule)
      .accessibilityLabel("\(name), \(path.last ?? "")")
    }
  }
  /// The path to show under the machine, longest first: whole, then with the
  /// folders after the first folded into "…", then from the parent, then only
  /// the folder.
  private static func foldings(_ path: [String]) -> [String] {
    let whole = path.joined(separator: " › ")
    guard path.count > 2 else { return path.count == 2 ? [whole, "… › \(path[1])"] : [whole] }
    return [
      whole,
      "\(path[0]) › … › \(path.suffix(2).joined(separator: " › "))",
      "… › \(path.suffix(2).joined(separator: " › "))",
      "… › \(path[path.count - 1])",
    ]
  }
  /// Back and forward through the folders seen, as in Files; held, each lists
  /// where it would go.
  @ViewBuilder private var history: some View {
    Menu {
      ForEach(Array(back.indices.reversed()), id: \.self) { index in
        Button(back[index].last ?? name, systemImage: "folder") { travel(back: back.count - index) }
      }
    } label: {
      Label("Back", systemImage: "chevron.backward")
    } primaryAction: {
      travel(back: 1)
    }
    .disabled(back.isEmpty)
    Menu {
      ForEach(Array(forward.indices.reversed()), id: \.self) { index in
        Button(forward[index].last ?? name, systemImage: "folder") {
          travel(forward: forward.count - index)
        }
      }
    } label: {
      Label("Forward", systemImage: "chevron.forward")
    } primaryAction: {
      travel(forward: 1)
    }
    .disabled(forward.isEmpty)
  }
  private func travel(back steps: Int) {
    for _ in 0..<steps {
      guard let previous = back.popLast() else { return }
      forward.append(path)
      path = previous
    }
  }
  private func travel(forward steps: Int) {
    for _ in 0..<steps {
      guard let next = forward.popLast() else { return }
      back.append(path)
      path = next
    }
  }
  /// Treemap or rings, as two buttons sharing the toolbar's glass, the one on
  /// show filled and tinted: a segmented control there would draw its track
  /// inside the glass.
  @ViewBuilder private var styleButtons: some View {
    ForEach(
      [(Style.treemap, "Treemap", "square.grid.2x2"), (.rings, "Rings", "circle.circle")], id: \.0
    ) { item in
      Button(item.1, systemImage: item.2) { style = item.0 }
        .symbolVariant(style == item.0 ? .fill : .none)
        .tint(style == item.0 ? Palette.accent : Palette.muted)
        .accessibilityAddTraits(style == item.0 ? .isSelected : [])
    }
  }
  @ViewBuilder private func content(_ state: DiskState?, path: [String]) -> some View {
    if let report = state?.report, let scan = report.last {
      explorer(
        scan.tree, path: path, disk: scan.disk, open: show,
        scanned: diskScannedText(scan, report: report)
      ) {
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
  /// folder, what could go, the free space, and when the scan ran.
  private func explorer(
    _ tree: DiskNode, path: [String], disk: Usage?, open: (([String]) -> Void)?,
    scanned: String? = nil,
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
        if let scanned {
          Text(scanned.prefix(1).uppercased() + scanned.dropFirst())
            .font(.footnote).foregroundStyle(Palette.muted)
        }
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
          up: path.isEmpty ? nil : open.map { _ in { show(Array(path.dropLast())) } }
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
