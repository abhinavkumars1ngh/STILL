/// Typed representation of physical camera capabilities reported at runtime
/// by the iOS AVFoundation / Android Camera2 native layer.
class CameraLensInfo {
  final String id;
  final String position; // 'back' | 'front' | 'external'
  final String label;
  final String lensKind; // 'wide' | 'ultraWide' | 'tele' | 'unknown'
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
  final bool raw;
  final bool heif;
  final int maxPhotoWidth;
  final int maxPhotoHeight;
  final double zoomMin;
  final double zoomMax;
  final bool stabilization;

  const CameraLensInfo({
    required this.id,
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
    required this.raw,
    required this.heif,
    required this.maxPhotoWidth,
    required this.maxPhotoHeight,
    this.zoomMin = 1.0,
    required this.zoomMax,
    required this.stabilization,
  });

  double get minExposureSeconds => minExposureNs / 1e9;
  double get maxExposureSeconds => maxExposureNs / 1e9;
  bool get isFront => position == 'front';
  bool get isBack => position == 'back';

  String get shortFocalLabel {
    if (focalLength35mm != null && focalLength35mm! > 0) {
      return '${focalLength35mm!.round()}mm';
    }
    return switch (lensKind) {
      'ultraWide' => '0.5×',
      'wide' => '1×',
      'tele' => '2×',
      _ => label,
    };
  }

  factory CameraLensInfo.fromMap(Map<dynamic, dynamic> m) {
    double? optD(String k) => (m[k] as num?)?.toDouble();
    double reqD(String k, double def) => (m[k] as num?)?.toDouble() ?? def;
    int reqI(String k, int def) => (m[k] as num?)?.toInt() ?? def;
    return CameraLensInfo(
      id: (m['id'] as String?) ?? '0',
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
      raw: m['raw'] == true,
      heif: m['heif'] == true,
      maxPhotoWidth: reqI('maxPhotoWidth', 4032),
      maxPhotoHeight: reqI('maxPhotoHeight', 3024),
      zoomMin: reqD('zoomMin', 1.0),
      zoomMax: reqD('zoomMax', 1.0),
      stabilization: m['stabilization'] == true,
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
