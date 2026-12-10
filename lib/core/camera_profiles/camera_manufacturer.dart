/// Supported camera manufacturers in the STILL. camera library.
///
/// Manufacturer and camera model names are used descriptively to identify
/// aesthetic inspiration only — STILL. is independent and not affiliated with
/// any camera manufacturer.
enum CameraManufacturer {
  fujifilm('FUJIFILM', 'Fujifilm', 'Film simulation & everyday colour science'),
  leica('LEICA', 'Leica', 'Expressive contrast & documentary clarity'),
  hasselblad('HASSELBLAD', 'Hasselblad', 'Natural colour & smooth tonal transitions');

  final String upperLabel;
  final String displayName;
  final String philosophy;
  const CameraManufacturer(this.upperLabel, this.displayName, this.philosophy);

  static CameraManufacturer fromId(String? id) =>
      CameraManufacturer.values.firstWhere(
        (m) => m.name == id,
        orElse: () => CameraManufacturer.fujifilm,
      );
}
