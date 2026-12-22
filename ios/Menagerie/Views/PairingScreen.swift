import AVFoundation
import FleetKit
import SwiftUI
import VisionKit

/// Pairs this iPhone with a Mac: scans the Mac's code, or takes one the Camera
/// app opened Menagerie with. It asks before it calls the Mac, since a code can
/// come from anywhere and names its Mac as it likes: the address is what counts.
struct PairingScreen: View {
  enum Step: Hashable, Identifiable {
    case scan
    case confirm(PairingInvitation)
    case pairing(PairingInvitation)
    case failed(String)
    var id: Self { self }
  }
  @Environment(FleetStore.self) private var store
  @Environment(\.dismiss) private var dismiss
  @State var step: Step
  @State private var canScan: Bool?
  var body: some View {
    NavigationStack {
      content
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.background)
        .navigationTitle("Pair with Mac").navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button(role: .close) { dismiss() }
          }
        }
    }
    .task(id: step) {
      switch step {
      case .scan:
        guard DataScannerViewController.isSupported else {
          canScan = false
          return
        }
        canScan = await AVCaptureDevice.requestAccess(for: .video)
      case .pairing(let invitation): await pair(invitation)
      default: break
      }
    }
  }
  @ViewBuilder private var content: some View {
    switch step {
    case .scan:
      if canScan == true {
        CodeScanner { step = .confirm($0) }
          .ignoresSafeArea(edges: .bottom)
          .overlay(alignment: .bottom) {
            Text("On the Mac, choose Pair iPhone… from the Menagerie menu.")
              .font(.callout).multilineTextAlignment(.center)
              .padding(.horizontal, 20).padding(.vertical, 12)
              .glassEffect().padding(24)
          }
      } else if canScan == false {
        ContentUnavailableView {
          Label("No Camera", systemImage: "camera")
        } description: {
          Text(
            "Allow Menagerie to use the camera in Settings, or scan the Mac’s code with the Camera app."
          )
        } actions: {
          Button("Open Settings") {
            if let url = URL(string: UIApplication.openSettingsURLString) {
              UIApplication.shared.open(url)
            }
          }
        }
      }
    case .confirm(let invitation):
      ContentUnavailableView {
        Label("Pair with \(invitation.mac)?", systemImage: "laptopcomputer.and.iphone")
      } description: {
        Text(
          "This iPhone will show and control the fleet of the Mac at \(invitation.address), in place of any fleet it has now."
        )
      } actions: {
        Button("Pair") { step = .pairing(invitation) }
          .buttonStyle(.glassProminent).tint(Palette.tint)
      }
    case .pairing(let invitation):
      ProgressView("Pairing with \(invitation.mac)…")
    case .failed(let reason):
      ContentUnavailableView {
        Label("Not Paired", systemImage: "exclamationmark.triangle")
      } description: {
        Text(reason)
      } actions: {
        Button("Scan Again") { step = .scan }
          .buttonStyle(.glassProminent).tint(Palette.tint)
      }
    }
  }
  private func pair(_ invitation: PairingInvitation) async {
    do {
      try await store.pair(invitation)
      dismiss()
    } catch {
      guard !Task.isCancelled else { return }
      step = .failed((error as? FleetError)?.description ?? error.localizedDescription)
    }
  }
}
