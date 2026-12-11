import 'dart:math' as math;
import '../catalog/lens_data.dart';
import '../camera_profiles/camera_profile.dart';
import '../camera/camera_capabilities.dart';
import '../film/aspect.dart';

enum LensFamily {
  ultraWide,
  wide,
  standard,
  portrait,
  telephoto,
  superTelephoto,
  macro,
  zoom,
  circularFisheye,
  fullFrameFisheye,
  tiltShift,
  anamorphic,
  petzval,
  softFocus,
  helios,
  mirror,
  pinhole,
  zonePlate,
  toy,
  selectiveFocus,
  diffusion,
  uncoated,
  stereographic,
  prism,
}

class LensProfile {
  final Map<String, dynamic> data;
  LensProfile(this.data);
  String get id => data['id'] as String;
  String get name => data['name'] as String;
  String get mount => data['mount'] as String;
  double get focal => (data['focal'] as num).toDouble();
  double get maxFocal => (data['maxFocal'] as num).toDouble();
  LensFamily get family => LensFamily.values.byName(data['family'] as String);
  bool get creative => mount == 'Creative';
  String get description => data['description'] as String;
  String get reference => data['reference'] as String;
  bool compatible(CameraProfile c) =>
      creative ||
      mount == LensCatalog.mountFor(c) ||
      (LensCatalog.mountFor(c) == 'XCD' && mount == 'V') ||
      (LensCatalog.mountFor(c) == 'L' && mount == 'M');
  String compatibility(CameraProfile c) => creative
      ? 'Universal computational optics'
      : mount == LensCatalog.mountFor(c)
      ? (mount == 'X100'
            ? 'Fixed lens / official conversion interpretation'
            : mount == 'Q'
            ? 'Fixed lens interpretation'
            : 'Native reference mount')
      : 'Adapter interpretation · manual operation';

  double equivalent(
    CameraProfile c,
    AspectOption aspect, [
    double? focalOverride,
  ]) {
    final dimensions = LensCatalog.sensorFor(c);
    final ratio = aspect.ratio;
    final w = math.min(dimensions.$1, dimensions.$2 * ratio);
    final h = math.min(dimensions.$2, dimensions.$1 / ratio);
    return (focalOverride ?? focal) *
        math.sqrt(36 * 36 + 24 * 24) /
        math.sqrt(w * w + h * h);
  }
}

class LensCatalog {
  static final all = (lensCatalogData['lenses'] as List)
      .map((v) => LensProfile(Map<String, dynamic>.from(v)))
      .toList(growable: false);
  static final creative = LensFamily.values
      .map(
        (f) => LensProfile({
          'id': 'creative_${f.name}',
          'name': '${label(f)} simulation',
          'mount': 'Creative',
          'family': f.name,
          'focal': switch (f) {
            LensFamily.ultraWide => 14.0,
            LensFamily.wide => 24.0,
            LensFamily.portrait => 85.0,
            LensFamily.telephoto => 135.0,
            LensFamily.superTelephoto => 200.0,
            LensFamily.macro => 90.0,
            _ => 50.0,
          },
          'maxFocal': f == LensFamily.zoom ? 200.0 : 50.0,
          'aperture': 0.0,
          'contrast': 0.0,
          'bloom': 0.0,
          'vignette': 0.0,
          'reference': 'docs/upgrade/OPTICAL_ENGINE.md',
          'description': description(f),
        }),
      )
      .toList(growable: false);
  static final focalPresets = List<int>.from(
    lensCatalogData['focalPresets'] as List,
  );
  static LensProfile byId(String id) => [
    ...all,
    ...creative,
  ].firstWhere((l) => l.id == id, orElse: () => all.first);
  static String mountFor(CameraProfile c) {
    if (c.id.startsWith('fuji_x100')) return 'X100';
    if (c.id.startsWith('fuji_gfx')) return 'G';
    if (c.id.startsWith('fuji_')) return 'X';
    if (c.id.startsWith('leica_q')) return 'Q';
    if (c.id == 'leica_sl3') return 'L';
    if (c.id.startsWith('leica_')) return 'M';
    if (c.id == 'hassy_xpan') return 'XPan';
    if (c.id == 'hassy_500cm' || c.id == 'hassy_503cw') return 'V';
    return 'XCD';
  }

  static (double, double) sensorFor(CameraProfile c) => switch (mountFor(c)) {
    'X' || 'X100' => (23.5, 15.6),
    'G' || 'XCD' => (43.8, 32.9),
    'V' => (56, 56),
    'XPan' => (65, 24),
    _ => (36, 24),
  };
  static LensProfile recommended(CameraProfile c) {
    final mount = mountFor(c);
    final target = switch (mount) {
      'V' => 80.0,
      'G' => 63.0,
      'XCD' => 45.0,
      'XPan' => 45.0,
      'X' || 'X100' => 23.0,
      'Q' => 28.0,
      _ => 35.0,
    };
    return all
            .where((l) => l.mount == mount && l.focal == target)
            .firstOrNull ??
        all.firstWhere((l) => l.mount == mount);
  }

