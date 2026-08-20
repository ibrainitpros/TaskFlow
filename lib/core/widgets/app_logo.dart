import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// TaskFlow brand mark (flowchart icon) with optional wordmark.
class AppLogo extends StatelessWidget {
  const AppLogo({
    super.key,
    this.size = 64,
    this.showWordmark = false,
    this.wordmarkStyle,
    this.spacing = 12,
  });

  static const assetPath = 'assets/branding/app_icon.png';

  final double size;
  final bool showWordmark;
  final TextStyle? wordmarkStyle;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    final mark = ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.22),
      child: Image.asset(
        assetPath,
        width: size,
        height: size,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.medium,
      ),
    );

    if (!showWordmark) return mark;

    final style = wordmarkStyle ??
        Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: context.colors.textPrimary,
            );

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        mark,
        SizedBox(width: spacing),
        Flexible(
          child: Text(
            'TaskFlow',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
      ],
    );
  }
}
