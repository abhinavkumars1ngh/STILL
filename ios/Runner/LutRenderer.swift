import AVFoundation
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

  /// Renders one upright camera frame through the EXACT SAME Metal/CoreImage 3D LUT +
  /// vignette pipeline into an AVAssetWriter pixel buffer pool for GPU-graded video.
  func renderVideoFrame(_ src: CVPixelBuffer, into pool: CVPixelBufferPool, width: Int, height: Int) -> CVPixelBuffer? {
    lock.lock()
    let data = cubeData, size = cubeSize, on = enabled, mask = self.mask
    lock.unlock()
    guard width > 0, height > 0 else { return nil }

    var outBuf: CVPixelBuffer?
    guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &outBuf) == kCVReturnSuccess, let out = outBuf else {
      return nil
    }

    let input = CIImage(cvPixelBuffer: src)
    let ext = input.extent
    let scaleX = CGFloat(width) / max(ext.width, 1)
    let scaleY = CGFloat(height) / max(ext.height, 1)
    let fillScale = max(scaleX, scaleY)
    let scaled = input.transformed(by: CGAffineTransform(scaleX: fillScale, y: fillScale))
    let sExt = scaled.extent
    let dx = (sExt.width - CGFloat(width)) * 0.5
    let dy = (sExt.height - CGFloat(height)) * 0.5
    let rect = CGRect(x: 0, y: 0, width: width, height: height)
    var img = scaled
      .transformed(by: CGAffineTransform(translationX: -sExt.origin.x - dx, y: -sExt.origin.y - dy))
      .clampedToExtent()
      .cropped(to: rect)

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
          .transformed(by: CGAffineTransform(scaleX: CGFloat(width) / n, y: CGFloat(height) / n))
          .cropped(to: rect)
        img = img.applyingFilter("CIMultiplyCompositing", parameters: [kCIInputBackgroundImageKey: m])
      }
    }

    ciContext.render(img, to: out, bounds: rect, colorSpace: srgb)
    return out
  }
}

/// Real-time GPU-graded MP4 video recorder using AVAssetWriter + AVAssetWriterInputPixelBufferAdaptor.
/// Receives the exact Metal/CoreImage LUT-graded frames and synchronised AAC audio buffers.
final class VideoRecorder {
  private let writeQueue = DispatchQueue(label: "app.still.video.writer", qos: .userInitiated)
  private let lock = NSLock()

  private var writer: AVAssetWriter?
  private var videoInput: AVAssetWriterInput?
  private var adaptor: AVAssetWriterInputPixelBufferAdaptor?
  private var audioInput: AVAssetWriterInput?

  private var outUrl: URL?
  private var width = 0
  private var height = 0
  private var fps = 30
  private var codec = "h264"
  private var hasAudio = false

  private var sessionStarted = false
  private var startPts: CMTime = .invalid
  private var lastPts: CMTime = .invalid
  private var droppedFrames = 0
  private var _isRecording = false

  var isRecording: Bool {
    lock.lock(); defer { lock.unlock() }
    return _isRecording
  }

  func start(outPath: String, width: Int, height: Int, fps: Int, codec: String, audio: Bool) throws {
    let url = URL(fileURLWithPath: outPath)
    try? FileManager.default.removeItem(at: url)

    // Ensure portrait-upright dimensions (matching upright preview buffer) & even pixel sizes
    let w = max(2, (min(width, height)) & ~1)
    let h = max(2, (max(width, height)) & ~1)

    let wtr = try AVAssetWriter(outputURL: url, fileType: .mp4)
    let codecType: AVVideoCodecType = (codec.lowercased() == "hevc") ? .hevc : .h264
    let bitrate = (w * h >= 2160 * 3840) ? 28_000_000 : ((w * h >= 1080 * 1920) ? 14_000_000 : 6_000_000)

    let vSettings: [String: Any] = [
      AVVideoCodecKey: codecType,
      AVVideoWidthKey: w,
      AVVideoHeightKey: h,
      AVVideoCompressionPropertiesKey: [
        AVVideoAverageBitRateKey: bitrate,
        AVVideoExpectedSourceFrameRateKey: fps,
      ],
    ]
    let vIn = AVAssetWriterInput(mediaType: .video, outputSettings: vSettings)
    vIn.expectsMediaDataInRealTime = true

    let bufAttrs: [String: Any] = [
      kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
      kCVPixelBufferWidthKey as String: w,
      kCVPixelBufferHeightKey as String: h,
      kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](),
      kCVPixelBufferMetalCompatibilityKey as String: true,
    ]
    let adp = AVAssetWriterInputPixelBufferAdaptor(
      assetWriterInput: vIn,
      sourcePixelBufferAttributes: bufAttrs
    )
    guard wtr.canAdd(vIn) else {
      throw CamError("video_init_failed", "Cannot add video input to AVAssetWriter")
    }
    wtr.add(vIn)

