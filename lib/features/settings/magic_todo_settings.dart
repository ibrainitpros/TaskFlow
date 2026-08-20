import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/magic/spiciness_provider.dart';
import '../../core/theme/app_colors.dart';

/// Global "Spiciness" slider controlling Magic ToDo breakdown detail (1–5).
class MagicTodoSettings extends ConsumerWidget {
  const MagicTodoSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final spiciness = ref.watch(spicinessProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'MAGIC TODO',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: colors.textSecondary,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.6,
              ),
        ),
        const SizedBox(height: 4),
        Text(
          'Spiciness controls how granular AI breakdowns are.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colors.textMuted,
              ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Icon(Icons.auto_awesome, size: 16, color: AppColors.accent),
            const SizedBox(width: 8),
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 3,
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                  overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                ),
                child: Slider(
                  value: spiciness.toDouble(),
                  min: 1,
                  max: 5,
                  divisions: 4,
                  label: '$spiciness',
                  activeColor: AppColors.accent,
                  onChanged: (value) {
                    ref
                        .read(spicinessProvider.notifier)
                        .setSpiciness(value.round());
                  },
                ),
              ),
            ),
            SizedBox(
              width: 18,
              child: Text(
                '$spiciness',
                textAlign: TextAlign.end,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: colors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ),
          ],
        ),
        Text(
          _spicinessHint(spiciness),
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colors.textSecondary,
              ),
        ),
      ],
    );
  }

  static String _spicinessHint(int spiciness) {
    if (spiciness <= 2) return 'High-level: 2–3 summary steps';
    if (spiciness == 3) return 'Standard: 4–6 actionable steps';
    return 'Micro: 7–12 detailed steps';
  }
}
