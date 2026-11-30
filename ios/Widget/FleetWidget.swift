import SwiftUI
import WidgetKit

/// The fleet at a glance on the Home Screen and Lock Screen. Like the Mac
/// app's popover, it badges only what is wrong.
struct FleetWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "fleet", provider: FleetProvider()) { entry in
      FleetWidgetView(entry: entry)
        .containerBackground(Palette.panel, for: .widget)
    }
    .configurationDisplayName("Fleet")
    .description("Your machines, with anything offline or down marked.")
    .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
  }
}
