import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/services/app_update_service.dart';
import '../core/theme/local_prefs_store.dart';
import '../core/theme/theme_models.dart';
import '../core/utils/web_share_bridge.dart';
import '../data/repositories/group_repository.dart';
import '../data/repositories/settlement_repository.dart';
import '../data/repositories/trip_repository.dart';
import '../data/services/fuel_price_service.dart';
import '../domain/models/fuel_models.dart';
import '../domain/models/group_models.dart';
import '../domain/models/settlement_models.dart';
import '../domain/models/trip_models.dart';
import '../domain/services/monthly_balance_calculator.dart';

const Object _unset = Object();

/// Formats [date] as canonical `'YYYY-MM'`.
String formatYearMonth(DateTime date) {
  final y = date.year.toString().padLeft(4, '0');
  final m = date.month.toString().padLeft(2, '0');
  return '$y-$m';
}

/// Normalizes [date] to local midnight (`year, month, day`).
DateTime normalizeCalendarDate(DateTime date) {
  return DateTime(date.year, date.month, date.day);
}

/// Active group + member session stored on this device.
class SessionState {
  const SessionState({
    this.groupId,
    this.memberId,
  });

  final String? groupId;
  final String? memberId;

  bool get isConfigured =>
      groupId != null &&
      groupId!.isNotEmpty &&
      memberId != null &&
      memberId!.isNotEmpty;

  SessionState copyWith({
    Object? groupId = _unset,
    Object? memberId = _unset,
  }) {
    return SessionState(
      groupId: identical(groupId, _unset) ? this.groupId : groupId as String?,
      memberId:
          identical(memberId, _unset) ? this.memberId : memberId as String?,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is SessionState &&
            other.groupId == groupId &&
            other.memberId == memberId;
  }

  @override
  int get hashCode => Object.hash(groupId, memberId);

  @override
  String toString() => 'SessionState(groupId: $groupId, memberId: $memberId)';
}

/// Whether GasGroup is running in device-local offline-first mode without Supabase.
final isLocalModeProvider = Provider<bool>((ref) => false);

/// Build-time Supabase URL injected via `--dart-define=SUPABASE_URL=...`.
final supabaseUrlProvider = Provider<String>(
  (ref) => const String.fromEnvironment('SUPABASE_URL'),
);

/// Build-time Supabase anon/publishable key via `--dart-define=SUPABASE_ANON_KEY=...`.
final supabaseAnonKeyProvider = Provider<String>(
  (ref) => const String.fromEnvironment('SUPABASE_ANON_KEY'),
);

/// Build-time custom fuel proxy URL injected via `--dart-define=FUEL_API_URL=...`.
final fuelApiUrlProvider = Provider<String>(
  (ref) => const String.fromEnvironment('FUEL_API_URL'),
);

/// Injectable async text share function (overridden in tests to avoid native
/// platform channel hangs).
typedef ShareTextCallback = Future<void> Function(String text);

/// Default share handler trying any injected WebView JS bridge before
/// falling back to `SharePlus.instance.share`.
final shareTextProvider = Provider<ShareTextCallback>((ref) {
  return (String text) async {
    if (tryShareViaWebBridge(text)) {
      return;
    }
    await SharePlus.instance.share(ShareParams(text: text));
  };
});

/// Shared [http.Client] closed automatically when the container disposes.
final httpClientProvider = Provider<http.Client>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return client;
});

/// Active [SupabaseClient] instance (initialized in `main.dart`).
final supabaseClientProvider = Provider<SupabaseClient>(
  (ref) => Supabase.instance.client,
);

/// Device-local preferences store; overridden in `main.dart` with initialized `SharedPreferences`.
final localPrefsStoreProvider = Provider<LocalPrefsStore>((ref) {
  throw UnimplementedError(
    'localPrefsStoreProvider must be overridden with an initialized LocalPrefsStore.',
  );
});

class DisplayModeNotifier extends Notifier<AppDisplayMode> {
  @override
  AppDisplayMode build() {
    return ref.watch(localPrefsStoreProvider).displayMode;
  }

  Future<void> setDisplayMode(AppDisplayMode mode) async {
    state = mode;
    await ref.read(localPrefsStoreProvider).setDisplayMode(mode);
  }
}

