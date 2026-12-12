import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gasgroup/app/providers.dart';
import 'package:gasgroup/core/theme/local_prefs_store.dart';
import 'package:gasgroup/core/theme/theme_engine.dart';
import 'package:gasgroup/core/theme/theme_models.dart';
import 'package:gasgroup/core/utils/pin_hasher.dart';
import 'package:gasgroup/core/widgets/member_appearance_picker.dart';
import 'package:gasgroup/data/repositories/group_repository.dart';
import 'package:gasgroup/data/repositories/settlement_repository.dart';
import 'package:gasgroup/data/repositories/trip_repository.dart';
import 'package:gasgroup/data/services/fuel_price_service.dart';
import 'package:gasgroup/domain/models/consumption_profile.dart';
import 'package:gasgroup/domain/models/fuel_models.dart';
import 'package:gasgroup/domain/models/group_models.dart';
import 'package:gasgroup/domain/models/settlement_models.dart';
import 'package:gasgroup/domain/models/trip_models.dart';
import 'package:gasgroup/features/profile/member_profile_sheet.dart';
import 'package:gasgroup/features/settings/car_fuel_section.dart';
import 'package:gasgroup/features/settings/consumption_profile_section.dart';
import 'package:gasgroup/features/settings/members_section.dart';
import 'package:gasgroup/features/settings/settings_screen.dart';
import 'package:gasgroup/features/settings/station_search_sheet.dart';
import 'package:gasgroup/features/settings/theme_picker_section.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeGroupRepository implements GroupRepository {
  _FakeGroupRepository({
    required this.group,
    required List<Member> members,
  }) : members = List<Member>.from(members);

  GroupConfig group;
  final List<Member> members;

  final List<GroupConfig> updatedConfigs = [];
  final List<({String groupId, String name, String colorHex, String avatarIcon})>
      addedMembers = [];
  final List<Member> updatedMembers = [];
  final List<({String memberId, bool archived})> archiveCalls = [];

  final _groupController = StreamController<GroupConfig?>.broadcast();
  final _membersController = StreamController<List<Member>>.broadcast();
  int _memberSeq = 100;

  void dispose() {
    _groupController.close();
    _membersController.close();
  }

  @override
  Stream<GroupConfig?> watchGroup(String groupId) {
    Future<void>.microtask(() {
      if (!_groupController.isClosed) {
        _groupController.add(group.id == groupId ? group : null);
      }
    });
    return _groupController.stream;
  }

  @override
  Stream<List<Member>> watchMembers(String groupId) {
    Future<void>.microtask(() {
      if (!_membersController.isClosed) {
        _membersController.add(
          group.id == groupId ? List<Member>.unmodifiable(members) : const [],
        );
      }
    });
    return _membersController.stream;
  }

  @override
  Future<GroupConfig?> getGroupById(String groupId) async =>
      group.id == groupId ? group : null;

  @override
  Future<GroupConfig?> findGroupByInviteCode(String inviteCode) async => null;

  @override
  Future<GroupConfig> createGroup({
    required String name,
    required double baseDistanceKm,
    required double consumptionLPer100Km,
    required FuelType fuelType,
    required String driverName,
    required String driverColorHex,
    required String driverAvatarIcon,
    required List<({String name, String colorHex, String avatarIcon})>
        initialFriends,
    String? driverPinHash,
    String? groupId,
    ConsumptionProfile? consumptionProfile,
  }) =>
      throw UnimplementedError();

  @override
  Future<void> updateGroupConfig(GroupConfig config) async {
    group = config;
    updatedConfigs.add(config);
    if (!_groupController.isClosed) {
      _groupController.add(group);
    }
  }

  @override
  Future<Member> addMember({
    required String groupId,
    required String name,
    required String colorHex,
    required String avatarIcon,
  }) async {
    addedMembers.add((
      groupId: groupId,
      name: name,
      colorHex: colorHex,
      avatarIcon: avatarIcon,
    ));
    final created = Member(
      id: 'm-new-${++_memberSeq}',
      groupId: groupId,
      name: name,
      role: MemberRole.passenger,
      colorHex: colorHex,
      avatarIcon: avatarIcon,
      isActive: true,
    );
    members.add(created);
    if (!_membersController.isClosed) {
      _membersController.add(List<Member>.unmodifiable(members));
    }
    return created;
  }

  @override
  Future<void> updateMember(Member member) async {
    updatedMembers.add(member);
    final idx = members.indexWhere((m) => m.id == member.id);
    if (idx >= 0) {
      members[idx] = member;
      if (!_membersController.isClosed) {
        _membersController.add(List<Member>.unmodifiable(members));
      }
    }
  }

  @override
  Future<void> setMemberArchived(
    String memberId, {
    required bool archived,
  }) async {
    archiveCalls.add((memberId: memberId, archived: archived));
    final idx = members.indexWhere((m) => m.id == memberId);
    if (idx >= 0) {
      members[idx] = members[idx].copyWith(
        isActive: !archived,
        archivedAt: archived ? DateTime.utc(2026, 12, 11) : null,
      );
      if (!_membersController.isClosed) {
        _membersController.add(List<Member>.unmodifiable(members));
      }
    }
  }
}

class _FakeTripRepository implements TripRepository {
  @override
  Future<Trip> createSpecialTrip({
    required Trip trip,
    required List<TripParticipant> participants,
    required String actorMemberId,
    required String actorName,
  }) =>
      throw UnimplementedError();

  @override
  Future<void> deleteTrip({
    required String groupId,
    required String tripId,
    required String yearMonth,
    required String actorMemberId,
    required String actorName,
    required String tripSummary,
  }) =>
      throw UnimplementedError();

  @override
  Future<Trip> updateTrip({
    required Trip trip,
    required List<TripParticipant> participants,
    required String actorMemberId,
    required String actorName,
  }) =>
      throw UnimplementedError();

