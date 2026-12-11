import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/theme/theme_models.dart';
import '../../core/utils/pin_hasher.dart';
import '../../domain/models/fuel_models.dart';
import '../../domain/models/group_models.dart';

enum _OnboardingStep {
  landing,
  createGroup,
  joinGroup,
}

class _FriendDraft {
  _FriendDraft({
    required this.controller,
    required this.colorHex,
    required this.avatarIcon,
  });

  final TextEditingController controller;
  String colorHex;
  String avatarIcon;
}

const List<String> _presetMemberColors = [
  '#2563EB',
  '#10B981',
  '#F59E0B',
  '#EC4899',
  '#8B5CF6',
  '#06B6D4',
  '#EF4444',
  '#84CC16',
];

const List<({String key, IconData icon, String label})> _presetAvatars = [
  (key: 'directions_car', icon: Icons.directions_car_rounded, label: 'Coche'),
  (key: 'face', icon: Icons.face_rounded, label: 'Cara'),
  (key: 'school', icon: Icons.school_rounded, label: 'Uni'),
  (key: 'bolt', icon: Icons.bolt_rounded, label: 'Rayo'),
  (key: 'star', icon: Icons.star_rounded, label: 'Estrella'),
  (key: 'person', icon: Icons.person_rounded, label: 'Persona'),
];

IconData _iconForAvatarKey(String key) {
  for (final option in _presetAvatars) {
    if (option.key == key) return option.icon;
  }
  return Icons.person_rounded;
}

Color _parseMemberColor(String hex, Color fallback) {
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

double? _parsePositiveDecimal(String raw) {
  final normalized = raw.trim().replaceAll(',', '.');
  final value = double.tryParse(normalized);
  if (value == null || !value.isFinite || value <= 0) {
    return null;
  }
  return value;
}

String _generateUuidV4() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-'
      '${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-'
      '${hex.substring(16, 20)}-'
      '${hex.substring(20, 32)}';
}

String _targetRouteForStartTab(StartTabPreference preference) {
  return switch (preference) {
    StartTabPreference.today => '/today',
    StartTabPreference.calendar => '/calendar',
  };
}

