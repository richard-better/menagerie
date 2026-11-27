import MenagerieCore
import SwiftUI

/// A machine's services as links, each with its health right beside its name.
struct ServiceList: View {
  var services: [Service]
  /// Health lines keyed by service index, such as "up · 20 ms".
  var health: (Int) -> String?
  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text("Services").font(.headline).padding(.bottom, 4)
      ForEach(services.enumerated(), id: \.offset) { index, service in
        if let url = URL(string: service.url) {
          ServiceRow(service: service, url: url, health: health(index))
        }
      }
    }
  }
}
