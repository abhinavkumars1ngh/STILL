import 'dart:typed_data';

sealed class CameraEvent {
  const CameraEvent();

  static CameraEvent? fromNative(dynamic raw) {
    if (raw is! Map) return null;
    final type = raw['type'] as String?;
    return switch (type) {
      'analysis' => AnalysisFrameEvent(
        width: (raw['width'] as num?)?.toInt() ?? 0,
        height: (raw['height'] as num?)?.toInt() ?? 0,
        rgba: raw['rgba'] as Uint8List?,
        luma: (raw['luma'] as Uint8List?) ?? Uint8List(0),
      ),
      'exposure' => ExposureTelemetryEvent(
        iso: (raw['iso'] as num?)?.toDouble(),
        exposureSeconds: (raw['exposureSeconds'] as num?)?.toDouble(),
        aperture: (raw['aperture'] as num?)?.toDouble(),
        lensPosition: (raw['lensPosition'] as num?)?.toDouble(),
        kelvin: (raw['kelvin'] as num?)?.toDouble(),
      ),
      'level' => LevelEvent(
        roll: (raw['roll'] as num?)?.toDouble() ?? 0,
        pitch: (raw['pitch'] as num?)?.toDouble() ?? 0,
      ),
      'orientation' => OrientationEvent(
        degrees: (raw['degrees'] as num?)?.toInt() ?? 0,
      ),
      'focus' => FocusStateEvent(state: (raw['state'] as String?) ?? 'focused'),
      'state' => SessionStateEvent(
        state: (raw['state'] as String?) ?? 'running',
        message: raw['message'] as String?,
      ),
      'thermal' => ThermalStateEvent(
        state: (raw['state'] as String?) ?? 'nominal',
      ),
      _ => null,
    };
  }
}

class AnalysisFrameEvent extends CameraEvent {
  final int width;
  final int height;
  final Uint8List luma;
  final Uint8List? rgba;
  const AnalysisFrameEvent({
    required this.width,
    required this.height,
    required this.luma,
    this.rgba,
  });
}

class ExposureTelemetryEvent extends CameraEvent {
  final double? iso;
  final double? exposureSeconds;
  final double? aperture;
  final double? lensPosition;
  final double? kelvin;
  const ExposureTelemetryEvent({
    this.iso,
    this.exposureSeconds,
    this.aperture,
    this.lensPosition,
    this.kelvin,
  });
}

class LevelEvent extends CameraEvent {
  final double roll;
  final double pitch;
  const LevelEvent({required this.roll, required this.pitch});
}

class OrientationEvent extends CameraEvent {
  final int degrees;
  const OrientationEvent({required this.degrees});
}

class FocusStateEvent extends CameraEvent {
  final String state; // searching | focused | failed | locked
  const FocusStateEvent({required this.state});
}

class SessionStateEvent extends CameraEvent {
  final String state; // running | interrupted | stopped | error
  final String? message;
  const SessionStateEvent({required this.state, this.message});
}

class ThermalStateEvent extends CameraEvent {
  final String state; // nominal | fair | serious | critical
  const ThermalStateEvent({required this.state});
}
