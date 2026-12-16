import SwiftUI

struct MeshExitPanel: View {
  typealias Node = MeshPreview.Node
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
  @Namespace private var modeSelection
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var browsing: Mode?
  @State private var choices: [Mode: Node] = [:]
  @State private var query = ""
  @State private var cursor: Node?
  @State private var confirming = false
  @State private var affected: [String] = []
  @FocusState private var searching: Bool
  @FocusState private var focusedMode: Mode?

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
      modePicker
      switch mode {
      case .direct:
        if case .internet(let city) = mesh.direct(name) {
          HStack(spacing: 10) {
            Image(systemName: "globe").font(.system(size: 16)).frame(width: 19)
            Text(city.rawValue)
            Spacer()
            Text(city.ip).monospacedDigit().foregroundStyle(.secondary)
          }.padding(.horizontal, 10).frame(height: MeshExitRow.height)
        }
      case .peer:
        if peers.isEmpty {
          Text("No exit nodes available. Set another machine to Direct to use it here.")
            .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        } else {
          ScrollView {
            VStack(spacing: 0) {
              ForEach(peers, id: \.self) { peer in
                if case .internet(let city) = mesh.direct(peer) {
                  row(.device(peer), detail: city.rawValue)
                }
              }
            }
          }.frame(height: listHeight(peers.count)).scrollBounceBehavior(.basedOnSize)
        }
      case .vpn: locations
      }
      if mode == .vpn || (draft != nil && draft != current) {
        Divider()
        footer
      }
    }
    .padding(16).frame(width: 396).fixedSize(horizontal: false, vertical: true)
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
      Text("This will also switch \(affected.formatted()) to Direct.")
    }
  }

  // Inline segmented pickers draw their own track. Match the toolbar’s single glass surface.
  private var modePicker: some View {
    HStack(spacing: 0) {
      ForEach(Mode.allCases, id: \.self) { item in
        Button {
          browsing = item
        } label: {
          Text(item.rawValue)
            .fontWeight(.medium)
            .frame(width: 94, height: 28)
            .contentShape(.capsule)
            .background {
              if item == mode {
                Capsule().fill(Palette.ink.opacity(0.16))
                  .matchedGeometryEffect(id: "selection", in: modeSelection)
              }
            }
        }
        .focused($focusedMode, equals: item)
        .onKeyPress(.leftArrow) { step(from: item, by: -1) }
        .onKeyPress(.rightArrow) { step(from: item, by: 1) }
      }
    }
    .buttonStyle(.plain)
    .padding(4)
    .glassEffect(.regular.interactive(), in: .capsule)
    .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: mode)
    .accessibilityRepresentation {
      Picker("Exit mode", selection: Binding(get: { mode }, set: { browsing = $0 })) {
        ForEach(Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
      }.pickerStyle(.segmented)
    }
  }

  private func step(from item: Mode, by offset: Int) -> KeyPress.Result {
    let modes = Mode.allCases
    guard let index = modes.firstIndex(of: item), modes.indices.contains(index + offset)
    else { return .ignored }
    focusedMode = modes[index + offset]
    browsing = modes[index + offset]
    return .handled
  }

  private var footer: some View {
    HStack {
      if mode == .vpn {
        VStack(alignment: .leading, spacing: 2) {
          Label(
            mesh.host == name ? "Hosted here" : "Via \(mesh.host ?? name)",
            systemImage: "server.rack")
          if search.isEmpty, let draft {
            let others = mesh.sharing(draft, excluding: name)
            if !others.isEmpty { Text("Shared with \(others.formatted())") }
          }
        }.font(.callout).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
      }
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

  private func listHeight(_ count: Int) -> CGFloat {
    CGFloat(min(count, 7)) * MeshExitRow.height
  }

  private var locations: some View {
    let nodes = mesh.locations(matching: search).map { node in
      if search.isEmpty, let draft, draft.country == node.country { return draft }
      return node
    }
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
      if nodes.isEmpty {
        Text("No matching countries or cities").foregroundStyle(.secondary).padding(.vertical, 10)
      } else {
        ScrollViewReader { proxy in
          ScrollView {
            VStack(spacing: 0) {
              ForEach(nodes, id: \.self) { node in
                row(node).id(node)
              }
            }
          }
          .frame(height: listHeight(nodes.count)).scrollBounceBehavior(.basedOnSize)
          .id(search)
          .onAppear {
            if search.isEmpty, let draft {
              proxy.scrollTo(draft, anchor: .center)
            }
          }
          .onChange(of: cursor) { if let cursor { proxy.scrollTo(cursor) } }
        }
      }
    }.onChange(of: search) {
      cursor = search.isEmpty ? nil : nodes.first
    }.task {
      await Task.yield()
      if focusedMode == nil { searching = true }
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
      node: node, selected: node == draft,
      showsCityMenu: search.isEmpty && node == draft,
      focused: searching && cursor == node, detail: detail,
      choose: choose)
  }
}
