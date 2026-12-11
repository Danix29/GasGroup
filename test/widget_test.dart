import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gasgroup/app/app.dart';
import 'package:gasgroup/app/providers.dart';
import 'package:gasgroup/core/theme/local_prefs_store.dart';
import 'package:gasgroup/core/theme/theme_models.dart';
import 'package:gasgroup/data/repositories/group_repository.dart';
import 'package:gasgroup/domain/models/fuel_models.dart';
import 'package:gasgroup/domain/models/group_models.dart';
import 'package:gasgroup/features/onboarding/onboarding_screen.dart';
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
          ],
          child: const GasGroupApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.text('Hoy · Modo Rápido'), findsOneWidget);

      final themeContext = tester.element(find.byType(NavigationBar));
      final theme = Theme.of(themeContext);
      expect(theme.scaffoldBackgroundColor, const Color(0xFF000000));
      expect(theme.colorScheme.primary, const Color(0xFF00E5FF));

      await tester.tap(find.text('Calendario'));
      await tester.pumpAndSettle();
      expect(find.text('Calendario · Trayectos'), findsOneWidget);

      await tester.tap(find.text('Gráficas'));
      await tester.pumpAndSettle();
      expect(find.text('Gráficas y Balance'), findsOneWidget);

      await tester.tap(find.text('Ajustes'));
      await tester.pumpAndSettle();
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
}
