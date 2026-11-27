/// The panels the fleet window's inspector can show for the selected machine.
enum InspectorPanel: String, CaseIterable, Identifiable {
  case log, changes
  var id: Self { self }
  var title: String {
    switch self {
    case .log: "Log"
    case .changes: "Changes"
    }
  }
}
