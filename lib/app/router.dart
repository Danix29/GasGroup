import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme/theme_models.dart';
import '../features/onboarding/onboarding_screen.dart';
import 'providers.dart';

/// Canonical route paths used across the GasGroup shell and onboarding flow.
abstract final class AppRoutes {
  static const String onboarding = '/onboarding';
  static const String today = '/today';
  static const String calendar = '/calendar';
  static const String charts = '/charts';
  static const String settings = '/settings';
}

/// Maps a persisted [StartTabPreference] to its canonical shell route path.
String routeForStartTab(StartTabPreference preference) {
  return switch (preference) {
    StartTabPreference.today => AppRoutes.today,
    StartTabPreference.calendar => AppRoutes.calendar,
  };
}

enum _SessionStatus {
  unconfigured,
  partialStale,
  validating,
  valid,
  stale,
}

final _sessionStatusProvider = Provider<_SessionStatus>((ref) {
  final session = ref.watch(sessionProvider);
  final hasAnyPartialSession =
      (session.groupId?.isNotEmpty ?? false) ||
      (session.memberId?.isNotEmpty ?? false);

  if (!session.isConfigured) {
    return hasAnyPartialSession
        ? _SessionStatus.partialStale
        : _SessionStatus.unconfigured;
  }

  final groupAsync = ref.watch(currentGroupProvider);
  final membersAsync = ref.watch(groupMembersProvider);

  final loadedGroup = groupAsync.hasValue ? groupAsync.value : null;
  final groupMissing = !groupAsync.isLoading &&
      groupAsync.hasValue &&
      (loadedGroup == null || loadedGroup.id != session.groupId);

  final memberMissing = !membersAsync.isLoading &&
      membersAsync.hasValue &&
      !membersAsync.requireValue.any(
        (m) => m.id == session.memberId && m.groupId == session.groupId,
      );

  if (groupMissing || memberMissing) {
    return _SessionStatus.stale;
  }

  if (groupAsync.isLoading || membersAsync.isLoading) {
    return _SessionStatus.validating;
  }

  return _SessionStatus.valid;
});

/// Global [GoRouter] configured with onboarding session guard and 4-tab shell.
final routerProvider = Provider<GoRouter>((ref) {
  final coordinator = _RouterRefreshCoordinator(ref);
  final initialSession = ref.read(sessionProvider);
  final initialRoute = initialSession.isConfigured
      ? routeForStartTab(ref.read(startTabProvider))
      : AppRoutes.onboarding;

  final router = GoRouter(
    initialLocation: initialRoute,
    refreshListenable: coordinator,
    redirect: (context, state) {
      final location = state.matchedLocation;
      final status = coordinator.evaluateAndSync();
      final isAllowedInShell =
          status == _SessionStatus.valid || status == _SessionStatus.validating;

      if (!isAllowedInShell) {
        return location == AppRoutes.onboarding ? null : AppRoutes.onboarding;
      }

      if (location == AppRoutes.onboarding || location == '/') {
        return routeForStartTab(ref.read(startTabProvider));
      }

      return null;
    },
    routes: [
      GoRoute(
        path: AppRoutes.onboarding,
        builder: (context, state) => const OnboardingScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return _GasGroupShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.today,
                builder: (context, state) => const _TabPlaceholderScreen(
                  title: 'Hoy · Modo Rápido',
                  subtitle: 'Registro diario de viajes y reparto rápido.',
                  icon: Icons.directions_car_rounded,
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.calendar,
                builder: (context, state) => const _TabPlaceholderScreen(
                  title: 'Calendario · Trayectos',
                  subtitle: 'Historial mensual por día y viajes especiales.',
                  icon: Icons.calendar_month_rounded,
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.charts,
                builder: (context, state) => const _TabPlaceholderScreen(
                  title: 'Gráficas y Balance',
                  subtitle: 'Evolución de gasolina, ahorro y liquidaciones.',
                  icon: Icons.bar_chart_rounded,
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.settings,
                builder: (context, state) => const _TabPlaceholderScreen(
                  title: 'Ajustes y Temas',
                  subtitle: 'Preferencias visuales, coche, gasolinera y grupo.',
                  icon: Icons.settings_rounded,
                ),
              ),
            ],
          ),
        ],
      ),
    ],
  );

  ref.onDispose(() {
    coordinator.dispose();
    router.dispose();
  });

  return router;
});

class _RouterRefreshCoordinator extends ChangeNotifier {
  _RouterRefreshCoordinator(this._ref) {
    _ref.listen<_SessionStatus>(
      _sessionStatusProvider,
      (_, next) {
        _syncStatus(next);
        if (!_disposed) {
          notifyListeners();
        }
      },
      fireImmediately: true,
    );
  }

  final Ref _ref;
  bool _isClearingSession = false;
  bool _disposed = false;

  _SessionStatus evaluateAndSync() {
    final status = _ref.read(_sessionStatusProvider);
    _syncStatus(status);
    return status;
  }

  void _syncStatus(_SessionStatus status) {
    if (status == _SessionStatus.stale || status == _SessionStatus.partialStale) {
      _scheduleClearSession();
    }
  }

  void _scheduleClearSession() {
    if (_isClearingSession || _disposed) return;
    _isClearingSession = true;
    Future<void>.microtask(() async {
      try {
        if (!_disposed) {
          await _ref.read(sessionProvider.notifier).clearSession();
        }
      } finally {
        _isClearingSession = false;
      }
    });
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class _GasGroupShell extends ConsumerWidget {
  const _GasGroupShell({required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groupAsync = ref.watch(currentGroupProvider);
    final isValidatingGroup = groupAsync.isLoading && !groupAsync.hasValue;

    return Scaffold(
      body: Column(
        children: [
          if (isValidatingGroup) const LinearProgressIndicator(minHeight: 2),
          Expanded(child: navigationShell),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: navigationShell.currentIndex,
        onDestinationSelected: (index) {
          navigationShell.goBranch(
            index,
            initialLocation: index == navigationShell.currentIndex,
          );
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.directions_car_outlined),
            selectedIcon: Icon(Icons.directions_car_rounded),
            label: 'Hoy',
          ),
          NavigationDestination(
            icon: Icon(Icons.calendar_month_outlined),
            selectedIcon: Icon(Icons.calendar_month_rounded),
            label: 'Calendario',
          ),
          NavigationDestination(
            icon: Icon(Icons.bar_chart_outlined),
            selectedIcon: Icon(Icons.bar_chart_rounded),
            label: 'Gráficas',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings_rounded),
            label: 'Ajustes',
          ),
        ],
      ),
    );
  }
}

class _TabPlaceholderScreen extends ConsumerWidget {
  const _TabPlaceholderScreen({
    required this.title,
    required this.subtitle,
    required this.icon,
  });

  final String title;
  final String subtitle;
  final IconData icon;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final group = ref.watch(currentGroupProvider).value;
    final member = ref.watch(activeMemberProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 28,
                    backgroundColor: theme.colorScheme.primaryContainer,
                    child: Icon(
                      icon,
                      size: 28,
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (group != null) ...[
                    Text(
                      group.name,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 4),
                  ],
                  if (member != null) ...[
                    Text(
                      'Sesión activa: ${member.name} (${member.role.label})',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                  ],
                  Text(
                    subtitle,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
