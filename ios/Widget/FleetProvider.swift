import WidgetKit

/// Reads the demo fleet. With real agents this would poll them, or read what
/// the app last saw from a shared app group.
struct FleetProvider: TimelineProvider {
  func placeholder(in context: Context) -> FleetEntry {
    FleetEntry(date: .now, snapshot: DemoFleet().snapshot())
  }
  func getSnapshot(in context: Context, completion: @escaping (FleetEntry) -> Void) {
    completion(placeholder(in: context))
  }
  func getTimeline(in context: Context, completion: @escaping (Timeline<FleetEntry>) -> Void) {
    completion(Timeline(entries: [placeholder(in: context)], policy: .after(.now + 15 * 60)))
  }
}
