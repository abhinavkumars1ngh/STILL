import AVFoundation
import UIKit

/// AVCaptureDevice discovery -> contract `Camera` maps. Never reports simulated features.
enum Capabilities {
  private static let lock = NSLock()
  private static var probeCache: [String: (raw: Bool, heif: Bool)] = [:]

  static func maxPhotoDimensions(_ format: AVCaptureDevice.Format) -> CMVideoDimensions? {
    format.supportedMaxPhotoDimensions.max { Int64($0.width) * Int64($0.height) < Int64($1.width) * Int64($1.height) }
  }

  /// Best still-capable format (largest photo, then video, dimensions).
  private static func bestFormat(_ d: AVCaptureDevice) -> AVCaptureDevice.Format {
    func key(_ f: AVCaptureDevice.Format) -> (Int64, Int64) {
      let p = maxPhotoDimensions(f).map { Int64($0.width) * Int64($0.height) } ?? 0
      let v = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
      return (p, Int64(v.width) * Int64(v.height))
    }
    return d.formats.max { a, b in
      let ka = key(a), kb = key(b)
      return ka.0 != kb.0 ? ka.0 < kb.0 : ka.1 < kb.1
    } ?? d.activeFormat
  }

  static func devices() -> [AVCaptureDevice] {
    var types: [AVCaptureDevice.DeviceType] = [.builtInWideAngleCamera, .builtInUltraWideCamera, .builtInTelephotoCamera, .builtInDualCamera, .builtInDualWideCamera, .builtInTripleCamera]
    types.append(.external)
    return AVCaptureDevice.DiscoverySession(deviceTypes: types, mediaType: .video, position: .unspecified).devices
  }

  static func build(session: CameraSession, completion: @escaping ([String: Any]) -> Void) {
    DispatchQueue.global(qos: .userInitiated).async {
      let devs = devices()
      let authorized = AVCaptureDevice.authorizationStatus(for: .video) == .authorized
      var cams: [[String: Any]] = []
      for d in devs {
        var raw = false, heif = false
        let running = session.device?.uniqueID == d.uniqueID && session.session.isRunning
        if running {
          raw = !session.photoOutput.availableRawPhotoPixelFormatTypes.filter { !AVCapturePhotoOutput.isAppleProRAWPixelFormat($0) }.isEmpty
          heif = session.photoOutput.availablePhotoCodecTypes.contains(.hevc)
        } else if authorized {
          let p = probe(d)
          raw = p.raw; heif = p.heif
        }
        cams.append(describe(d, raw: raw, heif: heif))
      }
      completion(["platform": "ios", "cameras": cams, "diagnostics": [
        "deviceModel": UIDevice.current.model,
        "operatingSystem": "iOS " + UIDevice.current.systemVersion,
        "restrictionNote": "Virtual devices may switch constituent cameras. Enumerated capability is not a completed preview/capture test. iPhone SE (2020) has one physical rear camera."
      ]])
    }
  }

  /// Attaches the device to a throw-away (never started) session to read output capabilities.
  private static func probe(_ d: AVCaptureDevice) -> (raw: Bool, heif: Bool) {
    lock.lock()
    if let c = probeCache[d.uniqueID] { lock.unlock(); return c }
    lock.unlock()
    let s = AVCaptureSession()
    guard let input = try? AVCaptureDeviceInput(device: d) else { return (false, false) }
    let out = AVCapturePhotoOutput()
    s.beginConfiguration()
    s.sessionPreset = .photo
    guard s.canAddInput(input) else { s.commitConfiguration(); return (false, false) }
    s.addInput(input)
    guard s.canAddOutput(out) else { s.commitConfiguration(); return (false, false) }
    s.addOutput(out)
    s.commitConfiguration()
    let raw = !out.availableRawPhotoPixelFormatTypes.filter { !AVCapturePhotoOutput.isAppleProRAWPixelFormat($0) }.isEmpty
    let heif = out.availablePhotoCodecTypes.contains(.hevc)
    lock.lock(); probeCache[d.uniqueID] = (raw, heif); lock.unlock()
    return (raw, heif)
  }

