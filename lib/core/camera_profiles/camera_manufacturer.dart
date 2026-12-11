/// Camera manufacturers represented in the STILL. Photographic Heritage Library.
///
/// Manufacturer and camera model names are used descriptively to identify
/// aesthetic and historical inspiration only — STILL. is independent and not
/// affiliated with or endorsed by any camera manufacturer.
enum CameraManufacturer {
  fujifilm('FUJIFILM', 'Fujifilm', 'Film heritage & modern colour science'),
  leica('LEICA', 'Leica', 'Documentary rangefinders & tonal clarity'),
  hasselblad('HASSELBLAD', 'Hasselblad', 'Medium-format natural colour & precision'),
  mamiya('MAMIYA', 'Mamiya', 'Fashion, editorial & medium-format portraiture'),
  pentax('PENTAX', 'Pentax', 'Classic SLRs, medium format & half-frame'),
  contax('CONTAX', 'Contax', 'Zeiss optics & refined analogue compacts'),
  yashica('YASHICA', 'Yashica', 'Accessible classics, TLRs & point-and-shoots'),
  nikon('NIKON', 'Nikon', 'Photojournalism, F-system SLRs & digital'),
  canon('CANON', 'Canon', 'Iconic FD/EF/RF SLRs & compact rangefinders'),
  olympus('OLYMPUS', 'Olympus', 'Compact engineering, OM SLRs & half-frame'),
  rollei('ROLLEI', 'Rollei', 'Square twin-lens reflexes & pocket 35mm'),
  ricoh('RICOH', 'Ricoh', 'Discreet fixed-lens street photography'),
  polaroid('POLAROID', 'Polaroid', 'Instant-film photography & tactile prints'),
  kodak('KODAK', 'Kodak', 'Accessible box-camera & snapshot heritage'),
  lomography('LOMOGRAPHY', 'Lomography', 'Experimental optics, panoramas & toy cameras'),
  largeFormat('LARGE FORMAT', 'Large Format', '4×5 field & view cameras');

  final String upperLabel;
  final String displayName;
  final String philosophy;
  const CameraManufacturer(this.upperLabel, this.displayName, this.philosophy);

  /// The three primary manufacturers pinned to the main camera screen strip.
  static const List<CameraManufacturer> primaryBar = [
    CameraManufacturer.fujifilm,
    CameraManufacturer.leica,
    CameraManufacturer.hasselblad,
  ];

  static CameraManufacturer fromId(String? id) =>
      CameraManufacturer.values.firstWhere(
        (m) => m.name == id,
        orElse: () => CameraManufacturer.fujifilm,
      );
}
