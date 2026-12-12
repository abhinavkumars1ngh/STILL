import AVFoundation
import CoreImage
import Flutter
import UIKit

/// Owns the AVCaptureSession, device controls, preview/analysis frame delivery and lifecycle handling.
final class CameraSession: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, AVCaptureAudioDataOutputSampleBufferDelegate {
  let queue = DispatchQueue(label: "app.still.camera.session", qos: .userInitiated)
  private let videoQueue = DispatchQueue(label: "app.still.camera.video", qos: .userInitiated)
  private let audioQueue = DispatchQueue(label: "app.still.camera.audio", qos: .userInitiated)

  let session = AVCaptureSession()
  let photoOutput = AVCapturePhotoOutput()
  private let videoOutput = AVCaptureVideoDataOutput()
  private let audioOutput = AVCaptureAudioDataOutput()
  private var audioInput: AVCaptureDeviceInput?
  private let videoRecorder = VideoRecorder()
  private let renderer: LutRenderer
  private let hub: EventHub
  private let photoCapture = PhotoCapture()

  private(set) var device: AVCaptureDevice?
  private var input: AVCaptureDeviceInput?
  private var rotationCoordinator: AVCaptureDevice.RotationCoordinator?
  private var wantsRunning = false
  private var observations: [NSKeyValueObservation] = []
  private var notificationTokens: [NSObjectProtocol] = []

  // Control state (session queue).
  private var exposureManual = false
  private var manualISO: Float = 100
  private var manualDuration = CMTime(value: 1, timescale: 60)
  private var focusManual = false
  private var manualLens: Float = 1
  private var wbManual = false
  private var manualKelvin: Float = 5500
  private var manualTint: Float = 0
  private var aeAfLocked = false
  private var pendingFocusLock = false

  // Video queue state.
  private var lastAnalysis: CFTimeInterval = 0
  private var lastExposure: CFTimeInterval = 0
  private var lastAudioMeter: CFTimeInterval = 0

  var isRunningDevice: Bool { session.isRunning }

