import SwiftUI
import PhotosUI

struct ContentView: View {
    @StateObject private var camera = CameraModel()
    @StateObject private var level = LevelMonitor()

    @State private var pickerItem: PhotosPickerItem?
    @State private var reference: UIImage?
    @State private var edges: UIImage?
    @State private var showEdges = false
    @State private var opacity = 0.5
    @State private var edgeOpacity = 0.9
    @State private var oldTilt: Tilt?
    @State private var showCompare = false

    // Overlay transform: committed value plus the in-flight gesture delta.
    @State private var position = CGSize.zero
    @State private var dragDelta = CGSize.zero
    @State private var scale: CGFloat = 1
    @State private var pinchDelta: CGFloat = 1
    @State private var angle = Angle.zero
    @State private var twistDelta = Angle.zero

    private var overlayImage: UIImage? { showEdges ? (edges ?? reference) : reference }

    var body: some View {
        VStack(spacing: 10) {
            levelBar
            viewfinder
            if let hint = camera.lensHint {
                Text(hint).font(.footnote).foregroundStyle(.secondary)
            }
            controls
        }
        .padding(.horizontal, 8)
        .background(Color.black.ignoresSafeArea())
        .onAppear {
            camera.start()
            level.start()
        }
        .onChange(of: pickerItem) { _, item in
            Task { await loadReference(item) }
        }
        .sheet(isPresented: $showCompare) {
            if let before = reference, let after = camera.lastCapture {
                BeforeAfterView(before: before, after: after)
                    .presentationDetents([.large])
            }
        }
    }

    private var viewfinder: some View {
        ZStack {
            CameraPreview(session: camera.session)
            if let notice = camera.notice {
                Text(notice)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding()
            }
            if let image = overlayImage {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .opacity(showEdges ? edgeOpacity : opacity)
                    .scaleEffect(scale * pinchDelta)
                    .rotationEffect(angle + twistDelta)
                    .offset(x: position.width + dragDelta.width, y: position.height + dragDelta.height)
                    .allowsHitTesting(false)
            }
            Color.clear
                .contentShape(Rectangle())
                .gesture(transformGesture)
        }
        .aspectRatio(3.0 / 4.0, contentMode: .fit)
        .clipped()
    }

    private var transformGesture: some Gesture {
        let drag = DragGesture()
            .onChanged { dragDelta = $0.translation }
            .onEnded {
                position.width += $0.translation.width
                position.height += $0.translation.height
                dragDelta = .zero
            }
        let pinch = MagnifyGesture()
            .onChanged { pinchDelta = $0.magnification }
            .onEnded {
                scale *= $0.magnification
                pinchDelta = 1
            }
        let twist = RotateGesture()
            .onChanged { twistDelta = $0.rotation }
            .onEnded {
                angle += $0.rotation
                twistDelta = .zero
            }
        return drag.simultaneously(with: pinch).simultaneously(with: twist)
    }

    private var levelBar: some View {
        // Aim for the old photo's tilt when it is known, otherwise for level.
        let target = oldTilt ?? Tilt()
        let ok = abs(level.roll - target.roll) < 1 && abs(level.pitch - target.pitch) < 2
        return HStack {
            Text(tiltText("Roll", level.roll, old: oldTilt?.roll))
            Spacer()
            Text(tiltText("Pitch", level.pitch, old: oldTilt?.pitch))
        }
        .font(.footnote.monospacedDigit())
        .padding(.horizontal, 12).padding(.vertical, 6)
        .background(ok ? Color.green.opacity(0.35) : Color.white.opacity(0.1), in: Capsule())
    }

    private func tiltText(_ name: String, _ now: Double, old: Double?) -> String {
        let text = String(format: "%@ %+.1f°", name, now)
        guard let old else { return text }
        return text + String(format: " (old %+.1f°)", old)
    }

    private var controls: some View {
        VStack(spacing: 12) {
            HStack {
                Image(systemName: "circle.lefthalf.filled")
                Slider(value: showEdges ? $edgeOpacity : $opacity, in: 0.05...0.95)
            }
            HStack(spacing: 14) {
                PhotosPicker(selection: $pickerItem, matching: .images, preferredItemEncoding: .current) {
                    Label("Before", systemImage: "photo")
                }
                Toggle(isOn: $showEdges) { Text("Edges") }
                    .toggleStyle(.button)
                    .disabled(reference == nil)
                Button("0.5x") { camera.setLens(0.5) }
                Button("1x") { camera.setLens(1) }
                Button("2x") { camera.setLens(2) }
            }
            .buttonStyle(.bordered)

            HStack(spacing: 28) {
                Button {
                    resetTransform()
                } label: {
                    Image(systemName: "arrow.counterclockwise").font(.title3)
                }
                .disabled(reference == nil)

                Button {
                    camera.capture()
                } label: {
                    Circle()
                        .strokeBorder(.white, lineWidth: 4)
                        .background(Circle().fill(.white.opacity(0.85)).padding(6))
                        .frame(width: 72, height: 72)
                }

                Button {
                    showCompare = true
                } label: {
                    Image(systemName: "rectangle.split.2x1").font(.title3)
                }
                .disabled(reference == nil || camera.lastCapture == nil)
            }
        }
        .padding(.bottom, 8)
    }

    private func resetTransform() {
        position = .zero
        scale = 1
        angle = .zero
    }

    private func loadReference(_ item: PhotosPickerItem?) async {
        guard let item, let data = try? await item.loadTransferable(type: Data.self),
              let raw = UIImage(data: data) else { return }
        let upright = ImageTools.normalized(raw)
        let edgeImage = ImageTools.edgeOverlay(upright)
        let focal = ImageTools.focalLength35(from: data)
        let tilt = ImageTools.tilt(from: data)
        await MainActor.run {
            reference = upright
            edges = edgeImage
            oldTilt = tilt
            resetTransform()
            if let focal { camera.match(focal35: focal) }
        }
    }
}
