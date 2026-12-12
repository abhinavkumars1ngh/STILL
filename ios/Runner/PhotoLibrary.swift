import Photos
import UIKit

/// PhotoKit add-only saving. Albums are skipped: adding to a named album needs read access, which
/// this app deliberately never requests.
enum PhotoLibrary {
  static func save(path: String, mime: String, rawDngPath: String?,
                   completion: @escaping (Result<[String: Any], CamError>) -> Void) {
    PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
      guard status == .authorized || status == .limited else {
        return completion(.failure(CamError("permission_denied", "Photo library add permission denied")))
      }
      guard FileManager.default.fileExists(atPath: path) else {
        return completion(.failure(CamError("io_error", "File not found")))
      }
      var mainId: String?
      PHPhotoLibrary.shared().performChanges({
        let o = PHAssetResourceCreationOptions()
        o.shouldMoveFile = false
        switch mime.lowercased() {
        case "image/heic", "image/heif": o.uniformTypeIdentifier = "public.heic"
        case "image/png": o.uniformTypeIdentifier = "public.png"
        default: o.uniformTypeIdentifier = "public.jpeg"
        }
        let req = PHAssetCreationRequest.forAsset()
        req.addResource(with: .photo, fileURL: URL(fileURLWithPath: path), options: o)
        mainId = req.placeholderForCreatedAsset?.localIdentifier
        if let dng = rawDngPath, FileManager.default.fileExists(atPath: dng) {
          let ro = PHAssetResourceCreationOptions()
          ro.shouldMoveFile = false
          ro.uniformTypeIdentifier = "com.adobe.raw-image"
          let rreq = PHAssetCreationRequest.forAsset()
          rreq.addResource(with: .photo, fileURL: URL(fileURLWithPath: dng), options: ro)
        }
      }, completionHandler: { ok, error in
        if ok {
          completion(.success(["ok": true, "id": mainId ?? NSNull()]))
        } else {
          let ns = error as NSError?
          if ns?.domain == NSCocoaErrorDomain && ns?.code == NSFileWriteOutOfSpaceError {
            completion(.failure(CamError("storage_full", "Not enough storage")))
          } else {
            completion(.success(["ok": false, "id": NSNull()]))
          }
        }
      })
    }
  }

  static func saveVideo(path: String,
                        completion: @escaping (Result<[String: Any], CamError>) -> Void) {
    PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
      guard status == .authorized || status == .limited else {
        return completion(.failure(CamError("permission_denied", "Photo library add permission denied")))
      }
      guard FileManager.default.fileExists(atPath: path) else {
        return completion(.failure(CamError("io_error", "Video file not found")))
      }
      var mainId: String?
      PHPhotoLibrary.shared().performChanges({
        let o = PHAssetResourceCreationOptions()
        o.shouldMoveFile = false
        let req = PHAssetCreationRequest.forAsset()
        req.addResource(with: .video, fileURL: URL(fileURLWithPath: path), options: o)
        mainId = req.placeholderForCreatedAsset?.localIdentifier
      }, completionHandler: { ok, error in
        if ok {
          completion(.success(["ok": true, "id": mainId ?? NSNull()]))
        } else {
          let ns = error as NSError?
          if ns?.domain == NSCocoaErrorDomain && ns?.code == NSFileWriteOutOfSpaceError {
            completion(.failure(CamError("storage_full", "Not enough storage")))
          } else {
            completion(.success(["ok": false, "id": NSNull()]))
          }
        }
      })
    }
  }
}
