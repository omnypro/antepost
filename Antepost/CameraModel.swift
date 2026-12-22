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
    @Published var lensHint: String?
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

    /// Manual lens buttons: 0.5x (ultra wide), 1x (main), 2x (main, digital crop).
    func setLens(_ x: Double) {
        queue.async {
            self.session.beginConfiguration()
            self.swapInput(ultraWide: x < 1)
            self.session.commitConfiguration()
            self.applyZoom(x < 1 ? 1 : CGFloat(x))
            DispatchQueue.main.async { self.lensHint = nil }
        }
    }

    /// Pick a lens and zoom that approximates the old photo's field of view.
    func match(focal35: Double) {
        queue.async {
            let hasUW = AVCaptureDevice.default(.builtInUltraWideCamera, for: .video, position: .back) != nil
            let useUW = focal35 < 20 && hasUW
            let base = useUW ? 13.0 : 24.0
            let zoom = max(1.0, focal35 / base)
            self.session.beginConfiguration()
            self.swapInput(ultraWide: useUW)
            self.session.commitConfiguration()
            self.applyZoom(CGFloat(zoom))
            let text = String(format: "Old photo ~%.0fmm equiv: %@ at %.1fx", focal35, useUW ? "ultra wide" : "main lens", zoom)
            DispatchQueue.main.async { self.lensHint = text }
        }
    }

    func capture() {
        queue.async {
            let settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
            if let c = self.output.connection(with: .video), c.isVideoRotationAngleSupported(90) {
                c.videoRotationAngle = 90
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
