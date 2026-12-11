import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme/theme_engine.dart';
import '../core/theme/theme_models.dart';
import 'providers.dart';
import 'router.dart';

/// Root Material 3 application shell reactive to theme, display mode, and router state.
class GasGroupApp extends ConsumerWidget {
  const GasGroupApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorTheme = ref.watch(colorThemeProvider);
    final displayMode = ref.watch(displayModeProvider);
    final router = ref.watch(routerProvider);

    final lightTheme = ThemeEngine.buildTheme(
      colorTheme: colorTheme,
      displayMode: displayMode == AppDisplayMode.system
          ? AppDisplayMode.system
          : AppDisplayMode.light,
      platformBrightness: Brightness.light,
    );

    final darkTheme = ThemeEngine.buildTheme(
      colorTheme: colorTheme,
      displayMode: displayMode == AppDisplayMode.amoled
          ? AppDisplayMode.amoled
          : AppDisplayMode.dark,
      platformBrightness: Brightness.dark,
    );

    final themeMode = switch (displayMode) {
      AppDisplayMode.light => ThemeMode.light,
      AppDisplayMode.dark || AppDisplayMode.amoled => ThemeMode.dark,
      AppDisplayMode.system => ThemeMode.system,
    };

    return MaterialApp.router(
      title: 'GasGroup',
      debugShowCheckedModeBanner: false,
      theme: lightTheme,
      darkTheme: darkTheme,
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}
