import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// ImageIO decode (EXIF orientation applied physically) and encode (EXIF copy).
enum ImageCodec {
  static let srgb = CGColorSpace(name: CGColorSpace.sRGB)!

  static func decodeUpright(path: String, maxDimension: Int?) -> Result<[String: Any], CamError> {
    guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil) else {
      return .failure(CamError("io_error", "Cannot open image"))
    }
    var maxPx = maxDimension ?? 0
    if maxPx <= 0 {
      let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any]
      let w = props?[kCGImagePropertyPixelWidth] as? Int ?? 0
      let h = props?[kCGImagePropertyPixelHeight] as? Int ?? 0
      maxPx = max(w, h)
    }
    guard maxPx > 0 else { return .failure(CamError("io_error", "Unknown image size")) }
    let opts: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: maxPx,
      kCGImageSourceShouldCacheImmediately: true,
    ]
    guard let img = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else {
      return .failure(CamError("io_error", "Decode failed"))
    }
    let w = img.width, h = img.height
    var buf = Data(count: w * h * 4)
    let ok: Bool = buf.withUnsafeMutableBytes { (p: UnsafeMutableRawBufferPointer) -> Bool in
      guard let ctx = CGContext(
        data: p.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: srgb,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
      ctx.interpolationQuality = .high
      ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))  // opaque photo: premultiplied == straight
      return true
    }
    guard ok else { return .failure(CamError("io_error", "Cannot allocate bitmap")) }
    let out = NSTemporaryDirectory() + "still_dec_\(UUID().uuidString).rgba"
    do {
      try buf.write(to: URL(fileURLWithPath: out), options: .atomic)
    } catch {
      return .failure(PhotoCapture.mapIO(error))
    }
    return .success(["rawPath": out, "width": w, "height": h])
  }

  static func encode(rawPath: String, width: Int, height: Int, heif: Bool, quality: Double,
                     exifSourcePath: String?, outPath: String, software: String) -> Result<[String: Any], CamError> {
    guard width > 0, height > 0 else { return .failure(CamError("invalid_args", "bad size")) }
    guard let data = try? Data(contentsOf: URL(fileURLWithPath: rawPath), options: .alwaysMapped),
          data.count >= width * height * 4,
          let provider = CGDataProvider(data: data as CFData),
          let img = CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
            space: srgb, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    else { return .failure(CamError("io_error", "Cannot read raw pixel file")) }

    var exif: [String: Any] = [:]
    var tiff: [String: Any] = [:]
    var exifAux: [String: Any]?
    if let sp = exifSourcePath,
       let s = CGImageSourceCreateWithURL(URL(fileURLWithPath: sp) as CFURL, nil),
       let props = CGImageSourceCopyPropertiesAtIndex(s, 0, nil) as? [String: Any] {
      exif = props[kCGImagePropertyExifDictionary as String] as? [String: Any] ?? [:]
      tiff = props[kCGImagePropertyTIFFDictionary as String] as? [String: Any] ?? [:]
      exifAux = props[kCGImagePropertyExifAuxDictionary as String] as? [String: Any]
    }
    exif[kCGImagePropertyExifPixelXDimension as String] = width
    exif[kCGImagePropertyExifPixelYDimension as String] = height
    exif[kCGImagePropertyExifColorSpace as String] = 1  // sRGB
    tiff[kCGImagePropertyTIFFOrientation as String] = 1
    tiff[kCGImagePropertyTIFFSoftware as String] = software

    var props: [String: Any] = [
      kCGImagePropertyOrientation as String: 1,
      kCGImagePropertyExifDictionary as String: exif,
      kCGImagePropertyTIFFDictionary as String: tiff,
      kCGImageDestinationLossyCompressionQuality as String: max(0.01, min(1.0, quality)),
    ]
    if let aux = exifAux { props[kCGImagePropertyExifAuxDictionary as String] = aux }

    let type = (heif ? UTType.heic : UTType.jpeg).identifier as CFString
    let url = URL(fileURLWithPath: outPath)
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, type, 1, nil) else {
      return .failure(CamError("unsupported", heif ? "HEIF encoding unavailable" : "JPEG encoder unavailable"))
    }
    CGImageDestinationAddImage(dest, img, props as CFDictionary)
    guard CGImageDestinationFinalize(dest) else {
      try? FileManager.default.removeItem(at: url)
      return .failure(CamError("io_error", "Encoding failed (storage full or encoder error)"))
    }
    return .success(["path": outPath])
  }
}
