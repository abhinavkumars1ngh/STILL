import CoreImage
import CoreVideo
import Flutter
import Metal

/// FlutterTexture exposing the most recently rendered preview frame.
final class StillTexture: NSObject, FlutterTexture {
  private let lock = NSLock()
  private var buffer: CVPixelBuffer?

  func set(_ b: CVPixelBuffer?) {
    lock.lock(); buffer = b; lock.unlock()
  }

  func copyPixelBuffer() -> Unmanaged<CVPixelBuffer>? {
    lock.lock(); defer { lock.unlock() }
    guard let b = buffer else { return nil }
    return Unmanaged.passRetained(b)
  }
}

/// Camera frame -> 3D LUT (CIColorCubeWithColorSpace, trilinear) -> vignette -> BGRA pixel buffer.
/// All colour maths happens on encoded sRGB values (working colour space = sRGB, non-linear).
final class LutRenderer {
  let texture = StillTexture()
  var onFrame: (() -> Void)?

  private let ciContext: CIContext
  private let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
  private let lock = NSLock()

  private var pool: CVPixelBufferPool?
  private var outW = 0
  private var outH = 0

  private var cubeData: Data?
  private var cubeSize = 0
  private var enabled = false
  private var vignette: Float = 0
  private var feather: Float = 0
  private var mask: CIImage?

  private static let maskRes = 256

  init() {
    let opts: [CIContextOption: Any] = [
      .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
      .outputColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
      .cacheIntermediates: false,
    ]
    if let dev = MTLCreateSystemDefaultDevice() {
      ciContext = CIContext(mtlDevice: dev, options: opts)
    } else {
      ciContext = CIContext(options: opts)
    }
  }

  /// Allocates the output pool (upright preview size).
  func configure(width: Int, height: Int) {
    lock.lock(); defer { lock.unlock() }
    outW = width; outH = height
    let attrs: [CFString: Any] = [
      kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA,
      kCVPixelBufferWidthKey: width,
      kCVPixelBufferHeightKey: height,
      kCVPixelBufferIOSurfacePropertiesKey: [String: Any](),
      kCVPixelBufferMetalCompatibilityKey: true,
    ]
    var p: CVPixelBufferPool?
    CVPixelBufferPoolCreate(nil, [kCVPixelBufferPoolMinimumBufferCountKey: 3] as CFDictionary, attrs as CFDictionary, &p)
    pool = p
  }

  func reset() {
    lock.lock()
    pool = nil; outW = 0; outH = 0
    lock.unlock()
    texture.set(nil)
    ciContext.clearCaches()
  }

  func setLut(size: Int, data: Data, vignette: Float, feather: Float, enabled: Bool) {
    // RGBA8 -> premultiplied float RGBA (alpha is 1 so identical), r fastest.
    var floats = [Float](repeating: 1, count: size * size * size * 4)
    data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
      let src = raw.bindMemory(to: UInt8.self)
      var i = 0
      while i < floats.count {
        floats[i] = Float(src[i]) / 255
        floats[i + 1] = Float(src[i + 1]) / 255
        floats[i + 2] = Float(src[i + 2]) / 255
        floats[i + 3] = 1
        i += 4
      }
    }
    let cube = floats.withUnsafeBufferPointer { Data(buffer: $0) }
    let v = max(0, min(1, vignette)), f = max(0, min(1, feather))
    let m = v > 0.0005 ? LutRenderer.buildMask(vignette: v, feather: f) : nil
    lock.lock()
    cubeData = cube; cubeSize = size; self.enabled = enabled
    self.vignette = v; self.feather = f; mask = m
    lock.unlock()
  }

  /// gain = 1 - vignette * smoothstep(...), per contract; stored as RGBA8 gain image.
  private static func buildMask(vignette: Float, feather: Float) -> CIImage {
    let n = maskRes
    var px = [UInt8](repeating: 255, count: n * n * 4)
    let edge0 = 0.9 * (1 - feather)
    let denom = max(1 - edge0, 1e-6)
    let invSqrt2: Float = 1 / Float(2.0).squareRoot()
    for j in 0..<n {
      let y = ((Float(j) + 0.5) / Float(n) - 0.5) * 2
      for i in 0..<n {
        let x = ((Float(i) + 0.5) / Float(n) - 0.5) * 2
        let r = (x * x + y * y).squareRoot() * invSqrt2
        let t = max(0, min(1, (r - edge0) / denom))
        let s = t * t * (3 - 2 * t)
        let gain = 1 - vignette * s
        let b = UInt8(max(0, min(255, (gain * 255).rounded())))
        let o = (j * n + i) * 4
        px[o] = b; px[o + 1] = b; px[o + 2] = b; px[o + 3] = 255
      }
    }
    let data = Data(px)
    return CIImage(bitmapData: data, bytesPerRow: n * 4, size: CGSize(width: n, height: n),
                   format: .RGBA8, colorSpace: nil)
  }

  /// Renders one camera frame (already upright). Called on the video queue.
  func process(_ src: CVPixelBuffer) {
    lock.lock()
    let pool = self.pool, w = outW, h = outH
    let data = cubeData, size = cubeSize, on = enabled, mask = self.mask
    lock.unlock()
    guard let pool = pool, w > 0, h > 0 else { return }

    var outBuf: CVPixelBuffer?
    guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &outBuf) == kCVReturnSuccess, let out = outBuf else { return }

    let input = CIImage(cvPixelBuffer: src)
    let ext = input.extent
    let scale = CGFloat(h) / ext.height
    let aspect = (CGFloat(w) / ext.width) / scale
    let rect = CGRect(x: 0, y: 0, width: w, height: h)

    var img = input
    if let lz = CIFilter(name: "CILanczosScaleTransform") {
      lz.setValue(input, forKey: kCIInputImageKey)
      lz.setValue(scale, forKey: kCIInputScaleKey)
      lz.setValue(aspect, forKey: kCIInputAspectRatioKey)
      if let o = lz.outputImage { img = o }
    }
    img = img.clampedToExtent().cropped(to: rect)

    if on {
      if let data = data, size > 1, let cube = CIFilter(name: "CIColorCubeWithColorSpace") {
        cube.setValue(size, forKey: "inputCubeDimension")
        cube.setValue(data, forKey: "inputCubeData")
        cube.setValue(srgb, forKey: "inputColorSpace")
        cube.setValue(img, forKey: kCIInputImageKey)
        if let o = cube.outputImage { img = o }
      }
      if let mask = mask {
        let n = CGFloat(LutRenderer.maskRes)
        let m = mask.clampedToExtent()
          .transformed(by: CGAffineTransform(scaleX: CGFloat(w) / n, y: CGFloat(h) / n))
          .cropped(to: rect)
        img = img.applyingFilter("CIMultiplyCompositing", parameters: [kCIInputBackgroundImageKey: m])
      }
    }

    ciContext.render(img, to: out, bounds: rect, colorSpace: srgb)
    texture.set(out)
    onFrame?()
  }
}
