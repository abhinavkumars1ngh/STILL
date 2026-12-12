import AVFoundation
import Flutter
import Photos
import UIKit
import AudioToolbox

/// Error carrying a contract error code.
struct CamError: Error {
  let code: String
  let message: String
  init(_ code: String, _ message: String) { self.code = code; self.message = message }
  var flutterError: FlutterError { FlutterError(code: code, message: message, details: nil) }
}

/// EventChannel sink; posts to the main thread.
final class EventHub: NSObject, FlutterStreamHandler {
  private var sink: FlutterEventSink?
  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    sink = events
    return nil
  }
  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    sink = nil
    return nil
  }
  func send(_ message: [String: Any]) {
    DispatchQueue.main.async { [weak self] in self?.sink?(message) }
  }
}

/// MethodChannel `app.still/camera` handler (see docs/NATIVE_CONTRACT.md).
public final class CameraPlugin: NSObject, FlutterPlugin {
  private let registrar: FlutterPluginRegistrar
  private let textures: FlutterTextureRegistry
  private let hub = EventHub()
  private let renderer = LutRenderer()
  private let session: CameraSession
  private let motion: MotionMonitor
  private let workQueue = DispatchQueue(label: "app.still.camera.work", qos: .userInitiated, attributes: .concurrent)
  private var textureId: Int64?

  public static func register(with registrar: FlutterPluginRegistrar) {
    let instance = CameraPlugin(registrar: registrar)
    let channel = FlutterMethodChannel(name: "app.still/camera", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(instance, channel: channel)
    FlutterEventChannel(name: "app.still/camera/events", binaryMessenger: registrar.messenger())
      .setStreamHandler(instance.hub)
  }

  init(registrar: FlutterPluginRegistrar) {
    self.registrar = registrar
    self.textures = registrar.textures()
    self.session = CameraSession(renderer: renderer, hub: hub)
    self.motion = MotionMonitor(hub: hub)
    super.init()
    renderer.onFrame = { [weak self] in
      DispatchQueue.main.async {
        guard let self = self, let id = self.textureId else { return }
        self.textures.textureFrameAvailable(id)
      }
    }
  }

  // MARK: dispatch

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    let reply: (Result<Any?, CamError>) -> Void = { r in
      DispatchQueue.main.async {
        switch r {
        case .success(let v): result(v)
        case .failure(let e): result(e.flutterError)
        }
      }
    }
    switch call.method {
    case "getPermissionStatus":
      reply(.success(Permissions.status()))
    case "requestPermission":
      Permissions.request { reply(.success($0)) }
    case "openSettings":
      DispatchQueue.main.async {
        if let url = URL(string: UIApplication.openSettingsURLString) {
          UIApplication.shared.open(url, options: [:], completionHandler: nil)
        }
        result(nil)
      }
    case "getCapabilities":
      Capabilities.build(session: session) { reply(.success($0)) }
    case "start":
      guard let cameraId = args["cameraId"] as? String else {
        return reply(.failure(CamError("invalid_args", "cameraId required")))
      }
      let quality = args["quality"] as? String ?? "high"
      startCamera(cameraId: cameraId, quality: quality, reply: reply)
    case "stop":
      stopCamera { reply(.success(nil)) }
    case "setLut":
      guard let size = (args["size"] as? NSNumber)?.intValue, size >= 2, size <= 65,
            let data = args["data"] as? FlutterStandardTypedData,
            data.data.count == size * size * size * 4 else {
        return reply(.failure(CamError("invalid_args", "LUT size/data mismatch")))
      }
      renderer.setLut(
        size: size, data: data.data,
        vignette: Float((args["vignette"] as? NSNumber)?.doubleValue ?? 0),
        feather: Float((args["vignetteFeather"] as? NSNumber)?.doubleValue ?? 0),
        enabled: args["enabled"] as? Bool ?? true)
      reply(.success(nil))
    case "setControls":
      session.setControls(args) { reply($0.map { ["applied": $0] as Any? }) }
    case "tapToFocus":
      guard let x = (args["x"] as? NSNumber)?.doubleValue, let y = (args["y"] as? NSNumber)?.doubleValue else {
        return reply(.failure(CamError("invalid_args", "x,y required")))
      }
      session.tapToFocus(x: x, y: y, lock: args["lock"] as? Bool ?? false)
      reply(.success(nil))
    case "setAeAfLock":
      session.setAeAfLock(args["lock"] as? Bool ?? false)
      reply(.success(nil))
    case "capture":
      guard let dir = args["dir"] as? String else {
        return reply(.failure(CamError("invalid_args", "dir required")))
      }
      let req = CaptureRequest(
        dir: dir,
        heif: (args["format"] as? String) == "heif",
        raw: args["raw"] as? Bool ?? false,
        flash: args["flash"] as? String ?? "off",
        mirrorFront: args["mirrorFront"] as? Bool ?? false,
        quality: (args["quality"] as? NSNumber)?.doubleValue ?? 0.95)
      session.capture(req) { reply($0.map { $0 as Any? }) }
    case "decodeUpright":
      guard let path = args["path"] as? String else {
        return reply(.failure(CamError("invalid_args", "path required")))
      }
      let maxDim = (args["maxDimension"] as? NSNumber)?.intValue
      workQueue.async { reply(ImageCodec.decodeUpright(path: path, maxDimension: maxDim).map { $0 as Any? }) }
    case "encodeImage":
      guard let rawPath = args["rawPath"] as? String,
            let w = (args["width"] as? NSNumber)?.intValue,
            let h = (args["height"] as? NSNumber)?.intValue,
            let outPath = args["outPath"] as? String else {
        return reply(.failure(CamError("invalid_args", "rawPath,width,height,outPath required")))
      }
      let heif = (args["format"] as? String) == "heif"
      let quality = (args["quality"] as? NSNumber)?.doubleValue ?? 0.95
      let src = args["exifSourcePath"] as? String
      let sw = args["software"] as? String ?? "STILL."
      workQueue.async {
        reply(ImageCodec.encode(rawPath: rawPath, width: w, height: h, heif: heif, quality: quality,
                                exifSourcePath: src, outPath: outPath, software: sw).map { $0 as Any? })
      }
    case "saveToLibrary":
      guard let path = args["path"] as? String else {
        return reply(.failure(CamError("invalid_args", "path required")))
      }
      PhotoLibrary.save(path: path, mime: args["mime"] as? String ?? "image/jpeg",
                        rawDngPath: args["rawDngPath"] as? String) { reply($0.map { $0 as Any? }) }
    case "playShutterSound":
      AudioServicesPlaySystemSound(1108)
      reply(.success(nil))
    case "getDeviceStatus":
      reply(.success(MotionMonitor.deviceStatus()))
    case "requestAudioPermission":
      AVCaptureDevice.requestAccess(for: .audio) { granted in
        reply(.success(["granted": granted]))
      }
    case "setTorch":
      session.setTorch(args["on"] as? Bool ?? false)
      reply(.success(nil))
    case "setVideoStabilization":
      session.setVideoStabilization(args["mode"] as? String ?? "off")
      reply(.success(nil))
    case "startVideoRecording":
      guard let outPath = args["outPath"] as? String else {
        return reply(.failure(CamError("invalid_args", "outPath required")))
      }
      let w = (args["width"] as? NSNumber)?.intValue ?? 1920
      let h = (args["height"] as? NSNumber)?.intValue ?? 1080
      let fps = (args["fps"] as? NSNumber)?.intValue ?? 30
      let codec = args["codec"] as? String ?? "h264"
      let audio = args["audio"] as? Bool ?? true
      let stab = args["stabilization"] as? String ?? "standard"
      session.startVideoRecording(outPath: outPath, width: w, height: h, fps: fps,
                                  codec: codec, audio: audio, stabilization: stab) {
        reply($0.map { $0 as Any? })
      }
    case "stopVideoRecording":
      session.stopVideoRecording { reply($0.map { $0 as Any? }) }
    case "saveVideoToLibrary":
      guard let path = args["path"] as? String else {
        return reply(.failure(CamError("invalid_args", "path required")))
      }
      PhotoLibrary.saveVideo(path: path) { reply($0.map { $0 as Any? }) }
    default:
      DispatchQueue.main.async { result(FlutterMethodNotImplemented) }
    }
  }

