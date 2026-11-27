import MenagerieCore
import SwiftUI

/// The selected machine's name, role and management on the left; on the right,
/// how far it has drifted from your checkout and the build it runs.
struct MachineHeader: View {
  var name: String
  var machine: Machine
  var status: MachineStatus
  var report: AgentStatus?
  var body: some View {
    HStack(alignment: .top) {
      VStack(alignment: .leading, spacing: 4) {
        Text(name).font(.title2).bold().textSelection(.enabled)
        if let role = machine.role { Text(role).font(.title3).foregroundStyle(Palette.muted) }
        Text(machineSubtitle(machine, uptime: report?.probes.system.value?.uptimeS))
          .font(.callout).foregroundStyle(Palette.muted)
      }
      Spacer()
      VStack(alignment: .trailing, spacing: 4) {
        // Only drift is worth words: online shows as the badge, in sync as nothing.
        if let drift = driftDescription(status) {
          Text(status.label).font(.title2).monospacedDigit().foregroundStyle(Palette.amber)
            .accessibilityLabel(drift)
          Text(drift).font(.callout).foregroundStyle(Palette.amber).accessibilityHidden(true)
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
