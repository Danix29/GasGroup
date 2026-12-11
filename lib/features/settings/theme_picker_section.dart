import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/theme/theme_engine.dart';
import '../../core/theme/theme_models.dart';

/// Device-local appearance and perspective preferences section:
/// display brightness mode, 4 live color theme swatches, start tab, and role view.
class ThemePickerSection extends ConsumerWidget {
  const ThemePickerSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final displayMode = ref.watch(displayModeProvider);
    final colorTheme = ref.watch(colorThemeProvider);
    final startTab = ref.watch(startTabProvider);
    final effectiveRole = ref.watch(effectiveViewRoleProvider);
    final activeMember = ref.watch(activeMemberProvider);
    final roleOverride = ref.watch(activeViewRoleOverrideProvider);
    final canToggleRole = activeMember?.isDriver == true;

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = GasGroupThemeExtension.of(context);
    final platformBrightness = MediaQuery.platformBrightnessOf(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(
                    Icons.palette_outlined,
                    size: 20,
                    color: colorScheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Temas y modos',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'Personaliza la apariencia solo en este móvil',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'Modo de pantalla',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: ext.subtleBorderColor),
              ),
              child: Row(
                children: [
                  for (var i = 0; i < AppDisplayMode.values.length; i++) ...[
                    if (i > 0) const SizedBox(width: 4),
                    Expanded(
                      child: _DisplayModeTile(
                        mode: AppDisplayMode.values[i],
                        selected: displayMode == AppDisplayMode.values[i],
                        onTap: () => ref
                            .read(displayModeProvider.notifier)
                            .setDisplayMode(AppDisplayMode.values[i]),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Tema de color',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (context, constraints) {
                const spacing = 10.0;
                final cardWidth = (constraints.maxWidth - spacing) / 2;
                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: [
                    for (final preset in AppColorTheme.values)
                      SizedBox(
                        width: cardWidth,
                        child: _ColorThemeSwatchCard(
                          preset: preset,
                          previewTheme: ThemeEngine.buildTheme(
                            colorTheme: preset,
                            displayMode: displayMode,
                            platformBrightness: platformBrightness,
                          ),
                          selected: colorTheme == preset,
                          onTap: () => ref
                              .read(colorThemeProvider.notifier)
                              .setColorTheme(preset),
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 18),
            Divider(color: ext.subtleBorderColor),
            const SizedBox(height: 14),
            Text(
              'Pantalla inicial al abrir',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            SegmentedButton<StartTabPreference>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              segments: [
                for (final tab in StartTabPreference.values)
                  ButtonSegment<StartTabPreference>(
                    value: tab,
                    icon: Icon(
                      tab == StartTabPreference.today
                          ? Icons.bolt_rounded
                          : Icons.calendar_month_rounded,
                      size: 18,
                    ),
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        tab.labelEs,
                        key: ValueKey('start_tab_${tab.key}'),
                        maxLines: 1,
                        softWrap: false,
                      ),
                    ),
                  ),
              ],
              selected: {startTab},
              onSelectionChanged: (selection) {
                if (selection.isNotEmpty) {
                  ref
                      .read(startTabProvider.notifier)
                      .setStartTab(selection.first);
                }
              },
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Vista activa en este móvil',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (canToggleRole && roleOverride != null)
                  TextButton(
                    onPressed: () => ref
                        .read(activeViewRoleOverrideProvider.notifier)
                        .setRoleOverride(null),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                    ),
                    child: const Text('Automática'),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            if (canToggleRole)
              SegmentedButton<ActiveViewRole>(
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                segments: [
                  for (final role in ActiveViewRole.values)
                    ButtonSegment<ActiveViewRole>(
                      value: role,
                      icon: Icon(
                        role == ActiveViewRole.driver
                            ? Icons.directions_car_rounded
                            : Icons.person_outline_rounded,
                        size: 18,
                      ),
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          role == ActiveViewRole.driver
                              ? 'Vista Conductor'
                              : 'Vista Pasajero',
                          key: ValueKey('view_role_${role.key}'),
                          maxLines: 1,
                          softWrap: false,
                        ),
                      ),
                    ),
                ],
                selected: {effectiveRole},
                onSelectionChanged: (selection) {
                  if (selection.isNotEmpty) {
                    ref
                        .read(activeViewRoleOverrideProvider.notifier)
                        .setRoleOverride(selection.first);
                  }
                },
              )
            else
              Container(
                key: const ValueKey('readonly_passenger_view_badge'),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: ext.subtleBorderColor),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.person_outline_rounded,
                      size: 18,
                      color: colorScheme.tertiary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Vista Pasajero',
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.tertiary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'Solo lectura',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colorScheme.tertiary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Text(
              effectiveRole == ActiveViewRole.driver
                  ? 'Permite editar el coche, gasolinera, miembros y liquidaciones.'
                  : 'Vista de solo lectura para coche y liquidaciones; viajes y temas siguen disponibles.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DisplayModeTile extends StatelessWidget {
  const _DisplayModeTile({
    required this.mode,
    required this.selected,
    required this.onTap,
  });

  final AppDisplayMode mode;
  final bool selected;
  final VoidCallback onTap;

  IconData get _icon => switch (mode) {
        AppDisplayMode.light => Icons.light_mode_rounded,
        AppDisplayMode.dark => Icons.dark_mode_rounded,
        AppDisplayMode.amoled => Icons.contrast_rounded,
        AppDisplayMode.system => Icons.brightness_auto_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Semantics(
      button: true,
      selected: selected,
      label: mode.labelEs,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: ValueKey('display_mode_${mode.key}'),
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
            decoration: BoxDecoration(
              color: selected
                  ? colorScheme.primary.withValues(alpha: isDark ? 0.24 : 0.14)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: selected ? colorScheme.primary : Colors.transparent,
                width: 1.4,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _icon,
                  size: 19,
                  color: selected
                      ? colorScheme.primary
                      : colorScheme.onSurfaceVariant,
                ),
                const SizedBox(height: 5),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    mode.labelEs,
                    maxLines: 1,
                    softWrap: false,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      color: selected
                          ? colorScheme.primary
                          : colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ColorThemeSwatchCard extends StatelessWidget {
  const _ColorThemeSwatchCard({
    required this.preset,
    required this.previewTheme,
    required this.selected,
    required this.onTap,
  });

  final AppColorTheme preset;
  final ThemeData previewTheme;
  final bool selected;
  final VoidCallback onTap;

  String get _tagline => switch (preset) {
        AppColorTheme.minimal => 'Acero y grafito',
        AppColorTheme.neon => 'Cian y violeta',
        AppColorTheme.pastel => 'Lavanda y menta',
        AppColorTheme.university => 'Burdeos y oro',
      };

  @override
  Widget build(BuildContext context) {
    final parentTheme = Theme.of(context);
    final previewScheme = previewTheme.colorScheme;
    final previewExt = previewTheme.extension<GasGroupThemeExtension>()!;
    final parentExt = GasGroupThemeExtension.of(context);

    return Semantics(
      button: true,
      selected: selected,
      label: preset.labelEs,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: ValueKey('color_theme_${preset.key}'),
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: previewTheme.scaffoldBackgroundColor,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected
                    ? previewScheme.primary
                    : parentExt.subtleBorderColor,
                width: selected ? 2.0 : 1.0,
              ),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: previewScheme.primary.withValues(alpha: 0.18),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ]
                  : null,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                  decoration: BoxDecoration(
                    color: previewExt.surfaceCardColor,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: previewExt.subtleBorderColor),
                  ),
                  child: Row(
                    children: [
                      _PaletteCircle(
                        color: previewScheme.primary,
                        borderColor: previewExt.surfaceCardColor,
                      ),
                      const SizedBox(width: 4),
                      _PaletteCircle(
                        color: previewScheme.secondary,
                        borderColor: previewExt.surfaceCardColor,
                      ),
                      const SizedBox(width: 4),
                      _PaletteCircle(
                        color: previewScheme.tertiary,
                        borderColor: previewExt.surfaceCardColor,
                      ),
                      const Spacer(),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 180),
                        child: selected
                            ? Icon(
                                Icons.check_circle_rounded,
                                key: const ValueKey('selected'),
                                size: 17,
                                color: previewScheme.primary,
                              )
                            : Container(
                                key: const ValueKey('preview_pill'),
                                width: 18,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: previewScheme.primary
                                      .withValues(alpha: 0.45),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  preset.labelEs,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: parentTheme.textTheme.titleSmall?.copyWith(
                    color: previewScheme.onSurface,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  _tagline,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: parentTheme.textTheme.labelSmall?.copyWith(
                    color: previewScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PaletteCircle extends StatelessWidget {
  const _PaletteCircle({
    required this.color,
    required this.borderColor,
  });

  final Color color;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 15,
      height: 15,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: borderColor, width: 1.5),
      ),
    );
  }
}
