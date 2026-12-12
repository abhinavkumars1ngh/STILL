/// One verified video resolution + supported frame-rate combination reported by
/// the active physical camera hardware.
class VideoFormatCapability {
  final String label; // e.g. '720p', '1080p', '4K'
  final int width;
  final int height;
  final List<int> fps;

  const VideoFormatCapability({
    required this.label,
    required this.width,
    required this.height,
    required this.fps,
  });

  factory VideoFormatCapability.fromMap(Map<dynamic, dynamic> m) =>
      VideoFormatCapability(
        label: (m['label'] as String?) ?? '1080p',
        width: (m['width'] as num?)?.toInt() ?? 1920,
        height: (m['height'] as num?)?.toInt() ?? 1080,
        fps: ((m['fps'] as List?) ?? const [30])
            .whereType<num>()
            .map((n) => n.toInt())
            .toList(growable: false),
      );
}

/// Typed representation of physical camera capabilities reported at runtime
/// by the iOS AVFoundation / Android Camera2 native layer.
class CameraLensInfo {
  final String id;
  final String? openId;
  final String? physicalId;
  final bool isLogical;
  final bool isPhysicalSubCamera;
  final String hardwareLevel;
  final int pixelArrayWidth;
  final int pixelArrayHeight;
  final double sensorMegapixels;
  final double maxJpegMegapixels;
  final int standardPhotoWidth;
  final int standardPhotoHeight;
  final bool supportsHighResCapture;
  final String position; // 'back' | 'front' | 'external'
  final String label;
  final String lensKind; // 'wide' | 'ultraWide' | 'tele' | 'highResTele' | 'unknown'
  final double? focalLengthMm;
  final double? focalLength35mm;
  final double? aperture; // fixed physical aperture or null
  final double minIso;
  final double maxIso;
  final int minExposureNs;
  final int maxExposureNs;
  final double exposureBiasMin;
  final double exposureBiasMax;
  final double exposureBiasStep;
  final bool manualExposure;
  final bool manualFocus;
  final double? minFocusDistanceM;
  final bool manualWhiteBalance;
  final double kelvinMin;
  final double kelvinMax;
  final bool flash;
  final bool torch;
  final bool raw;
  final bool heif;
  final int maxPhotoWidth;
  final int maxPhotoHeight;
  final double zoomMin;
  final double zoomMax;
  final bool oisAvailable;
  final bool eisAvailable;
  final bool stabilization;
  final List<VideoFormatCapability> videoModes;
  final List<String> videoStabilizationModes; // e.g. ['off', 'standard', 'cinematic']
  final List<String> videoCodecs; // e.g. ['h264', 'hevc']

  const CameraLensInfo({
    required this.id,
    this.openId,
    this.physicalId,
    this.isLogical = false,
    this.isPhysicalSubCamera = false,
    this.hardwareLevel = 'UNKNOWN',
    this.pixelArrayWidth = 0,
    this.pixelArrayHeight = 0,
    this.sensorMegapixels = 0.0,
    this.maxJpegMegapixels = 0.0,
    this.standardPhotoWidth = 0,
    this.standardPhotoHeight = 0,
    this.supportsHighResCapture = false,
    required this.position,
    required this.label,
    required this.lensKind,
    this.focalLengthMm,
    this.focalLength35mm,
    this.aperture,
    required this.minIso,
    required this.maxIso,
    required this.minExposureNs,
    required this.maxExposureNs,
    required this.exposureBiasMin,
    required this.exposureBiasMax,
    required this.exposureBiasStep,
    required this.manualExposure,
    required this.manualFocus,
    this.minFocusDistanceM,
    required this.manualWhiteBalance,
    required this.kelvinMin,
    required this.kelvinMax,
    required this.flash,
    this.torch = false,
    required this.raw,
    required this.heif,
    required this.maxPhotoWidth,
    required this.maxPhotoHeight,
    this.zoomMin = 1.0,
    required this.zoomMax,
    this.oisAvailable = false,
    this.eisAvailable = false,
    required this.stabilization,
    this.videoModes = const [],
    this.videoStabilizationModes = const ['off'],
    this.videoCodecs = const ['h264'],
  });

  double get minExposureSeconds => minExposureNs / 1e9;
  double get maxExposureSeconds => maxExposureNs / 1e9;
  bool get isFront => position == 'front';
  bool get isBack => position == 'back';
  bool get isHighResTele => lensKind == 'highResTele';
  bool get isTele => lensKind == 'tele' || lensKind == 'highResTele';
  bool get supportsEv =>
      exposureBiasMax > exposureBiasMin && exposureBiasStep > 0;
  bool get supportsVideo => videoModes.isNotEmpty;

  String get highResLabel => maxJpegMegapixels >= 16.0
      ? '${maxJpegMegapixels.round()}MP'
      : 'HI-RES';

  String? get hybridSubtitle => isHighResTele && maxJpegMegapixels >= 24.0
      ? '${maxJpegMegapixels.round()}MP · HYBRID'
      : null;

  VideoFormatCapability? videoModeFor(String label) =>
      videoModes.where((v) => v.label == label).firstOrNull ??
      videoModes.where((v) => v.label == '1080p').firstOrNull ??
      videoModes.firstOrNull;

  String get shortFocalLabel {
    return switch (lensKind) {
      'ultraWide' => '0.5×',
      'wide' => '1×',
      'highResTele' => '3×',
      'tele' => '3×',
      _ => focalLength35mm != null && focalLength35mm! > 0
          ? '${focalLength35mm!.round()}mm'
          : label,
    };
  }

