import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import 'car_fuel_section.dart';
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
              const SizedBox(height: 14),
              const ThemePickerSection(),
              const SizedBox(height: 14),
              const CarFuelSection(),
              const SizedBox(height: 14),
              const MembersSection(),
            ],
          ),
        ),
      ),
    );
  }
}
