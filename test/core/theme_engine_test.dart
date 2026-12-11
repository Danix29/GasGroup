// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gasgroup/core/theme/theme_engine.dart';
import 'package:gasgroup/core/theme/theme_models.dart';

void main() {
  group('Theme models', () {
    test('enums expose keys, Spanish labels, and fromKey parsing', () {
      expect(AppDisplayMode.light.key, 'light');
      expect(AppDisplayMode.light.labelEs, 'Claro');
      expect(AppDisplayMode.dark.labelEs, 'Oscuro');
      expect(AppDisplayMode.amoled.labelEs, 'AMOLED');
      expect(AppDisplayMode.system.labelEs, 'Sistema');
      expect(AppDisplayMode.fromKey('amoled'), AppDisplayMode.amoled);
      expect(AppDisplayMode.fromKey('unknown'), AppDisplayMode.system);
      expect(AppDisplayMode.fromKey(null), AppDisplayMode.system);

      expect(AppColorTheme.minimal.key, 'minimal');
      expect(AppColorTheme.minimal.labelEs, 'Minimal');
      expect(AppColorTheme.neon.labelEs, 'Neón');
      expect(AppColorTheme.pastel.labelEs, 'Pastel');
      expect(AppColorTheme.university.labelEs, 'Universitario');
      expect(AppColorTheme.fromKey('neon'), AppColorTheme.neon);
      expect(AppColorTheme.fromKey('missing'), AppColorTheme.minimal);

      expect(StartTabPreference.today.key, 'today');
      expect(StartTabPreference.today.labelEs, 'Hoy (Rápido)');
      expect(StartTabPreference.calendar.labelEs, 'Calendario');
      expect(StartTabPreference.fromKey('calendar'), StartTabPreference.calendar);
      expect(StartTabPreference.fromKey(null), StartTabPreference.today);

      expect(ActiveViewRole.driver.key, 'driver');
      expect(ActiveViewRole.driver.labelEs, 'Conductor');
      expect(ActiveViewRole.passenger.labelEs, 'Pasajero');
      expect(ActiveViewRole.fromKey('passenger'), ActiveViewRole.passenger);
      expect(ActiveViewRole.tryFromKey('invalid'), isNull);
      expect(ActiveViewRole.tryFromKey(null), isNull);
    });
  });

  group('ThemeEngine', () {
    test('AMOLED mode produces pure black scaffold and surface with dark brightness', () {
      for (final colorTheme in AppColorTheme.values) {
        final theme = ThemeEngine.buildTheme(
          colorTheme: colorTheme,
          displayMode: AppDisplayMode.amoled,
          platformBrightness: Brightness.light,
        );

        expect(theme.brightness, Brightness.dark);
        expect(theme.scaffoldBackgroundColor, const Color(0xFF000000));
        expect(theme.colorScheme.surface, const Color(0xFF000000));
        expect(theme.cardTheme.color, const Color(0xFF0D0D10));

        final ext = theme.extension<GasGroupThemeExtension>();
        expect(ext, isNotNull);
        expect(ext!.surfaceCardColor, const Color(0xFF0D0D10));
      }
    });

    test('light and dark modes use expected brightness and non-AMOLED surfaces', () {
      final lightTheme = ThemeEngine.buildTheme(
        colorTheme: AppColorTheme.minimal,
        displayMode: AppDisplayMode.light,
        platformBrightness: Brightness.dark,
      );
      expect(lightTheme.brightness, Brightness.light);
      expect(lightTheme.scaffoldBackgroundColor, isNot(const Color(0xFF000000)));

      final darkTheme = ThemeEngine.buildTheme(
        colorTheme: AppColorTheme.minimal,
        displayMode: AppDisplayMode.dark,
        platformBrightness: Brightness.light,
      );
      expect(darkTheme.brightness, Brightness.dark);
      expect(darkTheme.scaffoldBackgroundColor, isNot(const Color(0xFF000000)));
      expect(darkTheme.colorScheme.surface, isNot(const Color(0xFF000000)));
    });

    test('system mode resolves light and dark from platformBrightness', () {
      final systemLight = ThemeEngine.buildTheme(
        colorTheme: AppColorTheme.university,
        displayMode: AppDisplayMode.system,
        platformBrightness: Brightness.light,
      );
      expect(systemLight.brightness, Brightness.light);

      final systemDark = ThemeEngine.buildTheme(
        colorTheme: AppColorTheme.university,
        displayMode: AppDisplayMode.system,
        platformBrightness: Brightness.dark,
      );
      expect(systemDark.brightness, Brightness.dark);
    });

    test('all 4 color themes produce distinct primary colors and attach GasGroupThemeExtension', () {
      for (final mode in [AppDisplayMode.light, AppDisplayMode.dark, AppDisplayMode.amoled]) {
        final primaries = <Color>{};
        for (final colorTheme in AppColorTheme.values) {
          final theme = ThemeEngine.buildTheme(
            colorTheme: colorTheme,
            displayMode: mode,
            platformBrightness: Brightness.light,
          );
          expect(theme.useMaterial3, isTrue);
          primaries.add(theme.colorScheme.primary);

          final ext = theme.extension<GasGroupThemeExtension>();
          expect(ext, isNotNull);
          expect(ext!.fuelUpColor, isNot(equals(ext.fuelDownColor)));
          expect(ext.paidColor, isNot(equals(ext.pendingColor)));
        }
        expect(primaries.length, AppColorTheme.values.length);
      }
    });

    test('GasGroupThemeExtension supports copyWith and lerp', () {
      final a = ThemeEngine.buildTheme(
        colorTheme: AppColorTheme.minimal,
        displayMode: AppDisplayMode.light,
        platformBrightness: Brightness.light,
      ).extension<GasGroupThemeExtension>()!;

      final b = ThemeEngine.buildTheme(
        colorTheme: AppColorTheme.neon,
        displayMode: AppDisplayMode.amoled,
        platformBrightness: Brightness.dark,
      ).extension<GasGroupThemeExtension>()!;

      final copied = a.copyWith(savingsColor: const Color(0xFF123456));
      expect(copied.savingsColor, const Color(0xFF123456));
      expect(copied.fuelUpColor, a.fuelUpColor);

      final lerpedStart = a.lerp(b, 0.0);
      expect(lerpedStart.surfaceCardColor, a.surfaceCardColor);

      final lerpedEnd = a.lerp(b, 1.0);
      expect(lerpedEnd.surfaceCardColor, b.surfaceCardColor);

      final lerpedNull = a.lerp(null, 0.5);
      expect(lerpedNull.fuelUpColor, a.fuelUpColor);
    });
  });
}
