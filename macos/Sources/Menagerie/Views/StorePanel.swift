import MenagerieCore
import SwiftUI

struct StorePanel: View {
  let store: NixStore
  @State private var selected = Set<UInt64>()
  private func size(_ n: Int64) -> String {
    n == 0 ? "0 B" : n.formatted(.byteCount(style: .binary))
  }

  var body: some View {
    let extra = store.additional(removing: selected)
    let parts = [
      store.active, store.older - extra, store.total - store.active - store.older - store.dead,
      store.dead, extra,
    ]
    let labels = [
      "Active profile", "Older generations", "Other live paths", "Already collectible",
      "Selected only",
    ]
    GeometryReader { geo in
      HStack(spacing: 24) {
        ScrollView {
          VStack(alignment: .leading, spacing: 10) {
            Text("Cleanup Preview").font(Metrics.heading)
            Text(size(store.dead + extra)).font(.largeTitle.bold()).monospacedDigit()
            Text("\(size(store.dead)) already collectible + \(size(extra)) from selection")
              .foregroundStyle(
                Palette.muted)
            Divider()
            LazyVStack(alignment: .leading, spacing: 12) {
              ForEach(store.generations, id: \.self) { number in
                let current = number == store.current
                Toggle(
                  isOn: Binding(
                    get: { selected.contains(number) },
                    set: { on in
                      if on { selected.insert(number) } else { selected.remove(number) }
                    })
                ) {
                  HStack {
                    Text("#\(number)").frame(minWidth: 48, alignment: .leading)
                    if let date = store.dates[number] {
                      Text(date, format: .dateTime.year().month().day()).foregroundStyle(
                        Palette.muted)
                    }
                    Spacer()
                    if current {
                      Label("Current", systemImage: "lock")
                    } else {
                      let marginal =
                        store.additional(removing: selected.union([number]))
                        - store.additional(removing: selected.subtracting([number]))
                      Text(size(marginal)).help(
                        "Difference this generation makes with your current selection")
                    }
                  }
                }.toggleStyle(.checkbox).disabled(current || store.current == nil)
              }
            }
            if store.current == nil {
              Text("No current generation found. Selection unavailable.").foregroundStyle(
                Palette.amber)
            }
            Text(
              "Nothing will be deleted. Estimates use Nix archive sizes and count shared paths once. Disk savings may differ."
            )
            .font(.callout).foregroundStyle(Palette.muted).fixedSize(
              horizontal: false, vertical: true)
          }.frame(maxWidth: .infinity, alignment: .leading)
        }.frame(width: (geo.size.width - 49) * 0.61)
        Divider()
        VStack(spacing: 12) {
          Canvas { context, canvas in
            let radius = min(canvas.width, canvas.height) * 0.41
            let center = CGPoint(x: canvas.width / 2, y: canvas.height / 2)
            var start = -Double.pi / 2
            for i in parts.indices where parts[i] > 0 {
              let angle = Double(parts[i]) / Double(store.total) * 2 * Double.pi
              let gap = min(angle / 4, 0.009)
              var arc = Path()
              arc.addArc(
                center: center, radius: radius, startAngle: .radians(start + gap),
                endAngle: .radians(start + angle - gap), clockwise: false)
              context.stroke(arc, with: .color(Palette.graphLines[i]), lineWidth: radius * 0.4)
              start += angle
            }
          }.overlay {
            VStack {
              Text(size(store.total)).font(.title2.bold())
              Text("NAR size").foregroundStyle(Palette.muted)
            }
          }.frame(minHeight: 95, maxHeight: 178)
          ForEach(parts.indices, id: \.self) { i in
            HStack {
              Circle().fill(Palette.graphLines[i]).frame(width: 9, height: 9)
              Text(labels[i])
              Spacer()
              Text(size(parts[i])).monospacedDigit()
            }
          }
        }.frame(width: (geo.size.width - 49) * 0.39)
      }.frame(width: geo.size.width, height: geo.size.height)
    }.padding(.vertical, 8)
  }
}