  @override
  Future<Trip> upsertStandardTrip({
    required Trip trip,
    required List<TripParticipant> participants,
    required String actorMemberId,
    required String actorName,
  }) =>
      throw UnimplementedError();

  @override
  Stream<List<ActivityLogEntry>> watchActivityLogs(
    String groupId, {
    int limit = 50,
  }) =>
      Stream.value(const <ActivityLogEntry>[]);

  @override
  Stream<List<Trip>> watchAllTrips(String groupId) =>
      Stream.value(const <Trip>[]);

  @override
  Stream<List<Trip>> watchMonthTrips(String groupId, String yearMonth) =>
      Stream.value(const <Trip>[]);
}

class _FakeSettlementRepository implements SettlementRepository {
  @override
  Future<List<FuelPriceSnapshot>> fetchFuelHistory({
    required String stationId,
    required FuelType fuelType,
    int limitDays = 90,
  }) async =>
      const <FuelPriceSnapshot>[];

  @override
  Future<void> setMemberPaid({
    required String groupId,
    required String yearMonth,
    required String memberId,
    required bool isPaid,
    required double paidAmount,
  }) async {}

  @override
  Future<void> setMonthClosed({
    required String groupId,
    required String yearMonth,
    required bool closed,
    required String driverId,
  }) async {}

  @override
  Stream<Set<String>> watchClosedMonths(String groupId) =>
      Stream.value(const <String>{});

  @override
  Stream<List<MonthlySettlement>> watchSettlements(
    String groupId,
    String yearMonth,
  ) =>
      Stream.value(const <MonthlySettlement>[]);
}

class _FakeFuelPriceService implements FuelPriceService {
  _FakeFuelPriceService({
    this.error,
  });

  final Object? error;
  bool failCorridor = false;
  final List<({FuelType fuelType, List<String> municipalities})> fetchCalls = [];

  static const _corridorStations = [
    FuelStation(
      stationId: '2001',
      name: 'Repsol Alcalá Centro',
      address: 'Vía Complutense 44',
      municipality: 'ALCALÁ DE HENARES',
      price: 1.549,
      schedule: 'L-D: 06:00-23:00',
    ),
    FuelStation(
      stationId: '1001',
      name: 'Plenoil Torrejón',
      address: 'Av. Constitución 12',
      municipality: 'TORREJÓN DE ARDOZ',
      price: 1.489,
      schedule: '24H',
    ),
    FuelStation(
      stationId: '1002',
      name: 'Ballenoil Torrejón',
      address: 'C/ Circunvalación 64',
      municipality: 'TORREJÓN DE ARDOZ',
      price: 1.519,
      schedule: '24H',
    ),
  ];

  static const _madridProvinceExtra = [
    FuelStation(
      stationId: '3001',
      name: 'Costco Getafe',
      address: 'C/ Agustín de Betancourt 17',
      municipality: 'GETAFE',
      price: 1.399,
      schedule: 'L-S: 07:00-22:00',
    ),
  ];

  @override
  Future<FuelFetchResult> fetchMadridStations({
    required FuelType fuelType,
    List<String> municipalities = const [
      'TORREJÓN DE ARDOZ',
      'ALCALÁ DE HENARES',
    ],
    String? selectedStationId,
  }) async {
    fetchCalls.add((fuelType: fuelType, municipalities: municipalities));
    if (error != null) throw error!;

    final includeAll = municipalities.contains('ALL');
    if (!includeAll && failCorridor) {
      throw const FuelPriceUnavailableException();
    }
    final stations = includeAll
        ? [..._madridProvinceExtra, ..._corridorStations]
        : List<FuelStation>.from(_corridorStations)
      ..sort((a, b) => a.price.compareTo(b.price));

    return FuelFetchResult(
      stations: stations,
      municipalityAverages: const {
        'TORREJÓN DE ARDOZ': 1.504,
        'ALCALÁ DE HENARES': 1.549,
      },
      isFromCache: false,
      fetchedAt: DateTime.utc(2026, 12, 11, 10, 0),
    );
  }
}

