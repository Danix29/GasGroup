import 'package:material_ui/material_ui.dart';

/// Canonical 16-icon catalog shared across onboarding, member management,
/// chips, calendar, and personal profiles.
const Map<String, ({IconData icon, String labelEs})> kMemberAvatarIcons = {
  'directions_car': (icon: Icons.directions_car_rounded, labelEs: 'Coche'),
  'face': (icon: Icons.face_rounded, labelEs: 'Cara'),
  'school': (icon: Icons.school_rounded, labelEs: 'Uni'),
  'bolt': (icon: Icons.bolt_rounded, labelEs: 'Rayo'),
  'star': (icon: Icons.star_rounded, labelEs: 'Estrella'),
  'person': (icon: Icons.person_rounded, labelEs: 'Persona'),
  'local_fire_department': (
    icon: Icons.local_fire_department_rounded,
    labelEs: 'Fuego',
  ),
  'headphones': (icon: Icons.headphones_rounded, labelEs: 'Música'),
  'local_cafe': (icon: Icons.local_cafe_rounded, labelEs: 'Café'),
  'sports_esports': (icon: Icons.sports_esports_rounded, labelEs: 'Gaming'),
  'sports_soccer': (icon: Icons.sports_soccer_rounded, labelEs: 'Fútbol'),
  'pedal_bike': (icon: Icons.pedal_bike_rounded, labelEs: 'Bici'),
  'rocket_launch': (icon: Icons.rocket_launch_rounded, labelEs: 'Cohete'),
  'favorite': (icon: Icons.favorite_rounded, labelEs: 'Corazón'),
  'workspace_premium': (
    icon: Icons.workspace_premium_rounded,
    labelEs: 'VIP',
  ),
  'pets': (icon: Icons.pets_rounded, labelEs: 'Mascota'),
};

/// Canonical 10-color palette for member avatar badges and chart series.
const List<String> kMemberColorPalette = [
  '#2563EB',
  '#10B981',
  '#F59E0B',
  '#EC4899',
  '#8B5CF6',
  '#06B6D4',
  '#EF4444',
  '#84CC16',
  '#F97316',
  '#6366F1',
];

/// Resolves the Material [IconData] for a persisted `members.avatar_icon` [key].
IconData resolveMemberAvatarIcon(String key) {
  return kMemberAvatarIcons[key]?.icon ?? Icons.person_rounded;
}

/// Parses a `#RRGGBB` or `#AARRGGBB` hex color string with a safe [fallback].
Color parseMemberColor(String hex, Color fallback) {
  final cleaned = hex.trim().replaceFirst('#', '');
  if (cleaned.length == 6) {
    final value = int.tryParse('FF$cleaned', radix: 16);
    if (value != null) return Color(value);
  } else if (cleaned.length == 8) {
    final value = int.tryParse(cleaned, radix: 16);
    if (value != null) return Color(value);
  }
  return fallback;
}

/// Opens a modal bottom sheet with a live avatar preview, 10 color swatches,
/// and 16 labeled icon tiles.
Future<({String colorHex, String avatarIcon})?> showMemberAppearancePicker(
  BuildContext context, {
  required String initialColorHex,
  required String initialIconKey,
  String title = 'Elige icono y color',
}) {
  return showModalBottomSheet<({String colorHex, String avatarIcon})>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _MemberAppearancePickerSheet(
      initialColorHex: initialColorHex,
      initialIconKey: initialIconKey,
      title: title,
    ),
  );
}

/// Tappable circular avatar badge with an edit mini-icon and tooltip.
class EditableMemberAvatarBadge extends StatelessWidget {
  const EditableMemberAvatarBadge({
    super.key,
    required this.colorHex,
    required this.avatarIcon,
    required this.onTap,
    this.radius = 22,
    this.tooltip = 'Elegir icono y color',
  });

