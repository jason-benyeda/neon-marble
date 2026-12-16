import Combine
import CoreMotion
import Foundation
import UIKit

@MainActor
final class MotionController: ObservableObject {
    @Published private(set) var isAvailable = false
    @Published private(set) var isStreaming = false
    @Published private(set) var tilt = CGVector.zero
    @Published private(set) var status = "Awaiting motion"

    private let manager = CMMotionManager()
    private var neutralRoll = 0.0
    private var neutralPitch = 0.0

    func start() {
        guard manager.isDeviceMotionAvailable else {
            isAvailable = false
            status = "Motion unavailable"
            return
        }

        isAvailable = true
        status = "Calibrating..."
        manager.deviceMotionUpdateInterval = 1.0 / 60.0
        manager.startDeviceMotionUpdates(using: .xArbitraryZVertical, to: .main) { [weak self] motion, error in
            guard let self else { return }

            if let error {
                self.status = error.localizedDescription
                self.isStreaming = false
                return
            }
            guard let motion else { return }

            if !self.isStreaming {
                self.neutralRoll = motion.attitude.roll
                self.neutralPitch = motion.attitude.pitch
                self.isStreaming = true
                self.status = "Tilt online"
            }

            let roll = motion.attitude.roll - self.neutralRoll
            let pitch = motion.attitude.pitch - self.neutralPitch
            let orientation = UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .first(where: { $0.activationState == .foregroundActive })?
                .interfaceOrientation ?? .landscapeLeft
            let mapped: CGVector

            if orientation == .landscapeRight {
                mapped = CGVector(dx: pitch, dy: roll)
            } else if orientation == .landscapeLeft {
                mapped = CGVector(dx: -pitch, dy: -roll)
            } else {
                mapped = CGVector(dx: roll, dy: pitch)
            }

            self.tilt = CGVector(
                dx: Self.clamp(mapped.dx, limit: Physics.inputLimit),
                dy: Self.clamp(mapped.dy, limit: Physics.inputLimit)
            )
        }
    }

    func stop() {
        manager.stopDeviceMotionUpdates()
        isStreaming = false
        tilt = .zero
        status = "Motion paused"
    }

    func calibrate() {
        isStreaming = false
        status = "Calibrating..."
    }

    private static func clamp(_ value: Double, limit: Double) -> Double {
        min(max(value, -limit), limit)
    }
}
