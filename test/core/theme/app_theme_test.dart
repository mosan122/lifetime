import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifetime/core/theme/app_theme.dart';

void main() {
  test('tokens Tinta y papel', () {
    expect(AppTheme.cream, const Color(0xFFF5F5DC));
    expect(AppTheme.paper, const Color(0xFFFAF8EA));
    expect(AppTheme.ink, const Color(0xFF1F2A4D));
    expect(AppTheme.navy, AppTheme.ink);
    expect(AppTheme.text, const Color(0xFF26251F));
    expect(AppTheme.secondary, const Color(0xFF66604F));
    expect(AppTheme.sepia, const Color(0xFF74664A));
    expect(AppTheme.success, const Color(0xFF44614A));
    expect(AppTheme.error, const Color(0xFF8F372B));
    expect(AppTheme.divider, const Color(0xFFC9C9AC));
    expect(AppTheme.trail, const Color(0xFFB8954A));
    expect(AppTheme.radius, 2);
    expect(AppTheme.radiusSheet, 16);
  });

  test('ThemeData usa familias empaquetadas y tinta', () {
    final theme = AppTheme.light;
    expect(theme.scaffoldBackgroundColor, AppTheme.cream);
    expect(theme.colorScheme.primary, AppTheme.ink);
    expect(theme.colorScheme.onSurface, AppTheme.text);
    expect(theme.colorScheme.error, AppTheme.error);
    expect(theme.textTheme.headlineLarge?.fontFamily, AppTheme.displayFamily);
    expect(theme.textTheme.headlineLarge?.fontSize, 34);
    expect(theme.textTheme.headlineSmall?.fontFamily, AppTheme.displayFamily);
    expect(theme.textTheme.headlineSmall?.fontSize, 26);
    expect(theme.textTheme.bodyLarge?.fontFamily, AppTheme.uiFamily);
    expect(theme.textTheme.bodyLarge?.fontSize, 16);
    expect(theme.textTheme.bodyMedium?.fontSize, 14);
    expect(theme.textTheme.labelSmall?.fontFamily, AppTheme.uiFamily);
    expect(theme.textTheme.labelSmall?.fontWeight, FontWeight.w600);
    expect(AppTheme.story.fontFamily, AppTheme.storyFamily);
    expect(AppTheme.story.fontSize, 19);
  });
}
