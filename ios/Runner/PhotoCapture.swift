import AVFoundation
import ImageIO
import UIKit

struct CaptureRequest {
  let dir: String
  let heif: Bool
  let raw: Bool
  let flash: String
  let mirrorFront: Bool
  let quality: Double
}

/// AVCapturePhotoOutput wrapper. One capture in flight at a time.
final class PhotoCapture {
  private let lock = NSLock()
  private var inFlight: PhotoDelegate?

  func capture(request: CaptureRequest, device: AVCaptureDevice, output: AVCapturePhotoOutput,
               rotationAngle: CGFloat, kelvin: Double?,
               completion: @escaping (Result<[String: Any], CamError>) -> Void) {
    lock.lock()
    if inFlight != nil {
      lock.unlock()
      return completion(.failure(CamError("capture_failed", "A capture is already in progress")))
    }
    lock.unlock()

    do {
      try FileManager.default.createDirectory(atPath: request.dir, withIntermediateDirectories: true)
    } catch {
      return completion(.failure(PhotoCapture.mapIO(error)))
    }

    // Format selection (honest fallbacks).
    let useHeif = request.heif && output.availablePhotoCodecTypes.contains(.hevc)
    let codec: AVVideoCodecType = useHeif ? .hevc : .jpeg
    let processed: [String: Any] = [
      AVVideoCodecKey: codec,
      AVVideoCompressionPropertiesKey: [AVVideoQualityKey: max(0.01, min(1.0, request.quality))],
    ]

    var rawFormat: OSType?
    var fallback: String?
    if request.raw {
      if let f = output.availableRawPhotoPixelFormatTypes.first(where: { !AVCapturePhotoOutput.isAppleProRAWPixelFormat($0) }) {
        rawFormat = f
      } else {
        fallback = "Bayer RAW (DNG) is not available for this camera on this device"
      }
    }

    let settings: AVCapturePhotoSettings
    if let rf = rawFormat {
      settings = AVCapturePhotoSettings(rawPixelFormatType: rf, rawFileType: .dng,
                                        processedFormat: processed, processedFileType: useHeif ? .heic : .jpg)
    } else {
      settings = AVCapturePhotoSettings(format: processed)
    }

    // Dimensions: largest supported; Bayer RAW sensors cap at their native raw size, so when RAW is
    // requested prefer the largest size <= 13 MP (48 MP sensors only deliver Bayer RAW binned to 12 MP).
    let supported = device.activeFormat.supportedMaxPhotoDimensions
      .filter { d in
        d.width <= output.maxPhotoDimensions.width && d.height <= output.maxPhotoDimensions.height
      }
    func area(_ d: CMVideoDimensions) -> Int64 { Int64(d.width) * Int64(d.height) }
    var chosen = supported.max(by: { area($0) < area($1) })
    if rawFormat != nil {
      let capped = supported.filter { area($0) <= 13_000_000 }
      if let c = capped.max(by: { area($0) < area($1) }) {
        if let top = chosen, area(top) > area(c) {
          fallback = nil
        }
        chosen = c
      }
    }
    if let c = chosen { settings.maxPhotoDimensions = c }
    settings.photoQualityPrioritization = .quality

    let flashMode: AVCaptureDevice.FlashMode = request.flash == "on" ? .on : (request.flash == "auto" ? .auto : .off)
    if output.supportedFlashModes.contains(flashMode) { settings.flashMode = flashMode }

    if let c = output.connection(with: .video) {
      if c.isVideoRotationAngleSupported(rotationAngle) { c.videoRotationAngle = rotationAngle }
      if c.isVideoMirroringSupported {
        c.automaticallyAdjustsVideoMirroring = false
        c.isVideoMirrored = (device.position == .front) && request.mirrorFront
      }
    }

    let delegate = PhotoDelegate(
      dir: request.dir, heif: useHeif, mirrored: device.position == .front && request.mirrorFront,
      front: device.position == .front, lensName: device.localizedName,
      kelvin: kelvin, rawFallback: fallback, rawRequested: rawFormat != nil) { [weak self] result in
      self?.lock.lock(); self?.inFlight = nil; self?.lock.unlock()
      completion(result)
    }
    lock.lock(); inFlight = delegate; lock.unlock()
    output.capturePhoto(with: settings, delegate: delegate)
  }

  static func mapIO(_ error: Error) -> CamError {
    let ns = error as NSError
    if ns.domain == NSCocoaErrorDomain && ns.code == NSFileWriteOutOfSpaceError { return CamError("storage_full", "Not enough storage") }
    if ns.domain == NSPOSIXErrorDomain && ns.code == Int(ENOSPC) { return CamError("storage_full", "Not enough storage") }
    return CamError("io_error", error.localizedDescription)
  }
}

private final class PhotoDelegate: NSObject, AVCapturePhotoCaptureDelegate {
  private let dir: String
  private let heif: Bool
  private let mirrored: Bool
  private let front: Bool
  private let lensName: String
  private let kelvin: Double?
  private var rawFallback: String?
  private let rawRequested: Bool
  private let done: (Result<[String: Any], CamError>) -> Void

