// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Display brightness preference persisted per device.
enum AppDisplayMode {
  light('light', 'Claro'),
  dark('dark', 'Oscuro'),
  amoled('amoled', 'AMOLED'),
  system('system', 'Sistema');

  const AppDisplayMode(this.key, this.labelEs);

  final String key;
  final String labelEs;

  /// Parses [key] into an [AppDisplayMode], defaulting to [AppDisplayMode.system].
  static AppDisplayMode fromKey(String? key) {
    for (final value in values) {
      if (value.key == key) return value;
    }
    return AppDisplayMode.system;
  }
}

/// Visual color theme preset selectable per device.
enum AppColorTheme {
  minimal('minimal', 'Minimal'),
  neon('neon', 'Neón'),
  pastel('pastel', 'Pastel'),
  university('university', 'Universitario');

  const AppColorTheme(this.key, this.labelEs);

  final String key;
  final String labelEs;

  /// Parses [key] into an [AppColorTheme], defaulting to [AppColorTheme.minimal].
  static AppColorTheme fromKey(String? key) {
    for (final value in values) {
      if (value.key == key) return value;
    }
    return AppColorTheme.minimal;
  }
}

/// Preferred initial navigation tab on app launch.
enum StartTabPreference {
  today('today', 'Hoy (Rápido)'),
  calendar('calendar', 'Calendario');

  const StartTabPreference(this.key, this.labelEs);

  final String key;
  final String labelEs;

  /// Parses [key] into a [StartTabPreference], defaulting to [StartTabPreference.today].
  static StartTabPreference fromKey(String? key) {
    for (final value in values) {
      if (value.key == key) return value;
    }
    return StartTabPreference.today;
  }
}

/// Local UI role perspective (`Conductor` vs `Pasajero`).
enum ActiveViewRole {
  driver('driver', 'Conductor'),
  passenger('passenger', 'Pasajero');

  const ActiveViewRole(this.key, this.labelEs);

  final String key;
  final String labelEs;

  /// Parses [key] into an [ActiveViewRole], returning `null` if unset or unknown.
  static ActiveViewRole? tryFromKey(String? key) {
    if (key == null) return null;
    for (final value in values) {
      if (value.key == key) return value;
    }
    return null;
  }

  /// Parses [key] into an [ActiveViewRole], defaulting to [ActiveViewRole.driver].
  static ActiveViewRole fromKey(String? key) {
    return tryFromKey(key) ?? ActiveViewRole.driver;
  }
}

/// Semantic colors for fuel price deltas, savings, settlements, and card surfaces.
class GasGroupThemeExtension extends ThemeExtension<GasGroupThemeExtension> {
  const GasGroupThemeExtension({
    required this.fuelUpColor,
    required this.fuelDownColor,
    required this.savingsColor,
    required this.paidColor,
    required this.pendingColor,
    required this.warningDeltaColor,
    required this.surfaceCardColor,
    required this.subtleBorderColor,
  });

  final Color fuelUpColor;
  final Color fuelDownColor;
  final Color savingsColor;
  final Color paidColor;
  final Color pendingColor;
  final Color warningDeltaColor;
  final Color surfaceCardColor;
  final Color subtleBorderColor;

  /// Convenience lookup from the nearest [Theme].
  static GasGroupThemeExtension of(BuildContext context) {
    return Theme.of(context).extension<GasGroupThemeExtension>()!;
  }

  @override
  GasGroupThemeExtension copyWith({
    Color? fuelUpColor,
    Color? fuelDownColor,
    Color? savingsColor,
    Color? paidColor,
    Color? pendingColor,
    Color? warningDeltaColor,
    Color? surfaceCardColor,
    Color? subtleBorderColor,
  }) {
    return GasGroupThemeExtension(
      fuelUpColor: fuelUpColor ?? this.fuelUpColor,
      fuelDownColor: fuelDownColor ?? this.fuelDownColor,
      savingsColor: savingsColor ?? this.savingsColor,
      paidColor: paidColor ?? this.paidColor,
      pendingColor: pendingColor ?? this.pendingColor,
      warningDeltaColor: warningDeltaColor ?? this.warningDeltaColor,
      surfaceCardColor: surfaceCardColor ?? this.surfaceCardColor,
      subtleBorderColor: subtleBorderColor ?? this.subtleBorderColor,
    );
  }

  @override
  GasGroupThemeExtension lerp(
    covariant ThemeExtension<GasGroupThemeExtension>? other,
    double t,
  ) {
    if (other is! GasGroupThemeExtension) return this;
    return GasGroupThemeExtension(
      fuelUpColor: Color.lerp(fuelUpColor, other.fuelUpColor, t)!,
      fuelDownColor: Color.lerp(fuelDownColor, other.fuelDownColor, t)!,
      savingsColor: Color.lerp(savingsColor, other.savingsColor, t)!,
      paidColor: Color.lerp(paidColor, other.paidColor, t)!,
      pendingColor: Color.lerp(pendingColor, other.pendingColor, t)!,
      warningDeltaColor: Color.lerp(
        warningDeltaColor,
        other.warningDeltaColor,
        t,
      )!,
      surfaceCardColor: Color.lerp(
        surfaceCardColor,
        other.surfaceCardColor,
        t,
      )!,
      subtleBorderColor: Color.lerp(
        subtleBorderColor,
        other.subtleBorderColor,
        t,
      )!,
    );
  }
}
