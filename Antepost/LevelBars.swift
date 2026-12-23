import SwiftUI

extension LevelMonitor {
    static let rollTolerance = 1.0
    static let pitchTolerance = 2.0

    func matches(_ target: Tilt) -> Bool {
        abs(tilt.roll - target.roll) < Self.rollTolerance && abs(tilt.pitch - target.pitch) < Self.pitchTolerance
    }
}

/// Roll and pitch against the old photo's tilt, or against level when that is unknown.
struct LevelBars: View {
    let level: LevelMonitor
    let old: Tilt?

    var body: some View {
        let target = old ?? Tilt()
        let roll = LevelReading(name: "Roll", now: level.tilt.roll, target: target.roll, hasOld: old != nil,
                                span: 8, tolerance: LevelMonitor.rollTolerance)
        let pitch = LevelReading(name: "Pitch", now: level.tilt.pitch, target: target.pitch, hasOld: old != nil,
                                 span: 12, tolerance: LevelMonitor.pitchTolerance)
        GeometryReader { geo in
            ZStack {
                HStack(spacing: 24) {
                    LevelCell(reading: roll)
                    LevelCell(reading: pitch)
                }
                .padding(.horizontal, 16)
                .frame(height: geo.size.height, alignment: .bottom)
                .opacity(level.hold.isSideways ? 0 : 1)
                .accessibilityHidden(level.hold.isSideways)

                HStack(spacing: 0) {
                    LevelColumn(reading: roll)
                    LevelColumn(reading: pitch)
                }
                .padding(.vertical, 16)
                .frame(width: geo.size.height, height: geo.size.width)
                .rotationEffect(level.hold == .topRight ? .degrees(-90) : .degrees(90))
                .opacity(level.hold.isSideways ? 1 : 0)
                .accessibilityHidden(!level.hold.isSideways)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .animation(.easeInOut(duration: 0.25), value: level.hold)
    }
}

struct LevelReading {
    let name: LocalizedStringKey
    let now: Double
    let target: Double
    let hasOld: Bool
    let span: Double
    let tolerance: Double

    var matches: Bool { abs(now - target) < tolerance }
    var color: Color { matches ? .green : .white }
    var nowText: String { Self.degrees(now) }
    var targetText: String { Self.degrees(target) }

    /// Rounds first so that a tiny negative value does not read as minus zero.
    private static func degrees(_ value: Double) -> String {
        let rounded = (value * 10).rounded() / 10
        return (rounded == 0 ? 0 : rounded).formatted(.number.precision(.fractionLength(1))) + "°"
    }
}

/// Portrait: numbers above a horizontal bar.
private struct LevelCell: View {
    let reading: LevelReading

    var body: some View {
        VStack(spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(reading.name).font(.caption).foregroundStyle(.secondary)
                Spacer(minLength: 0)
                Text(reading.nowText).font(.system(size: 19, weight: .semibold)).foregroundStyle(reading.color)
                if reading.hasOld {
                    Text(reading.targetText).font(.system(size: 12, weight: .semibold)).foregroundStyle(.oldPhoto)
                }
            }
            .monospacedDigit()
            .lineLimit(1)
            .frame(height: 24)
            LevelRuler(reading: reading).frame(height: 24)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Landscape: numbers on top of a vertical bar.
private struct LevelColumn: View {
    let reading: LevelReading

    var body: some View {
        VStack(spacing: 8) {
            VStack(spacing: 0) {
                Text(reading.nowText).foregroundStyle(reading.color)
                if reading.hasOld {
                    Text(reading.targetText).foregroundStyle(.oldPhoto)
                }
            }
            .font(.system(size: 11, weight: .semibold))
            .monospacedDigit()
            GeometryReader { geo in
                LevelRuler(reading: reading)
                    .frame(width: geo.size.height, height: 24)
                    .rotationEffect(.degrees(-90))
                    .position(x: geo.size.width / 2, y: geo.size.height / 2)
            }
            Text(reading.name).font(.system(size: 11)).foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .accessibilityElement(children: .combine)
    }
}

private struct LevelRuler: View {
    let reading: LevelReading

    var body: some View {
        // A steep old photo needs a longer scale, or its ring would sit past the end.
        let span = max(reading.span, (abs(reading.target) * 1.5 / 5).rounded(.up) * 5)
        let step = span > 12 ? 5.0 : 1.0
        GeometryReader { geo in
            // Half a tick's width in, so that the end ticks sit flush with the edges.
            let half = geo.size.width / 2 - 0.75
            let x = { (value: Double) in geo.size.width / 2 + min(max(value / span, -1), 1) * half }
            ZStack {
                Path { path in
                    for value in stride(from: -span, through: span, by: step) where value != 0 {
                        path.move(to: CGPoint(x: x(value), y: 9))
                        path.addLine(to: CGPoint(x: x(value), y: 18))
                    }
                }
                .stroke(.white.opacity(0.4), lineWidth: 1.5)
                Path { path in
                    path.move(to: CGPoint(x: x(0), y: 5))
                    path.addLine(to: CGPoint(x: x(0), y: 19))
                }
                .stroke(.white.opacity(0.9), lineWidth: 1.5)
                Capsule()
                    .strokeBorder(reading.matches ? Color.green : .oldPhoto, lineWidth: 2.5)
                    .frame(width: 11, height: 24)
                    .position(x: x(reading.target), y: 12)
                Capsule()
                    .fill(reading.color)
                    .frame(width: 3, height: 24)
                    .position(x: x(reading.now), y: 12)
            }
        }
        .accessibilityHidden(true)
    }
}

extension ShapeStyle where Self == Color {
    /// Everything that belongs to the old photo.
    static var oldPhoto: Color { Color(red: 1, green: 0.76, blue: 0.1) }
}