/// Reactive light/dark/AMOLED/system display mode preference.
final displayModeProvider =
    NotifierProvider<DisplayModeNotifier, AppDisplayMode>(
  DisplayModeNotifier.new,
);

class ColorThemeNotifier extends Notifier<AppColorTheme> {
  @override
  AppColorTheme build() {
    return ref.watch(localPrefsStoreProvider).colorTheme;
  }

  Future<void> setColorTheme(AppColorTheme theme) async {
    state = theme;
    await ref.read(localPrefsStoreProvider).setColorTheme(theme);
  }
}

/// Reactive visual color palette preference (`Minimal`, `Neón`, `Pastel`, `Universitario`).
final colorThemeProvider = NotifierProvider<ColorThemeNotifier, AppColorTheme>(
  ColorThemeNotifier.new,
);

class StartTabNotifier extends Notifier<StartTabPreference> {
  @override
  StartTabPreference build() {
    return ref.watch(localPrefsStoreProvider).startTab;
  }

  Future<void> setStartTab(StartTabPreference tab) async {
    state = tab;
    await ref.read(localPrefsStoreProvider).setStartTab(tab);
  }
}

/// Reactive preferred initial navigation tab (`Hoy` vs `Calendario`).
final startTabProvider =
    NotifierProvider<StartTabNotifier, StartTabPreference>(
  StartTabNotifier.new,
);

class ActiveViewRoleOverrideNotifier extends Notifier<ActiveViewRole?> {
  @override
  ActiveViewRole? build() {
    return ref.watch(localPrefsStoreProvider).activeViewRoleOverride;
  }

  Future<void> setRoleOverride(ActiveViewRole? role) async {
    if (role == ActiveViewRole.driver &&
        ref.read(activeMemberProvider)?.isDriver != true) {
      return;
    }
    state = role;
    await ref.read(localPrefsStoreProvider).setActiveViewRoleOverride(role);
  }
}

/// Optional local UI perspective override (`Conductor` vs `Pasajero`).
final activeViewRoleOverrideProvider =
    NotifierProvider<ActiveViewRoleOverrideNotifier, ActiveViewRole?>(
  ActiveViewRoleOverrideNotifier.new,
);

class SessionNotifier extends Notifier<SessionState> {
  @override
  SessionState build() {
    final store = ref.watch(localPrefsStoreProvider);
    return SessionState(
      groupId: store.activeGroupId,
      memberId: store.activeMemberId,
    );
  }

  Future<void> setSession({
    required String groupId,
    required String memberId,
  }) async {
    final previousGroupId = state.groupId;
    final groupChanged = previousGroupId != null &&
        previousGroupId.isNotEmpty &&
        previousGroupId != groupId;

    state = SessionState(groupId: groupId, memberId: memberId);

    final store = ref.read(localPrefsStoreProvider);
    if (groupChanged && ref.mounted) {
      await ref
          .read(activeViewRoleOverrideProvider.notifier)
          .setRoleOverride(null);
    }
    await store.setActiveGroupId(groupId);
    await store.setActiveMemberId(memberId);
  }

  Future<void> setActiveMember(String memberId) async {
    state = state.copyWith(memberId: memberId);
    final store = ref.read(localPrefsStoreProvider);
    if (ref.mounted) {
      await ref
          .read(activeViewRoleOverrideProvider.notifier)
          .setRoleOverride(null);
    }
    await store.setActiveMemberId(memberId);
  }

  Future<void> clearSession() async {
    state = const SessionState();
    final store = ref.read(localPrefsStoreProvider);
    if (ref.mounted) {
      await ref
          .read(activeViewRoleOverrideProvider.notifier)
          .setRoleOverride(null);
    }
    await store.clearSession();
  }
}

/// Active joined group & member profile on this device.
final sessionProvider = NotifierProvider<SessionNotifier, SessionState>(
  SessionNotifier.new,
);

class SelectedTodayDateNotifier extends Notifier<DateTime> {
  @override
  DateTime build() {
    return normalizeCalendarDate(DateTime.now());
  }

  void setDate(DateTime date) {
    state = normalizeCalendarDate(date);
  }

  void stepDays(int deltaDays) {
    setDate(DateTime(state.year, state.month, state.day + deltaDays));
  }

