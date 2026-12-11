import 'package:flutter_test/flutter_test.dart';
import 'package:gasgroup/core/theme/local_prefs_store.dart';
import 'package:gasgroup/core/theme/theme_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('LocalPrefsStore', () {
    test('returns clean defaults on first run', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final store = LocalPrefsStore(prefs);

      expect(store.displayMode, AppDisplayMode.system);
      expect(store.colorTheme, AppColorTheme.minimal);
      expect(store.startTab, StartTabPreference.today);
      expect(store.activeGroupId, isNull);
      expect(store.activeMemberId, isNull);
      expect(store.activeViewRoleOverride, isNull);
      expect(store.cachedFuelPayloadJson, isNull);
      expect(store.cachedFuelFetchedAt, isNull);
      expect(store.cachedFuelTypeKey, isNull);
    });

    test('persists and reads back all preferences and cached fuel payload', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final store = LocalPrefsStore(prefs);

      await store.setDisplayMode(AppDisplayMode.amoled);
      await store.setColorTheme(AppColorTheme.neon);
      await store.setStartTab(StartTabPreference.calendar);
      await store.setActiveGroupId('group-123');
      await store.setActiveMemberId('member-456');
      await store.setActiveViewRoleOverride(ActiveViewRole.passenger);

      final fetchedAt = DateTime.utc(2026, 12, 11, 14, 30, 15);
      await store.saveCachedFuelPayload(
        '{"price":1.489}',
        fetchedAt,
        fuelTypeKey: 'gasolina95',
      );

      final reloaded = LocalPrefsStore(await SharedPreferences.getInstance());
      expect(reloaded.displayMode, AppDisplayMode.amoled);
      expect(reloaded.colorTheme, AppColorTheme.neon);
      expect(reloaded.startTab, StartTabPreference.calendar);
      expect(reloaded.activeGroupId, 'group-123');
      expect(reloaded.activeMemberId, 'member-456');
      expect(reloaded.activeViewRoleOverride, ActiveViewRole.passenger);
      expect(reloaded.cachedFuelPayloadJson, '{"price":1.489}');
      expect(reloaded.cachedFuelFetchedAt, fetchedAt);
      expect(reloaded.cachedFuelTypeKey, 'gasolina95');

      // Saving a legacy/untagged fuel payload clears any previous fuelTypeKey.
      await reloaded.saveCachedFuelPayload('{"price":1.499}', fetchedAt);
      expect(reloaded.cachedFuelTypeKey, isNull);
    });

    test('supports clearing nullable fields individually', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final store = LocalPrefsStore(prefs);

      await store.setActiveGroupId('g1');
      await store.setActiveMemberId('m1');
      await store.setActiveViewRoleOverride(ActiveViewRole.driver);

      await store.setActiveViewRoleOverride(null);
      expect(store.activeViewRoleOverride, isNull);
      expect(store.activeGroupId, 'g1');
      expect(store.activeMemberId, 'm1');

      await store.setActiveGroupId(null);
      await store.setActiveMemberId(null);
      expect(store.activeGroupId, isNull);
      expect(store.activeMemberId, isNull);
    });

    test('clearSession clears group/member/role without wiping theme preferences', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final store = LocalPrefsStore(prefs);

      await store.setDisplayMode(AppDisplayMode.dark);
      await store.setColorTheme(AppColorTheme.pastel);
      await store.setStartTab(StartTabPreference.calendar);
      await store.setActiveGroupId('group-abc');
      await store.setActiveMemberId('member-xyz');
      await store.setActiveViewRoleOverride(ActiveViewRole.passenger);
      await store.saveCachedFuelPayload(
        '{"ok":true}',
        DateTime(2026, 12, 11, 9, 0),
        fuelTypeKey: 'gasoleoA',
      );

      await store.clearSession();

      expect(store.activeGroupId, isNull);
      expect(store.activeMemberId, isNull);
      expect(store.activeViewRoleOverride, isNull);
      expect(store.displayMode, AppDisplayMode.dark);
      expect(store.colorTheme, AppColorTheme.pastel);
      expect(store.startTab, StartTabPreference.calendar);
      expect(store.cachedFuelPayloadJson, '{"ok":true}');
      expect(store.cachedFuelFetchedAt, DateTime(2026, 12, 11, 9, 0));
      expect(store.cachedFuelTypeKey, 'gasoleoA');
    });
  });
}
