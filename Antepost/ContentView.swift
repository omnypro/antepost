import SwiftUI
import PhotosUI

struct ContentView: View {
    @StateObject private var camera = CameraModel()
    @State private var level = LevelMonitor()

    @State private var pickerItem: PhotosPickerItem?
    @State private var reference: UIImage?
    @State private var edges: UIImage?
    @State private var showEdges = false
    @State private var opacity = 0.5
    @State private var edgeOpacity = 0.9
    @State private var oldTilt: Tilt?
    @State private var showCompare = false
    @State private var showStrength = false
    @State private var blink = false

    // Overlay transform: committed value plus the in-flight gesture delta.
    @State private var position = CGSize.zero
    @State private var dragDelta = CGSize.zero
    @State private var scale: CGFloat = 1
    @State private var pinchDelta: CGFloat = 1
    @State private var angle = Angle.zero
    @State private var twistDelta = Angle.zero

    private var overlayImage: UIImage? { showEdges ? (edges ?? reference) : reference }

    private var hasMoved: Bool { position != .zero || scale != 1 || angle != .zero }

    var body: some View {
        VStack(spacing: 0) {
            LevelBars(level: level, old: oldTilt)
                .frame(height: 64)
                .padding(.bottom, 10)
            viewfinder
                .layoutPriority(1)
            controls
                .frame(maxHeight: .infinity)
        }
        .background(Color.black.ignoresSafeArea())
        .onAppear {
            camera.start()
            level.start()
        }
        .onChange(of: pickerItem) { _, item in
            Task { await loadReference(item) }
        }
        .onChange(of: camera.shutterCount) {
            blink = true
            Task {
                try? await Task.sleep(for: .milliseconds(60))
                withAnimation(.easeOut(duration: 0.2)) { blink = false }
            }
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
                    .foregroundStyle(.white.opacity(0.8))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(.black.opacity(0.6), in: Capsule())
                    .turned(level.hold)
            }
            GeometryReader { geo in
                if let image = overlayImage {
                    let sideways = level.hold.isSideways
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(width: sideways ? geo.size.height : geo.size.width,
                               height: sideways ? geo.size.width : geo.size.height)
                        .opacity(showEdges ? edgeOpacity : opacity)
                        .scaleEffect(scale * pinchDelta)
                        .rotationEffect(angle + twistDelta)
                        .offset(x: position.width + dragDelta.width, y: position.height + dragDelta.height)
                        .rotationEffect(level.hold.angle)
                        .position(x: geo.size.width / 2, y: geo.size.height / 2)
                        .animation(.easeInOut(duration: 0.25), value: level.hold)
                }
            }
            .allowsHitTesting(false)
            Color.black
                .opacity(blink ? 1 : 0)
                .allowsHitTesting(false)
            Color.clear
                .contentShape(Rectangle())
                .gesture(transformGesture)
        }
        .aspectRatio(3.0 / 4.0, contentMode: .fit)
        .clipped()
    }

    private var transformGesture: some Gesture {
        let drag = DragGesture()
            .onChanged { dragDelta = level.hold.upright($0.translation) }
            .onEnded {
                let move = level.hold.upright($0.translation)
                position.width += move.width
                position.height += move.height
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

    private var controls: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button("Reset overlay", systemImage: "arrow.counterclockwise", action: resetTransform)
                    .labelStyle(.iconOnly)
                    .turned(level.hold)
                    .frame(width: 40, height: 28)
                    .contentShape(Rectangle())
                    .opacity(hasMoved ? 1 : 0)
                    .disabled(!hasMoved)
                Group {
                    StrengthScale(value: showEdges ? $edgeOpacity : $opacity)
                    Text((showEdges ? edgeOpacity : opacity).formatted(.percent.precision(.fractionLength(0))))
                        .font(.system(size: 13, weight: .semibold))
                        .monospacedDigit()
                        .fixedSize()
                        .turned(level.hold)
                        .frame(width: 40)
                        .accessibilityHidden(true)
                }
                .opacity(showStrength ? 1 : 0)
                .allowsHitTesting(showStrength)
                .accessibilityHidden(!showStrength)
            }
            // Keeps its height while hidden so that the shutter never moves.
            .frame(height: 28)
            .padding(.top, 6)
            .buttonStyle(.plain)
            Spacer(minLength: 0)
            HStack {
                beforeButton
                Spacer()
                ShutterButton(level: level, target: oldTilt ?? Tilt()) {
                    camera.capture(angle: level.hold.captureAngle)
                }
                Spacer()
                compareButton
            }
            .padding(.horizontal, 12)
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                GlassSegments(segments: [
                    Segment(id: "photo", label: String(localized: "Photo"), symbol: "photo", isOn: !showEdges) { showEdges = false },
                    Segment(id: "edges", label: String(localized: "Edges"), symbol: "rectangle.dashed", isOn: showEdges) { showEdges = true },
                ], hold: level.hold)
                .disabled(reference == nil)
                .opacity(reference == nil ? 0.5 : 1)
                .frame(width: 100)
                strengthButton
                GlassSegments(segments: lensSegments, hold: level.hold)
            }
        }
        .padding(.horizontal, 16)
    }

    private var strengthButton: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) { showStrength.toggle() }
        } label: {
            Image(systemName: "circle.lefthalf.filled")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(showStrength ? Color.oldPhoto : .white)
                .turned(level.hold)
                .frame(width: 44, height: 44)
                .contentShape(Circle())
                .glassEffect(.regular.interactive(), in: Circle())
        }
        .buttonStyle(.plain)
        .disabled(reference == nil)
        .opacity(reference == nil ? 0.5 : 1)
        .accessibilityLabel("Overlay strength")
        .accessibilityAddTraits(showStrength ? .isSelected : [])
    }

    private var beforeButton: some View {
        PhotosPicker(selection: $pickerItem, matching: .images, preferredItemEncoding: .current) {
            Group {
                if let reference {
                    Image(uiImage: reference)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 56, height: 56)
                        .turned(level.hold)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.oldPhoto, lineWidth: 2))
                } else {
                    Image(systemName: "photo.badge.plus")
                        .font(.title3)
                        .foregroundStyle(.oldPhoto)
                        .turned(level.hold)
                        .frame(width: 56, height: 56)
                        .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Choose the before photo")
    }

    private var compareButton: some View {
        let ready = reference != nil && camera.lastCapture != nil
        return Button {
            showCompare = true
        } label: {
            Group {
                if let after = camera.lastThumbnail {
                    CompareThumbnail(before: reference, after: after)
                        .id(camera.captureCount)
                        .transition(.asymmetric(insertion: .scale(scale: 0.3).combined(with: .opacity), removal: .identity))
                } else {
                    Image(systemName: "rectangle.split.2x1")
                        .font(.title3)
                        .foregroundStyle(.white.opacity(0.4))
                }
            }
            .frame(width: 56, height: 56)
            .animation(.spring(duration: 0.35, bounce: 0.3), value: camera.captureCount)
            .turned(level.hold)
            .glassEffect(.regular.interactive(ready), in: Circle())
        }
        .buttonStyle(UndimmedStyle())
        .disabled(!ready)
        .accessibilityLabel("Compare before and after")
    }

    /// The fixed lenses, plus a stop for the old photo unless a fixed one already fits.
    private var lensSegments: [Segment] {
        var stops = [0.5, 1, 2]
        var old: Double?
        if let matched = camera.matchedZoom {
            if let near = stops.first(where: { abs($0 - matched) < 0.05 }) {
                stops[stops.firstIndex(of: near)!] = matched
            } else {
                stops.append(matched)
                stops.sort()
            }
            old = matched
        }
        return stops.map { stop in
            Segment(id: "\(stop)", label: stop.formatted(.number.precision(.fractionLength(0...1))) + "×",
                    isOn: camera.zoom == stop, isOld: stop == old) { camera.setZoom(stop) }
        }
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
            camera.match(focal35: focal)
        }
    }
}
