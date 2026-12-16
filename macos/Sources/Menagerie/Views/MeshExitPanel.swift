import SwiftUI

struct MeshExitPanel: View {
  typealias Node = MeshPreview.Node
  typealias Country = MeshPreview.Country
  private enum Mode: String, CaseIterable {
    case direct = "Direct"
    case peer = "Tailscale"
    case vpn = "NordVPN"

    init(_ node: Node) {
      switch node {
      case .internet: self = .direct
      case .device: self = .peer
      case .vpn: self = .vpn
      }
    }
  }

  let mesh: MeshPreview
  let name: String
  var showsBack = false
  let close: () -> Void
  let select: @MainActor (Node, [String]) -> Void
  @State private var browsing: Mode?
  @State private var choices: [Mode: Node] = [:]
  @State private var query = ""
  @State private var cursor: Node?
  @State private var confirming = false
  @State private var affected: [String] = []
  @FocusState private var searching: Bool

  private var current: Node { mesh.routes[name] ?? mesh.direct(name) }
  private var mode: Mode { browsing ?? Mode(current) }
  private var draft: Node? {
    if mode == .direct { return mesh.direct(name) }
    return choices[mode] ?? (mode == Mode(current) ? current : nil)
  }
  private var search: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
  private var peers: [String] { mesh.exits(for: name) }

  var body: some View {
    VStack(spacing: 12) {
      HStack(spacing: 10) {
        if showsBack {
          Button("Back", systemImage: "chevron.left", action: close)
            .labelStyle(.iconOnly).buttonStyle(.glass).buttonBorderShape(.circle).controlSize(
              .large
            )
            .keyboardShortcut(.cancelAction).help("Back")
        }
        VStack(alignment: .leading, spacing: 3) {
          Text(name).font(.headline)
          Text("Current · \(current.title)").foregroundStyle(.secondary).font(.callout)
        }.lineLimit(1).truncationMode(.middle)
        Spacer(minLength: 4)
        Text("Simulated").font(.caption).foregroundStyle(.secondary)
      }
      Picker("Exit mode", selection: Binding(get: { mode }, set: { browsing = $0 })) {
        ForEach(Mode.allCases, id: \.self) { item in
          Text(item.rawValue).tag(item)
        }
      }.labelsHidden().pickerStyle(.segmented).controlSize(.large)
      Group {
        switch mode {
        case .direct:
          if case .internet(let city) = mesh.direct(name) {
            VStack(spacing: 8) {
              Image(systemName: "globe").font(.system(size: 36)).foregroundStyle(.secondary)
              Text(city.rawValue).font(.title2.weight(.medium))
              Text(city.ip).monospacedDigit().foregroundStyle(.secondary)
            }.frame(maxHeight: .infinity)
          }
        case .peer:
          if peers.isEmpty {
            ContentUnavailableView(
              "No available exit nodes", systemImage: "desktopcomputer",
              description: Text("Only machines using Direct can act as exit nodes."))
          } else {
            ScrollView {
              VStack(spacing: 0) {
                caption("Exit nodes")
                ForEach(peers, id: \.self) { peer in
                  if case .internet(let city) = mesh.direct(peer) {
                    row(.device(peer), detail: city.rawValue)
                  }
                }
              }
            }
          }
        case .vpn: locations
        }
      }.frame(maxWidth: .infinity).frame(height: 316)
      Divider()
      footer.frame(height: 36)
    }
    .padding(16).frame(width: 396)
    .onChange(of: mode) {
      query = ""
      cursor = nil
    }
    .confirmationDialog(
      "Change the exit for \(name)?", isPresented: $confirming, titleVisibility: .visible
    ) {
      if let draft { Button("Switch to \(draft.destination)") { apply(draft) } }
      Button("Cancel", role: .cancel) {}
    } message: {
      Text("This will also switch \(affected.formatted()) to Direct in the preview.")
    }
  }

  private var footer: some View {
    HStack {
      VStack(alignment: .leading, spacing: 2) {
        switch mode {
        case .direct: Text("Use this machine’s connection")
        case .peer: Text(draft == nil ? "Choose an exit node" : "Via Tailscale")
        case .vpn:
          Label(
            mesh.host == name ? "Hosted here" : "Via \(mesh.host ?? name)",
            systemImage: "server.rack")
          if search.isEmpty, let draft {
            let others = mesh.sharing(draft, excluding: name)
            if !others.isEmpty { Text("Shared with \(others.formatted())") }
          }
        }
      }.font(.callout).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
      Spacer(minLength: 4)
      if search.isEmpty, let draft, draft != current {
        Button("Switch to \(draft.destination)") {
          affected = mesh.clients(of: name)
          if affected.isEmpty { apply(draft) } else { confirming = true }
        }.buttonStyle(.glassProminent).controlSize(.large).tint(Palette.tint)
          .lineLimit(1).truncationMode(.middle).layoutPriority(1)
      }
    }
  }

  private func apply(_ node: Node) {
    select(node, affected)
    close()
  }

  private var locations: some View {
    let nodes =
      search.isEmpty
      ? mesh.suggestedLocations(current: current, draft: draft) : mesh.locations(matching: search)
    return VStack(spacing: 8) {
      HStack {
        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
        TextField("Search countries or cities", text: $query)
          .textFieldStyle(.plain).focused($searching)
          .onKeyPress(.downArrow) { move(1, in: nodes) }
          .onKeyPress(.upArrow) { move(-1, in: nodes) }
          .onSubmit {
            if let cursor, nodes.contains(cursor) { choose(cursor) }
          }
        if !query.isEmpty {
          Button("Clear", systemImage: "xmark.circle.fill") {
            query = ""
            searching = true
          }
          .labelStyle(.iconOnly).buttonStyle(.plain)
        }
      }.padding(.horizontal, 12).padding(.vertical, 9).glassEffect(.regular, in: .capsule)
      ScrollViewReader { proxy in
        ScrollView {
          VStack(spacing: 0) {
            if nodes.isEmpty { ContentUnavailableView.search(text: search) }
            ForEach(nodes, id: \.self) { node in
              if search.isEmpty {
                if node == nodes.first { caption("Recent") }
                if node == nodes.dropFirst(mesh.recent.count).first {
                  caption("Other countries").padding(.top, 8)
                }
              }
              row(node).id(node)
            }
          }
        }
        .id(search)
        .onChange(of: search) {
          cursor = search.isEmpty ? nil : nodes.first
          if search.isEmpty, let draft { proxy.scrollTo(draft) }
        }
        .onChange(of: cursor) { if let cursor { proxy.scrollTo(cursor) } }
      }
    }.task {
      await Task.yield()
      searching = true
    }
  }

  private func move(_ step: Int, in nodes: [Node]) -> KeyPress.Result {
    guard !nodes.isEmpty else { return .ignored }
    let index = cursor.flatMap { nodes.firstIndex(of: $0) } ?? (step > 0 ? -1 : nodes.count)
    cursor = nodes[min(nodes.count - 1, max(0, index + step))]
    return .handled
  }

  private func choose(_ node: Node) {
    choices[mode] = node
    cursor = nil
    query = ""
  }

  private func row(_ node: Node, detail: String = "") -> some View {
    MeshExitRow(
      node: node, current: current, selected: node == draft,
      focused: searching && cursor == node, detail: detail, choose: choose)
  }

  private func caption(_ title: String) -> some View {
    Text(title).font(.callout.weight(.medium)).foregroundStyle(.secondary)
      .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 10).frame(height: 24)
  }
}
