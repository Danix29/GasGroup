import 'package:shared_preferences/shared_preferences.dart';

import 'theme_models.dart';

/// Persists device-local theme, session, and cached fuel price preferences.
class LocalPrefsStore {
  LocalPrefsStore(this._prefs);

  final SharedPreferences _prefs;

  static const String _displayModeKey = 'gasgroup.display_mode';
  static const String _colorThemeKey = 'gasgroup.color_theme';
  static const String _startTabKey = 'gasgroup.start_tab';
  static const String _activeGroupIdKey = 'gasgroup.active_group_id';
  static const String _activeMemberIdKey = 'gasgroup.active_member_id';
  static const String _activeViewRoleOverrideKey =
      'gasgroup.active_view_role_override';
  static const String _cachedFuelPayloadJsonKey =
      'gasgroup.cached_fuel_payload_json';
  static const String _cachedFuelFetchedAtKey =
      'gasgroup.cached_fuel_fetched_at';
  static const String _cachedFuelTypeKey = 'gasgroup.cached_fuel_type_key';

  /// Selected display mode (`system` by default).
  AppDisplayMode get displayMode =>
      AppDisplayMode.fromKey(_prefs.getString(_displayModeKey));

  /// Saves the selected display [mode].
  Future<void> setDisplayMode(AppDisplayMode mode) async {
    await _prefs.setString(_displayModeKey, mode.key);
  }

  /// Selected color theme preset (`minimal` by default).
  AppColorTheme get colorTheme =>
      AppColorTheme.fromKey(_prefs.getString(_colorThemeKey));

  /// Saves the selected color [theme].
  Future<void> setColorTheme(AppColorTheme theme) async {
    await _prefs.setString(_colorThemeKey, theme.key);
  }

  /// Preferred initial tab (`today` by default).
  StartTabPreference get startTab =>
      StartTabPreference.fromKey(_prefs.getString(_startTabKey));

  /// Saves the preferred initial [tab].
  Future<void> setStartTab(StartTabPreference tab) async {
    await _prefs.setString(_startTabKey, tab.key);
  }

  /// Currently joined group ID, or `null` if none is stored.
  String? get activeGroupId {
    final value = _prefs.getString(_activeGroupIdKey);
    if (value == null || value.isEmpty) return null;
    return value;
  }

  /// Saves or clears [id] as the active group ID.
  Future<void> setActiveGroupId(String? id) async {
    if (id == null || id.isEmpty) {
      await _prefs.remove(_activeGroupIdKey);
      return;
    }
    await _prefs.setString(_activeGroupIdKey, id);
  }

  /// Currently selected member ID in the active group, or `null`.
  String? get activeMemberId {
    final value = _prefs.getString(_activeMemberIdKey);
    if (value == null || value.isEmpty) return null;
    return value;
  }

  /// Saves or clears [id] as the active member ID.
  Future<void> setActiveMemberId(String? id) async {
    if (id == null || id.isEmpty) {
      await _prefs.remove(_activeMemberIdKey);
      return;
    }
    await _prefs.setString(_activeMemberIdKey, id);
  }

  /// Optional local override for driver/passenger UI perspective.
  ActiveViewRole? get activeViewRoleOverride =>
      ActiveViewRole.tryFromKey(_prefs.getString(_activeViewRoleOverrideKey));

  /// Saves or clears the local [role] perspective override.
  Future<void> setActiveViewRoleOverride(ActiveViewRole? role) async {
    if (role == null) {
      await _prefs.remove(_activeViewRoleOverrideKey);
      return;
    }
    await _prefs.setString(_activeViewRoleOverrideKey, role.key);
  }

  /// Last cached MITECO fuel prices payload JSON, if available.
  String? get cachedFuelPayloadJson {
    final value = _prefs.getString(_cachedFuelPayloadJsonKey);
    if (value == null || value.isEmpty) return null;
    return value;
  }

  /// Timestamp of the last cached fuel payload, if available.
  DateTime? get cachedFuelFetchedAt {
    final raw = _prefs.getString(_cachedFuelFetchedAtKey);
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  }

  /// Fuel type key (`FuelType.dbValue`) associated with the cached payload, if set.
  String? get cachedFuelTypeKey {
    final value = _prefs.getString(_cachedFuelTypeKey);
    if (value == null || value.isEmpty) return null;
    return value;
  }

  /// Stores the cached fuel payload [json], [fetchedAt] timestamp, and optional [fuelTypeKey].
  Future<void> saveCachedFuelPayload(
    String json,
    DateTime fetchedAt, {
    String? fuelTypeKey,
  }) async {
    await _prefs.setString(_cachedFuelPayloadJsonKey, json);
    await _prefs.setString(
      _cachedFuelFetchedAtKey,
      fetchedAt.toIso8601String(),
    );
    if (fuelTypeKey == null || fuelTypeKey.isEmpty) {
      await _prefs.remove(_cachedFuelTypeKey);
    } else {
      await _prefs.setString(_cachedFuelTypeKey, fuelTypeKey);
    }
  }

  /// Clears group/member/role session keys while keeping theme preferences intact.
  Future<void> clearSession() async {
    await _prefs.remove(_activeGroupIdKey);
    await _prefs.remove(_activeMemberIdKey);
    await _prefs.remove(_activeViewRoleOverrideKey);
  }
}