  void resetToToday() {
    setDate(DateTime.now());
  }
}

/// Selected date in the "Hoy" quick-log screen.
final selectedTodayDateProvider =
    NotifierProvider<SelectedTodayDateNotifier, DateTime>(
  SelectedTodayDateNotifier.new,
);

class SelectedYearMonthNotifier extends Notifier<String> {
  @override
  String build() {
    return formatYearMonth(DateTime.now());
  }

  void setYearMonth(String yearMonth) {
    state = yearMonth;
  }

  void setFromDate(DateTime date) {
    state = formatYearMonth(date);
  }

  void stepMonths(int deltaMonths) {
    final parts = state.split('-');
    if (parts.length != 2) {
      state = formatYearMonth(DateTime.now());
      return;
    }
    final year = int.parse(parts[0]);
    final month = int.parse(parts[1]);
    state = formatYearMonth(DateTime(year, month + deltaMonths, 1));
  }
}

/// Selected `YYYY-MM` month for Calendar & Charts screens.
final selectedYearMonthProvider =
    NotifierProvider<SelectedYearMonthNotifier, String>(
  SelectedYearMonthNotifier.new,
);

/// Group & member repository backed by Supabase Realtime.
final groupRepositoryProvider = Provider<GroupRepository>((ref) {
  return SupabaseGroupRepository(ref.watch(supabaseClientProvider));
});

/// Trip & activity-log repository backed by Supabase Realtime.
final tripRepositoryProvider = Provider<TripRepository>((ref) {
  return SupabaseTripRepository.fromClient(ref.watch(supabaseClientProvider));
});

/// Settlement, closed-month, and fuel-history repository.
final settlementRepositoryProvider = Provider<SettlementRepository>((ref) {
  return SupabaseSettlementRepository(ref.watch(supabaseClientProvider));
});

/// Resilient MITECO fuel price service with local offline cache fallback.
final fuelPriceServiceProvider = Provider<FuelPriceService>((ref) {
  final customFuelEndpointUrl = ref.watch(fuelApiUrlProvider).trim();
  final supabaseUrl = ref.watch(supabaseUrlProvider).trim();
  final isLocalMode = ref.watch(isLocalModeProvider);

  FutureOr<void> Function(FuelPriceSnapshot snapshot)? onRecordSnapshot;
  if (customFuelEndpointUrl.isNotEmpty &&
      !isLocalMode &&
      supabaseUrl.isNotEmpty) {
    onRecordSnapshot = (FuelPriceSnapshot snapshot) {
      try {
        final client = ref.read(supabaseClientProvider);
        return client
            .from('fuel_price_history')
            .upsert(
              snapshot.toJson(),
              onConflict: 'station_id,fuel_type,recorded_date',
            )
            .then<void>((_) {}, onError: (Object _) {});
      } on Object {
        return null;
      }
    };
  }

  return EdgeFuelPriceService(
    supabaseUrl: supabaseUrl,
    supabaseAnonKey: ref.watch(supabaseAnonKeyProvider),
    prefsStore: ref.watch(localPrefsStoreProvider),
    customFuelEndpointUrl: customFuelEndpointUrl,
    onRecordSnapshot: onRecordSnapshot,
    httpClient: ref.watch(httpClientProvider),
  );
});

/// Live stream of the active [GroupConfig] for the joined session.
final currentGroupProvider = StreamProvider<GroupConfig?>((ref) {
  final groupId = ref.watch(sessionProvider.select((s) => s.groupId));
  if (groupId == null || groupId.isEmpty) {
    return Stream.value(null);
  }
  return ref.watch(groupRepositoryProvider).watchGroup(groupId);
});

/// Live stream of all members (active and archived) in the active group.
final groupMembersProvider = StreamProvider<List<Member>>((ref) {
  final groupId = ref.watch(sessionProvider.select((s) => s.groupId));
  if (groupId == null || groupId.isEmpty) {
    return Stream.value(const <Member>[]);
  }
  return ref.watch(groupRepositoryProvider).watchMembers(groupId);
});