    var aIn: AVAssetWriterInput?
    if audio {
      let aSettings: [String: Any] = [
        AVFormatIDKey: kAudioFormatMPEG4AAC,
        AVNumberOfChannelsKey: 1,
        AVSampleRateKey: 44100,
        AVEncoderBitRateKey: 128_000,
      ]
      let input = AVAssetWriterInput(mediaType: .audio, outputSettings: aSettings)
      input.expectsMediaDataInRealTime = true
      if wtr.canAdd(input) {
        wtr.add(input)
        aIn = input
      }
    }

    guard wtr.startWriting() else {
      throw CamError("video_init_failed", wtr.error?.localizedDescription ?? "Failed to start AVAssetWriter")
    }

    lock.lock()
    self.writer = wtr
    self.videoInput = vIn
    self.adaptor = adp
    self.audioInput = aIn
    self.outUrl = url
    self.width = w
    self.height = h
    self.fps = fps
    self.codec = codec.lowercased()
    self.hasAudio = (aIn != nil)
    self.sessionStarted = false
    self.startPts = .invalid
    self.lastPts = .invalid
    self.droppedFrames = 0
    self._isRecording = true
    lock.unlock()
  }

  func appendVideo(_ src: CVPixelBuffer, pts: CMTime, renderer: LutRenderer) {
    lock.lock()
    guard _isRecording, let wtr = writer, let vIn = videoInput, let adp = adaptor else {
      lock.unlock(); return
    }
    let w = width, h = height
    lock.unlock()

    guard wtr.status == .writing else { return }
    guard vIn.isReadyForMoreMediaData, let pool = adp.pixelBufferPool else {
      lock.lock(); droppedFrames += 1; lock.unlock()
      return
    }
    guard let graded = renderer.renderVideoFrame(src, into: pool, width: w, height: h) else {
      lock.lock(); droppedFrames += 1; lock.unlock()
      return
    }

    writeQueue.sync {
      self.lock.lock()
      let active = self._isRecording
      self.lock.unlock()
      guard active, wtr.status == .writing, vIn.isReadyForMoreMediaData else { return }

      if !self.sessionStarted {
        wtr.startSession(atSourceTime: pts)
        self.sessionStarted = true
        self.startPts = pts
      }
      if adp.append(graded, withPresentationTime: pts) {
        self.lastPts = pts
      } else {
        self.lock.lock(); self.droppedFrames += 1; self.lock.unlock()
      }
    }
  }

  func appendAudio(_ sampleBuffer: CMSampleBuffer) {
    lock.lock()
    guard _isRecording, let wtr = writer, let aIn = audioInput else {
      lock.unlock(); return
    }
    lock.unlock()

    writeQueue.sync {
      guard self.sessionStarted, wtr.status == .writing, aIn.isReadyForMoreMediaData else { return }
      aIn.append(sampleBuffer)
    }
  }

  func stop(completion: @escaping (Result<[String: Any], CamError>) -> Void) {
    writeQueue.async {
      self.lock.lock()
      guard self._isRecording, let wtr = self.writer, let url = self.outUrl else {
        self.lock.unlock()
        return completion(.failure(CamError("not_recording", "No active video recording")))
      }
      self._isRecording = false
      let vIn = self.videoInput
      let aIn = self.audioInput
      let w = self.width, h = self.height, fps = self.fps, codec = self.codec
      let hasAudio = self.hasAudio, dropped = self.droppedFrames
      let durMs = (self.startPts.isValid && self.lastPts.isValid)
        ? max(0, Int((CMTimeSubtract(self.lastPts, self.startPts).seconds * 1000.0).rounded()))
        : 0
      self.writer = nil
      self.videoInput = nil
      self.adaptor = nil
      self.audioInput = nil
      self.lock.unlock()

      vIn?.markAsFinished()
      aIn?.markAsFinished()

      if !self.sessionStarted {
        wtr.cancelWriting()
        try? FileManager.default.removeItem(at: url)
        return completion(.failure(CamError("video_empty", "No frames were recorded")))
      }

      wtr.finishWriting {
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.intValue ?? 0
        if wtr.status == .completed {
          completion(.success([
            "path": url.path,
            "durationMs": durMs,
            "width": w,
            "height": h,
            "fps": fps,
            "fileSizeBytes": size,
            "droppedFrames": dropped,
            "hasAudio": hasAudio,
            "codec": codec,
          ]))
        } else {
          completion(.failure(CamError("video_finish_failed", wtr.error?.localizedDescription ?? "Failed to finalise video")))
        }
      }
    }
  }
}