void main() {
  const groupId = 'group-1';
  const driverId = 'm-carlos';
  const anaId = 'm-ana';
  const hugoId = 'm-hugo';
  const archivedId = 'm-marta';

  const baseGroup = GroupConfig(
    id: groupId,
    inviteCode: 'GAS-429',
    name: 'GasGroup UAH',
    baseDistanceKm: 24.0,
    consumptionLPer100Km: 6.5,
    fuelType: FuelType.gasolina95,
  );

  final sampleMembers = <Member>[
    const Member(
      id: driverId,
      groupId: groupId,
      name: 'Carlos',
      role: MemberRole.driver,
      colorHex: '#2563EB',
      avatarIcon: 'directions_car',
      isActive: true,
    ),
    const Member(
      id: anaId,
      groupId: groupId,
      name: 'Ana',
      role: MemberRole.passenger,
      colorHex: '#10B981',
      avatarIcon: 'face',
      isActive: true,
    ),
    const Member(
      id: hugoId,
      groupId: groupId,
      name: 'Hugo',
      role: MemberRole.passenger,
      colorHex: '#F59E0B',
      avatarIcon: 'school',
      isActive: true,
    ),
    Member(
      id: archivedId,
      groupId: groupId,
      name: 'Marta Archivada',
      role: MemberRole.passenger,
      colorHex: '#8B5CF6',
      avatarIcon: 'person',
      isActive: false,
      archivedAt: DateTime.utc(2026, 11, 15),
    ),
  ];

  Future<({LocalPrefsStore store, ProviderContainer? container})> buildTestApp(
    WidgetTester tester, {
    required _FakeGroupRepository groupRepo,
    required _FakeFuelPriceService fuelService,
    String activeMemberId = driverId,
    ActiveViewRole? viewRoleOverride,
    AppDisplayMode initialDisplayMode = AppDisplayMode.light,
    AppColorTheme initialColorTheme = AppColorTheme.minimal,
    bool isLocalMode = false,
  }) async {
    SharedPreferences.setMockInitialValues({
      'gasgroup.active_group_id': groupRepo.group.id,
      'gasgroup.active_member_id': activeMemberId,
      'gasgroup.display_mode': initialDisplayMode.key,
      'gasgroup.color_theme': initialColorTheme.key,
      if (viewRoleOverride != null)
        'gasgroup.active_view_role_override': viewRoleOverride.key,
    });
    final prefs = await SharedPreferences.getInstance();
    final store = LocalPrefsStore(prefs);

    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          isLocalModeProvider.overrideWithValue(isLocalMode),
          localPrefsStoreProvider.overrideWithValue(store),
          groupRepositoryProvider.overrideWithValue(groupRepo),
          tripRepositoryProvider.overrideWithValue(_FakeTripRepository()),
          settlementRepositoryProvider
              .overrideWithValue(_FakeSettlementRepository()),
          fuelPriceServiceProvider.overrideWithValue(fuelService),
        ],
        child: Consumer(
          builder: (context, ref, _) {
            final colorTheme = ref.watch(colorThemeProvider);
            final displayMode = ref.watch(displayModeProvider);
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

            return MaterialApp(
              theme: lightTheme,
              darkTheme: darkTheme,
              themeMode: themeMode,
              home: const SettingsScreen(),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    return (store: store, container: null);
  }

  group('SettingsScreen & Sections', () {
    testWidgets(
      'selecting AMOLED and Neón updates live theme providers, ThemeData, and persists to LocalPrefsStore',
      (tester) async {
        final groupRepo =
            _FakeGroupRepository(group: baseGroup, members: sampleMembers);
        final fuelService = _FakeFuelPriceService();
        addTearDown(groupRepo.dispose);

        final env = await buildTestApp(
          tester,
          groupRepo: groupRepo,
          fuelService: fuelService,
        );

        expect(find.byType(ThemePickerSection), findsOneWidget);
        expect(find.byType(CarFuelSection), findsOneWidget);
        expect(find.byType(ConsumptionProfileSection), findsOneWidget);
        expect(find.byType(MembersSection), findsOneWidget);

        // Tap AMOLED display mode.
        await tester.tap(find.text('AMOLED'));
        await tester.pumpAndSettle();

        // Tap Neón color theme card.
        await tester.tap(find.text('Neón'));
        await tester.pumpAndSettle();

        // Tap Calendario start tab preference.
        final calendarTab = find.text('Calendario');
        await tester.ensureVisible(calendarTab);
        await tester.tap(calendarTab);
        await tester.pumpAndSettle();

        expect(env.store.displayMode, AppDisplayMode.amoled);
        expect(env.store.colorTheme, AppColorTheme.neon);
        expect(env.store.startTab, StartTabPreference.calendar);

        final theme = Theme.of(tester.element(find.byType(SettingsScreen)));
        expect(theme.brightness, Brightness.dark);
        expect(theme.scaffoldBackgroundColor, const Color(0xFF000000));
        expect(theme.colorScheme.primary, const Color(0xFF00E5FF));

        final container = ProviderScope.containerOf(
          tester.element(find.byType(SettingsScreen)),
        );
        expect(container.read(displayModeProvider), AppDisplayMode.amoled);
        expect(container.read(colorThemeProvider), AppColorTheme.neon);
        expect(container.read(startTabProvider), StartTabPreference.calendar);
      },
    );

    testWidgets(
      'StationSearchSheet filters "Plenoil", supports Madrid province toggle, updates stationId/stationName, and clears to average',
      (tester) async {
        final groupRepo =
            _FakeGroupRepository(group: baseGroup, members: sampleMembers);
        final fuelService = _FakeFuelPriceService();
        addTearDown(groupRepo.dispose);

        await buildTestApp(
          tester,
          groupRepo: groupRepo,
          fuelService: fuelService,
        );

        final searchBtn = find.text('Buscar gasolinera en Torrejón / Alcalá');
        await tester.ensureVisible(searchBtn);
        await tester.tap(searchBtn);
        await tester.pumpAndSettle();

        expect(find.byType(StationSearchSheet), findsOneWidget);
        expect(find.text('Plenoil Torrejón'), findsOneWidget);
        expect(find.text('Ballenoil Torrejón'), findsOneWidget);
        expect(find.text('Costco Getafe'), findsNothing);

        // Filter by "Alcala" (accent-insensitive) to surface Repsol Alcalá Centro.
        await tester.enterText(
          find.byKey(const ValueKey('station_search_field')),
          'Alcala',
        );
        await tester.pumpAndSettle();

        expect(find.text('Repsol Alcalá Centro'), findsOneWidget);
        expect(find.text('Plenoil Torrejón'), findsNothing);

        // Filter by "Plenoil".
        await tester.enterText(
          find.byKey(const ValueKey('station_search_field')),
          'Plenoil',
        );
        await tester.pumpAndSettle();

        expect(find.text('Plenoil Torrejón'), findsOneWidget);
        expect(find.text('Repsol Alcalá Centro'), findsNothing);

        // Select Plenoil Torrejón.
        await tester.tap(find.text('Plenoil Torrejón'));
        await tester.pumpAndSettle();

        expect(groupRepo.updatedConfigs, hasLength(1));
        expect(groupRepo.updatedConfigs.last.stationId, '1001');
        expect(groupRepo.updatedConfigs.last.stationName, 'Plenoil Torrejón');

        // Re-open sheet, test "Toda la provincia de Madrid" toggle, then select automatic average.
        await tester.ensureVisible(searchBtn);
        await tester.tap(searchBtn);
        await tester.pumpAndSettle();

        await tester.tap(find.text('Toda la provincia de Madrid'));
        await tester.pumpAndSettle();

        expect(fuelService.fetchCalls.last.municipalities, contains('ALL'));
        expect(find.text('Costco Getafe'), findsOneWidget);

        await tester.tap(find.text('Media automática (Torrejón/Alcalá)'));
        await tester.pumpAndSettle();

        expect(groupRepo.updatedConfigs.last.stationId, isNull);
        expect(groupRepo.updatedConfigs.last.stationName, isNull);
      },
    );

    testWidgets(
      'StationSearchSheet shows Spanish offline error state when fuel service fails',
      (tester) async {
        final groupRepo =
            _FakeGroupRepository(group: baseGroup, members: sampleMembers);
        final fuelService = _FakeFuelPriceService(
          error: const FuelPriceUnavailableException(),
        );
        addTearDown(groupRepo.dispose);

        await buildTestApp(
          tester,
          groupRepo: groupRepo,
          fuelService: fuelService,
        );

        final searchBtn = find.text('Buscar gasolinera en Torrejón / Alcalá');
        await tester.ensureVisible(searchBtn);
        await tester.tap(searchBtn);
        await tester.pumpAndSettle();

        expect(find.byType(StationSearchSheet), findsOneWidget);
        expect(find.text('Reintentar'), findsOneWidget);
        expect(find.text('Media automática (Torrejón/Alcalá)'), findsOneWidget);
      },
    );

    testWidgets(
      'toggling manual fuel price override saves 1.529 and turning it off clears to null, plus car distance/consumption updates',
      (tester) async {
        final groupRepo =
            _FakeGroupRepository(group: baseGroup, members: sampleMembers);
        final fuelService = _FakeFuelPriceService();
        addTearDown(groupRepo.dispose);

        await buildTestApp(
          tester,
          groupRepo: groupRepo,
          fuelService: fuelService,
        );

        // Update car distance and consumption.
        await tester.enterText(
          find.byKey(const ValueKey('car_distance_field')),
          '26,5',
        );
        await tester.enterText(
          find.byKey(const ValueKey('car_consumption_field')),
          '7,2',
        );
        final saveCarBtn = find.byKey(const ValueKey('save_car_config_button'));
        await tester.ensureVisible(saveCarBtn);
        await tester.tap(saveCarBtn);
        await tester.pumpAndSettle();

        expect(groupRepo.group.baseDistanceKm, 26.5);
        expect(groupRepo.group.consumptionLPer100Km, 7.2);

        // Toggle manual price override ON and enter 1,529.
        final manualSwitch = find.text('Usar precio manual (último repostaje)');
        await tester.ensureVisible(manualSwitch);
        await tester.tap(manualSwitch);
        await tester.pumpAndSettle();

        final manualField = find.byKey(const ValueKey('manual_price_field'));
        expect(manualField, findsOneWidget);
        await tester.enterText(manualField, '1,529');
        await tester.pumpAndSettle();

        final saveManualBtn =
            find.byKey(const ValueKey('save_manual_price_button'));
        await tester.ensureVisible(saveManualBtn);
        await tester.tap(saveManualBtn);
        await tester.pumpAndSettle();

        expect(groupRepo.group.manualPriceOverride, 1.529);

        // Turn manual price override OFF -> clears manualPriceOverride to null.
        await tester.ensureVisible(manualSwitch);
        await tester.tap(manualSwitch);
        await tester.pumpAndSettle();

        expect(groupRepo.group.manualPriceOverride, isNull);
      },
    );

    testWidgets(
      'adds member, edits member, archives active member, reactivates archived member, manages driver PIN, copies code, and clears session',
      (tester) async {
        String? clipboardText;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            final args = call.arguments as Map<dynamic, dynamic>;
            clipboardText = args['text'] as String?;
          }
          return null;
        });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
        });

        final groupRepo =
            _FakeGroupRepository(group: baseGroup, members: sampleMembers);
        final fuelService = _FakeFuelPriceService();
        addTearDown(groupRepo.dispose);

        final env = await buildTestApp(
          tester,
          groupRepo: groupRepo,
          fuelService: fuelService,
        );

        // Copy invite code.
        final copyBtn = find.text('Copiar código');
        await tester.ensureVisible(copyBtn);
        await tester.tap(copyBtn);
        await tester.pumpAndSettle();
        expect(clipboardText, 'GAS-429');

        // Add new member.
        final addBtn = find.text('Añadir miembro');
        await tester.ensureVisible(addBtn);
        await tester.tap(addBtn);
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const ValueKey('member_name_field')),
          'Sofía',
        );
        await tester.tap(find.text('Guardar miembro'));
        await tester.pumpAndSettle();

        expect(groupRepo.addedMembers, hasLength(1));
        expect(groupRepo.addedMembers.single.name, 'Sofía');
        expect(find.text('Sofía'), findsOneWidget);

        // Edit Ana's name.
        final editAnaBtn = find.byKey(const ValueKey('edit_member_$anaId'));
        await tester.ensureVisible(editAnaBtn);
        await tester.tap(editAnaBtn);
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const ValueKey('member_name_field')),
          'Ana Maria',
        );
        await tester.tap(find.text('Guardar miembro'));
        await tester.pumpAndSettle();

        expect(groupRepo.updatedMembers.last.name, 'Ana Maria');
        expect(find.text('Ana Maria'), findsOneWidget);

        // Archive Hugo.
        final archiveHugoBtn =
            find.byKey(const ValueKey('archive_member_$hugoId'));
        await tester.ensureVisible(archiveHugoBtn);
        await tester.tap(archiveHugoBtn);
        await tester.pumpAndSettle();

        expect(
          groupRepo.archiveCalls,
          contains((memberId: hugoId, archived: true)),
        );

        // Expand "Miembros archivados" and reactivate Marta Archivada.
        final archivedTile = find.text('Miembros archivados');
        await tester.ensureVisible(archivedTile);
        await tester.tap(archivedTile);
        await tester.pumpAndSettle();

        expect(find.text('Marta Archivada'), findsOneWidget);
        final reactivateBtn =
            find.byKey(const ValueKey('reactivate_member_$archivedId'));
        await tester.ensureVisible(reactivateBtn);
        await tester.tap(reactivateBtn);
        await tester.pumpAndSettle();

        expect(
          groupRepo.archiveCalls,
          contains((memberId: archivedId, archived: false)),
        );

        // Configure 4-digit Driver PIN.
        final pinBtn = find.text('Configurar / Cambiar PIN de conductor');
        await tester.ensureVisible(pinBtn);
        await tester.tap(pinBtn);
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const ValueKey('driver_pin_edit_field')),
          '2468',
        );
        await tester.tap(find.text('Guardar PIN'));
        await tester.pumpAndSettle();

        expect(groupRepo.group.driverPinHash, isNotNull);
        expect(
          PinHasher.verifyPin('2468', groupId, groupRepo.group.driverPinHash!),
          isTrue,
        );

        // Logout / switch group clears session.
        final logoutBtn =
            find.text('Cambiar de grupo / Cerrar sesión en este móvil');
        await tester.ensureVisible(logoutBtn);
        await tester.tap(logoutBtn);
        await tester.pumpAndSettle();

        await tester.tap(find.text('Cerrar sesión'));
        await tester.pumpAndSettle();

        expect(env.store.activeGroupId, isNull);
        expect(env.store.activeMemberId, isNull);
      },
    );

    testWidgets(
      'passenger view keeps local themes editable while making car config and member mutations read-only/hidden',
      (tester) async {
        final groupRepo =
            _FakeGroupRepository(group: baseGroup, members: sampleMembers);
        final fuelService = _FakeFuelPriceService();
        addTearDown(groupRepo.dispose);

        final env = await buildTestApp(
          tester,
          groupRepo: groupRepo,
          fuelService: fuelService,
          activeMemberId: anaId,
        );

        // Passenger sees read-only badge and no driver mutation controls.
        expect(find.text('Vista de pasajero · Solo lectura'), findsOneWidget);
        expect(find.text('Añadir miembro'), findsNothing);
        expect(find.byKey(const ValueKey('archive_member_$hugoId')), findsNothing);
        expect(
          find.text('Configurar / Cambiar PIN de conductor'),
          findsNothing,
        );

        final saveCarBtn = tester.widget<FilledButton>(
          find.byKey(const ValueKey('save_car_config_button')),
        );
        expect(saveCarBtn.onPressed, isNull);

        final stationSearchBtn = tester.widget<OutlinedButton>(
          find.byKey(const ValueKey('open_station_search_button')),
        );
        expect(stationSearchBtn.onPressed, isNull);

        final manualSwitch = tester.widget<Switch>(
          find.byKey(const ValueKey('manual_price_switch')),
        );
        expect(manualSwitch.onChanged, isNull);

        // Local themes and display modes are STILL editable in Passenger view.
        await tester.tap(find.text('AMOLED'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Pastel'));
        await tester.pumpAndSettle();

        expect(env.store.displayMode, AppDisplayMode.amoled);
        expect(env.store.colorTheme, AppColorTheme.pastel);
      },
    );

    testWidgets(
      'gates car and member mutations with showDriverPinDialog when driverPinHash is configured',
      (tester) async {
        final pinGroup = baseGroup.copyWith(
          driverPinHash: PinHasher.hashPin('4829', groupId),
        );
        final groupRepo =
            _FakeGroupRepository(group: pinGroup, members: sampleMembers);
        final fuelService = _FakeFuelPriceService();
        addTearDown(groupRepo.dispose);

        await buildTestApp(
          tester,
          groupRepo: groupRepo,
          fuelService: fuelService,
        );

        await tester.enterText(
          find.byKey(const ValueKey('car_distance_field')),
          '30.0',
        );
        final saveCarBtn = find.byKey(const ValueKey('save_car_config_button'));
        await tester.ensureVisible(saveCarBtn);
        await tester.tap(saveCarBtn);
        await tester.pumpAndSettle();

        // PIN dialog blocks mutation when cancelled.
        expect(find.text('PIN de conductor'), findsWidgets);
        await tester.tap(find.text('Cancelar'));
        await tester.pumpAndSettle();
        expect(groupRepo.group.baseDistanceKm, 24.0);

        // Correct PIN unlocks mutation.
        await tester.tap(saveCarBtn);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'PIN de 4 dígitos'),
          '4829',
        );
        await tester.tap(find.text('Desbloquear'));
        await tester.pumpAndSettle();
        expect(groupRepo.group.baseDistanceKm, 30.0);

        // Archiving member also checks PIN first.
        final archiveBtn = find.byKey(const ValueKey('archive_member_$hugoId'));
        await tester.ensureVisible(archiveBtn);
        await tester.tap(archiveBtn);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'PIN de 4 dígitos'),
          '4829',
        );
        await tester.tap(find.text('Desbloquear'));
        await tester.pumpAndSettle();

        expect(
          groupRepo.archiveCalls,
          contains((memberId: hugoId, archived: true)),
        );
      },
    );

    testWidgets(
      'renders cleanly on 360x780 narrow mobile viewport in AMOLED Universitario theme without overflow',
      (tester) async {
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final groupRepo = _FakeGroupRepository(
          group: baseGroup.copyWith(manualPriceOverride: 1.529),
          members: sampleMembers,
        );
        final fuelService = _FakeFuelPriceService();
        addTearDown(groupRepo.dispose);

        await buildTestApp(
          tester,
          groupRepo: groupRepo,
          fuelService: fuelService,
          initialDisplayMode: AppDisplayMode.amoled,
          initialColorTheme: AppColorTheme.university,
        );

        expect(find.byType(SettingsScreen), findsOneWidget);
        expect(find.text('Ajustes y Temas'), findsOneWidget);

        await tester.ensureVisible(
          find.text('Cambiar de grupo / Cerrar sesión en este móvil'),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'passenger cannot switch to Vista Conductor in Settings while driver can toggle to Vista Pasajero and back',
      (tester) async {
        // 1) Passenger (even without a driver PIN and with a stale driver override
        // in prefs) sees only a read-only Vista Pasajero badge and no toggle.
        final passengerGroupRepo =
            _FakeGroupRepository(group: baseGroup, members: sampleMembers);
        final passengerFuelService = _FakeFuelPriceService();
        addTearDown(passengerGroupRepo.dispose);

        await buildTestApp(
          tester,
          groupRepo: passengerGroupRepo,
          fuelService: passengerFuelService,
          activeMemberId: anaId,
          viewRoleOverride: ActiveViewRole.driver,
        );

        expect(find.text('Vista Conductor'), findsNothing);
        expect(
          find.byType(SegmentedButton<ActiveViewRole>),
          findsNothing,
        );
        final readonlyBadge =
            find.byKey(const ValueKey('readonly_passenger_view_badge'));
        expect(readonlyBadge, findsOneWidget);
        expect(
          find.descendant(
            of: readonlyBadge,
            matching: find.text('Vista Pasajero'),
          ),
          findsOneWidget,
        );

        final passengerContainer = ProviderScope.containerOf(
          tester.element(find.byType(SettingsScreen)),
        );
        expect(
          passengerContainer.read(effectiveViewRoleProvider),
          ActiveViewRole.passenger,
        );
        expect(find.text('Vista de pasajero · Solo lectura'), findsOneWidget);
        expect(find.text('Añadir miembro'), findsNothing);

        // 2) Driver can toggle between Vista Conductor and Vista Pasajero.
        final driverGroupRepo =
            _FakeGroupRepository(group: baseGroup, members: sampleMembers);
        final driverFuelService = _FakeFuelPriceService();
        addTearDown(driverGroupRepo.dispose);

        final driverEnv = await buildTestApp(
          tester,
          groupRepo: driverGroupRepo,
          fuelService: driverFuelService,
          activeMemberId: driverId,
        );

        expect(
          find.byType(SegmentedButton<ActiveViewRole>),
          findsOneWidget,
        );
        expect(find.text('Vista Conductor'), findsOneWidget);
        expect(find.text('Vista Pasajero'), findsOneWidget);
        expect(find.text('Añadir miembro'), findsOneWidget);

        // Switch down to Vista Pasajero preview.
        final passengerSegment =
            find.byKey(const ValueKey('view_role_passenger'));
        await tester.ensureVisible(passengerSegment);
        await tester.tap(passengerSegment);
        await tester.pumpAndSettle();

        final driverContainer = ProviderScope.containerOf(
          tester.element(find.byType(SettingsScreen)),
        );
        expect(
          driverContainer.read(effectiveViewRoleProvider),
          ActiveViewRole.passenger,
        );
        expect(
          driverEnv.store.activeViewRoleOverride,
          ActiveViewRole.passenger,
        );
        expect(find.text('Vista de pasajero · Solo lectura'), findsOneWidget);
        expect(find.text('Añadir miembro'), findsNothing);

        // Switch back to Vista Conductor.
        final driverSegment = find.byKey(const ValueKey('view_role_driver'));
        await tester.ensureVisible(driverSegment);
        await tester.tap(driverSegment);
        await tester.pumpAndSettle();

        expect(
          driverContainer.read(effectiveViewRoleProvider),
          ActiveViewRole.driver,
        );
        expect(
          driverEnv.store.activeViewRoleOverride,
          ActiveViewRole.driver,
        );
        expect(find.text('Vista de pasajero · Solo lectura'), findsNothing);
        expect(find.text('Añadir miembro'), findsOneWidget);
      },
    );

    testWidgets(
      'StationSearchSheet keeps Torrejón/Alcalá corridor average on _AverageStationTile when Toda la provincia de Madrid is enabled',
      (tester) async {
        final groupRepo =
            _FakeGroupRepository(group: baseGroup, members: sampleMembers);
        final fuelService = _FakeFuelPriceService();
        addTearDown(groupRepo.dispose);

        await buildTestApp(
          tester,
          groupRepo: groupRepo,
          fuelService: fuelService,
        );

        final searchBtn = find.text('Buscar gasolinera en Torrejón / Alcalá');
        await tester.ensureVisible(searchBtn);
        await tester.tap(searchBtn);
        await tester.pumpAndSettle();

        final avgOption = find.byKey(const ValueKey('station_average_option'));
        final avgPriceText = find.descendant(
          of: avgOption,
          matching: find.byKey(const ValueKey('station_average_price')),
        );

        // Corridor mean of (1.549 + 1.489 + 1.519) / 3 = 1.519 €/L.
        expect(
          tester.widget<Text>(avgPriceText).data,
          '1,519 €/L',
        );

        // Toggle "Toda la provincia de Madrid" -> Costco Getafe (1.399 €/L) loads,
        // whose province-wide overallAveragePrice would be 1.489 €/L, yet the
        // corridor tile still displays 1,519 €/L.
        await tester.tap(find.byKey(const ValueKey('all_madrid_toggle')));
        await tester.pumpAndSettle();

        expect(find.text('Costco Getafe'), findsOneWidget);
        expect(
          tester.widget<Text>(avgPriceText).data,
          '1,519 €/L',
        );

        // Close and re-open with initial corridor failure followed by ALL toggle:
        // _extractCorridorAverage still extracts 1,519 €/L from ALL results
        // without including Getafe.
        await tester.tap(find.byTooltip('Cerrar'));
        await tester.pumpAndSettle();

        final retryGroupRepo =
            _FakeGroupRepository(group: baseGroup, members: sampleMembers);
        final retryFuelService = _FakeFuelPriceService();
        addTearDown(retryGroupRepo.dispose);

        await buildTestApp(
          tester,
          groupRepo: retryGroupRepo,
          fuelService: retryFuelService,
        );

        retryFuelService.failCorridor = true;
        final retrySearchBtn =
            find.text('Buscar gasolinera en Torrejón / Alcalá');
        await tester.ensureVisible(retrySearchBtn);
        await tester.tap(retrySearchBtn);
        await tester.pumpAndSettle();

        expect(find.text('Reintentar'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('all_madrid_toggle')));
        await tester.pumpAndSettle();

        expect(find.text('Costco Getafe'), findsOneWidget);
        final retryAvgPriceText = find.descendant(
          of: find.byKey(const ValueKey('station_average_option')),
          matching: find.byKey(const ValueKey('station_average_price')),
        );
        expect(
          tester.widget<Text>(retryAvgPriceText).data,
          '1,519 €/L',
        );
      },
    );

    testWidgets(
      'CarFuelSection preserves 2-decimal metrics without rounding to 1 decimal and resets manual price controller when cleared',
      (tester) async {
        final groupRepo = _FakeGroupRepository(
          group: baseGroup.copyWith(
            baseDistanceKm: 24.25,
            consumptionLPer100Km: 6.55,
            manualPriceOverride: 1.599,
          ),
          members: sampleMembers,
        );
        final fuelService = _FakeFuelPriceService();
        addTearDown(groupRepo.dispose);

        await buildTestApp(
          tester,
          groupRepo: groupRepo,
          fuelService: fuelService,
        );

        final distanceField = tester.widget<TextFormField>(
          find.byKey(const ValueKey('car_distance_field')),
        );
        final consumptionField = tester.widget<TextFormField>(
          find.byKey(const ValueKey('car_consumption_field')),
        );
        expect(distanceField.controller?.text, '24.25');
        expect(consumptionField.controller?.text, '6.55');

        // Also verifies trailing zero trimming for whole numbers (24.0 -> "24").
        await groupRepo.updateGroupConfig(
          groupRepo.group.copyWith(baseDistanceKm: 24.0, consumptionLPer100Km: 6.5),
        );
        await tester.pumpAndSettle();
        expect(distanceField.controller?.text, '24');
        expect(consumptionField.controller?.text, '6.5');

        // Turn manual override OFF -> clears manualPriceOverride to null and resets controller.
        final manualSwitch = find.byKey(const ValueKey('manual_price_switch'));
        await tester.ensureVisible(manualSwitch);
        await tester.tap(manualSwitch);
        await tester.pumpAndSettle();

        expect(groupRepo.group.manualPriceOverride, isNull);

        // Turn manual override ON again -> fills current live price (1.519), not stale 1.599.
        await tester.tap(manualSwitch);
        await tester.pumpAndSettle();

        final manualField = tester.widget<TextFormField>(
          find.byKey(const ValueKey('manual_price_field')),
        );
        expect(manualField.controller?.text, '1.519');
      },
    );

    testWidgets(
      'displays "Modo local (este móvil)" info banner only when isLocalModeProvider is true',
      (tester) async {
        final cloudGroupRepo =
            _FakeGroupRepository(group: baseGroup, members: sampleMembers);
        final cloudFuelService = _FakeFuelPriceService();
        addTearDown(cloudGroupRepo.dispose);

        await buildTestApp(
          tester,
          groupRepo: cloudGroupRepo,
          fuelService: cloudFuelService,
          isLocalMode: false,
        );

        expect(find.byKey(const ValueKey('local_mode_banner')), findsNothing);
        expect(find.text('Modo local (este móvil)'), findsNothing);

        final localGroupRepo =
            _FakeGroupRepository(group: baseGroup, members: sampleMembers);
        final localFuelService = _FakeFuelPriceService();
        addTearDown(localGroupRepo.dispose);

        await buildTestApp(
          tester,
          groupRepo: localGroupRepo,
          fuelService: localFuelService,
          isLocalMode: true,
        );

        expect(find.byKey(const ValueKey('local_mode_banner')), findsOneWidget);
        expect(find.text('Modo local (este móvil)'), findsOneWidget);
        expect(find.textContaining('MITECO'), findsOneWidget);
        expect(find.textContaining('Supabase'), findsOneWidget);
        expect(find.textContaining('Android e iPhone'), findsOneWidget);
      },
    );

    testWidgets(
      'displays MemberProfileCard at top opening Mi Perfil and lets driver pick any of 16 icons and 10 colors in member dialog',
      (tester) async {
        final groupRepo =
            _FakeGroupRepository(group: baseGroup, members: sampleMembers);
        final fuelService = _FakeFuelPriceService();
        addTearDown(groupRepo.dispose);

        await buildTestApp(
          tester,
          groupRepo: groupRepo,
          fuelService: fuelService,
        );

        expect(find.byType(MemberProfileCard), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('member_profile_card')));
        await tester.pumpAndSettle();

        expect(find.byType(MemberProfileSheet), findsOneWidget);
        expect(find.text('Mi Perfil'), findsOneWidget);
        Navigator.of(tester.element(find.byType(MemberProfileSheet))).pop();
        await tester.pumpAndSettle();

        final editAnaBtn = find.byKey(const ValueKey('edit_member_$anaId'));
        await tester.ensureVisible(editAnaBtn);
        await tester.tap(editAnaBtn);
        await tester.pumpAndSettle();

        for (final hex in kMemberColorPalette) {
          expect(
            find.byKey(ValueKey('appearance_color_$hex')),
            findsOneWidget,
          );
        }
        for (final iconKey in kMemberAvatarIcons.keys) {
          expect(
            find.byKey(ValueKey('appearance_icon_$iconKey')),
            findsOneWidget,
          );
        }

        await tester.tap(find.byKey(const ValueKey('appearance_color_#06B6D4')));
        await tester.pumpAndSettle();
        final headphonesTile = find.byKey(
          const ValueKey('appearance_icon_headphones'),
        );
        await tester.ensureVisible(headphonesTile);
        await tester.tap(headphonesTile);
        await tester.pumpAndSettle();

        await tester.tap(find.text('Guardar miembro'));
        await tester.pumpAndSettle();

        expect(groupRepo.updatedMembers.last.colorHex, '#06B6D4');
        expect(groupRepo.updatedMembers.last.avatarIcon, 'headphones');
      },
    );

    testWidgets(
      'ConsumptionProfileSection displays live summary, toggles flip preview, steppers/slider update and reset button restores defaults',
      (tester) async {
        final groupRepo = _FakeGroupRepository(
          group: baseGroup.copyWith(manualPriceOverride: 1.395),
          members: sampleMembers,
        );
        final fuelService = _FakeFuelPriceService();
        addTearDown(groupRepo.dispose);

        await buildTestApp(
          tester,
          groupRepo: groupRepo,
          fuelService: fuelService,
        );

        expect(find.text('Consumo realista'), findsOneWidget);
        final summaryFinder =
            find.byKey(const ValueKey('consumption_summary_text'));
        expect(summaryFinder, findsOneWidget);
        expect(
          tester.widget<Text>(summaryFinder).data,
          'Con estos ajustes: 6,5 → 8,8 L/100 km (24 km ida y vuelta ≈ 2,94 €)',
        );

        // Toggle A/C off -> flips summary preview and updates GroupConfig.
        final acSwitch = find.byKey(const ValueKey('consumption_ac_switch'));
        await tester.ensureVisible(acSwitch);
        await tester.tap(acSwitch);
        await tester.pumpAndSettle();

        expect(
          groupRepo.group.effectiveConsumptionProfile.airConditioningEnabled,
          isFalse,
        );
        expect(
          tester.widget<Text>(summaryFinder).data,
          'Con estos ajustes: 6,5 → 8,1 L/100 km (24 km ida y vuelta ≈ 2,72 €)',
        );

        // Increment basePeople from 4 -> 5.
        final peoplePlus =
            find.byKey(const ValueKey('consumption_base_people_plus'));
        await tester.ensureVisible(peoplePlus);
        await tester.tap(peoplePlus);
        await tester.pumpAndSettle();
        expect(groupRepo.group.effectiveConsumptionProfile.basePeople, 5);

        // Drag traffic slider from 7.5 towards 10.0 -> updates trafficMinutesPerLeg.
        final sliderFinder =
            find.byKey(const ValueKey('consumption_traffic_slider'));
        await tester.ensureVisible(sliderFinder);
        await tester.drag(sliderFinder, const Offset(200, 0));
        await tester.pumpAndSettle();
        expect(
          groupRepo.group.effectiveConsumptionProfile.trafficMinutesPerLeg,
          greaterThan(7.5),
        );

        // Reset button restores ConsumptionProfile.defaults and preview.
        final resetBtn =
            find.byKey(const ValueKey('consumption_reset_button'));
        await tester.ensureVisible(resetBtn);
        await tester.tap(resetBtn);
        await tester.pumpAndSettle();

        expect(
          groupRepo.group.effectiveConsumptionProfile,
          equals(ConsumptionProfile.defaults),
        );
        expect(
          tester.widget<Text>(summaryFinder).data,
          'Con estos ajustes: 6,5 → 8,8 L/100 km (24 km ida y vuelta ≈ 2,94 €)',
        );
      },
    );

    testWidgets(
      'ConsumptionProfileSection is read-only for passengers and gates mutations with driver PIN when configured',
      (tester) async {
        // 1) Passenger view: all switches, slider, and reset button disabled.
        final passengerGroupRepo =
            _FakeGroupRepository(group: baseGroup, members: sampleMembers);
        addTearDown(passengerGroupRepo.dispose);

        await buildTestApp(
          tester,
          groupRepo: passengerGroupRepo,
          fuelService: _FakeFuelPriceService(),
          activeMemberId: anaId,
        );

        expect(
          tester
              .widget<Switch>(
                find.byKey(const ValueKey('consumption_load_switch')),
              )
              .onChanged,
          isNull,
        );
        expect(
          tester
              .widget<Switch>(
                find.byKey(const ValueKey('consumption_ac_switch')),
              )
              .onChanged,
          isNull,
        );
        expect(
          tester
              .widget<Slider>(
                find.byKey(const ValueKey('consumption_traffic_slider')),
              )
              .onChanged,
          isNull,
        );
        expect(
          tester
              .widget<OutlinedButton>(
                find.byKey(const ValueKey('consumption_reset_button')),
              )
              .onPressed,
          isNull,
        );
        expect(passengerGroupRepo.updatedConfigs, isEmpty);

        // 2) Driver with PIN configured: toggling A/C prompts showDriverPinDialog.
        final pinGroup = baseGroup.copyWith(
          driverPinHash: PinHasher.hashPin('4829', groupId),
        );
        final driverGroupRepo =
            _FakeGroupRepository(group: pinGroup, members: sampleMembers);
        addTearDown(driverGroupRepo.dispose);

        await buildTestApp(
          tester,
          groupRepo: driverGroupRepo,
          fuelService: _FakeFuelPriceService(),
        );

        final acSwitch = find.byKey(const ValueKey('consumption_ac_switch'));
        await tester.ensureVisible(acSwitch);
        await tester.tap(acSwitch);
        await tester.pumpAndSettle();

        expect(find.text('PIN de conductor'), findsWidgets);
        await tester.tap(find.text('Cancelar'));
        await tester.pumpAndSettle();
        expect(
          driverGroupRepo
              .group.effectiveConsumptionProfile.airConditioningEnabled,
          isTrue,
        );
        expect(driverGroupRepo.updatedConfigs, isEmpty);

        await tester.tap(acSwitch);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'PIN de 4 dígitos'),
          '4829',
        );
        await tester.tap(find.text('Desbloquear'));
        await tester.pumpAndSettle();

        expect(
          driverGroupRepo
              .group.effectiveConsumptionProfile.airConditioningEnabled,
          isFalse,
        );
        expect(driverGroupRepo.updatedConfigs, hasLength(1));
      },
    );
  });
}
