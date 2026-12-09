import AVFoundation
import SwiftUI
import UIKit

/// The phone's camera reading barcodes (Part 5). Packets use EAN-13, EAN-8 and UPC. Each new barcode is reported once
/// while this screen is open.
///
/// Our own camera screen, not VisionKit's scanner: with the iPhone Duo open, VisionKit's picture was on its side
/// (owner, 9 Dec 2026). Apple's rotation coordinator keeps the picture level on both displays (Duo guide 4g).
struct BarcodeScanner: UIViewRepresentable {
    let found: (String) -> Void

    static var canScan: Bool { CameraPreview.backCamera != nil }

    func makeUIView(context: Context) -> CameraPreview {
        let view = CameraPreview(readsBarcodes: true)
        view.found = found
        view.start()
        return view
    }

    func updateUIView(_ view: CameraPreview, context: Context) {
        view.found = found
    }

    static func dismantleUIView(_ view: CameraPreview, coordinator: ()) {
        view.stop()
    }
}

/// The camera for one still photo of a label, on our own screen (see `BarcodeScanner`): a shutter and one way back.
/// `back` names the way back ("Back" or "Skip"); it reports nil.
struct LabelCamera: View {
    let back: String
    let taken: (UIImage?) -> Void
    @State private var handle = CameraHandle()

    var body: some View {
        ZStack(alignment: .bottom) {
            CameraPreviewView(handle: handle, taken: taken)
                .ignoresSafeArea()
            HStack {
                Button(back) { taken(nil) }
                    .buttonStyle(OutlinedButtonStyle())
                    .fixedSize()
                    .background(Palette.background, in: .rect(cornerRadius: 14))
                Spacer()
                Button {
                    handle.takePhoto()
                } label: {
                    Circle()
                        .strokeBorder(.white, lineWidth: 4)
                        .background(Circle().fill(.white.opacity(0.85)).padding(8))
                        .frame(width: 76, height: 76)
                }
                .accessibilityLabel("Take photo")
                Spacer()
                // Balances the way back, so the shutter sits in the middle.
                Button(back) {}.buttonStyle(OutlinedButtonStyle()).fixedSize().hidden()
            }
            .padding(16)
        }
    }
}

/// Lets a SwiftUI button reach the camera view it shows.
@MainActor
final class CameraHandle {
    weak var view: CameraPreview?

    func takePhoto() { view?.takePhoto() }
}

private struct CameraPreviewView: UIViewRepresentable {
    let handle: CameraHandle
    let taken: (UIImage?) -> Void

    func makeUIView(context: Context) -> CameraPreview {
        let view = CameraPreview(readsBarcodes: false)
        view.taken = taken
        handle.view = view
        view.start()
        return view
    }

    func updateUIView(_ view: CameraPreview, context: Context) {
        view.taken = taken
        handle.view = view
    }

    static func dismantleUIView(_ view: CameraPreview, coordinator: ()) {
        view.stop()
    }
}