/// First-run onboarding screen supporting group creation and invite-code joining.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  _OnboardingStep _step = _OnboardingStep.landing;
  bool _isSubmitting = false;
  String? _errorMessage;

  // Create-group controllers and state.
  final GlobalKey<FormState> _createFormKey = GlobalKey<FormState>();
  final TextEditingController _groupNameController =
      TextEditingController(text: 'GasGroup UAH');
  final TextEditingController _distanceController =
      TextEditingController(text: '24.0');
  final TextEditingController _consumptionController =
      TextEditingController(text: '6.5');
  final TextEditingController _driverNameController = TextEditingController();
  final TextEditingController _driverPinController = TextEditingController();
  FuelType _selectedFuelType = FuelType.gasolina95;
  String _driverColorHex = _presetMemberColors.first;
  String _driverAvatarIcon = _presetAvatars.first.key;
  late final List<_FriendDraft> _friendDrafts;

  // Join-group controllers and state.
  final TextEditingController _inviteCodeController = TextEditingController();
  bool _isSearchingGroup = false;
  GroupConfig? _foundGroup;
  List<Member> _activeFoundMembers = const <Member>[];
  String? _selectedMemberId;

  @override
  void initState() {
    super.initState();
    _friendDrafts = List.generate(3, _createFriendDraft);
  }

  _FriendDraft _createFriendDraft(int index) {
    final colorHex =
        _presetMemberColors[(index + 1) % _presetMemberColors.length];
    final avatarIcon =
        _presetAvatars[(index + 1) % _presetAvatars.length].key;
    return _FriendDraft(
      controller: TextEditingController(),
      colorHex: colorHex,
      avatarIcon: avatarIcon,
    );
  }

  @override
  void dispose() {
    _groupNameController.dispose();
    _distanceController.dispose();
    _consumptionController.dispose();
    _driverNameController.dispose();
    _driverPinController.dispose();
    for (final draft in _friendDrafts) {
      draft.controller.dispose();
    }
    _inviteCodeController.dispose();
    super.dispose();
  }

  void _switchStep(_OnboardingStep step) {
    setState(() {
      _step = step;
      _errorMessage = null;
    });
  }

  void _addFriendRow() {
    setState(() {
      _friendDrafts.add(_createFriendDraft(_friendDrafts.length));
    });
  }

  void _removeFriendRow(int index) {
    setState(() {
      final removed = _friendDrafts.removeAt(index);
      removed.controller.dispose();
    });
  }

  void _cycleFriendAppearance(int index) {
    setState(() {
      final draft = _friendDrafts[index];
      final nextColorIndex =
          (_presetMemberColors.indexOf(draft.colorHex) + 1) %
              _presetMemberColors.length;
      final nextAvatarIndex =
          (_presetAvatars.indexWhere((a) => a.key == draft.avatarIcon) + 1) %
              _presetAvatars.length;
      draft.colorHex = _presetMemberColors[nextColorIndex];
      draft.avatarIcon = _presetAvatars[nextAvatarIndex].key;
    });
  }

  Future<void> _submitCreateGroup() async {
    if (_isSubmitting) return;
    final form = _createFormKey.currentState;
    if (form == null || !form.validate()) return;

    final distanceKm = _parsePositiveDecimal(_distanceController.text);
    final consumption = _parsePositiveDecimal(_consumptionController.text);
    if (distanceKm == null || consumption == null) return;

    final pin = _driverPinController.text.trim();
    final friends = <({String name, String colorHex, String avatarIcon})>[
      for (final draft in _friendDrafts)
        if (draft.controller.text.trim().isNotEmpty)
          (
            name: draft.controller.text.trim(),
            colorHex: draft.colorHex,
            avatarIcon: draft.avatarIcon,
          ),
    ];

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      final groupRepo = ref.read(groupRepositoryProvider);
      final groupId = _generateUuidV4();
      final pinHash = pin.isEmpty ? null : PinHasher.hashPin(pin, groupId);
      final createdGroup = await groupRepo.createGroup(
        groupId: groupId,
        name: _groupNameController.text.trim(),
        baseDistanceKm: distanceKm,
        consumptionLPer100Km: consumption,
        fuelType: _selectedFuelType,
        driverName: _driverNameController.text.trim(),
        driverColorHex: _driverColorHex,
        driverAvatarIcon: _driverAvatarIcon,
        initialFriends: friends,
        driverPinHash: pinHash,
      );

      final members = await groupRepo
          .watchMembers(createdGroup.id)
          .firstWhere((list) => list.isNotEmpty)
          .timeout(const Duration(seconds: 10));

      final driver = members.firstWhere(
        (m) => m.isDriver,
        orElse: () => members.first,
      );

      if (!mounted) return;
      setState(() => _isSubmitting = false);

      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _InviteCodeDialog(
          groupName: createdGroup.name,
          inviteCode: createdGroup.inviteCode,
        ),
      );

      await ref.read(sessionProvider.notifier).setSession(
            groupId: createdGroup.id,
            memberId: driver.id,
          );
      if (!mounted) return;
      final targetRoute = _targetRouteForStartTab(ref.read(startTabProvider));
      GoRouter.maybeOf(context)?.go(targetRoute);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage =
            'No se pudo crear el grupo. Revisa tu conexión e inténtalo de nuevo.';
      });
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  Future<void> _searchInviteCode() async {
    if (_isSearchingGroup) return;
    final code = _inviteCodeController.text.trim().toUpperCase();
    if (code.isEmpty) {
      setState(() {
        _errorMessage = 'Introduce un código de invitación.';
      });
      return;
    }

    setState(() {
      _isSearchingGroup = true;
      _errorMessage = null;
      _foundGroup = null;
      _activeFoundMembers = const <Member>[];
      _selectedMemberId = null;
    });

    try {
      final groupRepo = ref.read(groupRepositoryProvider);
      final group = await groupRepo.findGroupByInviteCode(code);
      if (group == null) {
        if (!mounted) return;
        setState(() {
          _errorMessage = 'No encontramos ningún grupo con ese código.';
        });
        return;
      }

      final allMembers = await groupRepo
          .watchMembers(group.id)
          .first
          .timeout(const Duration(seconds: 10));
      final activeMembers =
          allMembers.where((m) => m.isActive).toList(growable: false);

      if (!mounted) return;
      setState(() {
        _foundGroup = group;
        _activeFoundMembers = activeMembers;
        if (activeMembers.isEmpty) {
          _errorMessage = 'Este grupo no tiene miembros activos disponibles.';
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage =
            'No pudimos buscar el grupo ahora mismo. Inténtalo de nuevo.';
      });
    } finally {
      if (mounted) {
        setState(() => _isSearchingGroup = false);
      }
    }
  }

  Future<void> _confirmJoinGroup() async {
    final group = _foundGroup;
    final memberId = _selectedMemberId;
    if (group == null || memberId == null || _isSubmitting) return;

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      await ref.read(sessionProvider.notifier).setSession(
            groupId: group.id,
            memberId: memberId,
          );
      if (!mounted) return;
      final targetRoute = _targetRouteForStartTab(ref.read(startTabProvider));
      GoRouter.maybeOf(context)?.go(targetRoute);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'No se pudo guardar la sesión. Inténtalo de nuevo.';
      });
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: switch (_step) {
                _OnboardingStep.landing => _buildLanding(context),
                _OnboardingStep.createGroup => _buildCreateGroupForm(context),
                _OnboardingStep.joinGroup => _buildJoinGroupForm(context),
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLanding(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _HeroHeaderCard(),
        const SizedBox(height: 20),
        _OptionPathCard(
          icon: Icons.add_circle_outline_rounded,
          title: 'Crear grupo',
          subtitle:
              'Configura el coche, el combustible y los integrantes para generar un código compartido.',
          isPrimary: true,
          onTap: () => _switchStep(_OnboardingStep.createGroup),
        ),
        const SizedBox(height: 12),
        _OptionPathCard(
          icon: Icons.group_add_outlined,
          title: 'Unirse con código',
          subtitle:
              'Introduce el código de invitación (ej. GAS-429) y selecciona tu perfil.',
          isPrimary: false,
          onTap: () => _switchStep(_OnboardingStep.joinGroup),
        ),
      ],
    );
  }

  Widget _buildStepHeader(
    BuildContext context, {
    required String title,
    required String subtitle,
  }) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextButton.icon(
          onPressed: _isSubmitting ? null : () => _switchStep(_OnboardingStep.landing),
          icon: const Icon(Icons.arrow_back_rounded, size: 18),
          label: const Text('Volver'),
        ),
        const SizedBox(height: 4),
        Text(
          title,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _buildErrorBanner(BuildContext context) {
    final message = _errorMessage;
    if (message == null) return const SizedBox.shrink();

    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colorScheme.errorContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(
              Icons.error_outline_rounded,
              color: colorScheme.onErrorContainer,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  color: colorScheme.onErrorContainer,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCreateGroupForm(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Form(
      key: _createFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildStepHeader(
            context,
            title: 'Nuevo grupo de coche',
            subtitle:
                'Define los datos base del trayecto y las personas del grupo.',
          ),
          const SizedBox(height: 16),
          _buildErrorBanner(context),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Coche y trayecto',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _groupNameController,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Nombre del grupo',
                      prefixIcon: Icon(Icons.directions_car_outlined),
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Introduce un nombre para el grupo';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _distanceController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Distancia base (km)',
                            suffixText: 'km',
                          ),
                          validator: (value) {
                            if (value == null ||
                                _parsePositiveDecimal(value) == null) {
                              return 'Km > 0';
                            }
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _consumptionController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Consumo medio (L/100 km)',
                            suffixText: 'L/100',
                          ),
                          validator: (value) {
                            if (value == null ||
                                _parsePositiveDecimal(value) == null) {
                              return 'Consumo > 0';
                            }
                            return null;
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<FuelType>(
                    initialValue: _selectedFuelType,
                    decoration: const InputDecoration(
                      labelText: 'Combustible',
                      prefixIcon: Icon(Icons.local_gas_station_outlined),
                    ),
                    items: [
                      for (final fuel in FuelType.values)
                        DropdownMenuItem<FuelType>(
                          value: fuel,
                          child: Text(fuel.label),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _selectedFuelType = value);
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Perfil del conductor',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _driverNameController,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Tu nombre (Conductor)',
                      hintText: 'Ej. Carlos',
                      prefixIcon: Icon(Icons.person_outline_rounded),
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Introduce el nombre del conductor';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Color y avatar',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final hex in _presetMemberColors)
                        _ColorSwatchChip(
                          color: _parseMemberColor(hex, colorScheme.primary),
                          selected: _driverColorHex == hex,
                          onTap: () => setState(() => _driverColorHex = hex),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final option in _presetAvatars)
                        ChoiceChip(
                          avatar: Icon(option.icon, size: 18),
                          label: Text(option.label),
                          selected: _driverAvatarIcon == option.key,
                          onSelected: (_) {
                            setState(() => _driverAvatarIcon = option.key);
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Amigos iniciales',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _addFriendRow,
                        icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                        label: const Text('Añadir amigo'),
                      ),
                    ],
                  ),
                  Text(
                    'Puedes dejar filas vacías o añadir más personas después en Ajustes.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  for (var i = 0; i < _friendDrafts.length; i++) ...[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: () => _cycleFriendAppearance(i),
                            child: _MemberAvatarBadge(
                              colorHex: _friendDrafts[i].colorHex,
                              avatarIcon: _friendDrafts[i].avatarIcon,
                              radius: 20,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: _friendDrafts[i].controller,
                            textCapitalization: TextCapitalization.words,
                            decoration: InputDecoration(
                              labelText: 'Amigo ${i + 1}',
                              hintText: 'Nombre del pasajero',
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: IconButton(
                            tooltip: 'Eliminar amigo',
                            onPressed: () => _removeFriendRow(i),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ),
                      ],
                    ),
                    if (i < _friendDrafts.length - 1) const SizedBox(height: 10),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: TextFormField(
                controller: _driverPinController,
                obscureText: true,
                maxLength: 4,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                ],
                decoration: const InputDecoration(
                  labelText: 'PIN de conductor (opcional, 4 dígitos)',
                  helperText:
                      'Protege cambios del coche y cierre de mes frente a toques accidentales.',
                  counterText: '',
                  prefixIcon: Icon(Icons.lock_outline_rounded),
                ),
                validator: (value) {
                  final trimmed = value?.trim() ?? '';
                  if (trimmed.isEmpty) return null;
                  if (!RegExp(r'^\d{4}$').hasMatch(trimmed)) {
                    return 'El PIN debe tener exactamente 4 dígitos';
                  }
                  return null;
                },
              ),
            ),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _isSubmitting ? null : _submitCreateGroup,
            icon: _isSubmitting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.check_rounded),
            label: Text(
              _isSubmitting ? 'Creando grupo...' : 'Crear grupo y continuar',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildJoinGroupForm(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final foundGroup = _foundGroup;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildStepHeader(
          context,
          title: 'Unirse con código',
          subtitle:
              'Escribe el código que compartió el conductor y elige quién eres.',
        ),
        const SizedBox(height: 16),
        _buildErrorBanner(context),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _inviteCodeController,
                  textCapitalization: TextCapitalization.characters,
                  textInputAction: TextInputAction.search,
                  inputFormatters: [
                    _UpperCaseTextFormatter(),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Código de invitación',
                    hintText: 'Ej. GAS-429',
                    prefixIcon: Icon(Icons.vpn_key_outlined),
                  ),
                  onFieldSubmitted: (_) => _searchInviteCode(),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _isSearchingGroup ? null : _searchInviteCode,
                  icon: _isSearchingGroup
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.search_rounded),
                  label: Text(
                    _isSearchingGroup ? 'Buscando...' : 'Buscar grupo',
                  ),
                ),
              ],
            ),
          ),
        ),
        if (foundGroup != null) ...[
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          foundGroup.name,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Chip(label: Text(foundGroup.inviteCode)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Selecciona tu perfil activo:',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  for (final member in _activeFoundMembers) ...[
                    _MemberSelectCard(
                      member: member,
                      selected: _selectedMemberId == member.id,
                      onTap: () {
                        setState(() => _selectedMemberId = member.id);
                      },
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (_activeFoundMembers.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    FilledButton.icon(
                      onPressed: (_selectedMemberId != null && !_isSubmitting)
                          ? _confirmJoinGroup
                          : null,
                      icon: const Icon(Icons.login_rounded),
                      label: const Text('Unirse al grupo'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _HeroHeaderCard extends StatelessWidget {
  const _HeroHeaderCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = theme.extension<GasGroupThemeExtension>();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(
                    Icons.local_gas_station_rounded,
                    color: colorScheme.onPrimaryContainer,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'GasGroup',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'Torrejón ↔ Alcalá · Gasolina compartida',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Chip(
                  avatar: Icon(
                    Icons.flash_on_rounded,
                    size: 16,
                    color: colorScheme.primary,
                  ),
                  label: const Text('1 toque al día'),
                ),
                Chip(
                  avatar: Icon(
                    Icons.trending_down_rounded,
                    size: 16,
                    color: ext?.savingsColor ?? colorScheme.tertiary,
                  ),
                  label: const Text('MITECO en vivo'),
                ),
                Chip(
                  avatar: Icon(
                    Icons.sync_rounded,
                    size: 16,
                    color: ext?.paidColor ?? colorScheme.secondary,
                  ),
                  label: const Text('Sincronizado'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _OptionPathCard extends StatelessWidget {
  const _OptionPathCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.isPrimary,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool isPrimary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      color: isPrimary ? colorScheme.primaryContainer.withValues(alpha: 0.45) : null,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: isPrimary
                    ? colorScheme.primary
                    : colorScheme.secondaryContainer,
                child: Icon(
                  icon,
                  color: isPrimary
                      ? colorScheme.onPrimary
                      : colorScheme.onSecondaryContainer,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                color: colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ColorSwatchChip extends StatelessWidget {
  const _ColorSwatchChip({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected
                ? Theme.of(context).colorScheme.onSurface
                : Colors.transparent,
            width: 2.5,
          ),
        ),
        child: selected
            ? const Icon(Icons.check_rounded, size: 18, color: Colors.white)
            : null,
      ),
    );
  }
}

class _MemberAvatarBadge extends StatelessWidget {
  const _MemberAvatarBadge({
    required this.colorHex,
    required this.avatarIcon,
    this.radius = 22,
  });

  final String colorHex;
  final String avatarIcon;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final color = _parseMemberColor(
      colorHex,
      Theme.of(context).colorScheme.primary,
    );
    return CircleAvatar(
      radius: radius,
      backgroundColor: color.withValues(alpha: 0.18),
      child: Icon(
        _iconForAvatarKey(avatarIcon),
        color: color,
        size: radius,
      ),
    );
  }
}

class _MemberSelectCard extends StatelessWidget {
  const _MemberSelectCard({
    required this.member,
    required this.selected,
    required this.onTap,
  });

  final Member member;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      color: selected
          ? colorScheme.primaryContainer.withValues(alpha: 0.55)
          : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selected ? colorScheme.primary : colorScheme.outline,
          width: selected ? 1.8 : 1.0,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              _MemberAvatarBadge(
                colorHex: member.colorHex,
                avatarIcon: member.avatarIcon,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      member.name,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      member.role.label,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (selected)
                Icon(
                  Icons.check_circle_rounded,
                  color: colorScheme.primary,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InviteCodeDialog extends StatefulWidget {
  const _InviteCodeDialog({
    required this.groupName,
    required this.inviteCode,
  });

  final String groupName;
  final String inviteCode;

  @override
  State<_InviteCodeDialog> createState() => _InviteCodeDialogState();
}

class _InviteCodeDialogState extends State<_InviteCodeDialog> {
  bool _copied = false;

  Future<void> _copyCode() async {
    await Clipboard.setData(ClipboardData(text: widget.inviteCode));
    if (!mounted) return;
    setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return AlertDialog(
      icon: Icon(
        Icons.celebration_rounded,
        color: colorScheme.primary,
        size: 32,
      ),
      title: Text('${widget.groupName} listo'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Comparte este código con tus amigos para que se unan:',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            decoration: BoxDecoration(
              color: colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(14),
            ),
            child: SelectableText(
              widget.inviteCode,
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: 2,
                color: colorScheme.onPrimaryContainer,
              ),
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _copyCode,
            icon: Icon(
              _copied ? Icons.check_rounded : Icons.copy_rounded,
              size: 18,
            ),
            label: Text(_copied ? 'Código copiado' : 'Copiar código'),
          ),
        ],
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Entrar al grupo'),
        ),
      ],
    );
  }
}

class _UpperCaseTextFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    return newValue.copyWith(text: newValue.text.toUpperCase());
  }
}
