import MenagerieCore
import SwiftUI

struct StorePanel: View {
  let store: NixStore
  @State private var selected = Set<UInt64>()
  @State private var highlight: Int?
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
      "Active profile", "Older generations", "Other live paths", "Reclaimable now",
      "Selected generations",
    ]
    GeometryReader { geo in
      HStack(spacing: 20) {
        VStack(alignment: .leading, spacing: 14) {
          VStack(alignment: .leading, spacing: 4) {
            Text("Estimated reclaimable space").font(.headline).foregroundStyle(Palette.muted)
            Text(size(store.dead + extra)).font(
              .system(size: 38, weight: .semibold, design: .rounded)
            )
            .monospacedDigit().contentTransition(.numericText(value: Double(store.dead + extra)))
            .help("Estimate based on Nix archive sizes (NAR). Shared paths count once.")
            Text("\(size(store.dead)) now + \(size(extra)) from selection").foregroundStyle(
              Palette.muted)
          }.padding(.horizontal, 10)
          ScrollView {
            LazyVStack(spacing: 0) {
              ForEach(store.generations, id: \.self) { number in
                generation(number)
                if number != store.generations.last { Divider().padding(.leading, 41) }
              }
            }.background(Palette.raised.opacity(0.65)).clipShape(.rect(cornerRadius: 14))
          }
          if store.current == nil {
            Text("No current generation found. Selection unavailable.").foregroundStyle(
              Palette.amber)
          }
          Label("Preview only. Actual disk savings may differ.", systemImage: "info.circle")
            .font(.callout).foregroundStyle(Palette.muted).padding(.horizontal, 10)
        }
        Divider()
        VStack(spacing: 14) {
          ring(parts)
          VStack(spacing: 0) {
            ForEach(parts.indices, id: \.self) { i in
              HStack {
                Circle().fill(Palette.graphLines[i]).frame(width: 9, height: 9)
                Text(labels[i])
                Spacer()
                Text(size(parts[i])).monospacedDigit().fontWeight(.medium)
              }.padding(.horizontal, 8).frame(minHeight: 31)
                .background(
                  highlight == i ? Palette.raised : Color.clear, in: .rect(cornerRadius: 7)
                )
                .contentShape(.rect).onHover { inside in
                  if inside { highlight = i } else if highlight == i { highlight = nil }
                }.accessibilityElement(children: .combine)
            }
          }
        }.frame(width: (geo.size.width - 41) * 0.42)
      }.padding(.vertical, 10)
    }
  }

  private func generation(_ number: UInt64) -> some View {
    let current = number == store.current
    let picked = selected.contains(number)
    return Toggle(
      isOn: Binding(
        get: { picked },
        set: { on in
          let animate = !reduceMotion && NSApp.currentEvent?.type != .keyDown
          withAnimation(animate ? .smooth(duration: 0.26) : nil) {
            if on { selected.insert(number) } else { selected.remove(number) }
          }
        })
    ) {
      HStack(spacing: 10) {
        Text("#\(number)").fontWeight(.semibold).frame(minWidth: 42, alignment: .leading)
        if let date = store.dates[number] {
          Text(date, format: .dateTime.year().month().day()).foregroundStyle(Palette.muted)
            .lineLimit(1)
        }
        Spacer(minLength: 0)
        if current {
          Label("Current", systemImage: "lock.fill").font(.callout)
        } else {
          let marginal =
            store.additional(removing: selected.union([number]))
            - store.additional(removing: selected.subtracting([number]))
          Text(size(marginal)).monospacedDigit().fixedSize()
            .help("Difference this generation makes with your current selection")
        }
      }.frame(minHeight: 43).contentShape(.rect)
    }.toggleStyle(.checkbox).padding(.horizontal, 12)
      .background(picked ? Palette.selection : Color.clear)
      .hoverHighlight().disabled(current || store.current == nil)
  }

  private func ring(_ parts: [Int64]) -> some View {
    GeometryReader { geo in
      let diameter = min(geo.size.width, geo.size.height, 270)
      let total = Double(max(1, store.total))
      ZStack {
        ForEach(parts.indices, id: \.self) { i in
          let start = Double(parts.prefix(i).reduce(0, +)) / total
          let fraction = Double(parts[i]) / total
          let gap = min(fraction * 0.15, 0.002)
          Circle().trim(from: start + gap, to: start + fraction - gap)
            .stroke(Palette.graphLines[i], lineWidth: diameter * 0.123)
            .rotationEffect(.degrees(-90))
            .frame(width: diameter * 0.81, height: diameter * 0.81)
            .opacity(highlight == nil || highlight == i ? 1 : 0.36)
            .scaleEffect(highlight == i && !reduceMotion ? 1.035 : 1)
            .animation(reduceMotion ? nil : .smooth(duration: 0.16), value: highlight)
        }
        VStack(spacing: 3) {
          Text(size(highlight.map { parts[$0] } ?? store.total))
            .font(.system(.title2, design: .rounded, weight: .semibold)).monospacedDigit()
          Text(
            highlight.map {
              (Double(parts[$0]) / total).formatted(.percent.precision(.fractionLength(1)))
            } ?? "Archive size"
          )
          .font(.callout).foregroundStyle(Palette.muted)
        }.frame(width: diameter * 0.63).lineLimit(1).minimumScaleFactor(0.7)
      }.frame(maxWidth: .infinity, maxHeight: .infinity)
        .onContinuousHover { phase in
          guard case .active(let point) = phase else {
            highlight = nil
            return
          }
          let x = point.x - geo.size.width / 2
          let y = point.y - geo.size.height / 2
          guard abs(hypot(x, y) - diameter * 0.405) <= diameter * 0.065 else {
            highlight = nil
            return
          }
          let angle = atan2(x, -y) / (2 * .pi)
          let offset = (angle < 0 ? angle + 1 : angle) * total
          var end: Int64 = 0
          highlight = parts.indices.first { i in
            end += parts[i]
            return Double(end) > offset
          }
        }
    }.accessibilityElement(children: .ignore).accessibilityLabel("Store archive size")
      .accessibilityValue(size(store.total))
  }
}
