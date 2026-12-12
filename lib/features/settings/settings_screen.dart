import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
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
            ],
          ),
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
