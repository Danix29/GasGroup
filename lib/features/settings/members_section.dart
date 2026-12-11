import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/theme/theme_models.dart';
import '../../core/utils/pin_hasher.dart';
import '../../domain/models/group_models.dart';
import '../onboarding/driver_pin_dialog.dart';
import '../today/today_shared_widgets.dart';

/// Group invite code, active & archived members, driver PIN management,
/// and device session switch/logout section.
class MembersSection extends ConsumerStatefulWidget {
  const MembersSection({super.key});

  @override
  ConsumerState<MembersSection> createState() => _MembersSectionState();
}

class _MembersSectionState extends ConsumerState<MembersSection> {
  bool _isMutating = false;
  bool _codeCopied = false;

  void _showSnackBar(String message) {
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<bool> _authorizeMutation(GroupConfig group) {
    return showDriverPinDialog(
      context,
      groupId: group.id,
      pinHash: group.driverPinHash,
    );
  }

  Future<void> _copyInviteCode(String inviteCode) async {
    await Clipboard.setData(ClipboardData(text: inviteCode));
    if (!mounted) return;
    setState(() => _codeCopied = true);
    _showSnackBar('Código $inviteCode copiado al portapapeles');
  }

  Future<void> _handleAddMember(
    GroupConfig group,
    int currentMemberCount,
  ) async {
    if (_isMutating) return;
    final authorized = await _authorizeMutation(group);
    if (!authorized || !mounted) return;

    final defaultColor =
        kMemberPresetColors[currentMemberCount % kMemberPresetColors.length];
    final defaultAvatar =
        kMemberAvatarOptions[currentMemberCount % kMemberAvatarOptions.length]
            .key;

    final result = await showDialog<
        ({String name, String colorHex, String avatarIcon})>(
      context: context,
      builder: (_) => _MemberEditorDialog(
        title: 'Añadir miembro',
        initialName: '',
        initialColorHex: defaultColor,
        initialAvatarIcon: defaultAvatar,
      ),
    );
    if (result == null || !mounted) return;

    setState(() => _isMutating = true);
    try {
      await ref.read(groupRepositoryProvider).addMember(
            groupId: group.id,
            name: result.name,
            colorHex: result.colorHex,
            avatarIcon: result.avatarIcon,
          );
      if (mounted) {
        _showSnackBar('${result.name} añadido al grupo');
      }
    } catch (error) {
      if (mounted) {
        _showSnackBar('No se pudo añadir el miembro: $error');
      }
    } finally {
      if (mounted) {
        setState(() => _isMutating = false);
      }
    }
  }

  Future<void> _handleEditMember(GroupConfig group, Member member) async {
    if (_isMutating) return;
    final authorized = await _authorizeMutation(group);
    if (!authorized || !mounted) return;

    final result = await showDialog<
        ({String name, String colorHex, String avatarIcon})>(
      context: context,
      builder: (_) => _MemberEditorDialog(
        title: 'Editar miembro',
        initialName: member.name,
        initialColorHex: member.colorHex,
        initialAvatarIcon: member.avatarIcon,
      ),
    );
    if (result == null || !mounted) return;

    setState(() => _isMutating = true);
    try {
      await ref.read(groupRepositoryProvider).updateMember(
            member.copyWith(
              name: result.name,
              colorHex: result.colorHex,
              avatarIcon: result.avatarIcon,
            ),
          );
      if (mounted) {
        _showSnackBar('Perfil de ${result.name} actualizado');
      }
    } catch (error) {
      if (mounted) {
        _showSnackBar('No se pudo actualizar el miembro: $error');
      }
    } finally {
      if (mounted) {
        setState(() => _isMutating = false);
      }
    }
  }

  Future<void> _handleArchiveToggle(
    GroupConfig group,
    Member member, {
    required bool archived,
  }) async {
    if (_isMutating) return;
    final authorized = await _authorizeMutation(group);
    if (!authorized || !mounted) return;

    setState(() => _isMutating = true);
    try {
      await ref
          .read(groupRepositoryProvider)
          .setMemberArchived(member.id, archived: archived);
      if (mounted) {
        _showSnackBar(
          archived
              ? '${member.name} archivado (historial conservado)'
              : '${member.name} reactivado',
        );
      }
    } catch (error) {
      if (mounted) {
        _showSnackBar('No se pudo actualizar el estado: $error');
      }
    } finally {
      if (mounted) {
        setState(() => _isMutating = false);
      }
    }
  }

  Future<void> _handleConfigureDriverPin(GroupConfig group) async {
    if (_isMutating) return;
    final hasPin = group.driverPinHash != null && group.driverPinHash!.isNotEmpty;
    if (hasPin) {
      final authorized = await _authorizeMutation(group);
      if (!authorized || !mounted) return;
    }

    final action = await showDialog<({bool clearPin, String? pin})>(
      context: context,
      builder: (_) => _DriverPinEditorDialog(hasExistingPin: hasPin),
    );
    if (action == null || !mounted) return;

    setState(() => _isMutating = true);
    try {
      final nextHash = action.clearPin
          ? null
          : PinHasher.hashPin(action.pin!, group.id);
      await ref.read(groupRepositoryProvider).updateGroupConfig(
            group.copyWith(driverPinHash: nextHash),
          );
      if (mounted) {
        _showSnackBar(
          action.clearPin
              ? 'PIN de conductor desactivado'
              : 'PIN de conductor guardado',
        );
      }
    } catch (error) {
      if (mounted) {
        _showSnackBar('No se pudo guardar el PIN: $error');
      }
    } finally {
      if (mounted) {
        setState(() => _isMutating = false);
      }
    }
  }

  Future<void> _handleLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: Icon(
          Icons.logout_rounded,
          color: Theme.of(dialogContext).colorScheme.error,
        ),
        title: const Text('¿Cambiar de grupo o cerrar sesión?'),
        content: const Text(
          'Volverás a la pantalla inicial para unirte con otro código o elegir otro perfil en este móvil. Tus temas locales se conservarán.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Cerrar sesión'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    await ref.read(sessionProvider.notifier).clearSession();
  }

  @override
  Widget build(BuildContext context) {
    final group = ref.watch(currentGroupProvider).value;
    if (group == null) return const SizedBox.shrink();

    final members = ref.watch(groupMembersProvider).value ?? const <Member>[];
    final activeMember = ref.watch(activeMemberProvider);
    final viewRole = ref.watch(effectiveViewRoleProvider);
    final isDriverView = viewRole == ActiveViewRole.driver;

    final activeMembers =
        members.where((m) => m.isActive).toList(growable: false);
    final archivedMembers =
        members.where((m) => !m.isActive).toList(growable: false);

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = GasGroupThemeExtension.of(context);
    final hasPin =
        group.driverPinHash != null && group.driverPinHash!.isNotEmpty;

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
                    Icons.group_outlined,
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
                        'Grupo y miembros',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'Código compartido, integrantes y seguridad',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colorScheme.primaryContainer.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: colorScheme.primary.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Código de invitación',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 2),
                        SelectableText(
                          group.inviteCode,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.6,
                            color: colorScheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  OutlinedButton.icon(
                    key: const ValueKey('copy_invite_code_button'),
                    onPressed: () => _copyInviteCode(group.inviteCode),
                    icon: Icon(
                      _codeCopied ? Icons.check_rounded : Icons.copy_rounded,
                      size: 16,
                    ),
                    label: const Text('Copiar código'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Miembros activos (${activeMembers.length})',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (isDriverView)
                  FilledButton.tonalIcon(
                    key: const ValueKey('add_member_button'),
                    onPressed: _isMutating
                        ? null
                        : () => _handleAddMember(group, members.length),
                    icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                    label: const Text('Añadir miembro'),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < activeMembers.length; i++) ...[
              if (i > 0) const SizedBox(height: 8),
              _ActiveMemberTile(
                member: activeMembers[i],
                isCurrentUser: activeMembers[i].id == activeMember?.id,
                isDriverView: isDriverView,
                isMutating: _isMutating,
                onEdit: () => _handleEditMember(group, activeMembers[i]),
                onArchive: (!activeMembers[i].isDriver &&
                        activeMembers[i].id != activeMember?.id)
                    ? () => _handleArchiveToggle(
                          group,
                          activeMembers[i],
                          archived: true,
                        )
                    : null,
              ),
            ],
            if (archivedMembers.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: ext.subtleBorderColor),
                ),
                child: ExpansionTile(
                  shape: const Border(),
                  collapsedShape: const Border(),
                  tilePadding: const EdgeInsets.symmetric(horizontal: 12),
                  childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  leading: Icon(
                    Icons.inventory_2_outlined,
                    size: 20,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  title: Row(
                    children: [
                      const Flexible(
                        child: Text(
                          'Miembros archivados',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainerHigh,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '${archivedMembers.length}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  children: [
                    for (var i = 0; i < archivedMembers.length; i++) ...[
                      if (i > 0) const SizedBox(height: 8),
                      _ArchivedMemberTile(
                        member: archivedMembers[i],
                        isDriverView: isDriverView,
                        isMutating: _isMutating,
                        onReactivate: () => _handleArchiveToggle(
                          group,
                          archivedMembers[i],
                          archived: false,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            if (isDriverView) ...[
              const SizedBox(height: 16),
              Divider(color: ext.subtleBorderColor),
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(
                    hasPin ? Icons.lock_rounded : Icons.lock_open_rounded,
                    size: 18,
                    color: hasPin ? ext.paidColor : colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'PIN de conductor',
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          hasPin
                              ? 'PIN activo (4 dígitos)'
                              : 'Sin PIN configurado',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                key: const ValueKey('configure_driver_pin_button'),
                onPressed: _isMutating
                    ? null
                    : () => _handleConfigureDriverPin(group),
                icon: const Icon(Icons.pin_outlined, size: 18),
                label: const Text('Configurar / Cambiar PIN de conductor'),
              ),
            ],
            const SizedBox(height: 16),
            Divider(color: ext.subtleBorderColor),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const ValueKey('logout_session_button'),
              style: OutlinedButton.styleFrom(
                foregroundColor: colorScheme.error,
                side: BorderSide(
                  color: colorScheme.error.withValues(alpha: 0.45),
                ),
              ),
              onPressed: _isMutating ? null : _handleLogout,
              icon: const Icon(Icons.logout_rounded, size: 18),
              label: const Text(
                'Cambiar de grupo / Cerrar sesión en este móvil',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActiveMemberTile extends StatelessWidget {
  const _ActiveMemberTile({
    required this.member,
    required this.isCurrentUser,
    required this.isDriverView,
    required this.isMutating,
    required this.onEdit,
    required this.onArchive,
  });

  final Member member;
  final bool isCurrentUser;
  final bool isDriverView;
  final bool isMutating;
  final VoidCallback onEdit;
  final VoidCallback? onArchive;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = GasGroupThemeExtension.of(context);

    return Container(
      key: ValueKey('member_tile_${member.id}'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: ext.surfaceCardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: ext.subtleBorderColor),
      ),
      child: Row(
        children: [
          MemberAvatarBadge(
            colorHex: member.colorHex,
            avatarIcon: member.avatarIcon,
            radius: 18,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      member.name,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (isCurrentUser)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'Tú',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colorScheme.onPrimaryContainer,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  member.role.label,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: member.isDriver
                        ? colorScheme.primary
                        : colorScheme.onSurfaceVariant,
                    fontWeight:
                        member.isDriver ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          if (isDriverView) ...[
            IconButton(
              key: ValueKey('edit_member_${member.id}'),
              tooltip: 'Editar miembro',
              visualDensity: VisualDensity.compact,
              onPressed: isMutating ? null : onEdit,
              icon: const Icon(Icons.edit_outlined, size: 19),
            ),
            if (onArchive != null)
              TextButton(
                key: ValueKey('archive_member_${member.id}'),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: isMutating ? null : onArchive,
                child: const Text('Archivar'),
              ),
          ],
        ],
      ),
    );
  }
}

class _ArchivedMemberTile extends StatelessWidget {
  const _ArchivedMemberTile({
    required this.member,
    required this.isDriverView,
    required this.isMutating,
    required this.onReactivate,
  });

  final Member member;
  final bool isDriverView;
  final bool isMutating;
  final VoidCallback onReactivate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ext = GasGroupThemeExtension.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: ext.surfaceCardColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: ext.subtleBorderColor),
      ),
      child: Row(
        children: [
          Opacity(
            opacity: 0.7,
            child: MemberAvatarBadge(
              colorHex: member.colorHex,
              avatarIcon: member.avatarIcon,
              radius: 16,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  member.name,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  'Archivado · historial conservado',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (isDriverView)
            OutlinedButton(
              key: ValueKey('reactivate_member_${member.id}'),
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              onPressed: isMutating ? null : onReactivate,
              child: const Text('Reactivar'),
            ),
        ],
      ),
    );
  }
}

class _MemberEditorDialog extends StatefulWidget {
  const _MemberEditorDialog({
    required this.title,
    required this.initialName,
    required this.initialColorHex,
    required this.initialAvatarIcon,
  });

  final String title;
  final String initialName;
  final String initialColorHex;
  final String initialAvatarIcon;

  @override
  State<_MemberEditorDialog> createState() => _MemberEditorDialogState();
}

class _MemberEditorDialogState extends State<_MemberEditorDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late String _colorHex;
  late String _avatarIcon;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialName);
    _colorHex = widget.initialColorHex;
    _avatarIcon = widget.initialAvatarIcon;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.of(context).pop((
      name: _nameController.text.trim(),
      colorHex: _colorHex,
      avatarIcon: _avatarIcon,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return AlertDialog(
      scrollable: true,
      title: Text(widget.title),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              key: const ValueKey('member_name_field'),
              controller: _nameController,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Nombre',
                prefixIcon: Icon(Icons.person_outline_rounded),
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Introduce un nombre';
                }
                return null;
              },
              onFieldSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 14),
            Text(
              'Color',
              style: theme.textTheme.labelMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final hex in kMemberPresetColors)
                  GestureDetector(
                    onTap: () => setState(() => _colorHex = hex),
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: parseMemberColor(hex, colorScheme.primary),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _colorHex == hex
                              ? colorScheme.onSurface
                              : Colors.transparent,
                          width: 2.2,
                        ),
                      ),
                      child: _colorHex == hex
                          ? const Icon(
                              Icons.check_rounded,
                              size: 16,
                              color: Colors.white,
                            )
                          : null,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              'Avatar',
              style: theme.textTheme.labelMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final option in kMemberAvatarOptions)
                  ChoiceChip(
                    avatar: Icon(option.icon, size: 16),
                    label: Text(option.label),
                    selected: _avatarIcon == option.key,
                    onSelected: (_) {
                      setState(() => _avatarIcon = option.key);
                    },
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Guardar miembro'),
        ),
      ],
    );
  }
}

class _DriverPinEditorDialog extends StatefulWidget {
  const _DriverPinEditorDialog({
    required this.hasExistingPin,
  });

  final bool hasExistingPin;

  @override
  State<_DriverPinEditorDialog> createState() => _DriverPinEditorDialogState();
}

class _DriverPinEditorDialogState extends State<_DriverPinEditorDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _pinController = TextEditingController();

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  void _savePin() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.of(context).pop((
      clearPin: false,
      pin: _pinController.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AlertDialog(
      scrollable: true,
      icon: Icon(
        Icons.lock_outline_rounded,
        color: theme.colorScheme.primary,
      ),
      title: Text(
        widget.hasExistingPin
            ? 'Cambiar PIN de conductor'
            : 'Configurar PIN de conductor',
      ),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Protege ajustes del coche, miembros y cierre de mes con un código de 4 dígitos.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              key: const ValueKey('driver_pin_edit_field'),
              controller: _pinController,
              autofocus: true,
              obscureText: true,
              maxLength: 4,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
              ],
              decoration: const InputDecoration(
                labelText: 'Nuevo PIN (4 dígitos)',
                counterText: '',
                prefixIcon: Icon(Icons.pin_outlined),
              ),
              validator: (value) {
                final trimmed = value?.trim() ?? '';
                if (!RegExp(r'^\d{4}$').hasMatch(trimmed)) {
                  return 'Introduce exactamente 4 dígitos';
                }
                return null;
              },
              onFieldSubmitted: (_) => _savePin(),
            ),
          ],
        ),
      ),
      actions: [
        if (widget.hasExistingPin)
          TextButton(
            onPressed: () =>
                Navigator.of(context).pop((clearPin: true, pin: null)),
            child: const Text('Quitar PIN'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _savePin,
          child: const Text('Guardar PIN'),
        ),
      ],
    );
  }
}
