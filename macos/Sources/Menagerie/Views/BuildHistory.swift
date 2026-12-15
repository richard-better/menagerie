import MenagerieCore
import SwiftUI

struct BuildHistory: View {
  let model: Model
  @State private var selected: UUID?
  @State private var traces = [UUID: Trace]()
  var body: some View {
    let records = model.traceRecords.filter {
      guard $0.machine == model.selected && $0.fleet == model.fleetPath else { return false }
      if case .rollback = $0.action { return false }
      return true
    }.sorted { $0.start > $1.start }
    let generations = model.generations(model.selected)
    Group {
      if records.isEmpty {
        ContentUnavailableView(
          "No Saved Builds", systemImage: "hammer",
          description: Text("Builds run from this Mac will appear here."))
      } else if let selected, let trace = traces[selected] {
        VStack {
          Button("All Builds", systemImage: "chevron.left") { self.selected = nil }.buttonStyle(
            .glass
          ).controlSize(.large).frame(
            maxWidth: .infinity, alignment: .leading)
          TraceView(trace: trace)
        }
      } else {
        ScrollView {
          LazyVStack(spacing: 0) {
            ForEach(records) { record in
              let trace = traces[record.id]
              let builds = trace?.spans.filter { $0.kind == .build } ?? []
              let downloads = trace?.spans.filter { $0.kind == .download }.count ?? 0
              let slowest = builds.max {
                $0.duration(at: record.start) < $1.duration(at: record.start)
              }
              Button {
                selected = record.id
              } label: {
                HStack(spacing: 14) {
                  Image(
                    systemName: record.failure == nil
                      ? "hammer.fill" : "exclamationmark.triangle.fill"
                  )
                  .font(.title3).foregroundStyle(
                    record.failure == nil ? Palette.accent : Palette.amber
                  )
                  .frame(width: 38, height: 38).background(Palette.raised, in: .circle)
                  VStack(alignment: .leading, spacing: 7) {
                    HStack {
                      if record.failure != nil {
                        Text("Failed").fontWeight(.semibold).foregroundStyle(
                          Palette.amber)
                      }
                      if let gen = record.generation { Text("#\(gen)").fontWeight(.semibold) }
                      if case .build(let commit) = record.action {
                        Text(commit.prefix(8)).monospaced()
                      } else if let gen = record.generation,
                        let rev = generations.first(where: { $0.number == gen })?.rev
                      {
                        Text(rev.prefix(8)).monospaced()
                      } else {
                        Text(record.action.title).fontWeight(.medium)
                      }
                      Text(
                        record.start.formatted(date: .abbreviated, time: .shortened)
                      ).foregroundStyle(Palette.muted)
                      Spacer()
                      Text(durationText(record.duration)).monospacedDigit().fontWeight(.semibold)

                    }
                    if let failure = record.failure {
                      Text(failure).foregroundStyle(Palette.amber).lineLimit(2).help(failure)
                    }
                    if trace != nil && (record.failure == nil || !builds.isEmpty || downloads > 0) {
                      HStack {
                        Text("\(builds.count) builds · \(downloads) downloads")
                        Spacer()
                        if let slowest {
                          Text(
                            "Longest build · \(slowest.name) · \(durationText(slowest.duration(at: record.start)))"
                          ).lineLimit(1).truncationMode(.middle)
                        }
                      }.font(.callout).foregroundStyle(Palette.muted)
                    }
                  }
                  if trace != nil {
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                      .foregroundStyle(Palette.muted)
                  }
                }.padding(.vertical, 16).contentShape(.rect)
              }.buttonStyle(InspectorRowStyle()).disabled(trace == nil)
              if records.last?.id != record.id { Divider().padding(.leading, 60) }
            }
          }
        }
      }
    }.task(id: records.map(\.id)) {
      let store = model.traceStore
      let loaded = await Task.detached {
        var result = [UUID: Trace]()
        for record in records { result[record.id] = store.trace(record.id) }
        return result
      }.value
      if !Task.isCancelled { traces = loaded }
    }
  }
}
