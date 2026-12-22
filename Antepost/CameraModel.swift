import AVFoundation
import Photos
import UIKit

/// Owns the capture session. Lens matching is approximate: it picks the ultra wide or
/// main camera and applies a digital zoom based on the reference photo's 35mm-equivalent focal length.
final class CameraModel: NSObject, ObservableObject {
    let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
    private let queue = DispatchQueue(label: "antepost.camera")
    private var input: AVCaptureDeviceInput?
    private var configured = false

    @Published var lastCapture: UIImage?
    @Published private(set) var zoom = 1.0
    /// Zoom that matches the old photo, when its focal length is known.
    @Published private(set) var matchedZoom: Double?
    /// Why the viewfinder is black, when it is.
    @Published var notice: String?

    func start() {
        AVCaptureDevice.requestAccess(for: .video) { granted in
            guard granted else {
                DispatchQueue.main.async { self.notice = "Camera access is off. Allow it in Settings." }
                return
            }
            self.queue.async {
                if !self.configured { self.configure() }
                let text = self.input == nil ? "No camera on this device." : nil
                DispatchQueue.main.async { self.notice = text }
                if !self.session.isRunning { self.session.startRunning() }
            }
        }
    }

    private func configure() {
        session.beginConfiguration()
        session.sessionPreset = .photo
        swapInput(ultraWide: false)
        if session.canAddOutput(output) { session.addOutput(output) }
        session.commitConfiguration()
        configured = true
    }

    private func swapInput(ultraWide: Bool) {
        let type: AVCaptureDevice.DeviceType = ultraWide ? .builtInUltraWideCamera : .builtInWideAngleCamera
        guard let device = AVCaptureDevice.default(type, for: .video, position: .back)
                ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let newInput = try? AVCaptureDeviceInput(device: device) else { return }
        if input?.device.deviceType == device.deviceType { return }
        if let old = input { session.removeInput(old) }
        if session.canAddInput(newInput) {
            session.addInput(newInput)
            input = newInput
        }
    }

    private func applyZoom(_ factor: CGFloat) {
        guard let device = input?.device else { return }
        do {
            try device.lockForConfiguration()
            device.videoZoomFactor = min(max(1, factor), device.activeFormat.videoMaxZoomFactor)
            device.unlockForConfiguration()
        } catch {}
    }

    /// Zoom relative to the main lens. Below 1 uses the ultra wide.
    func setZoom(_ x: Double) {
        zoom = x
        queue.async {
            guard self.configured else { return }
            let hasUW = AVCaptureDevice.default(.builtInUltraWideCamera, for: .video, position: .back) != nil
            // The main lens cannot go wider than 1x, so anything noticeably wider needs the ultra wide.
            let useUW = x < 0.95 && hasUW
            self.session.beginConfiguration()
            self.swapInput(ultraWide: useUW)
            self.session.commitConfiguration()
            self.applyZoom(CGFloat(useUW ? x * 24 / 13 : x))
        }
    }

    /// Adds a lens stop for the old photo's field of view and selects it.
    func match(focal35: Double?) {
        let base = 24.0
        let wasMatched = matchedZoom == zoom
        matchedZoom = focal35.map { $0 / base }
        if let matchedZoom { setZoom(matchedZoom) } else if wasMatched { setZoom(1) }
    }

    func capture(angle: CGFloat) {
        queue.async {
            let settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
            if let c = self.output.connection(with: .video), c.isVideoRotationAngleSupported(angle) {
                c.videoRotationAngle = angle
            }
            self.output.capturePhoto(with: settings, delegate: self)
        }
    }
}

extension CameraModel: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard error == nil, let data = photo.fileDataRepresentation() else { return }
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else { return }
            PHPhotoLibrary.shared().performChanges({
                PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
            })
        }
        let image = UIImage(data: data)
        DispatchQueue.main.async { self.lastCapture = image }
    }
}
