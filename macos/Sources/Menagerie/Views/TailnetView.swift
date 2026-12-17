import MenagerieCore
import SwiftUI

struct TailnetView: View {
  let model: Model
  @State private var inventory: Tailnet?
  @State private var problem: String?
  @State private var search = ""

  var body: some View {
    Group {
      if let problem {
        ContentUnavailableView(
          "Tailscale Unavailable", systemImage: "network.slash",
          description: Text(problem))
      } else if let inventory {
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
    .task(id: model.discoveryRevision) {
      repeat {
        let result = await Task.detached { Result { try Tailnet.read() } }.value
        guard !Task.isCancelled else { return }
        switch result {
        case .success(let value):
          inventory = value
          problem = nil
        case .failure(let error):
          problem = (error as? FleetError)?.description ?? "Couldn’t read Tailscale status."
        }
        try? await Task.sleep(for: .seconds(15))
      } while !Task.isCancelled
    }
  }

  private func devices(_ peers: [Tailnet.Peer]) -> some View {
    let matches = peers.filter { peer in
      search.isEmpty
        || [peer.name, peer.dns, peer.address, peer.os].contains {
          $0.localizedStandardContains(search)
        }
    }
    return ScrollView {
      LazyVStack(alignment: .leading, spacing: 0) {
        ForEach([true, false], id: \.self) { online in
          let group = matches.filter { $0.online == online }
          if !group.isEmpty {
            Text(online ? "Online" : "Offline").font(Metrics.heading)
              .padding(.top, 16).padding(.bottom, 4)
            ForEach(group) { peer in
              if peer.id != group.first?.id { Divider().padding(.leading, 50) }
              TailnetRow(model: model, peer: peer)
            }
          }
        }
        if matches.isEmpty { ContentUnavailableView.search(text: search) }
      }
      .padding(.horizontal, 28).padding(.bottom, 20)
    }
    .searchable(text: $search, prompt: "Search devices")
  }
}
