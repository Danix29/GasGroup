import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/services/app_update_service.dart';
import '../core/theme/theme_engine.dart';
import '../core/theme/theme_models.dart';
import 'providers.dart';
import 'router.dart';

/// Root Material 3 application shell reactive to theme, display mode, router
/// state, and automatic startup update checks.
class GasGroupApp extends ConsumerStatefulWidget {
  const GasGroupApp({super.key});

  @override
  ConsumerState<GasGroupApp> createState() => _GasGroupAppState();
}

class _GasGroupAppState extends ConsumerState<GasGroupApp> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        ref.read(appUpdateProvider.notifier).checkForUpdates(autoApply: kIsWeb),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final colorTheme = ref.watch(colorThemeProvider);
    final displayMode = ref.watch(displayModeProvider);
    final router = ref.watch(routerProvider);
    final updateState = ref.watch(appUpdateProvider);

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
      builder: (context, child) {
        final showUpdateBanner =
            updateState.status == AppUpdateStatus.updating ||
                updateState.status == AppUpdateStatus.updateAvailable;
        if (!showUpdateBanner || child == null) {
          return child ?? const SizedBox.shrink();
        }
        return Stack(
          children: [
            child,
            Positioned(
              left: 16,
              right: 16,
              top: MediaQuery.paddingOf(context).top + 8,
              child: Material(
                elevation: 6,
                borderRadius: BorderRadius.circular(14),
                color: Theme.of(context).colorScheme.primaryContainer,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          updateState.status == AppUpdateStatus.updating
                              ? 'Actualizando GasGroup a ${updateState.remoteDisplayLabel ?? 'la última versión'}...'
                              : 'Nueva versión ${updateState.remoteDisplayLabel ?? ''} disponible',
                          style: Theme.of(context)
                              .textTheme
                              .labelMedium
                              ?.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onPrimaryContainer,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ),
                      if (updateState.status == AppUpdateStatus.updateAvailable)
                        TextButton(
                          onPressed: () => ref
                              .read(appUpdateProvider.notifier)
                              .applyUpdateNow(),
                          child: const Text('Actualizar'),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