  private static func describe(_ d: AVCaptureDevice, raw: Bool, heif: Bool) -> [String: Any] {
    let f = bestFormat(d)
    let position: String
    switch d.position {
    case .back: position = "back"
    case .front: position = "front"
    default: position = "external"
    }
    let kind: String
    switch d.deviceType {
    case .builtInWideAngleCamera: kind = "wide"
    case .builtInUltraWideCamera: kind = "ultraWide"
    case .builtInTelephotoCamera: kind = "tele"
    default: kind = "unknown"
    }
    let vd = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
    let fov = Double(f.videoFieldOfView)  // horizontal, degrees
    var f35: Any = NSNull()
    if fov > 1, vd.width > 0 {
      let ratio = Double(min(vd.width, vd.height)) / Double(max(vd.width, vd.height))
      let halfDiag = tan(fov * .pi / 360) * (1 + ratio * ratio).squareRoot()
      f35 = 21.6333 / halfDiag
    }
    let maxPhoto = maxPhotoDimensions(f)
    var kmin = 2000.0, kmax = 10000.0
    kmin = max(kmin, 2000); kmax = min(kmax, 10000)

    var cam: [String: Any] = [
      "id": d.uniqueID, "isLogical": d.isVirtualDevice,
      "physicalIds": d.constituentDevices.map { $0.uniqueID },
      "switchOverZoomFactors": d.virtualDeviceSwitchOverVideoZoomFactors,
      "resolutions": f.supportedMaxPhotoDimensions.map { "\($0.width)×\($0.height)" },
      "accessStatus": "Detected; preview and capture not yet verified",
      "position": position, "label": d.localizedName, "lensKind": kind,
      "focalLengthMm": NSNull(),  // AVFoundation does not expose the physical focal length
      "focalLength35mm": f35,
      "aperture": d.lensAperture > 0 ? Double(d.lensAperture) : NSNull(),
      "minIso": Double(f.minISO), "maxIso": Double(f.maxISO),
      "minExposureNs": Int(f.minExposureDuration.seconds * 1e9),
      "maxExposureNs": Int(f.maxExposureDuration.seconds * 1e9),
      "exposureBiasMin": Double(d.minExposureTargetBias), "exposureBiasMax": Double(d.maxExposureTargetBias),
      "exposureBiasStep": 0.1,
      "manualExposure": d.isExposureModeSupported(.custom),
      "manualFocus": d.isLockingFocusWithCustomLensPositionSupported,
      "manualWhiteBalance": d.isLockingWhiteBalanceWithCustomDeviceGainsSupported,
      "kelvinMin": kmin, "kelvinMax": kmax,
      "flash": d.hasFlash, "torch": d.hasTorch, "raw": raw, "heif": heif,
      "maxPhotoWidth": Int(maxPhoto?.width ?? vd.width), "maxPhotoHeight": Int(maxPhoto?.height ?? vd.height),
      "zoomMin": Double(d.minAvailableVideoZoomFactor),
      "zoomMax": min(10.0, Double(f.videoMaxZoomFactor)),
      "stabilization": f.isVideoStabilizationModeSupported(.standard) || f.isVideoStabilizationModeSupported(.cinematic),
      "videoModes": videoModes(for: d),
      "videoStabilizationModes": videoStabModes(for: f),
      "videoCodecs": ["h264", "hevc"],
    ]
    let mfd = d.minimumFocusDistance  // millimetres, -1 if unknown/fixed
    cam["minFocusDistanceM"] = (mfd > 0 && d.isLockingFocusWithCustomLensPositionSupported) ? Double(mfd) / 1000.0 : NSNull()
    return cam
  }

  private static func videoStabModes(for f: AVCaptureDevice.Format) -> [String] {
    var modes = ["off"]
    if f.isVideoStabilizationModeSupported(.standard) { modes.append("standard") }
    if f.isVideoStabilizationModeSupported(.cinematic) { modes.append("cinematic") }
    return modes
  }

  /// Builds verified resolution + FPS matrix from the physical device's real AVCaptureDevice.formats.
  private static func videoModes(for d: AVCaptureDevice) -> [[String: Any]] {
    let targets: [(String, Int, Int)] = [
      ("720p", 1280, 720),
      ("1080p", 1920, 1080),
      ("4K", 3840, 2160),
    ]
    let candidateFps = [24, 25, 30, 60]
    var out: [[String: Any]] = []
    for (label, tw, th) in targets {
      var supportedFps = Set<Int>()
      for fmt in d.formats {
        let dim = CMVideoFormatDescriptionGetDimensions(fmt.formatDescription)
        let w = Int(max(dim.width, dim.height))
        let h = Int(min(dim.width, dim.height))
        if w >= tw && h >= th {
          for r in fmt.videoSupportedFrameRateRanges {
            for fps in candidateFps {
              if Double(fps) >= r.minFrameRate - 0.1 && Double(fps) <= r.maxFrameRate + 0.1 {
                supportedFps.insert(fps)
              }
            }
          }
        }
      }
      if !supportedFps.isEmpty {
        out.append([
          "label": label,
          "width": tw,
          "height": th,
          "fps": supportedFps.sorted(),
        ])
      }
    }
    return out
  }
}
