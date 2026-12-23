// swift-tools-version: 6.2

import Foundation
import PackageDescription

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
  .path

let mesh = Context.environment["MENAGERIE_MESH"] == "1"
let meshFiles = [
  "Model/MeshPreview.swift", "Views/MeshView.swift", "Views/MeshLink.swift",
  "Views/MeshRoutePicker.swift", "Views/MeshExitAnchor.swift", "Views/MeshExitPanel.swift",
  "Views/MeshExitRow.swift", "Views/MeshExitWindow.swift",
]

let package = Package(
  name: "Menagerie",
  platforms: [.macOS("27.0"), .iOS("27.0")],
  products: [
    .executable(name: "Menagerie", targets: ["Menagerie"]),
    // The models the iOS app shares: the fleet file and the agent protocol.
    .library(name: "FleetKit", targets: ["FleetKit"]),
    // Another machine's screen, for both apps.
    .library(name: "ScreenKit", targets: ["ScreenKit"]),
  ],
  dependencies: [
    .package(url: "https://github.com/jpsim/Yams.git", from: "6.1.0"),
    // A young library that handles passwords: read what changed before moving on.
    .package(url: "https://github.com/kitknox/rootshell-vnc.git", exact: "0.1.61"),
  ],
  targets: [
    .systemLibrary(name: "CGhostty"),
    .target(
      name: "GhosttyBridge", dependencies: ["CGhostty"],
      cSettings: [.unsafeFlags(["-I" + root + "/target/ghostty/include"])],
      linkerSettings: [.unsafeFlags(["-L" + root + "/target/ghostty/lib"])]),
    .target(name: "AdminBridge", linkerSettings: [.linkedFramework("Security")]),
    .target(
      name: "FleetKit", dependencies: ["Yams"],
      // Menagerie's own sync plugins, as plugin.json files.
      resources: [.copy("Plugins")]),
    .target(
      name: "ScreenKit",
      dependencies: ["FleetKit", .product(name: "rootshellVNC", package: "rootshell-vnc")]),
    .target(
      name: "MenagerieCore", dependencies: ["FleetKit", "Yams", "AdminBridge", "GhosttyBridge"]),
    .executableTarget(
      name: "Menagerie", dependencies: ["MenagerieCore", "ScreenKit"],
      // The vendored Xit code's license and notes ship in the app bundle, not
      // as SwiftPM resources.
      exclude: ["Vendor/Xit/LICENSE", "Vendor/Xit/README.md"] + (mesh ? [] : meshFiles),
      swiftSettings: mesh ? [.define("MENAGERIE_MESH")] : []),
    .testTarget(name: "MenagerieCoreTests", dependencies: ["MenagerieCore"]),
    .testTarget(
      name: "MenagerieModelTests", dependencies: ["Menagerie", "MenagerieCore"],
      exclude: mesh ? [] : ["MeshPreviewTests.swift", "MeshExitWindowTests.swift"]),
  ]
)