  factory CameraLensInfo.fromMap(Map<dynamic, dynamic> m) {
    double? optD(String k) => (m[k] as num?)?.toDouble();
    double reqD(String k, double def) => (m[k] as num?)?.toDouble() ?? def;
    int reqI(String k, int def) => (m[k] as num?)?.toInt() ?? def;
    return CameraLensInfo(
      id: (m['id'] as String?) ?? '0',
      openId: m['openId'] as String?,
      physicalId: m['physicalId'] as String?,
      isLogical: m['isLogical'] == true,
      isPhysicalSubCamera: m['isPhysicalSubCamera'] == true,
      hardwareLevel: (m['hardwareLevel'] as String?) ?? 'UNKNOWN',
      pixelArrayWidth: reqI('pixelArrayWidth', 0),
      pixelArrayHeight: reqI('pixelArrayHeight', 0),
      sensorMegapixels: reqD('sensorMegapixels', 0.0),
      maxJpegMegapixels: reqD('maxJpegMegapixels', 0.0),
      standardPhotoWidth: reqI('standardPhotoWidth', 0),
      standardPhotoHeight: reqI('standardPhotoHeight', 0),
      supportsHighResCapture: m['supportsHighResCapture'] == true,
      position: (m['position'] as String?) ?? 'back',
      label: (m['label'] as String?) ?? 'Camera',
      lensKind: (m['lensKind'] as String?) ?? 'wide',
      focalLengthMm: optD('focalLengthMm'),
      focalLength35mm: optD('focalLength35mm'),
      aperture: optD('aperture'),
      minIso: reqD('minIso', 50),
      maxIso: reqD('maxIso', 1600),
      minExposureNs: reqI('minExposureNs', 100000),
      maxExposureNs: reqI('maxExposureNs', 500000000),
      exposureBiasMin: reqD('exposureBiasMin', -2.0),
      exposureBiasMax: reqD('exposureBiasMax', 2.0),
      exposureBiasStep: reqD('exposureBiasStep', 0.1),
      manualExposure: m['manualExposure'] == true,
      manualFocus: m['manualFocus'] == true,
      minFocusDistanceM: optD('minFocusDistanceM'),
      manualWhiteBalance: m['manualWhiteBalance'] == true,
      kelvinMin: reqD('kelvinMin', 2500),
      kelvinMax: reqD('kelvinMax', 8500),
      flash: m['flash'] == true,
      torch: m['torch'] == true || m['flash'] == true,
      raw: m['raw'] == true,
      heif: m['heif'] == true,
      maxPhotoWidth: reqI('maxPhotoWidth', 4032),
      maxPhotoHeight: reqI('maxPhotoHeight', 3024),
      zoomMin: reqD('zoomMin', 1.0),
      zoomMax: reqD('zoomMax', 1.0),
      oisAvailable: m['oisAvailable'] == true,
      eisAvailable: m['eisAvailable'] == true,
      stabilization: m['stabilization'] == true,
      videoModes: ((m['videoModes'] as List?) ?? const [])
          .whereType<Map<dynamic, dynamic>>()
          .map(VideoFormatCapability.fromMap)
          .toList(growable: false),
      videoStabilizationModes:
          ((m['videoStabilizationModes'] as List?) ?? const ['off'])
              .whereType<String>()
              .toList(growable: false),
      videoCodecs: ((m['videoCodecs'] as List?) ?? const ['h264'])
          .whereType<String>()
          .toList(growable: false),
    );
  }
}

class DeviceCameraCapabilities {
  final Map<String, dynamic> diagnosticData;
  final String platform;
  final List<CameraLensInfo> cameras;

  const DeviceCameraCapabilities({
    this.diagnosticData = const {},
    required this.platform,
    required this.cameras,
  });

  List<CameraLensInfo> get backCameras =>
      cameras.where((c) => c.position == 'back').toList();

  List<CameraLensInfo> get frontCameras =>
      cameras.where((c) => c.position == 'front').toList();

  CameraLensInfo? get defaultBack =>
      backCameras.where((c) => c.lensKind == 'wide').firstOrNull ??
      backCameras.firstOrNull;

  CameraLensInfo? get ultraWideBack =>
      backCameras.where((c) => c.lensKind == 'ultraWide').firstOrNull;

  CameraLensInfo? get teleBack =>
      backCameras.where((c) => c.lensKind == 'highResTele').firstOrNull ??
      backCameras.where((c) => c.lensKind == 'tele').firstOrNull;

  /// Distinct selectable rear lenses ordered Ultrawide (0.5x) -> Main (1x) -> Tele/64MP (3x).
  List<CameraLensInfo> get orderedRearStops {
    final stops = <CameraLensInfo>[];
    final seenKinds = <String>{};
    for (final kind in const ['ultraWide', 'wide', 'highResTele', 'tele']) {
      final match = backCameras.where((c) => c.lensKind == kind).firstOrNull;
      if (match != null && seenKinds.add(match.isTele ? 'tele' : kind)) {
        stops.add(match);
      }
    }
    return stops.isEmpty ? backCameras : stops;
  }

  CameraLensInfo? get defaultFront => frontCameras.firstOrNull;

  factory DeviceCameraCapabilities.fromMap(Map<dynamic, dynamic> m) {
    final rawList = (m['cameras'] as List?) ?? const [];
    return DeviceCameraCapabilities(
      diagnosticData: Map<String, dynamic>.from(m),
      platform: (m['platform'] as String?) ?? 'unknown',
      cameras: rawList
          .whereType<Map<dynamic, dynamic>>()
          .map(CameraLensInfo.fromMap)
          .toList(growable: false),
    );
  }
}
