import SwiftUI

/// The license texts scripts/ios copies into the app from each package.
struct LicenseList: View {
  private let files: [URL] = {
    let folder = Bundle.main.url(forResource: "Licenses", withExtension: nil)
    let files = folder.flatMap {
      try? FileManager.default.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil)
    }
    return (files ?? []).sorted {
      $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending
    }
  }()
  var body: some View {
    List(files, id: \.self) { file in
      NavigationLink(file.deletingPathExtension().lastPathComponent) { LicenseText(file: file) }
    }
    .navigationTitle("Licenses")
    .navigationBarTitleDisplayMode(.inline)
  }
}
