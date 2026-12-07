import SwiftUI

/// The top of the machine's history on its page, fading out; tapping it opens
/// the whole graph.
struct HistoryCard: View {
  @Environment(FleetStore.self) private var store
  var name: String
  var body: some View {
    NavigationLink(value: HistoryRoute(machine: name)) {
      VStack(alignment: .leading, spacing: 4) {
        HStack {
          Text("History").font(.title3.weight(.semibold)).foregroundStyle(Palette.ink)
          Spacer()
          Image(systemName: "chevron.right").font(.footnote.weight(.semibold))
            .foregroundStyle(Palette.muted)
        }
        let items = store.history(name)
        if items.isEmpty {
          Text(store.historyProblem ?? "Reading the history from a machine…")
            .font(.footnote).foregroundStyle(Palette.muted).padding(.top, 4)
        }
        VStack(spacing: 0) {
          ForEach(items.prefix(4)) { item in
            HistoryRow(item: item, lanes: store.lanes)
          }
        }
        .mask {
          LinearGradient(
            stops: [.init(color: .black, location: 0.6), .init(color: .clear, location: 1)],
            startPoint: .top, endPoint: .bottom)
        }
        .allowsHitTesting(false)
      }
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .card()
    .accessibilityLabel("History")
    .accessibilityHint("Roll back or build a commit")
  }
}