/// Currently selected [Member] in the active group, or `null` if unavailable.
final activeMemberProvider = Provider<Member?>((ref) {
  final memberId = ref.watch(sessionProvider.select((s) => s.memberId));
  if (memberId == null || memberId.isEmpty) return null;

  final members = ref.watch(groupMembersProvider).value;
  if (members == null) return null;

  for (final member in members) {
    if (member.id == memberId) return member;
  }
  return null;
});

/// Effective UI view role (drivers may override down to passenger; non-drivers
/// are always constrained to [ActiveViewRole.passenger]).
final effectiveViewRoleProvider = Provider<ActiveViewRole>((ref) {
  final member = ref.watch(activeMemberProvider);
  if (member == null || !member.isDriver) {
    return ActiveViewRole.passenger;
  }

  final override = ref.watch(activeViewRoleOverrideProvider);
  return override ?? ActiveViewRole.driver;
});

/// Live stream of trips for a specific `YYYY-MM` month.
final monthTripsProvider =
    StreamProvider.family<List<Trip>, String>((ref, yearMonth) {
  final groupId = ref.watch(sessionProvider.select((s) => s.groupId));
  if (groupId == null || groupId.isEmpty) {
    return Stream.value(const <Trip>[]);
  }
  return ref.watch(tripRepositoryProvider).watchMonthTrips(groupId, yearMonth);
});

/// Live stream of all trips across the group (used for multi-month charts).
final allTripsProvider = StreamProvider<List<Trip>>((ref) {
  final groupId = ref.watch(sessionProvider.select((s) => s.groupId));
  if (groupId == null || groupId.isEmpty) {
    return Stream.value(const <Trip>[]);
  }
  return ref.watch(tripRepositoryProvider).watchAllTrips(groupId);
});

/// Live stream of monthly settlement records for a specific `YYYY-MM` month.
final monthSettlementsProvider =
    StreamProvider.family<List<MonthlySettlement>, String>((ref, yearMonth) {
  final groupId = ref.watch(sessionProvider.select((s) => s.groupId));
  if (groupId == null || groupId.isEmpty) {
    return Stream.value(const <MonthlySettlement>[]);
  }
  return ref
      .watch(settlementRepositoryProvider)
      .watchSettlements(groupId, yearMonth);
});

/// Live stream of closed `YYYY-MM` month keys for the active group.
final closedMonthsProvider = StreamProvider<Set<String>>((ref) {
  final groupId = ref.watch(sessionProvider.select((s) => s.groupId));
  if (groupId == null || groupId.isEmpty) {
    return Stream.value(const <String>{});
  }
  return ref.watch(settlementRepositoryProvider).watchClosedMonths(groupId);
});

/// Live stream of recent collaborative audit log entries.
final activityLogsProvider = StreamProvider<List<ActivityLogEntry>>((ref) {
  final groupId = ref.watch(sessionProvider.select((s) => s.groupId));
  if (groupId == null || groupId.isEmpty) {
    return Stream.value(const <ActivityLogEntry>[]);
  }
  return ref.watch(tripRepositoryProvider).watchActivityLogs(groupId);
});

/// Live (or cached-fallback) Madrid fuel prices for the active group's fuel & station.
final liveFuelProvider = FutureProvider<FuelFetchResult>((ref) async {
  final groupId = ref.watch(sessionProvider.select((s) => s.groupId));
  final hasGroup = groupId != null && groupId.isNotEmpty;
  final fuelPriceService = ref.watch(fuelPriceServiceProvider);

  if (hasGroup) {
    var isDisposed = false;
    final asyncGroup = ref.read(currentGroupProvider);
    final isLoadingTargetGroup = !asyncGroup.hasError &&
        (!asyncGroup.hasValue ||
            (asyncGroup.isLoading && asyncGroup.value?.id != groupId));
    if (isLoadingTargetGroup) {
      final waiter = Completer<void>();
      final sub = ref.listen<AsyncValue<GroupConfig?>>(
        currentGroupProvider,
        (_, next) {
          if (waiter.isCompleted) return;
          if (next.hasError ||
              (next.hasValue &&
                  (!next.isLoading || next.value?.id == groupId))) {
            waiter.complete();
          }
        },
      );
      ref.onDispose(() {
        isDisposed = true;
        if (!sub.closed) sub.close();
        if (!waiter.isCompleted) waiter.complete();
      });
      unawaited(
        ref.watch(currentGroupProvider.future).then<void>(
          (_) {
            if (!waiter.isCompleted) waiter.complete();
          },
          onError: (Object _) {
            if (!waiter.isCompleted) waiter.complete();
          },
        ),
      );
      await waiter.future;
      if (!sub.closed) sub.close();
      if (isDisposed || !ref.mounted) {
        return Completer<FuelFetchResult>().future;
      }
    }
  }

  final fuelConfig = ref.watch(
    currentGroupProvider.select(
      (asyncGroup) => (
        fuelType: asyncGroup.value?.fuelType ?? FuelType.gasolina95,
        stationId: asyncGroup.value?.stationId,
      ),
    ),
  );

  return fuelPriceService.fetchMadridStations(
    fuelType: fuelConfig.fuelType,
    selectedStationId: fuelConfig.stationId,
  );
});

