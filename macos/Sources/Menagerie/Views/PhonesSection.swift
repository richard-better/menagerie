import MenagerieCore
import SwiftUI

/// Settings: the iPhones that follow this Mac's fleet file.
struct PhonesSection: View {
  var model: Model
  @Environment(\.openWindow) private var openWindow
  @State private var phones: [PairedPhone]
  @State private var problem: String?
  private let store = PairedPhones()
  init(model: Model) {
    self.model = model
    // Read before the window takes its size from what it shows.
    _phones = State(initialValue: (try? store.list(fleet: model.fleetPath)) ?? [])
  }
  var body: some View {
    Section {
      ForEach(phones) { phone in
        LabeledContent {
          Button("Remove") { change { try store.remove(phone.id) } }
            .accessibilityLabel("Remove \(phone.name)")
        } label: {
          Text(phone.name)
          Text("Paired \(phone.paired.formatted(date: .abbreviated, time: .shortened))")
        }
      }
      HStack {
        Spacer()
        Button("Pair iPhone…") {
          openWindow(id: FleetWindow.id)
          model.isPairing = true
        }
        .disabled(!model.canPair)
      }
    } header: {
      Text("iPhones")
    } footer: {
      if let problem {
        Text(problem).foregroundStyle(Palette.amber)
      } else if !phones.isEmpty {
        Text(
          "A removed iPhone gets no more changes to the fleet file. It keeps its copy, and Tailscale still decides which machines it can reach."
        ).foregroundStyle(.secondary)
      }
    }
    .onAppear { change {} }
    .onChange(of: model.isPairing) { change {} }
  }
  private func change(_ action: () throws -> Void) {
    do {
      try action()
      phones = try store.list(fleet: model.fleetPath)
      problem = nil
    } catch {
      problem = (error as? FleetError)?.description ?? error.localizedDescription
    }
  }
}