  final String colorHex;
  final String avatarIcon;
  final VoidCallback? onTap;
  final double radius;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final color = parseMemberColor(colorHex, colorScheme.primary);

    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: radius * 2 + 4,
            height: radius * 2 + 4,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                Container(
                  width: radius * 2,
                  height: radius * 2,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.18),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: color.withValues(alpha: 0.55),
                      width: 1.5,
                    ),
                  ),
                  child: Icon(
                    resolveMemberAvatarIcon(avatarIcon),
                    color: color,
                    size: radius * 1.1,
                  ),
                ),
                Positioned(
                  right: -1,
                  bottom: -1,
                  child: Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: colorScheme.primary,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: colorScheme.surface,
                        width: 1.5,
                      ),
                    ),
                    child: Icon(
                      Icons.edit_rounded,
                      size: 10,
                      color: colorScheme.onPrimary,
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

/// Reusable live avatar preview + 10 color swatches + 16 labeled icon tiles.
class MemberAppearanceSelector extends StatelessWidget {
  const MemberAppearanceSelector({
    super.key,
    required this.colorHex,
    required this.avatarIcon,
    required this.onColorChanged,
    required this.onIconChanged,
    this.previewName,
    this.iconTileWidth = 74,
  });

  final String colorHex;
  final String avatarIcon;
  final ValueChanged<String> onColorChanged;
  final ValueChanged<String> onIconChanged;
  final String? previewName;
  final double iconTileWidth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final selectedColor = parseMemberColor(colorHex, colorScheme.primary);
    final selectedMeta = kMemberAvatarIcons[avatarIcon] ??
        (icon: resolveMemberAvatarIcon(avatarIcon), labelEs: 'Persona');
    final displayName = previewName?.trim();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: selectedColor.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: selectedColor.withValues(alpha: 0.35)),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: selectedColor.withValues(alpha: 0.2),
                child: Icon(
                  selectedMeta.icon,
                  color: selectedColor,
                  size: 30,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (displayName != null && displayName.isNotEmpty) ...[
                      Text(
                        displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                    ],
                    Text(
                      'Vista previa · ${selectedMeta.labelEs}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: selectedColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Así te verán en viajes y gráficas',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Color',
          style: theme.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final hex in kMemberColorPalette)
              _ColorSwatchButton(
                key: ValueKey('appearance_color_$hex'),
                color: parseMemberColor(hex, colorScheme.primary),
                selected: colorHex.toUpperCase() == hex.toUpperCase(),
                onTap: () => onColorChanged(hex),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          'Icono',
          style: theme.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final entry in kMemberAvatarIcons.entries)
              _IconChoiceTile(
                key: ValueKey('appearance_icon_${entry.key}'),
                width: iconTileWidth,
                icon: entry.value.icon,
                label: entry.value.labelEs,
                accentColor: selectedColor,
                selected: avatarIcon == entry.key,
                onTap: () => onIconChanged(entry.key),
              ),
          ],
        ),
      ],
    );
  }
}

class _MemberAppearancePickerSheet extends StatefulWidget {
  const _MemberAppearancePickerSheet({
    required this.initialColorHex,
    required this.initialIconKey,
    required this.title,
  });

  final String initialColorHex;
  final String initialIconKey;
  final String title;

  @override
  State<_MemberAppearancePickerSheet> createState() =>
      _MemberAppearancePickerSheetState();
}

class _MemberAppearancePickerSheetState
    extends State<_MemberAppearancePickerSheet> {
  late String _colorHex;
  late String _iconKey;

  @override
  void initState() {
    super.initState();
    _colorHex = widget.initialColorHex;
    _iconKey = kMemberAvatarIcons.containsKey(widget.initialIconKey)
        ? widget.initialIconKey
        : 'person';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.86;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.title,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Elige un color y un icono para distinguirte en el grupo.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            MemberAppearanceSelector(
              colorHex: _colorHex,
              avatarIcon: _iconKey,
              onColorChanged: (hex) => setState(() => _colorHex = hex),
              onIconChanged: (key) => setState(() => _iconKey = key),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancelar'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    key: const ValueKey('appearance_picker_apply'),
                    onPressed: () => Navigator.of(context).pop((
                      colorHex: _colorHex,
                      avatarIcon: _iconKey,
                    )),
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: const Text('Aplicar'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ColorSwatchButton extends StatelessWidget {
  const _ColorSwatchButton({
    super.key,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(
                color: selected ? colorScheme.onSurface : Colors.transparent,
                width: 2.5,
              ),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: color.withValues(alpha: 0.38),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : null,
            ),
            child: selected
                ? const Icon(Icons.check_rounded, size: 18, color: Colors.white)
                : null,
          ),
        ),
      ),
    );
  }
}

class _IconChoiceTile extends StatelessWidget {
  const _IconChoiceTile({
    super.key,
    required this.width,
    required this.icon,
    required this.label,
    required this.accentColor,
    required this.selected,
    required this.onTap,
  });

  final double width;
  final IconData icon;
  final String label;
  final Color accentColor;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            width: width,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            decoration: BoxDecoration(
              color: selected
                  ? accentColor.withValues(alpha: 0.14)
                  : colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selected
                    ? accentColor
                    : colorScheme.outlineVariant.withValues(alpha: 0.7),
                width: selected ? 1.8 : 1.0,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 22,
                  color: selected ? accentColor : colorScheme.onSurfaceVariant,
                ),
                const SizedBox(height: 4),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 11,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    color: selected
                        ? colorScheme.onSurface
                        : colorScheme.onSurfaceVariant,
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
