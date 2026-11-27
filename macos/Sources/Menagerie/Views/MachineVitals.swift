import MenagerieCore
import SwiftUI

/// Load and resources: side by side when there is room, so neither stretches
/// across a wide window, and stacked when there is not.
struct MachineVitals: View {
  var report: AgentStatus
  var body: some View {
    ViewThatFits(in: .horizontal) {
      HStack(alignment: .top, spacing: 40) {
        // Taller beside the meters, so the chart fills the height they take.
        LoadSection(report: report, chartHeight: 150).frame(minWidth: 420)
        ResourceGrid(report: report, columns: 1).frame(width: 300)
      }
      VStack(alignment: .leading, spacing: Metrics.sectionSpacing) {
        LoadSection(report: report)
        ResourceGrid(report: report, columns: 2)
      }
    }
  }
}
