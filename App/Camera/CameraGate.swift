import AVFoundation
import SwiftUI
import UIKit

/// ENG-T22, DR-10: the camera is asked for when Scan or a label photo first needs it. Off: "Camera off." with
/// [Open Settings], and nothing else.
enum CameraGate {
    enum State: Equatable { case allowed, notAsked, off }

    static var state: State {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: .allowed
        case .notDetermined: .notAsked
        default: .off
        }
    }

    /// Asks once; true when the camera may be used.
    static func ask() async -> Bool {
        switch state {
        case .allowed: true
        case .off: false
        case .notAsked: await AVCaptureDevice.requestAccess(for: .video)
        }
    }
}

/// DR-10: "Camera off." [Open Settings].
struct CameraOffView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(ScreenLines.cameraOff).textRole(.answer).foregroundStyle(Palette.ink)
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
            .buttonStyle(FilledButtonStyle())
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// N11: photos go to Claude with the long edge at 1,200 pixels, as JPEG (about 1,440 tokens each).
enum PhotoResize {
    static let longEdge: CGFloat = 1_200

    static func jpeg(_ image: UIImage, longEdge: CGFloat = longEdge, quality: CGFloat = 0.8) -> Data? {
        let size = image.size
        let scale = min(1, longEdge / max(size.width, size.height, 1))
        let target = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        return resized.jpegData(compressionQuality: quality)
    }
}