  init(renderer: LutRenderer, hub: EventHub) {
    self.renderer = renderer
    self.hub = hub
    super.init()
    let nc = NotificationCenter.default
    notificationTokens.append(nc.addObserver(forName: .AVCaptureSessionWasInterrupted, object: session, queue: nil) { [weak self] n in
      var msg = "interrupted"
      if let raw = n.userInfo?[AVCaptureSessionInterruptionReasonKey] as? Int,
         let r = AVCaptureSession.InterruptionReason(rawValue: raw) {
        msg = "interrupted: \(r)"
      }
      self?.hub.send(["type": "state", "state": "interrupted", "message": msg])
    })
    notificationTokens.append(nc.addObserver(forName: .AVCaptureSessionInterruptionEnded, object: session, queue: nil) { [weak self] _ in
      self?.hub.send(["type": "state", "state": "running"])
    })
    notificationTokens.append(nc.addObserver(forName: .AVCaptureSessionRuntimeError, object: session, queue: nil) { [weak self] n in
      guard let self = self else { return }
      let err = n.userInfo?[AVCaptureSessionErrorKey] as? NSError
      self.hub.send(["type": "state", "state": "error", "message": err?.localizedDescription ?? "runtime error"])
      self.queue.async {
        if self.wantsRunning, err?.code == AVError.mediaServicesWereReset.rawValue, !self.session.isRunning {
          self.session.startRunning()
        }
      }
    })
    notificationTokens.append(nc.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: nil) { [weak self] _ in
      guard let self = self else { return }
      self.queue.async {
        if self.wantsRunning, !self.session.isRunning {
          self.session.startRunning()
          self.hub.send(["type": "state", "state": self.session.isRunning ? "running" : "interrupted"])
        }
      }
    })
    notificationTokens.append(nc.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: nil) { [weak self] _ in
      guard let self = self, self.wantsRunning else { return }
      self.hub.send(["type": "state", "state": "interrupted", "message": "background"])
    })
  }

  deinit {
    notificationTokens.forEach { NotificationCenter.default.removeObserver($0) }
  }

  // MARK: start / stop

  func start(cameraId: String, quality: String, completion: @escaping (Result<(width: Int, height: Int), CamError>) -> Void) {
    queue.async {
      self.teardown()
      guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized else {
        return completion(.failure(CamError("permission_denied", "Camera permission not granted")))
      }
      guard let dev = AVCaptureDevice(uniqueID: cameraId) else {
        return completion(.failure(CamError("no_camera", "Camera \(cameraId) not found")))
      }
      do {
        let input = try AVCaptureDeviceInput(device: dev)
        self.session.beginConfiguration()
        self.session.sessionPreset = .photo
        guard self.session.canAddInput(input) else {
          self.session.commitConfiguration()
          return completion(.failure(CamError("no_camera", "Cannot add camera input")))
        }
        self.session.addInput(input)
        self.videoOutput.alwaysDiscardsLateVideoFrames = true
        self.videoOutput.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        self.videoOutput.setSampleBufferDelegate(self, queue: self.videoQueue)
        if self.session.canAddOutput(self.videoOutput) { self.session.addOutput(self.videoOutput) }
        if self.session.canAddOutput(self.photoOutput) { self.session.addOutput(self.photoOutput) }
        self.session.commitConfiguration()

        self.input = input
        self.device = dev

        // Preview connection: upright for portrait-held device, selfie-mirrored for the front camera.
        if let c = self.videoOutput.connection(with: .video) {
          if c.isVideoRotationAngleSupported(90) { c.videoRotationAngle = 90 }
          if c.isVideoMirroringSupported {
            c.automaticallyAdjustsVideoMirroring = false
            c.isVideoMirrored = dev.position == .front
          }
        }
        // Max still resolution.
        if let best = Capabilities.maxPhotoDimensions(dev.activeFormat) {
          self.photoOutput.maxPhotoDimensions = best
        }
        self.photoOutput.maxPhotoQualityPrioritization = .quality
        if let pc = self.photoOutput.connection(with: .video), pc.isVideoMirroringSupported {
          pc.automaticallyAdjustsVideoMirroring = false
        }
        self.rotationCoordinator = AVCaptureDevice.RotationCoordinator(device: dev, previewLayer: nil)

        // Default continuous modes.
        try dev.lockForConfiguration()
        if dev.isExposureModeSupported(.continuousAutoExposure) { dev.exposureMode = .continuousAutoExposure }
        if dev.isFocusModeSupported(.continuousAutoFocus) { dev.focusMode = .continuousAutoFocus }
        if dev.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) { dev.whiteBalanceMode = .continuousAutoWhiteBalance }
        dev.isSubjectAreaChangeMonitoringEnabled = true
        dev.unlockForConfiguration()

        self.exposureManual = false; self.focusManual = false; self.wbManual = false
        self.aeAfLocked = false; self.pendingFocusLock = false
        self.observeFocus(dev)

        // Preview size from the active format aspect, capped by quality.
        let dims = CMVideoFormatDescriptionGetDimensions(dev.activeFormat.formatDescription)
        let size = CameraSession.previewSize(sensorW: Int(dims.width), sensorH: Int(dims.height), quality: quality)
        self.renderer.configure(width: size.width, height: size.height)

        self.wantsRunning = true
        self.session.startRunning()
        self.hub.send(["type": "state", "state": self.session.isRunning ? "running" : "error",
                       "message": self.session.isRunning ? "" : "session failed to start"])
        completion(.success(size))
      } catch {
        self.teardown()
        completion(.failure(CamError("no_camera", error.localizedDescription)))
      }
    }
  }

  func stop(completion: @escaping () -> Void) {
    queue.async {
      self.teardown()
      self.hub.send(["type": "state", "state": "stopped"])
      completion()
    }
  }

  /// Must run on `queue`.
  private func teardown() {
    wantsRunning = false
    if videoRecorder.isRecording {
      videoRecorder.stop { _ in }
    }
    observations.forEach { $0.invalidate() }
    observations.removeAll()
    if session.isRunning { session.stopRunning() }
    videoOutput.setSampleBufferDelegate(nil, queue: nil)
    audioOutput.setSampleBufferDelegate(nil, queue: nil)
    session.beginConfiguration()
    session.inputs.forEach { session.removeInput($0) }
    session.outputs.forEach { session.removeOutput($0) }
    session.commitConfiguration()
    input = nil; audioInput = nil; device = nil; rotationCoordinator = nil
  }

  static func previewSize(sensorW: Int, sensorH: Int, quality: String) -> (width: Int, height: Int) {
    let capLong: Double, capShort: Double
    switch quality {
    case "low": capLong = 640; capShort = 480
    case "balanced": capLong = 960; capShort = 720
    default: capLong = 1280; capShort = 960
    }
    let longSide = Double(max(sensorW, sensorH)), shortSide = Double(min(sensorW, sensorH))
    let aspect = shortSide / max(longSide, 1)
    var l = capLong, s = l * aspect
    if s > capShort { s = capShort; l = s / aspect }
    l = min(l, longSide); s = min(s, shortSide)
    let w = max(2, Int(s.rounded()) & ~1), h = max(2, Int(l.rounded()) & ~1)
    return (w, h)  // portrait upright: width < height
  }

  // MARK: frames

  func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
    if output === audioOutput {
      videoRecorder.appendAudio(sampleBuffer)
      let now = CACurrentMediaTime()
      if now - lastAudioMeter >= 0.12 {
        lastAudioMeter = now
        if let (db, peak) = CameraSession.audioLevelDb(sampleBuffer) {
          hub.send(["type": "audioLevel", "db": db, "peakDb": peak])
        }
      }
      return
    }
    guard let pb = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
    let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
    renderer.process(pb)
    if videoRecorder.isRecording {
      videoRecorder.appendVideo(pb, pts: pts, renderer: renderer)
    }
    let now = CACurrentMediaTime()
    if now - lastAnalysis >= 0.1 {
      lastAnalysis = now
      if let ev = CameraSession.analysisEvent(pb) { hub.send(ev) }
    }
    if now - lastExposure >= 0.25 {
      lastExposure = now
      if let d = device { hub.send(exposureEvent(d)) }
    }
  }

  private static func audioLevelDb(_ sampleBuffer: CMSampleBuffer) -> (Double, Double)? {
    guard let block = CMSampleBufferGetDataBuffer(sampleBuffer) else { return nil }
    var length = 0
    var dataPtr: UnsafeMutablePointer<Int8>?
    guard CMBlockBufferGetDataPointer(block, atOffset: 0, lengthAtOffsetOut: nil, totalLengthOut: &length, dataPointerOut: &dataPtr) == kCMBlockBufferNoErr,
          let ptr = dataPtr, length >= 2 else { return nil }
    let samples = ptr.withMemoryRebound(to: Int16.self, capacity: length / 2) {
      UnsafeBufferPointer(start: $0, count: length / 2)
    }
    var sumSq = 0.0
    var peak = 0.0
    for s in samples {
      let n = abs(Double(s)) / 32768.0
      sumSq += n * n
      if n > peak { peak = n }
    }
    let rms = (sumSq / Double(max(samples.count, 1))).squareRoot()
    let db = rms > 1e-6 ? max(-60.0, 20.0 * log10(rms)) : -60.0
    let peakDb = peak > 1e-6 ? max(-60.0, 20.0 * log10(peak)) : -60.0
    return (db, peakDb)
  }

  private static func analysisEvent(_ pb: CVPixelBuffer) -> [String: Any]? {
    CVPixelBufferLockBaseAddress(pb, .readOnly)
    defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }
    guard let base = CVPixelBufferGetBaseAddress(pb) else { return nil }
    let w = CVPixelBufferGetWidth(pb), h = CVPixelBufferGetHeight(pb)
    let stride = CVPixelBufferGetBytesPerRow(pb)
    let scale = min(160.0 / Double(w), 213.0 / Double(h), 1.0)
    let aw = max(1, Int(Double(w) * scale)), ah = max(1, Int(Double(h) * scale))
    var luma = [UInt8](repeating: 0, count: aw * ah)
    var rgba = [UInt8](repeating: 255, count: aw * ah * 4)
    let p = base.assumingMemoryBound(to: UInt8.self)
    for y in 0..<ah {
      let sy = min(h - 1, Int((Double(y) + 0.5) / Double(ah) * Double(h)))
      let row = p + sy * stride
      for x in 0..<aw {
        let sx = min(w - 1, Int((Double(x) + 0.5) / Double(aw) * Double(w)))
        let px = row + sx * 4  // BGRA
        let i = (y * aw + x) * 4
        rgba[i] = px[2]; rgba[i+1] = px[1]; rgba[i+2] = px[0]
        luma[y * aw + x] = UInt8((Int(px[0]) * 29 + Int(px[1]) * 150 + Int(px[2]) * 77) >> 8)
      }
    }
    return ["type": "analysis", "width": aw, "height": ah, "luma": FlutterStandardTypedData(bytes: Data(luma)), "rgba": FlutterStandardTypedData(bytes: Data(rgba))]
  }

  private func exposureEvent(_ d: AVCaptureDevice) -> [String: Any] {
    var e: [String: Any] = [
      "type": "exposure", "iso": Double(d.iso), "exposureSeconds": d.exposureDuration.seconds,
      "aperture": Double(d.lensAperture), "lensPosition": Double(d.lensPosition),
    ]
    if let k = CameraSession.kelvin(d) { e["kelvin"] = k }
    return e
  }

  static func clampGains(_ g: AVCaptureDevice.WhiteBalanceGains, _ d: AVCaptureDevice) -> AVCaptureDevice.WhiteBalanceGains {
    let mx = d.maxWhiteBalanceGain
    return AVCaptureDevice.WhiteBalanceGains(
      redGain: max(1, min(mx, g.redGain)), greenGain: max(1, min(mx, g.greenGain)), blueGain: max(1, min(mx, g.blueGain)))
  }

  static func kelvin(_ d: AVCaptureDevice) -> Double? {
    let g = clampGains(d.deviceWhiteBalanceGains, d)
    let t = d.temperatureAndTintValues(for: g)
    return t.temperature.isFinite && t.temperature > 0 ? Double(t.temperature) : nil
  }

  // MARK: controls

  func setControls(_ a: [String: Any], completion: @escaping (Result<[String: Any], CamError>) -> Void) {
    queue.async {
      guard let d = self.device else { return completion(.failure(CamError("no_camera", "Camera not started"))) }
      func num(_ k: String) -> Double? { (a[k] as? NSNumber)?.doubleValue }
      var applied: [String: Any] = [:]
      do {
        try d.lockForConfiguration()
        defer { d.unlockForConfiguration() }
        let fmt = d.activeFormat

        // Exposure
        let wasManualExposure = self.exposureManual
        if let m = a["exposureMode"] as? String { self.exposureManual = (m == "manual") && d.isExposureModeSupported(.custom) }
        if !wasManualExposure && self.exposureManual {
          self.manualISO = max(fmt.minISO, min(fmt.maxISO, d.iso))
          let curS = max(fmt.minExposureDuration.seconds, min(fmt.maxExposureDuration.seconds, d.exposureDuration.seconds))
          self.manualDuration = CMTime(seconds: curS, preferredTimescale: 1_000_000_000)
        }
        if let iso = num("iso") { self.manualISO = max(fmt.minISO, min(fmt.maxISO, Float(iso))) }
        if let ns = num("exposureNs") {
          let lo = fmt.minExposureDuration.seconds, hi = fmt.maxExposureDuration.seconds
          let s = max(lo, min(hi, ns / 1e9))
          self.manualDuration = CMTime(seconds: s, preferredTimescale: 1_000_000_000)
        }
        if a["exposureMode"] != nil || a["iso"] != nil || a["exposureNs"] != nil {
          if self.exposureManual {
            self.manualISO = max(fmt.minISO, min(fmt.maxISO, self.manualISO))
            let clampedS = max(fmt.minExposureDuration.seconds, min(fmt.maxExposureDuration.seconds, self.manualDuration.seconds))
            self.manualDuration = CMTime(seconds: clampedS, preferredTimescale: 1_000_000_000)
            d.setExposureModeCustom(duration: self.manualDuration, iso: self.manualISO, completionHandler: nil)
            applied["iso"] = Double(self.manualISO)
            applied["exposureNs"] = Int(self.manualDuration.seconds * 1e9)
          } else {
            let mode: AVCaptureDevice.ExposureMode = self.aeAfLocked ? .locked : .continuousAutoExposure
            if d.isExposureModeSupported(mode) { d.exposureMode = mode }
          }
          applied["exposureMode"] = self.exposureManual ? "manual" : "auto"
        }
        if let b = num("exposureBias") {
          let v = max(d.minExposureTargetBias, min(d.maxExposureTargetBias, Float(b)))
          d.setExposureTargetBias(v, completionHandler: nil)
          applied["exposureBias"] = Double(v)
        }

        // Focus
        if let m = a["focusMode"] as? String {
          self.focusManual = (m == "manual") && d.isLockingFocusWithCustomLensPositionSupported
        }
        if let f = num("focusDistance") { self.manualLens = Float(max(0, min(1, f))) }
        if a["focusMode"] != nil || a["focusDistance"] != nil {
          if self.focusManual {
            d.setFocusModeLocked(lensPosition: self.manualLens, completionHandler: nil)
            applied["focusDistance"] = Double(self.manualLens)
          } else {
            let mode: AVCaptureDevice.FocusMode = self.aeAfLocked ? .locked : .continuousAutoFocus
            if d.isFocusModeSupported(mode) { d.focusMode = mode }
          }
          applied["focusMode"] = self.focusManual ? "manual" : "auto"
        }

        // White balance
        if let m = a["wbMode"] as? String {
          self.wbManual = (m == "manual") && d.isLockingWhiteBalanceWithCustomDeviceGainsSupported
        }
        if let k = num("kelvin") { self.manualKelvin = Float(max(2000, min(10000, k))) }
        if let t = num("tint") { self.manualTint = Float(max(-100, min(100, t))) }
        if a["wbMode"] != nil || a["kelvin"] != nil || a["tint"] != nil {
          if self.wbManual {
            let tt = AVCaptureDevice.WhiteBalanceTemperatureAndTintValues(temperature: self.manualKelvin, tint: self.manualTint)
            let g = CameraSession.clampGains(d.deviceWhiteBalanceGains(for: tt), d)
            d.setWhiteBalanceModeLocked(with: g, completionHandler: nil)
            applied["kelvin"] = Double(self.manualKelvin)
            applied["tint"] = Double(self.manualTint)
          } else {
            let mode: AVCaptureDevice.WhiteBalanceMode = self.aeAfLocked ? .locked : .continuousAutoWhiteBalance
            if d.isWhiteBalanceModeSupported(mode) { d.whiteBalanceMode = mode }
          }
          applied["wbMode"] = self.wbManual ? "manual" : "auto"
        }

        // Zoom
        if let z = num("zoom") {
          let mn = max(0.5, Double(d.minAvailableVideoZoomFactor))
          let mx = min(10.0, Double(fmt.videoMaxZoomFactor))
          let v = max(mn, min(mx, z))
          d.videoZoomFactor = CGFloat(v)
          applied["zoom"] = v
        }
      } catch {
        return completion(.failure(CamError("capture_failed", error.localizedDescription)))
      }
      completion(.success(applied))
    }
  }

  func tapToFocus(x: Double, y: Double, lock: Bool) {
    queue.async {
      guard let d = self.device else { return }
      let cx = max(0, min(1, x)), cy = max(0, min(1, y))
      // Upright preview coords -> sensor (landscape-right) coords.
      let p = d.position == .front ? CGPoint(x: cy, y: cx) : CGPoint(x: cy, y: 1 - cx)
      do {
        try d.lockForConfiguration()
        defer { d.unlockForConfiguration() }
        var any = false
        if d.isFocusPointOfInterestSupported && d.isFocusModeSupported(.autoFocus) && !self.focusManual {
          d.focusPointOfInterest = p; d.focusMode = .autoFocus; any = true
        }
        if d.isExposurePointOfInterestSupported && !self.exposureManual {
          d.exposurePointOfInterest = p
          if d.isExposureModeSupported(.autoExpose) { d.exposureMode = .autoExpose }
          any = true
        }
        self.aeAfLocked = false
        self.pendingFocusLock = lock && any
        self.hub.send(["type": "focus", "state": any ? "searching" : "failed"])
        if any && !d.isFocusPointOfInterestSupported { self.finishFocus(d) }
      } catch {
        self.hub.send(["type": "focus", "state": "failed"])
      }
    }
  }

  func setAeAfLock(_ lock: Bool) {
    queue.async {
      guard let d = self.device else { return }
      do {
        try d.lockForConfiguration()
        defer { d.unlockForConfiguration() }
        self.aeAfLocked = lock
        self.pendingFocusLock = false
        if lock {
          if !self.focusManual, d.isFocusModeSupported(.locked) { d.focusMode = .locked }
          if !self.exposureManual, d.isExposureModeSupported(.locked) { d.exposureMode = .locked }
          if !self.wbManual, d.isWhiteBalanceModeSupported(.locked) { d.whiteBalanceMode = .locked }
          self.hub.send(["type": "focus", "state": "locked"])
        } else {
          if !self.focusManual, d.isFocusModeSupported(.continuousAutoFocus) { d.focusMode = .continuousAutoFocus }
          if !self.exposureManual, d.isExposureModeSupported(.continuousAutoExposure) { d.exposureMode = .continuousAutoExposure }
          if !self.wbManual, d.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) { d.whiteBalanceMode = .continuousAutoWhiteBalance }
          self.hub.send(["type": "focus", "state": "focused"])
        }
      } catch {}
    }
  }

  private func observeFocus(_ d: AVCaptureDevice) {
    observations.append(d.observe(\.isAdjustingFocus, options: [.new]) { [weak self] dev, change in
      guard let self = self else { return }
      self.queue.async {
        if change.newValue == true {
          self.hub.send(["type": "focus", "state": "searching"])
        } else {
          self.finishFocus(dev)
        }
      }
    })
  }

  /// Session queue.
  private func finishFocus(_ d: AVCaptureDevice) {
    if pendingFocusLock {
      pendingFocusLock = false
      do {
        try d.lockForConfiguration()
        if !focusManual, d.isFocusModeSupported(.locked) { d.focusMode = .locked }
        if !exposureManual, d.isExposureModeSupported(.locked) { d.exposureMode = .locked }
        d.unlockForConfiguration()
        aeAfLocked = true
        hub.send(["type": "focus", "state": "locked"])
        return
      } catch {}
    }
    hub.send(["type": "focus", "state": "focused"])
  }

  // MARK: capture

  func capture(_ req: CaptureRequest, completion: @escaping (Result<[String: Any], CamError>) -> Void) {
    queue.async {
      guard let d = self.device, self.session.isRunning else {
        return completion(.failure(CamError("capture_failed", "Camera not running")))
      }
      // Sample orientation at shutter time.
      var angle: CGFloat = 90
      if let c = self.rotationCoordinator { angle = c.videoRotationAngleForHorizonLevelCapture }
      let kelvin = CameraSession.kelvin(d)
      self.photoCapture.capture(request: req, device: d, output: self.photoOutput,
                                rotationAngle: angle, kelvin: kelvin, completion: completion)
    }
  }

  // MARK: video & torch

  func setTorch(_ on: Bool) {
    queue.async {
      guard let d = self.device, d.hasTorch else { return }
      do {
        try d.lockForConfiguration()
        if on && d.isTorchModeSupported(.on) {
          try d.setTorchModeOn(level: AVCaptureDevice.maxAvailableTorchLevel)
        } else if d.isTorchModeSupported(.off) {
          d.torchMode = .off
        }
        d.unlockForConfiguration()
      } catch {}
    }
  }

  func setVideoStabilization(_ mode: String) {
    queue.async {
      guard let conn = self.videoOutput.connection(with: .video),
            conn.isVideoStabilizationSupported else { return }
      switch mode {
      case "cinematic":
        conn.preferredVideoStabilizationMode = .cinematic
      case "standard":
        conn.preferredVideoStabilizationMode = .standard
      default:
        conn.preferredVideoStabilizationMode = .off
      }
    }
  }

  func startVideoRecording(outPath: String, width: Int, height: Int, fps: Int,
                           codec: String, audio: Bool, stabilization: String,
                           completion: @escaping (Result<[String: Any], CamError>) -> Void) {
    queue.async {
      guard let d = self.device, self.session.isRunning else {
        return completion(.failure(CamError("no_camera", "Camera not running")))
      }
      guard !self.videoRecorder.isRecording else {
        return completion(.failure(CamError("already_recording", "Already recording")))
      }

      // Apply requested frame rate where supported by active format
      do {
        try d.lockForConfiguration()
        let desired = Double(fps)
        let supported = d.activeFormat.videoSupportedFrameRateRanges.contains {
          desired >= $0.minFrameRate - 0.1 && desired <= $0.maxFrameRate + 0.1
        }
        if supported {
          let dur = CMTime(value: 1, timescale: CMTimeScale(fps))
          d.activeVideoMinFrameDuration = dur
          d.activeVideoMaxFrameDuration = dur
        }
        d.unlockForConfiguration()
      } catch {}

      if let conn = self.videoOutput.connection(with: .video), conn.isVideoStabilizationSupported {
        switch stabilization {
        case "cinematic": conn.preferredVideoStabilizationMode = .cinematic
        case "standard": conn.preferredVideoStabilizationMode = .standard
        default: conn.preferredVideoStabilizationMode = .off
        }
      }

      var micAttached = false
      if audio && AVCaptureDevice.authorizationStatus(for: .audio) == .authorized {
        if self.audioInput == nil, let mic = AVCaptureDevice.default(for: .audio),
           let aIn = try? AVCaptureDeviceInput(device: mic) {
          self.session.beginConfiguration()
          if self.session.canAddInput(aIn) {
            self.session.addInput(aIn)
            self.audioInput = aIn
          }
          if !self.session.outputs.contains(self.audioOutput) && self.session.canAddOutput(self.audioOutput) {
            self.audioOutput.setSampleBufferDelegate(self, queue: self.audioQueue)
            self.session.addOutput(self.audioOutput)
          }
          self.session.commitConfiguration()
        }
        micAttached = (self.audioInput != nil)
      }

      do {
        try self.videoRecorder.start(
          outPath: outPath,
          width: width,
          height: height,
          fps: fps,
          codec: codec,
          audio: micAttached
        )
        self.hub.send(["type": "videoStatus", "state": "recording"])
        completion(.success(["ok": true, "audio": micAttached, "fps": fps]))
      } catch let e as CamError {
        completion(.failure(e))
      } catch {
        completion(.failure(CamError("video_init_failed", error.localizedDescription)))
      }
    }
  }

  func stopVideoRecording(completion: @escaping (Result<[String: Any], CamError>) -> Void) {
    videoRecorder.stop { [weak self] res in
      self?.queue.async {
        if let self = self {
          if let aIn = self.audioInput {
            self.session.beginConfiguration()
            self.audioOutput.setSampleBufferDelegate(nil, queue: nil)
            self.session.removeInput(aIn)
            self.session.removeOutput(self.audioOutput)
            self.session.commitConfiguration()
            self.audioInput = nil
          }
          self.hub.send(["type": "videoStatus", "state": "stopped"])
        }
        completion(res)
      }
    }
  }
}
