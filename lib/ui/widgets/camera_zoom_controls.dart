import 'package:flutter/material.dart';
import '../theme/still_theme.dart';

class CameraZoomControls extends StatelessWidget {
  final double value, min, max;
  final ValueChanged<double>? onChanged;

  const CameraZoomControls({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: StillColors.matteBlack.withValues(alpha: 0.75),
      borderRadius: BorderRadius.circular(24),
    ),
    child: Row(
      children: [
        TextButton(
          onPressed: onChanged == null
              ? null
              : () => onChanged!(1.0.clamp(min, max)),
          child: Text(
            '${value.toStringAsFixed(1)}×',
            style: StillText.monoSmall.copyWith(color: StillColors.amber),
          ),
        ),
        Expanded(
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            activeColor: StillColors.amber,
            label: '${value.toStringAsFixed(1)}×',
            semanticFormatterCallback: (v) =>
                '${v.toStringAsFixed(1)} times zoom',
            onChanged: onChanged,
          ),
        ),
        if (max >= 2 && min <= 2)
          TextButton(
            onPressed: onChanged == null ? null : () => onChanged!(2),
            child: const Text('2×', style: StillText.monoSmall),
          ),
      ],
    ),
  );
}
