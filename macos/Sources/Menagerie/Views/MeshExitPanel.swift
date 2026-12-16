import SwiftUI

struct MeshExitPanel: View {
  typealias Node = MeshPreview.Node
  typealias Country = MeshPreview.Country
  private enum Style: String, CaseIterable {
    case drill = "A · Drill down"
    case segments = "B · Segments"
    case quick = "C · Quick switch"
  }
  private enum Page: Hashable {
    case root, peers, countries
    case cities(Country)
  }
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
  @AppStorage("meshExitPickerStyle") private var style = Style.drill
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var page = Page.root
  @State private var returning = false
  @State private var query = ""
  @State private var choice: Node?
  @State private var confirming = false
  @State private var affected: [String] = []
  @FocusState private var searching: Bool

  private var current: Node { mesh.routes[name] ?? mesh.direct(name) }
  private var draft: Node { choice ?? current }
  private var peers: [String] { mesh.exits(for: name) }
  private var host: String { mesh.host == name ? "On this machine" : "via \(mesh.host ?? name)" }
  private var search: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
  private var heading: String {
    switch page {
    case .root: name
    case .peers: "Tailscale"
    case .countries: "NordVPN"
    case .cities(let country): country.rawValue
    }
  }

  var body: some View {
    VStack(spacing: 14) {
      HStack(spacing: 10) {
        if showsBack || page != .root {
          Button("Back", systemImage: "chevron.left", action: back)
            .labelStyle(.iconOnly).buttonStyle(.glass).buttonBorderShape(.circle).controlSize(
              .large
            )
            .keyboardShortcut(.cancelAction).help("Back")
        }
        VStack(alignment: .leading, spacing: 2) {
          Text(heading).font(.headline)
          Text(page == .root ? current.title : name).foregroundStyle(.secondary)
        }.lineLimit(1).truncationMode(.middle)
        Spacer(minLength: 0)
        VStack(alignment: .trailing, spacing: 3) {
          Menu(style.rawValue) {
            Picker("Picker design", selection: $style) {
              ForEach(Style.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.inline)
          }.menuStyle(.button).buttonStyle(.glass).fixedSize()
          Text("Simulated").font(.caption).foregroundStyle(.secondary)
        }
      }
      ZStack(alignment: .top) {
        content.id(page)
          .transition(reduceMotion ? .identity : .push(from: returning ? .leading : .trailing))
      }.padding(6).clipped().padding(-6)
    }
    .padding(16).frame(width: 396)
    .onChange(of: style) {
      choice = nil
      query = ""
      page = .root
    }
    .confirmationDialog(
      "Change the exit for \(name)?", isPresented: $confirming, titleVisibility: .visible
    ) {
      Button("Switch to \(draft.title)", action: apply)
      Button("Cancel", role: .cancel) { if style != .segments { choice = nil } }
    } message: {
      Text("This will also switch \(affected.formatted()) to Direct in the preview.")
    }
  }

  @ViewBuilder private var content: some View {
    switch page {
    case .root:
      switch style {
      case .drill: drill
      case .segments: segments
      case .quick: searchList(quick: true)
      }
    case .peers: peerList
    case .countries: searchList(quick: false)
    case .cities(let country):
      VStack(spacing: 10) {
        group {
          MeshExitRow(
            title: "Automatic", flag: country.locations.flag, checked: draft == .vpn(country)
          ) {
            choose(.vpn(country))
          }
          ForEach(country.locations.cities, id: \.self) { city in
            let node = Node.vpn(country, city: city)
            MeshExitRow(title: city, symbol: "mappin", checked: draft == node) { choose(node) }
          }
        }
        caption("NordVPN \(host)")
      }
    }
  }

  private func navigate(_ destination: Page, backwards: Bool = false) {
    returning = backwards
    searching = false
    if destination == .root && style != .segments { query = "" }
    withAnimation(reduceMotion ? nil : .snappy(duration: 0.28)) { page = destination }
  }

  private func back() {
    if page == .root {
      close()
    } else if case .cities = page, style != .segments {
      navigate(.countries, backwards: true)
    } else {
      navigate(.root, backwards: true)
    }
  }

  private func choose(_ node: Node) {
    choice = node
    if style == .segments {
      query = ""
      if page != .root { back() }
    } else {
      commit(node)
    }
  }

  private func commit(_ node: Node) {
    guard node != current else {
      close()
      return
    }
    affected = mesh.clients(of: name)
    if affected.isEmpty {
      select(node, [])
      close()
    } else {
      confirming = true
    }
  }

  private func apply() {
    select(draft, affected)
    close()
  }

  private var drill: some View {
    VStack(spacing: 10) {
      group {
        if case .internet(let city) = mesh.direct(name) {
          MeshExitRow(
            title: "Direct", symbol: "globe", subtitle: "Use this machine’s connection",
            detail: city.rawValue, checked: Mode(current) == .direct
          ) { choose(mesh.direct(name)) }
        }
        Divider().padding(.leading, 40)
        MeshExitRow(
          title: "Tailscale", symbol: "point.3.connected.trianglepath.dotted",
          subtitle: "Use another machine", detail: Mode(current) == .peer ? current.title : "",
          pushes: true
        ) { navigate(.peers) }
        Divider().padding(.leading, 40)
        MeshExitRow(
          title: "NordVPN", symbol: "shield", subtitle: host,
          detail: vpnLocation, pushes: true
        ) { navigate(.countries) }
      }
      caption("Recent VPN locations")
      group { recents }
    }
  }

  private var vpnLocation: String {
    if case .vpn(let country, let city) = current { return city ?? country.rawValue }
    return ""
  }

  private var recents: some View {
    ForEach(mesh.recent, id: \.self) { node in
      if case .vpn(let country, let city) = node {
        MeshExitRow(
          title: city ?? country.rawValue, flag: country.locations.flag,
          detail: city == nil ? "Automatic" : country.rawValue, checked: current == node
        ) {
          choose(node)
        }
      }
    }
  }

  private var peerList: some View {
    ScrollView {
      group {
        ForEach(peers, id: \.self) { peer in result(.device(peer)) }
        if peers.isEmpty { Text("No available exit nodes").foregroundStyle(.secondary).padding() }
      }
    }.frame(height: min(300, CGFloat(max(2, peers.count)) * 38))
  }

  private var segments: some View {
    VStack(spacing: 12) {
      Picker("Exit mode", selection: Binding(get: { Mode(draft) }, set: changeMode)) {
        ForEach(Mode.allCases, id: \.self) { mode in
          Text(mode.rawValue).tag(mode).disabled(mode == .peer && peers.isEmpty)
        }
      }.labelsHidden().pickerStyle(.segmented).controlSize(.large)
      switch draft {
      case .internet(let city):
        group {
          MeshExitRow(
            title: "Direct", symbol: "globe", subtitle: "Use this machine’s connection",
            detail: city.rawValue, checked: true
          ) { choose(mesh.direct(name)) }
        }
      case .device: peerList
      case .vpn(let country, let city):
        searchList(quick: false)
        MeshExitRow(title: "City", symbol: "mappin", detail: city ?? "Automatic", pushes: true) {
          navigate(.cities(country))
        }
      }
      if draft != current {
        Divider()
        HStack {
          VStack(alignment: .leading, spacing: 2) {
            Text(draft.title).fontWeight(.semibold)
            let others = mesh.sharing(draft, excluding: name)
            if !others.isEmpty {
              Text("Shared with \(others.formatted())").font(.callout).foregroundStyle(.secondary)
            }
          }
          Spacer()
          Button("Apply Exit") { commit(draft) }.buttonStyle(.glassProminent).controlSize(.large)
            .tint(Palette.tint)
        }
      }
    }
  }

  private func changeMode(_ mode: Mode) {
    query = ""
    if Mode(current) == mode {
      choice = nil
      return
    }
    switch mode {
    case .direct: choice = mesh.direct(name)
    case .peer: choice = peers.first.map(Node.device)
    case .vpn: choice = mesh.recent.first
    }
  }

  private func searchList(quick: Bool) -> some View {
    let matches = mesh.search(search, includingExitsFor: quick ? name : nil)
    return VStack(spacing: 8) {
      HStack {
        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
        TextField(
          quick ? "Search exits, countries or cities" : "Find a country or city", text: $query
        )
        .textFieldStyle(.plain).focused($searching)
        .onSubmit {
          if !search.isEmpty, let first = matches.first { activate(first) }
        }
        if !query.isEmpty {
          Button("Clear", systemImage: "xmark.circle.fill") {
            query = ""
            searching = true
          }
          .labelStyle(.iconOnly).buttonStyle(.plain)
        }
      }
      .padding(.horizontal, 12).padding(.vertical, 9)
      .glassEffect(.regular, in: .capsule)
      ScrollViewReader { proxy in
        ScrollView {
          VStack(spacing: 0) {
            if quick && search.isEmpty {
              result(mesh.direct(name))
              ForEach(peers, id: \.self) { result(.device($0)) }
              caption("Recent VPN locations").padding(.vertical, 6)
              recents
              MeshExitRow(title: "All countries", symbol: "globe", pushes: true) {
                navigate(.countries)
              }
            } else {
              ForEach(matches, id: \.self) { result($0) }
              if matches.isEmpty { ContentUnavailableView.search(text: search) }
            }
          }
        }
        .onAppear {
          if !quick && search.isEmpty, case .vpn(let country, _) = draft {
            proxy.scrollTo(Node.vpn(country), anchor: .top)
          }
        }
      }.frame(height: style == .segments ? 228 : 318).id(search)
      caption("NordVPN \(host)")
    }.onAppear { searching = true }
  }

  private func activate(_ node: Node) {
    if case .vpn(let country, nil) = node, style != .segments {
      navigate(.cities(country))
    } else {
      choose(node)
    }
  }

  @ViewBuilder private func result(_ node: Node) -> some View {
    switch node {
    case .internet(let city):
      MeshExitRow(
        title: "Direct", symbol: "globe", detail: city.rawValue,
        checked: draft == node
      ) { choose(node) }
    case .device(let peer):
      MeshExitRow(
        title: peer, symbol: "desktopcomputer", detail: "Tailscale",
        checked: draft == node
      ) { choose(node) }
    case .vpn(let country, let city):
      if let city {
        MeshExitRow(title: city, symbol: "mappin", detail: country.rawValue, checked: draft == node)
        {
          choose(node)
        }
      } else {
        let pinned = country.locations.cities.first { draft == .vpn(country, city: $0) }
        MeshExitRow(
          title: country.rawValue, flag: country.locations.flag,
          detail: style == .segments ? pinned ?? "Automatic" : pinned ?? "",
          checked: draft == node || pinned != nil, pushes: style != .segments
        ) { activate(node) }
      }
    }
  }

  private func caption(_ title: String) -> some View {
    Text(title).font(.callout.weight(.medium)).foregroundStyle(.secondary)
      .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 10)
  }

  private func group<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
    VStack(spacing: 0, content: content).frame(maxWidth: .infinity)
      .background(.primary.opacity(0.05), in: .rect(cornerRadius: 12))
  }
}
