import SwiftUI

extension View {
    /// Turns a control's content upright for the way the phone is held.
    func turned(_ hold: Hold) -> some View {
        rotationEffect(hold.angle).animation(.easeInOut(duration: 0.25), value: hold)
    }
}

/// Ruled scale for the overlay's strength.
struct StrengthScale: View {
    @Binding var value: Double
    private let range = 0.05...0.95

    var body: some View {
        GeometryReader { geo in
            let x = { (v: Double) in 2 + (v - range.lowerBound) / (range.upperBound - range.lowerBound) * (geo.size.width - 4) }
            ZStack {
                ForEach(0..<37, id: \.self) { tick in
                    let v = range.lowerBound + Double(tick) * 0.025
                    Capsule()
                        .fill(.white.opacity(v <= value ? 0.95 : 0.3))
                        .frame(width: 1.5, height: tick % 9 == 0 ? 14 : 10)
                        .position(x: x(v), y: geo.size.height / 2)
                }
                Capsule()
                    .fill(.oldPhoto)
                    .frame(width: 3, height: 22)
                    .position(x: x(value), y: geo.size.height / 2)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                let part = (drag.location.x - 2) / (geo.size.width - 4)
                set(range.lowerBound + part * (range.upperBound - range.lowerBound))
            })
        }
        .accessibilityElement()
        .accessibilityLabel("Overlay strength")
        .accessibilityValue(value.formatted(.percent.precision(.fractionLength(0))))
        .accessibilityAdjustableAction { set(value + ($0 == .increment ? 0.05 : -0.05)) }
    }

    private func set(_ new: Double) {
        value = min(max(new, range.lowerBound), range.upperBound)
    }
}

/// Green when the phone matches the old photo's tilt.
struct ShutterButton: View {
    let level: LevelMonitor
    let target: Tilt
    let action: () -> Void

    var body: some View {
        let matches = level.matches(target)
        Button(action: action) {
            Circle()
                .fill(matches ? .green : .white)
                .animation(.easeOut(duration: 0.15), value: matches)
        }
        .buttonStyle(ShutterStyle())
        .accessibilityLabel("Take photo")
    }
}

/// The disc shrinks inside a fixed ring while pressed.
private struct ShutterStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(8)
            .scaleEffect(configuration.isPressed ? 0.86 : 1)
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
            .overlay(Circle().strokeBorder(.white, lineWidth: 4))
            .frame(width: 74, height: 74)
            .contentShape(Circle())
    }
}

/// One choice in a glass capsule.
struct Segment: Identifiable {
    let id: String
    let label: String
    let isOn: Bool
    var isOld = false
    let select: () -> Void
}

struct GlassSegments: View {
    let segments: [Segment]
    let hold: Hold

    var body: some View {
        HStack(spacing: 0) {
            ForEach(segments) { segment in
                Button(action: segment.select) {
                    Text(segment.label)
                        .font(.system(size: hold.isSideways ? 12 : 14, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(segment.isOn || segment.isOld ? Color.oldPhoto : .white)
                        .fixedSize()
                        .turned(hold)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(.white.opacity(segment.isOn ? 0.17 : 0), in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(segment.isOn ? .isSelected : [])
            }
        }
        .padding(4)
        .frame(height: 44)
        .glassEffect(.regular.interactive(), in: Capsule())
    }
}
