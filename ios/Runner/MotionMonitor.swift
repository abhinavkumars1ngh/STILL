import CoreMotion
import Foundation

/// CoreMotion level/orientation events and thermal state.
final class MotionMonitor {
  private let hub: EventHub
  private let motion = CMMotionManager()
  private let opQueue: OperationQueue = {
    let q = OperationQueue()
    q.name = "app.still.motion"
    q.maxConcurrentOperationCount = 1
    q.qualityOfService = .userInitiated
    return q
  }()
  private var lastDegrees = -1
  private var thermalToken: NSObjectProtocol?

  init(hub: EventHub) { self.hub = hub }

  static func thermalName(_ s: ProcessInfo.ThermalState) -> String {
    switch s {
    case .nominal: return "nominal"
    case .fair: return "fair"
    case .serious: return "serious"
    case .critical: return "critical"
    @unknown default: return "nominal"
    }
  }

  func start() {
    stop()
    lastDegrees = -1
    if motion.isDeviceMotionAvailable {
      motion.deviceMotionUpdateInterval = 1.0 / 20.0
      motion.startDeviceMotionUpdates(to: opQueue) { [weak self] dm, _ in
        guard let self = self, let g = dm?.gravity else { return }
        // Portrait upright: gravity = (0,-1,0).
        let ang = atan2(g.x, -g.y) * 180 / .pi
        let roll = ang - (ang / 90).rounded() * 90
        let pitch = atan2(g.z, (g.x * g.x + g.y * g.y).squareRoot()) * 180 / .pi
        self.hub.send(["type": "level", "roll": roll, "pitch": pitch])
        self.updateOrientation(x: g.x, y: g.y, z: g.z)
      }
    }
    hub.send(["type": "thermal", "state": MotionMonitor.thermalName(ProcessInfo.processInfo.thermalState)])
    thermalToken = NotificationCenter.default.addObserver(
      forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: nil) { [weak self] _ in
      self?.hub.send(["type": "thermal", "state": MotionMonitor.thermalName(ProcessInfo.processInfo.thermalState)])
    }
  }

  func stop() {
    motion.stopDeviceMotionUpdates()
    if let t = thermalToken { NotificationCenter.default.removeObserver(t); thermalToken = nil }
  }

  /// Degrees clockwise the UI must rotate to counter the device rotation.
  private func updateOrientation(x: Double, y: Double, z: Double) {
    if abs(z) > 0.9 { return }  // flat: keep last
    let deg: Int
    if abs(x) > abs(y) {
      deg = x < 0 ? 90 : 270  // left edge down (device turned CCW) -> UI turns CW
    } else {
      deg = y > 0 ? 180 : 0
    }
    if deg != lastDegrees {
      lastDegrees = deg
      hub.send(["type": "orientation", "degrees": deg])
    }
  }

  static func deviceStatus() -> [String: Any] {
    var free = 0
    if let v = try? URL(fileURLWithPath: NSHomeDirectory())
      .resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage {
      free = Int(v)
    }
    return [
      "thermal": thermalName(ProcessInfo.processInfo.thermalState),
      "freeBytes": free,
      "lowPower": ProcessInfo.processInfo.isLowPowerModeEnabled,
    ]
  }
}
