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
        activePhysicalId: raw['activePhysicalId'] as String?,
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
      'audioLevel' => AudioLevelEvent(
        db: (raw['db'] as num?)?.toDouble() ?? -60.0,
        peakDb: (raw['peakDb'] as num?)?.toDouble() ?? -60.0,
      ),
      'videoStatus' => VideoStatusEvent(
        state: (raw['state'] as String?) ?? 'idle',
        durationMs: (raw['durationMs'] as num?)?.toInt() ?? 0,
        droppedFrames: (raw['droppedFrames'] as num?)?.toInt() ?? 0,
        message: raw['message'] as String?,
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
  final String? activePhysicalId;
  const ExposureTelemetryEvent({
    this.iso,
    this.exposureSeconds,
    this.aperture,
    this.lensPosition,
    this.kelvin,
    this.activePhysicalId,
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

class AudioLevelEvent extends CameraEvent {
  final double db; // average RMS in dBFS (-60..0)
  final double peakDb;
  const AudioLevelEvent({required this.db, required this.peakDb});
}

class VideoStatusEvent extends CameraEvent {
  final String state; // recording | stopped | interrupted | error
  final int durationMs;
  final int droppedFrames;
  final String? message;
  const VideoStatusEvent({
    required this.state,
    this.durationMs = 0,
    this.droppedFrames = 0,
    this.message,
  });
}
