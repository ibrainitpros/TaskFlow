import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../theme/app_colors.dart';

/// Compact build version label (e.g. `v1.0.0`).
class AppVersionLabel extends StatelessWidget {
  const AppVersionLabel({super.key});

  static Future<PackageInfo>? _info;

  static Future<PackageInfo> _load() =>
      _info ??= PackageInfo.fromPlatform();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return FutureBuilder<PackageInfo>(
      future: _load(),
      builder: (context, snapshot) {
        final version = snapshot.data?.version;
        if (version == null || version.isEmpty) {
          return const SizedBox.shrink();
        }
        return Text(
          'v$version',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: colors.textMuted,
                fontWeight: FontWeight.w500,
                letterSpacing: 0.2,
              ),
        );
      },
    );
  }
}
