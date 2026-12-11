// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'theme_models.dart';

/// Builds Material 3 [ThemeData] instances for all GasGroup themes and modes.
abstract final class ThemeEngine {
  static const Color _amoledBlack = Color(0xFF000000);
  static const Color _amoledCard = Color(0xFF0D0D10);

  /// Resolves the effective [Brightness] from [displayMode] and [platformBrightness].
  static Brightness resolveBrightness(
    AppDisplayMode displayMode,
    Brightness platformBrightness,
  ) {
    return switch (displayMode) {
      AppDisplayMode.light => Brightness.light,
      AppDisplayMode.dark || AppDisplayMode.amoled => Brightness.dark,
      AppDisplayMode.system => platformBrightness,
    };
  }

  /// Builds a complete Material 3 [ThemeData] with [GasGroupThemeExtension].
  static ThemeData buildTheme({
    required AppColorTheme colorTheme,
    required AppDisplayMode displayMode,
    required Brightness platformBrightness,
  }) {
    final brightness = resolveBrightness(displayMode, platformBrightness);
    final isAmoled = displayMode == AppDisplayMode.amoled;
    final isDark = brightness == Brightness.dark;
    final palette = _paletteFor(colorTheme, isDark: isDark, isAmoled: isAmoled);

    final colorScheme = isDark
        ? ColorScheme.dark(
            primary: palette.primary,
            onPrimary: palette.onPrimary,
            primaryContainer: palette.primaryContainer,
            onPrimaryContainer: palette.onPrimaryContainer,
            secondary: palette.secondary,
            onSecondary: palette.onSecondary,
            secondaryContainer: palette.secondaryContainer,
            onSecondaryContainer: palette.onSecondaryContainer,
            tertiary: palette.tertiary,
            onTertiary: palette.onTertiary,
            error: palette.error,
            onError: palette.onError,
            surface: palette.surface,
            onSurface: palette.onSurface,
            onSurfaceVariant: palette.onSurfaceVariant,
            outline: palette.border,
            outlineVariant: palette.border.withValues(alpha: 0.65),
            surfaceContainerLowest: isAmoled
                ? _amoledBlack
                : palette.scaffoldBackground,
            surfaceContainerLow: isAmoled
                ? const Color(0xFF08080A)
                : palette.cardSurface,
            surfaceContainer: palette.cardSurface,
            surfaceContainerHigh: isAmoled
                ? const Color(0xFF141418)
                : palette.elevatedSurface,
            surfaceContainerHighest: isAmoled
                ? const Color(0xFF1B1B21)
                : palette.highestSurface,
          )
        : ColorScheme.light(
            primary: palette.primary,
            onPrimary: palette.onPrimary,
            primaryContainer: palette.primaryContainer,
            onPrimaryContainer: palette.onPrimaryContainer,
            secondary: palette.secondary,
            onSecondary: palette.onSecondary,
            secondaryContainer: palette.secondaryContainer,
            onSecondaryContainer: palette.onSecondaryContainer,
            tertiary: palette.tertiary,
            onTertiary: palette.onTertiary,
            error: palette.error,
            onError: palette.onError,
            surface: palette.surface,
            onSurface: palette.onSurface,
            onSurfaceVariant: palette.onSurfaceVariant,
            outline: palette.border,
            outlineVariant: palette.border.withValues(alpha: 0.65),
            surfaceContainerLowest: palette.cardSurface,
            surfaceContainerLow: palette.scaffoldBackground,
            surfaceContainer: palette.elevatedSurface,
            surfaceContainerHigh: palette.highestSurface,
            surfaceContainerHighest: palette.highestSurface,
          );

    final extension = GasGroupThemeExtension(
      fuelUpColor: isDark ? const Color(0xFFFF6B6B) : const Color(0xFFD9383A),
      fuelDownColor: isDark ? const Color(0xFF34D399) : const Color(0xFF15803D),
      savingsColor: isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0F766E),
      paidColor: isDark ? const Color(0xFF4ADE80) : const Color(0xFF16A34A),
      pendingColor: isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706),
      warningDeltaColor: isDark
          ? const Color(0xFFFB923C)
          : const Color(0xFFEA580C),
      surfaceCardColor: palette.cardSurface,
      subtleBorderColor: palette.border,
    );

    final borderSide = BorderSide(
      color: palette.border,
      width: isAmoled ? 1.0 : 0.85,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: palette.scaffoldBackground,
      canvasColor: palette.scaffoldBackground,
      cardTheme: CardThemeData(
        color: palette.cardSurface,
        elevation: 0,
        margin: EdgeInsets.zero,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: borderSide,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: palette.scaffoldBackground,
        foregroundColor: palette.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: isAmoled ? _amoledBlack : palette.cardSurface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: palette.primary.withValues(alpha: isDark ? 0.22 : 0.14),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? palette.primary : palette.onSurfaceVariant,
          );
        }),
      ),
      dividerTheme: DividerThemeData(
        color: palette.border,
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isAmoled
            ? _amoledCard
            : (isDark ? palette.elevatedSurface : palette.scaffoldBackground),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: borderSide,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: borderSide,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: palette.primary, width: 1.5),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: palette.cardSurface,
        selectedColor: palette.primary.withValues(alpha: isDark ? 0.22 : 0.14),
        side: borderSide,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        ),
      ),
      extensions: <ThemeExtension<dynamic>>[extension],
    );
  }

  static _ThemePalette _paletteFor(
    AppColorTheme theme, {
    required bool isDark,
    required bool isAmoled,
  }) {
    return switch (theme) {
      AppColorTheme.minimal => isDark
          ? _ThemePalette(
              primary: const Color(0xFF7CB2DE),
              onPrimary: const Color(0xFF082035),
              primaryContainer: const Color(0xFF1D3E5C),
              onPrimaryContainer: const Color(0xFFD6E6F4),
              secondary: const Color(0xFF9FB2C7),
              onSecondary: const Color(0xFF13202C),
              secondaryContainer: const Color(0xFF2B3847),
              onSecondaryContainer: const Color(0xFFDEE6EE),
              tertiary: const Color(0xFF77C5C2),
              onTertiary: const Color(0xFF082625),
              error: const Color(0xFFFF8A8A),
              onError: const Color(0xFF420808),
              scaffoldBackground:
                  isAmoled ? _amoledBlack : const Color(0xFF101318),
              surface: isAmoled ? _amoledBlack : const Color(0xFF101318),
              cardSurface: isAmoled ? _amoledCard : const Color(0xFF171C23),
              elevatedSurface:
                  isAmoled ? const Color(0xFF141418) : const Color(0xFF1F2630),
              highestSurface:
                  isAmoled ? const Color(0xFF1B1B21) : const Color(0xFF28303D),
              onSurface: const Color(0xFFF1F4F8),
              onSurfaceVariant: const Color(0xFFA3B0C0),
              border: isAmoled
                  ? const Color(0xFF22252C)
                  : const Color(0xFF29323F),
            )
          : const _ThemePalette(
              primary: Color(0xFF2B597F),
              onPrimary: Colors.white,
              primaryContainer: Color(0xFFD6E6F4),
              onPrimaryContainer: Color(0xFF0E2942),
              secondary: Color(0xFF526375),
              onSecondary: Colors.white,
              secondaryContainer: Color(0xFFDEE6EE),
              onSecondaryContainer: Color(0xFF1A2530),
              tertiary: Color(0xFF3E7B79),
              onTertiary: Colors.white,
              error: Color(0xFFBA1A1A),
              onError: Colors.white,
              scaffoldBackground: Color(0xFFF6F8FA),
              surface: Color(0xFFF6F8FA),
              cardSurface: Color(0xFFFFFFFF),
              elevatedSurface: Color(0xFFEDF1F5),
              highestSurface: Color(0xFFE3E9F0),
              onSurface: Color(0xFF131A22),
              onSurfaceVariant: Color(0xFF596574),
              border: Color(0xFFE0E6ED),
            ),
      AppColorTheme.neon => isDark
          ? _ThemePalette(
              primary: const Color(0xFF00E5FF),
              onPrimary: const Color(0xFF002026),
              primaryContainer: const Color(0xFF004854),
              onPrimaryContainer: const Color(0xFFB5F8FF),
              secondary: const Color(0xFFB47CFF),
              onSecondary: const Color(0xFF21004D),
              secondaryContainer: const Color(0xFF3A1A6E),
              onSecondaryContainer: const Color(0xFFEDE2FF),
              tertiary: const Color(0xFFFF5CA8),
              onTertiary: const Color(0xFF3A001E),
              error: const Color(0xFFFF6B81),
              onError: const Color(0xFF42000E),
              scaffoldBackground:
                  isAmoled ? _amoledBlack : const Color(0xFF0B0E17),
              surface: isAmoled ? _amoledBlack : const Color(0xFF0B0E17),
              cardSurface: isAmoled ? _amoledCard : const Color(0xFF131826),
              elevatedSurface:
                  isAmoled ? const Color(0xFF141418) : const Color(0xFF1A2135),
              highestSurface:
                  isAmoled ? const Color(0xFF1B1B21) : const Color(0xFF232C44),
              onSurface: const Color(0xFFF2F6FF),
              onSurfaceVariant: const Color(0xFF9EABC4),
              border: isAmoled
                  ? const Color(0xFF1F2B38)
                  : const Color(0xFF26314A),
            )
          : const _ThemePalette(
              primary: Color(0xFF008BA3),
              onPrimary: Colors.white,
              primaryContainer: Color(0xFFC8F7FF),
              onPrimaryContainer: Color(0xFF00323D),
              secondary: Color(0xFF7C3AED),
              onSecondary: Colors.white,
              secondaryContainer: Color(0xFFEDE2FF),
              onSecondaryContainer: Color(0xFF2A0C5E),
              tertiary: Color(0xFFE11D74),
              onTertiary: Colors.white,
              error: Color(0xFFC81E3A),
              onError: Colors.white,
              scaffoldBackground: Color(0xFFF4F7FB),
              surface: Color(0xFFF4F7FB),
              cardSurface: Color(0xFFFFFFFF),
              elevatedSurface: Color(0xFFEAF0F7),
              highestSurface: Color(0xFFDFE8F2),
              onSurface: Color(0xFF0F172A),
              onSurfaceVariant: Color(0xFF526078),
              border: Color(0xFFDCE4EF),
            ),
      AppColorTheme.pastel => isDark
          ? _ThemePalette(
              primary: const Color(0xFFB8AEFF),
              onPrimary: const Color(0xFF231954),
              primaryContainer: const Color(0xFF3D3478),
              onPrimaryContainer: const Color(0xFFECE8FF),
              secondary: const Color(0xFF8BE0C3),
              onSecondary: const Color(0xFF0C3427),
              secondaryContainer: const Color(0xFF234D40),
              onSecondaryContainer: const Color(0xFFDDF5EC),
              tertiary: const Color(0xFFFFB79E),
              onTertiary: const Color(0xFF3F190D),
              error: const Color(0xFFFF9AA2),
              onError: const Color(0xFF420C14),
              scaffoldBackground:
                  isAmoled ? _amoledBlack : const Color(0xFF14121B),
              surface: isAmoled ? _amoledBlack : const Color(0xFF14121B),
              cardSurface: isAmoled ? _amoledCard : const Color(0xFF1D1A27),
              elevatedSurface:
                  isAmoled ? const Color(0xFF141418) : const Color(0xFF262233),
              highestSurface:
                  isAmoled ? const Color(0xFF1B1B21) : const Color(0xFF302B40),
              onSurface: const Color(0xFFF5F2FC),
              onSurfaceVariant: const Color(0xFFB7B0CC),
              border: isAmoled
                  ? const Color(0xFF262332)
                  : const Color(0xFF322D43),
            )
          : const _ThemePalette(
              primary: Color(0xFF7B6FD0),
              onPrimary: Colors.white,
              primaryContainer: Color(0xFFECE8FF),
              onPrimaryContainer: Color(0xFF2B2261),
              secondary: Color(0xFF4CA88B),
              onSecondary: Colors.white,
              secondaryContainer: Color(0xFFDDF5EC),
              onSecondaryContainer: Color(0xFF123C2F),
              tertiary: Color(0xFFE58C72),
              onTertiary: Color(0xFF3E180D),
              error: Color(0xFFC94A5A),
              onError: Colors.white,
              scaffoldBackground: Color(0xFFFAF8FE),
              surface: Color(0xFFFAF8FE),
              cardSurface: Color(0xFFFFFFFF),
              elevatedSurface: Color(0xFFF2EEFA),
              highestSurface: Color(0xFFE9E3F6),
              onSurface: Color(0xFF1F1B2E),
              onSurfaceVariant: Color(0xFF665F7D),
              border: Color(0xFFEBE5F5),
            ),
      AppColorTheme.university => isDark
          ? _ThemePalette(
              primary: const Color(0xFFE06D84),
              onPrimary: const Color(0xFF3D0613),
              primaryContainer: const Color(0xFF631426),
              onPrimaryContainer: const Color(0xFFFFDCE2),
              secondary: const Color(0xFFE5B84B),
              onSecondary: const Color(0xFF2B1D00),
              secondaryContainer: const Color(0xFF523C0A),
              onSecondaryContainer: const Color(0xFFFFF0C7),
              tertiary: const Color(0xFF8DA5C9),
              onTertiary: const Color(0xFF0E2038),
              error: const Color(0xFFFF897D),
              onError: const Color(0xFF440905),
              scaffoldBackground:
                  isAmoled ? _amoledBlack : const Color(0xFF161113),
              surface: isAmoled ? _amoledBlack : const Color(0xFF161113),
              cardSurface: isAmoled ? _amoledCard : const Color(0xFF21191C),
              elevatedSurface:
                  isAmoled ? const Color(0xFF141418) : const Color(0xFF2B2024),
              highestSurface:
                  isAmoled ? const Color(0xFF1B1B21) : const Color(0xFF35282D),
              onSurface: const Color(0xFFFAF3F4),
              onSurfaceVariant: const Color(0xFFC7B3B8),
              border: isAmoled
                  ? const Color(0xFF2A2024)
                  : const Color(0xFF382A2F),
            )
          : const _ThemePalette(
              primary: Color(0xFF8C1D35),
              onPrimary: Colors.white,
              primaryContainer: Color(0xFFFFDCE2),
              onPrimaryContainer: Color(0xFF400714),
              secondary: Color(0xFFC28E23),
              onSecondary: Color(0xFF2A1C00),
              secondaryContainer: Color(0xFFFFF0C7),
              onSecondaryContainer: Color(0xFF3B2900),
              tertiary: Color(0xFF4A5D7A),
              onTertiary: Colors.white,
              error: Color(0xFFB3261E),
              onError: Colors.white,
              scaffoldBackground: Color(0xFFFBF8F6),
              surface: Color(0xFFFBF8F6),
              cardSurface: Color(0xFFFFFFFF),
              elevatedSurface: Color(0xFFF4EDE9),
              highestSurface: Color(0xFFECE2DC),
              onSurface: Color(0xFF221719),
              onSurfaceVariant: Color(0xFF6B585C),
              border: Color(0xFFEEDFD9),
            ),
    };
  }
}

class _ThemePalette {
  const _ThemePalette({
    required this.primary,
    required this.onPrimary,
    required this.primaryContainer,
    required this.onPrimaryContainer,
    required this.secondary,
    required this.onSecondary,
    required this.secondaryContainer,
    required this.onSecondaryContainer,
    required this.tertiary,
    required this.onTertiary,
    required this.error,
    required this.onError,
    required this.scaffoldBackground,
    required this.surface,
    required this.cardSurface,
    required this.elevatedSurface,
    required this.highestSurface,
    required this.onSurface,
    required this.onSurfaceVariant,
    required this.border,
  });

  final Color primary;
  final Color onPrimary;
  final Color primaryContainer;
  final Color onPrimaryContainer;
  final Color secondary;
  final Color onSecondary;
  final Color secondaryContainer;
  final Color onSecondaryContainer;
  final Color tertiary;
  final Color onTertiary;
  final Color error;
  final Color onError;
  final Color scaffoldBackground;
  final Color surface;
  final Color cardSurface;
  final Color elevatedSurface;
  final Color highestSurface;
  final Color onSurface;
  final Color onSurfaceVariant;
  final Color border;
}