  // MARK: start/stop

  private func startCamera(cameraId: String, quality: String,
                           reply: @escaping (Result<Any?, CamError>) -> Void) {
    // Runs on main (method channel thread).
    releaseTexture()
    let id = textures.register(renderer.texture)
    textureId = id
    session.start(cameraId: cameraId, quality: quality) { [weak self] result in
      DispatchQueue.main.async {
        switch result {
        case .success(let size):
          self?.motion.start()
          reply(.success(["textureId": id, "width": size.width, "height": size.height] as [String: Any]))
        case .failure(let e):
          self?.releaseTexture()
          reply(.failure(e))
        }
      }
    }
  }

  private func stopCamera(done: @escaping () -> Void) {
    motion.stop()
    session.stop { [weak self] in
      DispatchQueue.main.async {
        self?.releaseTexture()
        self?.renderer.reset()
        done()
      }
    }
  }

  private func releaseTexture() {
    if let id = textureId {
      textures.unregisterTexture(id)
      textureId = nil
    }
  }
}

enum Permissions {
  static func name(_ s: AVAuthorizationStatus) -> String {
    switch s {
    case .authorized: return "granted"
    case .denied: return "denied"
    case .restricted: return "restricted"
    default: return "notDetermined"
    }
  }
  static func name(_ s: PHAuthorizationStatus) -> String {
    switch s {
    case .authorized, .limited: return "granted"
    case .denied: return "denied"
    case .restricted: return "restricted"
    default: return "notDetermined"
    }
  }
  static func status() -> [String: Any] {
    [
      "camera": name(AVCaptureDevice.authorizationStatus(for: .video)),
      "photoAdd": name(PHPhotoLibrary.authorizationStatus(for: .addOnly)),
    ]
  }
  static func request(_ done: @escaping ([String: Any]) -> Void) {
    AVCaptureDevice.requestAccess(for: .video) { _ in
      PHPhotoLibrary.requestAuthorization(for: .addOnly) { _ in done(status()) }
    }
  }
}
