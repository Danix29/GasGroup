import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/services/app_update_service.dart';
import '../profile/member_profile_sheet.dart';
import 'car_fuel_section.dart';
import 'consumption_profile_section.dart';
import 'members_section.dart';
import 'theme_picker_section.dart';

/// "Ajustes, Temas y Modos" tab screen combining device-local visual/role
/// preferences, shared car/station configuration, and group member management.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groupAsync = ref.watch(currentGroupProvider);
    final membersAsync = ref.watch(groupMembersProvider);
    final group = groupAsync.value;
    final activeMember = ref.watch(activeMemberProvider);
    final viewRole = ref.watch(effectiveViewRoleProvider);
    final isLocalMode = ref.watch(isLocalModeProvider);

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    if (group == null && (groupAsync.isLoading || membersAsync.isLoading)) {
      return const Scaffold(
        body: SafeArea(
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    if (group == null) {
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'No se pudo cargar el grupo activo.',
                    style: theme.textTheme.bodyLarge,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: () =>
                        ref.read(sessionProvider.notifier).clearSession(),
                    icon: const Icon(Icons.logout_rounded),
                    label: const Text('Volver al inicio'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final subtitleParts = <String>[
      if (group.name.isNotEmpty) group.name,
      if (activeMember != null)
        '${activeMember.name} · ${viewRole.labelEs}'
      else
        viewRole.labelEs,
    ];

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Ajustes y Temas',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitleParts.join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              if (isLocalMode) ...[
                const SizedBox(height: 12),
                const _LocalModeBanner(),
              ],
              const SizedBox(height: 14),
              const MemberProfileCard(),
              const SizedBox(height: 14),
              const ThemePickerSection(),
              const SizedBox(height: 14),
              const CarFuelSection(),
              const SizedBox(height: 14),
              const ConsumptionProfileSection(),
              const SizedBox(height: 14),
              const MembersSection(),
              const SizedBox(height: 14),
              const _AppVersionAndUpdateSection(),
            ],
          ),
        ),
      ),
    );
  }
}

class _AppVersionAndUpdateSection extends ConsumerWidget {
  const _AppVersionAndUpdateSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final updateState = ref.watch(appUpdateProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final statusText = switch (updateState.status) {
      AppUpdateStatus.idle => 'Comprobación automática al abrir activada',
      AppUpdateStatus.checking => 'Comprobando si hay una versión nueva...',
      AppUpdateStatus.upToDate =>
        'Tienes la última versión (${updateState.currentDisplayLabel})',
      AppUpdateStatus.updateAvailable =>
        'Nueva versión disponible: ${updateState.remoteDisplayLabel ?? ''}',
      AppUpdateStatus.updating => 'Descargando última versión...',
      AppUpdateStatus.error =>
        updateState.errorMessage ?? 'No se pudo comprobar ahora.',
    };

    final isBusy = updateState.status == AppUpdateStatus.checking ||
        updateState.status == AppUpdateStatus.updating;

    return Card(
      key: const ValueKey('app_version_section'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.system_update_rounded,
                  size: 20,
                  color: colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Versión de la app',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    updateState.currentDisplayLabel,
                    key: const ValueKey('app_version_badge'),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSecondaryContainer,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              statusText,
              style: theme.textTheme.bodySmall?.copyWith(
                color: updateState.status == AppUpdateStatus.updateAvailable
                    ? colorScheme.primary
                    : colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    key: const ValueKey('check_updates_button'),
                    onPressed: isBusy
                        ? null
                        : () => ref
                            .read(appUpdateProvider.notifier)
                            .checkForUpdates(autoApply: false),
                    icon: isBusy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh_rounded, size: 18),
                    label: Text(
                      isBusy
                          ? 'Comprobando...'
                          : 'Comprobar actualizaciones',
                    ),
                  ),
                ),
                if (updateState.status == AppUpdateStatus.updateAvailable) ...[
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    key: const ValueKey('apply_update_button'),
                    onPressed: () => ref
                        .read(appUpdateProvider.notifier)
                        .applyUpdateNow(),
                    icon: const Icon(Icons.download_rounded, size: 18),
                    label: const Text('Actualizar'),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LocalModeBanner extends StatelessWidget {
  const _LocalModeBanner();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      key: const ValueKey('local_mode_banner'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: colorScheme.primaryContainer.withValues(alpha: 0.42),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: colorScheme.primary.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: colorScheme.primary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.smartphone_rounded,
              size: 19,
              color: colorScheme.primary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Modo local (este móvil)',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Los viajes y los precios de combustible MITECO en directo funcionan en local ahora mismo. Conecta Supabase más adelante para sincronizar en tiempo real con amigos en Android e iPhone.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
