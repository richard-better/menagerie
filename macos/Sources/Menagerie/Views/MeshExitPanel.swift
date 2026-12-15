import SwiftUI

struct MeshExitPanel: View {
  typealias Node = MeshPreview.Node
  typealias Country = MeshPreview.Country
  let mesh: MeshPreview
  let name: String
  var showsBack = false
  let close: () -> Void
  let select: @MainActor (Node, [String]) -> Void
  @State private var query = ""
  @State private var choice: Node?
  @State private var expanded: Country?
  @State private var confirming = false
  @State private var affected: [String] = []
  @State private var hovered: Node?
  @FocusState private var searching: Bool

  private var current: Node { mesh.routes[name] ?? mesh.direct(name) }
  private var draft: Node { choice ?? current }
  private var search: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

  var body: some View {
    VStack(spacing: 12) {
      HStack(spacing: 10) {
        if showsBack {
          Button("Back", systemImage: "chevron.left", action: close)
            .labelStyle(.iconOnly).buttonStyle(.glass).controlSize(.large)
            .keyboardShortcut(.cancelAction).help("Back to fleet")
        }
        VStack(alignment: .leading, spacing: 2) {
          Text(name).font(.headline)
          Text(current.title).foregroundStyle(.secondary)
        }
        Spacer()
        Text("Simulated").font(.callout).foregroundStyle(.secondary)
      }
      HStack {
        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
        TextField("Search countries, cities or exit nodes", text: $query)
          .textFieldStyle(.plain).focused($searching)
        if !query.isEmpty {
          Button("Clear", systemImage: "xmark.circle.fill") {
            query = ""
            searching = true
          }
          .labelStyle(.iconOnly).buttonStyle(.plain)
        }
      }
      .padding(9).background(.primary.opacity(0.07), in: .rect(cornerRadius: 9))
      results
      if current != draft {
        Divider()
        HStack {
          VStack(alignment: .leading, spacing: 2) {
            Text(draft.title).fontWeight(.semibold)
            Text(detail).font(.callout).foregroundStyle(.secondary).lineLimit(2).help(detail)
          }
          Spacer()

          Button("Apply Exit") {
            affected = mesh.clients(of: name)
            if affected.isEmpty { apply() } else { confirming = true }
          }.buttonStyle(.borderedProminent).tint(Palette.tint).keyboardShortcut(.defaultAction)
        }.frame(minHeight: 38)
      }
    }
    .padding(16).frame(width: 396)
    .onAppear { searching = true }
    .confirmationDialog(
      "Change the exit for \(name)?", isPresented: $confirming, titleVisibility: .visible
    ) {
      Button("Switch to \(draft.title)", action: apply)
      Button("Cancel", role: .cancel) {}
    } message: {
      Text("This will also switch \(affected.formatted()) to Direct in the preview.")
    }
  }

  private func apply() {
    select(draft, affected)
    close()
  }

  private var detail: String {
    let others = mesh.sharing(draft, excluding: name)
    if !others.isEmpty { return "Shared with \(others.formatted())" }
    switch draft {
    case .internet(let city): return city.rawValue
    case .device: return "Tailscale exit node"
    case .vpn(let country, let city):
      let location = city == nil ? "Automatic city" : country.rawValue
      return "\(location) via \(mesh.host ?? name)"
    }
  }

  private var results: some View {
    let direct = search.isEmpty || "Direct".localizedStandardContains(search)
    let peers = mesh.exits(for: name).filter {
      search.isEmpty || $0.localizedStandardContains(search)
    }
    let countries = Country.allCases.filter { $0.matches(search) }
    return ScrollView {
      VStack(spacing: 2) {
        if direct {
          if case .internet(let city) = mesh.direct(name) {
            row(mesh.direct(name), "Direct", city.rawValue, symbol: "globe")
          }
        }
        ForEach(peers, id: \.self) { peer in
          row(.device(peer), peer, "Tailscale", symbol: "desktopcomputer")
        }
        if let host = mesh.host, !countries.isEmpty {
          HStack {
            Label("NordVPN", systemImage: "shield.lefthalf.filled").fontWeight(.semibold)
            Spacer()
            Text("via \(host)").foregroundStyle(.secondary)
          }.padding(.horizontal, 8).padding(.vertical, 9)
          if search.isEmpty {
            heading("Recent")
            ForEach(mesh.recent, id: \.self) { country($0) }
            heading("Other countries")
            ForEach(countries.filter { !mesh.recent.contains($0) }, id: \.self) { country($0) }
          } else {
            ForEach(countries, id: \.self) { country($0) }
          }
        } else if peers.isEmpty && !direct {
          ContentUnavailableView.search(text: search)
        }
      }
    }.frame(height: current == draft ? 403 : 340).id(search)
  }

  private func heading(_ title: String) -> some View {
    Text(title).font(.callout.weight(.medium)).foregroundStyle(.secondary)
      .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 9).padding(.top, 6)
  }

  @ViewBuilder private func country(_ country: Country) -> some View {
    let cities = country.locations.cities
    let matchesCity = !search.isEmpty && !country.rawValue.localizedStandardContains(search)
    let open = expanded == country || matchesCity
    let selectedCity = cities.first { draft == .vpn(country, city: $0) }
    HStack(spacing: 2) {
      row(
        .vpn(country), country.rawValue, open ? "Automatic" : selectedCity ?? "Automatic",
        flag: country.locations.flag, checked: !open && selectedCity != nil)
      if !matchesCity {
        Button {
          expanded = open ? nil : country
        } label: {
          Image(systemName: open ? "chevron.down" : "chevron.right")
            .font(.callout.weight(.medium)).frame(width: 28, height: 30).contentShape(.rect)
        }.buttonStyle(.plain).accessibilityLabel(
          "\(open ? "Hide" : "Show") cities in \(country.rawValue)")
      }
    }
    if open {
      ForEach(cities.filter { !matchesCity || $0.localizedStandardContains(search) }, id: \.self) {
        city in
        row(.vpn(country, city: city), city, "")
      }
    }
  }

  private func row(
    _ node: Node, _ title: String, _ subtitle: String, symbol: String? = nil,
    flag: String? = nil, checked: Bool = false
  ) -> some View {
    let selected = draft == node || checked
    return Button {
      choice = node
    } label: {
      HStack(spacing: 9) {
        ZStack {
          if let flag { Text(flag).font(.title3) }
          if let symbol { Image(systemName: symbol) }
        }.frame(width: 21)
        Text(title)
        Spacer()
        Text(subtitle).foregroundStyle(.secondary).font(.callout)
        if selected {
          Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(Palette.accent)
        }
      }
      .padding(.horizontal, 9).frame(height: 34)
      .background(
        selected ? Palette.selection : hovered == node ? Color.primary.opacity(0.06) : .clear,
        in: .rect(cornerRadius: 8)
      ).contentShape(.rect)
    }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
      .onHover { inside in if inside { hovered = node } else if hovered == node { hovered = nil } }
  }
}
