import 'package:flutter/material.dart';

import 'app_colors.dart';

abstract final class AppTextStyles {
  static const titleLarge = TextStyle(
    fontFamily: 'Manrope',
    fontSize: 22,
    height: 28 / 22,
    fontWeight: FontWeight.w700,
    color: AppColors.onSurface,
  );

  static const titleMedium = TextStyle(
    fontFamily: 'Manrope',
    fontSize: 16,
    height: 24 / 16,
    fontWeight: FontWeight.w700,
    color: AppColors.onSurface,
  );

  static const bodyMedium = TextStyle(
    fontFamily: 'Manrope',
    fontSize: 16,
    height: 24 / 16,
    color: AppColors.onSurfaceVariant,
  );

  static const bodySmall = TextStyle(
    fontFamily: 'Manrope',
    fontSize: 12,
    height: 16 / 12,
    color: AppColors.onSurfaceVariant,
  );
}
