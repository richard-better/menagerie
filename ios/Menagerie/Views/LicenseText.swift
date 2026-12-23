import SwiftUI

/// One package's license, as it wrote it.
struct LicenseText: View {
  var file: URL
  var body: some View {
    ScrollView {
      Text((try? String(contentsOf: file, encoding: .utf8)) ?? "")
        .font(.footnote.monospaced()).textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading).padding()
    }
    .navigationTitle(file.deletingPathExtension().lastPathComponent)
    .navigationBarTitleDisplayMode(.inline)
  }
}
