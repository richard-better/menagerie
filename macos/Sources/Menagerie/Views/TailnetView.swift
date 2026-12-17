import MenagerieCore
import SwiftUI

struct TailnetView: View {
  let model: Model
  @State private var search = ""
  @State private var expanded = Set<Int64>()
  @State private var overrides =
    UserDefaults.standard.dictionary(forKey: "tailnetOwnership") as? [String: Bool] ?? [:]

  var body: some View {
    VStack(spacing: 0) {
      FleetNotes(model: model).padding(.horizontal, 28)
      if let problem = model.discoveryProblem {
        ContentUnavailableView(
          "Tailscale Unavailable", systemImage: "network.slash", description: Text(problem))
      } else if let inventory = model.inventory {
        if inventory.peers.isEmpty {
          ContentUnavailableView(
            "No Other Devices", systemImage: "network",
            description: Text("Only this Mac is visible on your tailnet."))
        } else {
          devices(inventory.peers)
        }
      } else {
        ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
      }
    }
    .onChange(of: overrides) { UserDefaults.standard.set(overrides, forKey: "tailnetOwnership") }
  }

  private func group(_ peer: Tailnet.Peer) -> Tailnet.Ownership {
    guard let mine = overrides[peer.id] else { return peer.ownership }
    return mine ? .mine : .unknown
  }

  private func devices(_ peers: [Tailnet.Peer]) -> some View {
    let matches = peers.filter { peer in
      if search.isEmpty { return true }
      if case .person(let owner) = group(peer), owner.name.localizedStandardContains(search) {
        return true
      }
      return ([peer.name, peer.dns, peer.address, peer.os] + peer.tags).contains {
        $0.localizedStandardContains(search)
      }
    }
    let groups = Dictionary(grouping: matches, by: group)
    let owners = groups.keys.compactMap { key -> Tailnet.Owner? in
      if case .person(let owner) = key { return owner }
      return nil
    }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    return ScrollView {
      LazyVStack(alignment: .leading, spacing: 8) {
        if let mine = groups[.mine] {
          heading("My Devices")
          cards(mine)
        }
        if let tagged = groups[.tagged] {
          heading("Tagged Devices")
          cards(tagged)
        }
        if !owners.isEmpty {
          heading("Other People")
          ForEach(owners, id: \.id) { owner in
            let devices = groups[.person(owner)] ?? []
            ownerRow(owner, count: devices.count)
            if expanded.contains(owner.id) || !search.isEmpty {
              cards(devices)
            }
          }
        }
        if let unknown = groups[.unknown] {
          heading("Other Devices")
          cards(unknown)
        }
        if matches.isEmpty { ContentUnavailableView.search(text: search) }
      }
      .padding(.horizontal, 28).padding(.bottom, 20)
    }
    .searchable(text: $search, prompt: "Search Tailscale")
  }

  private func heading(_ title: String) -> some View {
    Text(title).font(Metrics.heading).padding(.top, 14).padding(.bottom, 2)
  }

  private func cards(_ peers: [Tailnet.Peer]) -> some View {
    ForEach(peers) { peer in
      TailnetRow(model: model, peer: peer, override: $overrides[peer.id])
    }
  }

  private func ownerRow(_ owner: Tailnet.Owner, count: Int) -> some View {
    let open = expanded.contains(owner.id) || !search.isEmpty
    return Button {
      if open { expanded.remove(owner.id) } else { expanded.insert(owner.id) }
    } label: {
      HStack(spacing: 12) {
        AsyncImage(url: owner.photo) { phase in
          if let image = phase.image {
            image.resizable().scaledToFill()
          } else {
            Circle().fill(Palette.selection).overlay {
              Text(
                owner.name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init)
                  .joined()
              )
              .font(.caption.bold()).foregroundStyle(Palette.accent)
            }
          }
        }.frame(width: 30, height: 30).clipShape(.circle)
        Text(owner.name).fontWeight(.medium)
        Spacer()
        Text(count == 1 ? "1 device" : "\(count) devices").foregroundStyle(Palette.muted)
        if search.isEmpty {
          Image(systemName: open ? "chevron.down" : "chevron.right").font(.caption.bold()).frame(
            width: 12)
        }
      }.padding(.horizontal, 16).padding(.vertical, 7).contentShape(.rect)
        .background(Palette.raised.opacity(0.55), in: .rect(cornerRadius: 12))
    }.buttonStyle(.plain).disabled(!search.isEmpty)
  }
}