  static String label(LensFamily f) => switch (f) {
    LensFamily.ultraWide => 'Ultra-wide',
    LensFamily.wide => 'Wide angle',
    LensFamily.standard => 'Standard prime',
    LensFamily.portrait => 'Portrait',
    LensFamily.telephoto => 'Telephoto',
    LensFamily.superTelephoto => 'Super telephoto',
    LensFamily.macro => 'Macro assistance',
    LensFamily.zoom => 'Zoom',
    LensFamily.circularFisheye => 'Circular fisheye',
    LensFamily.fullFrameFisheye => 'Full-frame fisheye',
    LensFamily.tiltShift => 'Tilt-shift',
    LensFamily.anamorphic => 'Anamorphic',
    LensFamily.petzval => 'Petzval',
    LensFamily.softFocus => 'Soft focus',
    LensFamily.helios => 'Helios-inspired',
    LensFamily.mirror => 'Mirror/reflex',
    LensFamily.pinhole => 'Pinhole',
    LensFamily.zonePlate => 'Zone plate',
    LensFamily.toy => 'Toy camera',
    LensFamily.selectiveFocus => 'Selective focus',
    LensFamily.diffusion => 'Diffusion',
    LensFamily.uncoated => 'Uncoated vintage',
    LensFamily.stereographic => 'Stereographic',
    LensFamily.prism => 'Prism',
  };
  static String description(LensFamily f) => switch (f) {
    LensFamily.circularFisheye =>
      'Curved image inside a black circle. Uses only the captured scene.',
    LensFamily.fullFrameFisheye =>
      'Edge-to-edge radial curvature without extra field of view.',
    LensFamily.tiltShift =>
      'Movable horizontal or vertical sharp band with miniature-style blur.',
    LensFamily.petzval || LensFamily.helios =>
      'Manual central focus region with swirling peripheral samples; no automatic subject detection.',
    LensFamily.mirror =>
      'Ring-shaped highlight sampling around a manual sharp region.',
    LensFamily.anamorphic =>
      'Cinematic crop with horizontal highlight streaks; no optical squeeze.',
    LensFamily.zonePlate => 'Concentric diffraction-inspired light spread.',
    LensFamily.selectiveFocus || LensFamily.portrait =>
      'Movable manual sharp region with gradual blur. No depth or subject-edge claim.',
    LensFamily.macro =>
      'Close-focus assistance and local detail; native minimum focus still applies.',
    LensFamily.prism => 'Repeated edge imagery and colour separation.',
    LensFamily.diffusion =>
      'Highlight-weighted light spread with gentle contrast.',
    LensFamily.pinhole =>
      'Soft detail and strong falloff; does not simulate a long exposure.',
    LensFamily.stereographic =>
      'Alternative radial mapping of the available scene.',
    LensFamily.toy =>
      'Barrel geometry, uneven edge softness and chromatic separation.',
    LensFamily.uncoated => 'Warm veiling glare and reduced optical contrast.',
    LensFamily.softFocus =>
      'Diffuse highlights with a retained central detail image.',
    _ =>
      'Capability-aware framing and subtle optical rendering. Perspective still depends on camera position.',
  };
}

class FramingPlan {
  final CameraLensInfo hardware;
  final double zoom, equivalent, effectiveMegapixels;
  const FramingPlan(
    this.hardware,
    this.zoom,
    this.equivalent,
    this.effectiveMegapixels,
  );
  static double baseEquivalent(CameraLensInfo c, AspectOption a) {
    final w = c.maxPhotoWidth.toDouble(), h = c.maxPhotoHeight.toDouble();
    if (w <= 0 || h <= 0) return c.focalLength35mm ?? 0;
    final long = math.max(w, h), short = math.min(w, h);
    final cw = math.min(long, short * a.ratio),
        ch = math.min(short, long / a.ratio);
    return (c.focalLength35mm ?? 0) *
        math.sqrt(w * w + h * h) /
        math.sqrt(cw * cw + ch * ch);
  }

  static List<FramingPlan> options(
    List<CameraLensInfo> cameras,
    double target,
    AspectOption aspect, {
    bool macro = false,
    double iso = 100,
  }) {
    final plans = <FramingPlan>[];
    for (final c in cameras.where((c) => c.isBack)) {
      final base = baseEquivalent(c, aspect);
      if (base <= 0) continue;
      final z = target / base;
      if (z < c.zoomMin - .01 || z > c.zoomMax + .01) continue;
      final crop = aspect.cropRect(c.maxPhotoWidth, c.maxPhotoHeight);
      plans.add(
        FramingPlan(
          c,
          z.clamp(c.zoomMin, c.zoomMax),
          target,
          crop.w * crop.h / (math.max(1, z) * math.max(1, z)) / 1e6,
        ),
      );
    }
    double score(FramingPlan p) {
      final focus = macro ? (p.hardware.minFocusDistanceM ?? 10) : 1.0;
      final aperture = p.hardware.aperture ?? 2.8;
      final noise = iso > 800 ? aperture * aperture : 1.0;
      return p.effectiveMegapixels / (focus * noise);
    }

    plans.sort((a, b) => score(b).compareTo(score(a)));
    return plans;
  }
}
