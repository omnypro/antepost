import CoreMotion
import SwiftUI

/// Roll and pitch in degrees, 0 when the phone is upright and square to a wall.
struct Tilt {
    var roll = 0.0
    var pitch = 0.0

    init(roll: Double = 0, pitch: Double = 0) {
        self.roll = roll
        self.pitch = pitch
    }

    /// From a unit gravity vector in which -y is the bottom of the picture.
    init(x: Double, y: Double, z: Double) {
        roll = atan2(x, -y) * 180 / .pi
        pitch = asin(max(-1, min(1, z))) * 180 / .pi
    }
}

/// How the phone is held. The interface stays in portrait, so views turn themselves upright.
enum Hold: String {
    case upright, topLeft, topRight

    var isSideways: Bool { self != .upright }

    /// Rotation that makes content upright for the person holding the phone.
    var angle: Angle {
        switch self {
        case .upright: .zero
        case .topLeft: .degrees(90)
        case .topRight: .degrees(-90)
        }
    }

    /// Rotation of the back camera's picture, for AVCaptureConnection.
    var captureAngle: CGFloat {
        switch self {
        case .upright: 90
        case .topLeft: 0
        case .topRight: 180
        }
    }

    /// Converts a screen translation to the upright directions.
    func upright(_ t: CGSize) -> CGSize {
        switch self {
        case .upright: t
        case .topLeft: CGSize(width: t.height, height: -t.width)
        case .topRight: CGSize(width: -t.height, height: t.width)
        }
    }
}

@Observable
final class LevelMonitor {
    private(set) var tilt = Tilt()
    private(set) var hold = Hold.upright
    @ObservationIgnored private let manager = CMMotionManager()

    func start() {
        #if targetEnvironment(simulator)
        // The Simulator has no motion sensor, so HOLD, ROLL and PITCH in the environment set the readings.
        let env = ProcessInfo.processInfo.environment
        hold = Hold(rawValue: env["HOLD"] ?? "") ?? .upright
        tilt = Tilt(roll: Double(env["ROLL"] ?? "") ?? 0, pitch: Double(env["PITCH"] ?? "") ?? 0)
        #endif
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 20.0
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let g = motion?.gravity else { return }
            self?.update(x: g.x, y: g.y, z: g.z)
        }
    }

    private func update(x: Double, y: Double, z: Double) {
        // Within 35 degrees of a direction, switch to it. In between, or with the phone
        // nearly flat, keep the last one so the screen does not flip back and forth.
        let length = (x * x + y * y).squareRoot()
        if length > 0.35 {
            let limit = length * cos(35 * Double.pi / 180)
            let new: Hold = if -y > limit { .upright } else if -x > limit { .topLeft } else if x > limit { .topRight } else { hold }
            if new != hold { hold = new }
        }
        switch hold {
        case .upright: tilt = Tilt(x: x, y: y, z: z)
        case .topLeft: tilt = Tilt(x: -y, y: x, z: z)
        case .topRight: tilt = Tilt(x: y, y: -x, z: z)
        }
    }
}
