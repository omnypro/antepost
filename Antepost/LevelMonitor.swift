import CoreMotion
import Foundation

struct Tilt {
    var roll = 0.0
    var pitch = 0.0
}

/// Roll and pitch in degrees, 0 when the phone is upright and square to a wall.
final class LevelMonitor: ObservableObject {
    private let manager = CMMotionManager()
    @Published var roll: Double = 0
    @Published var pitch: Double = 0

    func start() {
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 20.0
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let g = motion?.gravity else { return }
            self?.roll = atan2(g.x, -g.y) * 180 / .pi
            self?.pitch = asin(max(-1, min(1, g.z))) * 180 / .pi
        }
    }
}
