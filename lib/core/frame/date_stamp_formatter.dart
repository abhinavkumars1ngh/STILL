import '../metadata/capture_metadata.dart';
import 'frame_settings.dart';

/// Formats the classic quartz date-back string for Style B.
class DateStampFormatter {
  const DateStampFormatter._();

  static String format(DateTime dt, DateStampSettings settings) {
    final y2 = MetaFormat.two(dt.year % 100);
    final y = settings.twoDigitYear ? "'$y2" : '${dt.year}';
    final m = MetaFormat.two(dt.month);
    final d = MetaFormat.two(dt.day);
    final mon = MetaFormat.months[dt.month - 1];

    final datePart = switch (settings.format) {
      StampFormat.ymd2 => settings.twoDigitYear ? "'$y2 $m $d" : '${dt.year} $m $d',
      StampFormat.mdy => '$mon $d $y',
      StampFormat.dmy => settings.twoDigitYear ? '$d.$m.$y2' : '$d.$m.${dt.year}',
    };

    if (!settings.withTime) return datePart;
    final hh = MetaFormat.two(dt.hour);
    final mm = MetaFormat.two(dt.minute);
    return '$datePart  $hh:$mm';
  }
}