  private var originalPath: String?
  private var rawPath: String?
  private var metadata: [String: Any] = [:]
  private var failure: CamError?
  private let date = Date()

  init(dir: String, heif: Bool, mirrored: Bool, front: Bool, lensName: String, kelvin: Double?,
       rawFallback: String?, rawRequested: Bool, done: @escaping (Result<[String: Any], CamError>) -> Void) {
    self.dir = dir; self.heif = heif; self.mirrored = mirrored; self.front = front
    self.lensName = lensName; self.kelvin = kelvin; self.rawFallback = rawFallback
    self.rawRequested = rawRequested; self.done = done
  }

  private func stamp() -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = "yyyyMMdd_HHmmss_SSS"
    return f.string(from: date)
  }

  func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
    if let error = error {
      failure = CamError("capture_failed", error.localizedDescription)
      return
    }
    guard let data = photo.fileDataRepresentation() else {
      failure = CamError("capture_failed", "No image data")
      return
    }
    let isRaw = photo.isRawPhoto
    let ext = isRaw ? "dng" : (heif ? "heic" : "jpg")
    let path = (dir as NSString).appendingPathComponent("STILL_\(stamp()).\(ext)")
    do {
      try data.write(to: URL(fileURLWithPath: path), options: .atomic)
    } catch {
      failure = PhotoCapture.mapIO(error)
      return
    }
    if isRaw {
      rawPath = path
    } else {
      originalPath = path
      metadata = photo.metadata
    }
  }

  func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: Error?) {
    if failure == nil, let error = error { failure = CamError("capture_failed", error.localizedDescription) }
    if let f = failure {
      // Clean partial files.
      if let p = originalPath { try? FileManager.default.removeItem(atPath: p) }
      if let p = rawPath { try? FileManager.default.removeItem(atPath: p) }
      return done(.failure(f))
    }
    guard let original = originalPath else { return done(.failure(CamError("capture_failed", "No photo produced"))) }
    if rawRequested && rawPath == nil && rawFallback == nil {
      rawFallback = "RAW file was not delivered by the camera"
    }

    // File properties (stored pixel dims and orientation).
    var width = 0, height = 0, orientation = 1
    if let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: original) as CFURL, nil),
       let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] {
      width = (props[kCGImagePropertyPixelWidth] as? Int) ?? 0
      height = (props[kCGImagePropertyPixelHeight] as? Int) ?? 0
      orientation = (props[kCGImagePropertyOrientation] as? Int) ?? 1
    }
    let exif = metadata[kCGImagePropertyExifDictionary as String] as? [String: Any] ?? [:]
    let tiff = metadata[kCGImagePropertyTIFFDictionary as String] as? [String: Any] ?? [:]
    func d(_ k: CFString) -> Double? { (exif[k as String] as? NSNumber)?.doubleValue }

    let iso = (exif[kCGImagePropertyExifISOSpeedRatings as String] as? [NSNumber])?.first?.doubleValue
    let flashBits = (exif[kCGImagePropertyExifFlash as String] as? NSNumber)?.intValue ?? 0

    let iso8601 = ISO8601DateFormatter()
    iso8601.timeZone = TimeZone.current
    iso8601.formatOptions = [.withInternetDateTime]

    var meta: [String: Any] = [
      "flashFired": (flashBits & 1) == 1,
      "make": (tiff[kCGImagePropertyTIFFMake as String] as? String) ?? "Apple",
      "model": (tiff[kCGImagePropertyTIFFModel as String] as? String) ?? PhotoDelegate.machine(),
      "software": (tiff[kCGImagePropertyTIFFSoftware as String] as? String) ?? "iOS \(UIDevice.current.systemVersion)",
      "camera": front ? "front" : "back",
      "dateTimeOriginal": iso8601.string(from: date),
      "exifOrientation": orientation,
      "mirrored": mirrored,
      "lens": (exif[kCGImagePropertyExifLensModel as String] as? String) ?? lensName,
    ]
    if let v = iso { meta["iso"] = v }
    if let v = d(kCGImagePropertyExifExposureTime) { meta["exposureSeconds"] = v }
    if let v = d(kCGImagePropertyExifFocalLength) { meta["focalLengthMm"] = v }
    if let v = d(kCGImagePropertyExifFocalLenIn35mmFilm) { meta["focalLength35mm"] = v }
    if let v = d(kCGImagePropertyExifFNumber) { meta["aperture"] = v }
    if let v = d(kCGImagePropertyExifExposureBiasValue) { meta["exposureBias"] = v }
    if let k = kelvin { meta["whiteBalanceKelvin"] = k }

    var result: [String: Any] = [
      "originalPath": original, "width": width, "height": height,
      "format": heif ? "heif" : "jpeg", "meta": meta,
    ]
    if let r = rawPath { result["rawPath"] = r }
    if let f = rawFallback { result["rawFallbackReason"] = f }
    done(.success(result))
  }

  static func machine() -> String {
    var info = utsname()
    uname(&info)
    return withUnsafePointer(to: &info.machine) {
      $0.withMemoryRebound(to: CChar.self, capacity: Int(_SYS_NAMELEN)) { String(cString: $0) }
    }
  }
}