/// Historical daily price snapshots for a given station, fuel type, and lookback window.
final fuelHistoryProvider = FutureProvider.family<List<FuelPriceSnapshot>,
    ({String stationId, FuelType fuelType, int limitDays})>((ref, args) {
  return ref.watch(settlementRepositoryProvider).fetchFuelHistory(
        stationId: args.stationId,
        fuelType: args.fuelType,
        limitDays: args.limitDays,
      );
});

/// Derived monthly balance & settlement report for a specific `YYYY-MM` month.
final monthlyBalanceReportProvider =
    Provider.family<AsyncValue<MonthlyBalanceReport>, String>((ref, yearMonth) {
  final membersAsync = ref.watch(groupMembersProvider);
  final tripsAsync = ref.watch(monthTripsProvider(yearMonth));
  final settlementsAsync = ref.watch(monthSettlementsProvider(yearMonth));

  if (membersAsync.hasError) {
    return AsyncError(membersAsync.error!, membersAsync.stackTrace!);
  }
  if (tripsAsync.hasError) {
    return AsyncError(tripsAsync.error!, tripsAsync.stackTrace!);
  }
  if (settlementsAsync.hasError) {
    return AsyncError(
      settlementsAsync.error!,
      settlementsAsync.stackTrace!,
    );
  }

  final members = membersAsync.value;
  final trips = tripsAsync.value;
  final settlements = settlementsAsync.value;
  if (members == null || trips == null || settlements == null) {
    return const AsyncLoading();
  }

  String driverId = '';
  for (final member in members) {
    if (member.isDriver) {
      driverId = member.id;
      break;
    }
  }

  return AsyncData(
    MonthlyBalanceCalculator.compute(
      yearMonth: yearMonth,
      allMembers: members,
      monthTrips: trips,
      settlements: settlements,
      driverId: driverId,
    ),
  );
});

/// Service that checks `version.json` and reloads cache-busted web bundles.
final appUpdateServiceProvider = Provider<AppUpdateService>((ref) {
  return AppUpdateService(httpClient: ref.watch(httpClientProvider));
});

/// Reactive in-app update state checked on launch and manually from Ajustes.
final appUpdateProvider =
    NotifierProvider<AppUpdateNotifier, AppUpdateState>(
  AppUpdateNotifier.new,
);

class AppUpdateNotifier extends Notifier<AppUpdateState> {
  @override
  AppUpdateState build() => const AppUpdateState();

  Future<void> checkForUpdates({bool autoApply = false}) async {
    if (state.status == AppUpdateStatus.checking ||
        state.status == AppUpdateStatus.updating) {
      return;
    }
    state = state.copyWith(status: AppUpdateStatus.checking);
    final result = await ref.read(appUpdateServiceProvider).checkForUpdate(
          currentVersion: state.currentVersion,
          currentBuild: state.currentBuild,
        );
    if (!ref.mounted) return;
    state = result;
    if (autoApply && result.status == AppUpdateStatus.updateAvailable) {
      await applyUpdateNow();
    }
  }

  Future<bool> applyUpdateNow() async {
    state = state.copyWith(status: AppUpdateStatus.updating);
    final reloaded = await ref.read(appUpdateServiceProvider).applyUpdate();
    if (!ref.mounted) return reloaded;
    if (!reloaded) {
      state = state.copyWith(status: AppUpdateStatus.updateAvailable);
    }
    return reloaded;
  }
}
