import MenagerieCore
import SwiftUI

/// The selected machine's name and management on the left; on the right, its
/// drift label and the build it runs. Drift is in words only for the tooltip and
/// VoiceOver.
struct MachineHeader: View {
  var name: String
  var machine: Machine
  var status: MachineStatus
  var report: AgentStatus?
  var body: some View {
    HStack(alignment: .top) {
      VStack(alignment: .leading, spacing: 4) {
        Text(name).font(.title2).bold().textSelection(.enabled).help(machine.role ?? "")
        Text(machineSubtitle(machine, uptime: report?.probes.system.value?.uptimeS))
          .font(.callout).foregroundStyle(Palette.muted)
      }
      Spacer()
      VStack(alignment: .trailing, spacing: 4) {
        // Only drift is worth words: online shows as the badge, in sync as nothing.
        if let drift = driftDescription(status) {
          Text(status.label).font(.title2).monospacedDigit().foregroundStyle(Palette.amber)
            .help(drift).accessibilityLabel(drift)
        }
        if let report, report.probes.revision.isFresh(now: report.agent.now),
          let revision = report.probes.revision.value
        {
          Group {
            if let generation = revision.generation {
              Text("Generation \(generation) · \(revision.rev.prefix(7))")
            } else {
              Text(revision.rev.prefix(7))
            }
          }
          .font(.callout.monospaced()).foregroundStyle(Palette.muted).textSelection(.enabled)
          .help(revision.rev)
        }
      }
    }
    .fixedSize(horizontal: false, vertical: true)
  }
}