/// The back camera's live picture, with barcode reading or one photo.
///
/// iPhone Duo (Duo guide 4g): `AVCaptureDevice.RotationCoordinator` gives the angle that keeps the picture level,
/// and changes it when the app moves between the outer and inner displays or the phone turns. The same coordinator
/// sets the photo's angle when it is taken. The back camera faces away from the display in use (open or closed), so
/// the picture is never mirrored.
final class CameraPreview: UIView, AVCaptureMetadataOutputObjectsDelegate, AVCapturePhotoCaptureDelegate {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }

    /// The back camera: a camera with an ultra wide first, so it can switch to it for close barcodes and labels.
    static var backCamera: AVCaptureDevice? {
        AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInTripleCamera, .builtInDualWideCamera, .builtInWideAngleCamera],
            mediaType: .video, position: .back
        ).devices.first
    }

    var found: ((String) -> Void)?
    var taken: ((UIImage?) -> Void)?

    private let readsBarcodes: Bool
    private let box = SessionBox()
    private let photoOutput = AVCapturePhotoOutput()
    private var device: AVCaptureDevice?
    private var rotation: AVCaptureDevice.RotationCoordinator?
    private var previewAngle: NSKeyValueObservation?
    private var reported: Set<String> = []
    private var capturing = false

    private var previewLayer: AVCaptureVideoPreviewLayer {
        // The layer class above makes this cast always succeed.
        layer as! AVCaptureVideoPreviewLayer
    }

    init(readsBarcodes: Bool) {
        self.readsBarcodes = readsBarcodes
        super.init(frame: .zero)
        backgroundColor = .black
        previewLayer.videoGravity = .resizeAspectFill
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Sets up the camera and starts the picture. Without a camera (the simulator) the view stays black.
    func start() {
        guard let device = Self.backCamera, let input = try? AVCaptureDeviceInput(device: device) else { return }
        self.device = device
        let session = box.session
        session.beginConfiguration()
        session.sessionPreset = readsBarcodes ? .high : .photo
        if session.canAddInput(input) { session.addInput(input) }
        if readsBarcodes {
            let metadata = AVCaptureMetadataOutput()
            if session.canAddOutput(metadata) {
                session.addOutput(metadata)
                metadata.setMetadataObjectsDelegate(self, queue: .main)
                metadata.metadataObjectTypes = [.ean13, .ean8, .upce].filter(metadata.availableMetadataObjectTypes.contains)
            }
        } else if session.canAddOutput(photoOutput) {
            session.addOutput(photoOutput)
            photoOutput.maxPhotoQualityPrioritization = .balanced
        }
        session.commitConfiguration()
        setUpFocus(device)
        previewLayer.session = session
        watchRotation(device)
        box.run()
    }

    func stop() {
        previewAngle?.invalidate()
        previewAngle = nil
        rotation = nil
        box.halt()
    }

    func takePhoto() {
        guard !readsBarcodes, !capturing, box.session.isRunning else { return }
        capturing = true
        if let rotation, let connection = photoOutput.connection(with: .video) {
            let angle = rotation.videoRotationAngleForHorizonLevelCapture
            if connection.isVideoRotationAngleSupported(angle) { connection.videoRotationAngle = angle }
        }
        photoOutput.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
    }

    /// A camera with an ultra wide starts at the usual 1x picture; it switches to the ultra wide by itself for close
    /// subjects. Focus keeps adjusting, and prefers near things.
    private func setUpFocus(_ device: AVCaptureDevice) {
        guard (try? device.lockForConfiguration()) != nil else { return }
        if let first = device.virtualDeviceSwitchOverVideoZoomFactors.first {
            device.videoZoomFactor = CGFloat(truncating: first)
        }
        if device.isFocusModeSupported(.continuousAutoFocus) { device.focusMode = .continuousAutoFocus }
        if device.isAutoFocusRangeRestrictionSupported { device.autoFocusRangeRestriction = .near }
        device.unlockForConfiguration()
    }

    /// Duo guide 4g: the coordinator follows the display in use; it reports on the main queue.
    private func watchRotation(_ device: AVCaptureDevice) {
        let coordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: previewLayer)
        rotation = coordinator
        previewAngle = coordinator.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.initial, .new]) {
            [weak self] coordinator, _ in
            let angle = coordinator.videoRotationAngleForHorizonLevelPreview
            MainActor.assumeIsolated { self?.setPreviewAngle(angle) }
        }
    }

    private func setPreviewAngle(_ angle: CGFloat) {
        guard let connection = previewLayer.connection, connection.isVideoRotationAngleSupported(angle) else { return }
        connection.videoRotationAngle = angle
    }

    // MARK: Barcodes (on the main queue)

    nonisolated func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject],
                                    from connection: AVCaptureConnection) {
        let codes = metadataObjects.compactMap { ($0 as? AVMetadataMachineReadableCodeObject)?.stringValue }
        guard !codes.isEmpty else { return }
        MainActor.assumeIsolated { report(codes) }
    }

    private func report(_ codes: [String]) {
        for code in codes where !reported.contains(code) {
            reported.insert(code)
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            found?(code)
        }
    }

    // MARK: The photo

    nonisolated func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto,
                                 error: (any Error)?) {
        let data = error == nil ? photo.fileDataRepresentation() : nil
        Task { @MainActor in self.finish(data) }
    }

    private func finish(_ data: Data?) {
        capturing = false
        guard let data, let image = UIImage(data: data) else { return }
        taken?(image)
    }
}

/// The capture session, which is not safe to share between threads: it starts and stops on its own queue, as
/// starting can take a moment (Apple: never on the main thread).
private final class SessionBox: @unchecked Sendable {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "EZFeed.camera")

    func run() {
        queue.async { if !self.session.isRunning { self.session.startRunning() } }
    }

    func halt() {
        queue.async { if self.session.isRunning { self.session.stopRunning() } }
    }
}

/// A photo from the phone's photo library: used only where there is no camera (the simulator).
struct PhotoTaker: UIViewControllerRepresentable {
    let taken: (UIImage?) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .photoLibrary
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(taken: taken) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let taken: (UIImage?) -> Void

        init(taken: @escaping (UIImage?) -> Void) {
            self.taken = taken
        }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            taken(info[.originalImage] as? UIImage)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            taken(nil)
        }
    }
}
