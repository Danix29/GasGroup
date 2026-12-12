import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gasgroup/app/app.dart';
import 'package:gasgroup/app/providers.dart';
import 'package:gasgroup/core/theme/local_prefs_store.dart';
import 'package:gasgroup/core/theme/theme_models.dart';
import 'package:gasgroup/data/local/local_gasgroup_store.dart';
import 'package:gasgroup/data/repositories/group_repository.dart';
import 'package:gasgroup/data/repositories/settlement_repository.dart';
import 'package:gasgroup/data/repositories/trip_repository.dart';
import 'package:gasgroup/data/services/fuel_price_service.dart';
import 'package:gasgroup/domain/models/consumption_profile.dart';
import 'package:gasgroup/domain/models/fuel_models.dart';
import 'package:gasgroup/domain/models/group_models.dart';
import 'package:gasgroup/domain/models/settlement_models.dart';
import 'package:gasgroup/domain/models/trip_models.dart';
import 'package:gasgroup/features/calendar/calendar_screen.dart';
import 'package:gasgroup/features/onboarding/onboarding_screen.dart';
import 'package:gasgroup/features/settings/settings_screen.dart';
import 'package:gasgroup/features/today/today_screen.dart';
import 'package:gasgroup/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SmokeGroupRepository implements GroupRepository {
  _SmokeGroupRepository({
    this.group,
    this.members = const [],
  });

  final GroupConfig? group;
  final List<Member> members;

  @override
  Future<Member> addMember({
    required String groupId,
    required String name,
    required String colorHex,
    required String avatarIcon,
  }) =>
      throw UnimplementedError();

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
  Future<GroupConfig?> findGroupByInviteCode(String inviteCode) async => group;

  @override
  Future<GroupConfig?> getGroupById(String groupId) async =>
      group?.id == groupId ? group : null;

  @override
  Future<void> setMemberArchived(
    String memberId, {
    required bool archived,
  }) =>
      throw UnimplementedError();

  @override
  Future<void> updateGroupConfig(GroupConfig config) =>
      throw UnimplementedError();

  @override
  Future<void> updateMember(Member member) => throw UnimplementedError();

  @override
  Stream<GroupConfig?> watchGroup(String groupId) =>
      Stream.value(group?.id == groupId ? group : null);

  @override
  Stream<List<Member>> watchMembers(String groupId) =>
      Stream.value(group?.id == groupId ? members : const <Member>[]);
}

