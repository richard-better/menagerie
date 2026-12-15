import MenagerieCore
import SwiftUI

/// Load and resources: side by side on a wide window, so neither stretches across
/// it, and otherwise the load chart across the top with the meters in a row
/// under it, or two rows when four do not fit.
struct MachineVitals: View {
  var report: AgentStatus
  var showDisk: () -> Void
  var body: some View {
    ViewThatFits(in: .horizontal) {
      HStack(alignment: .top, spacing: 40) {
        // Taller beside the meters, so the chart fills the height they take.
        // Its minimum keeps the window's default size, wide enough for a
        // 120-column terminal, on the stacked layout.
        LoadSection(report: report, chartHeight: 150).frame(minWidth: 620)
        ResourceGrid(report: report, columns: 1, showDisk: showDisk).frame(width: 300)
      }
      if report.probes.battery.value == nil {
        stacked(columns: 3).frame(minWidth: 620)
      } else {
        stacked(columns: 4).frame(minWidth: 840)
      }
      stacked(columns: 2)
    }
  }
  private func stacked(columns: Int) -> some View {
    VStack(alignment: .leading, spacing: Metrics.sectionSpacing) {
      LoadSection(report: report, chartHeight: 120)
      ResourceGrid(report: report, columns: columns, showDisk: showDisk)
    }
  }
}
