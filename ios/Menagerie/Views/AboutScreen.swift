import SwiftUI

/// The version, the privacy policy, where to get help, and the licenses of what
/// the app is built on.
struct AboutScreen: View {
  @Environment(\.dismiss) private var dismiss
  private static let site = URL(string: "https://menagerie.richardb.me")!
  private static let source = URL(string: "https://github.com/richard-better/menagerie")!
  private var version: String {
    let info = Bundle.main.infoDictionary ?? [:]
    let version = info["CFBundleShortVersionString"] as? String ?? ""
    let build = info["CFBundleVersion"] as? String ?? ""
    return "\(version) (\(build))"
  }
  var body: some View {
    NavigationStack {
      List {
        Section {
          LabeledContent("Version", value: version)
        }
        Section {
          Link("Privacy Policy", destination: Self.site.appending(path: "privacy"))
          Link("Support", destination: Self.site.appending(path: "support"))
          Link("Source Code", destination: Self.source)
        }
        Section {
          NavigationLink("Licenses") { LicenseList() }
        }
      }
      .navigationTitle("About")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("Done", systemImage: "checkmark") { dismiss() }
        }
      }
    }
  }
}