class _SmokeTripRepository implements TripRepository {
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

class _SmokeSettlementRepository implements SettlementRepository {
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

class _SmokeFuelPriceService implements FuelPriceService {
  @override
  Future<FuelFetchResult> fetchMadridStations({
    required FuelType fuelType,
    List<String> municipalities = const [
      'TORREJÓN DE ARDOZ',
      'ALCALÁ DE HENARES',
    ],
    String? selectedStationId,
  }) async {
    return FuelFetchResult(
      stations: const [
        FuelStation(
          stationId: '1001',
          name: 'Plenoil Torrejón',
          address: 'Av. Constitución 12',
          municipality: 'TORREJÓN DE ARDOZ',
          price: 1.489,
          schedule: '24H',
        ),
      ],
      municipalityAverages: const {'TORREJÓN DE ARDOZ': 1.489},
      isFromCache: false,
      fetchedAt: DateTime.utc(2026, 12, 11, 10, 0),
    );
  }
}

void main() {
  testWidgets(
    'GasGroupApp boots to OnboardingScreen when no session is stored',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final store = LocalPrefsStore(prefs);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localPrefsStoreProvider.overrideWithValue(store),
            groupRepositoryProvider.overrideWithValue(_SmokeGroupRepository()),
          ],
          child: const GasGroupApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(OnboardingScreen), findsOneWidget);
      expect(find.text('Crear grupo'), findsOneWidget);
      expect(find.text('Unirse con código'), findsOneWidget);
    },
  );

  testWidgets(
    'GasGroupApp restores valid session into 4-tab shell, switches tabs, and applies AMOLED theme',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'gasgroup.active_group_id': 'group-1',
        'gasgroup.active_member_id': 'member-1',
        'gasgroup.display_mode': AppDisplayMode.amoled.key,
        'gasgroup.color_theme': AppColorTheme.neon.key,
      });
      final prefs = await SharedPreferences.getInstance();
      final store = LocalPrefsStore(prefs);

      const group = GroupConfig(
        id: 'group-1',
        inviteCode: 'GAS-429',
        name: 'GasGroup UAH',
      );
      const members = [
        Member(
          id: 'member-1',
          groupId: 'group-1',
          name: 'Carlos',
          role: MemberRole.driver,
          colorHex: '#2563EB',
          avatarIcon: 'directions_car',
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localPrefsStoreProvider.overrideWithValue(store),
            groupRepositoryProvider.overrideWithValue(
              _SmokeGroupRepository(group: group, members: members),
            ),
            tripRepositoryProvider.overrideWithValue(_SmokeTripRepository()),
            settlementRepositoryProvider
                .overrideWithValue(_SmokeSettlementRepository()),
            fuelPriceServiceProvider.overrideWithValue(_SmokeFuelPriceService()),
          ],
          child: const GasGroupApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(TodayScreen), findsOneWidget);
      expect(find.text('GasGroup UAH'), findsOneWidget);

      final themeContext = tester.element(find.byType(NavigationBar));
      final theme = Theme.of(themeContext);
      expect(theme.scaffoldBackgroundColor, const Color(0xFF000000));
      expect(theme.colorScheme.primary, const Color(0xFF00E5FF));

      await tester.tap(find.text('Calendario'));
      await tester.pumpAndSettle();
      expect(find.byType(CalendarScreen), findsOneWidget);

      await tester.tap(find.text('Gráficas'));
      await tester.pumpAndSettle();
      expect(find.text('Gráficas y Balance'), findsOneWidget);

      await tester.tap(find.text('Ajustes'));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.text('Ajustes y Temas'), findsOneWidget);
    },
  );

  testWidgets(
    'GasGroupApp reacts dynamically to system brightness in AppDisplayMode.system',
    (tester) async {
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      SharedPreferences.setMockInitialValues({
        'gasgroup.display_mode': AppDisplayMode.system.key,
        'gasgroup.color_theme': AppColorTheme.minimal.key,
      });
      final prefs = await SharedPreferences.getInstance();
      final store = LocalPrefsStore(prefs);

      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localPrefsStoreProvider.overrideWithValue(store),
            groupRepositoryProvider.overrideWithValue(_SmokeGroupRepository()),
          ],
          child: const GasGroupApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        Theme.of(tester.element(find.byType(OnboardingScreen))).brightness,
        Brightness.light,
      );

      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await tester.pumpAndSettle();

      expect(
        Theme.of(tester.element(find.byType(OnboardingScreen))).brightness,
        Brightness.dark,
      );
    },
  );

  testWidgets(
    'MissingSupabaseConfigApp displays Spanish --dart-define instructions',
    (tester) async {
      await tester.pumpWidget(const MissingSupabaseConfigApp());
      await tester.pumpAndSettle();

      expect(find.text('Falta la configuración de Supabase'), findsOneWidget);
      expect(find.textContaining('--dart-define=SUPABASE_URL='), findsOneWidget);
      expect(
        find.textContaining('--dart-define=SUPABASE_ANON_KEY='),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'buildLocalGasGroupApp launches OnboardingScreen without Supabase and restores persisted local session into shell with local banner',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      var prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(buildLocalGasGroupApp(prefs));
      await tester.pumpAndSettle();

      expect(find.byType(OnboardingScreen), findsOneWidget);
      final onboardingContainer = ProviderScope.containerOf(
        tester.element(find.byType(OnboardingScreen)),
      );
      expect(onboardingContainer.read(isLocalModeProvider), isTrue);

      // Seed local group & session, then reboot buildLocalGasGroupApp.
      final localStore = LocalGasGroupStore(prefs);
      addTearDown(localStore.dispose);
      final group = await localStore.groups.createGroup(
        groupId: 'local-g1',
        name: 'GasGroup Local',
        baseDistanceKm: 24.0,
        consumptionLPer100Km: 6.5,
        fuelType: FuelType.gasolina95,
        driverName: 'Carlos',
        driverColorHex: '#2563EB',
        driverAvatarIcon: 'directions_car',
        initialFriends: const [
          (name: 'Ana', colorHex: '#10B981', avatarIcon: 'face'),
        ],
      );
      final members = await localStore.groups.watchMembers(group.id).first;
      final prefsStore = LocalPrefsStore(prefs);
      await prefsStore.setActiveGroupId(group.id);
      await prefsStore.setActiveMemberId(members.first.id);

      await tester.pumpWidget(buildLocalGasGroupApp(prefs));
      await tester.pumpAndSettle();

      expect(find.byType(TodayScreen), findsOneWidget);
      expect(find.text('GasGroup Local'), findsOneWidget);

      await tester.tap(find.text('Ajustes'));
      await tester.pumpAndSettle();

      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.text('Modo local (este móvil)'), findsOneWidget);
    },
  );
}
