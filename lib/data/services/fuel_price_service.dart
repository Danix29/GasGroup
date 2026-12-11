import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/theme/local_prefs_store.dart';
import '../../domain/models/fuel_models.dart';

/// Thrown when live fuel prices cannot be retrieved and no local cache exists.
class FuelPriceUnavailableException implements Exception {
  const FuelPriceUnavailableException([
    this.message =
        'No se pudieron obtener los precios de combustible y no hay caché local.',
  ]);

  final String message;

  @override
  String toString() => 'FuelPriceUnavailableException: $message';
}

/// Normalized response returned by [FuelPriceService.fetchMadridStations].
class FuelFetchResult {
  const FuelFetchResult({
    required this.stations,
    required this.municipalityAverages,
    required this.isFromCache,
    required this.fetchedAt,
  });

  final List<FuelStation> stations;
  final Map<String, double> municipalityAverages;
  final bool isFromCache;
  final DateTime fetchedAt;

  /// Finds the station matching [stationId], or `null` if absent.
  FuelStation? findStation(String? stationId) {
    if (stationId == null || stationId.isEmpty) return null;
    for (final station in stations) {
      if (station.stationId == stationId) return station;
    }
    return null;
  }

  /// Mean price across [stations], or `null` when [stations] is empty.
  double? get overallAveragePrice {
    if (stations.isEmpty) return null;
    final sum = stations.fold<double>(0.0, (acc, s) => acc + s.price);
    return sum / stations.length;
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is FuelFetchResult &&
            other.isFromCache == isFromCache &&
            other.fetchedAt == fetchedAt &&
            _listEquals(other.stations, stations) &&
            _mapEquals(other.municipalityAverages, municipalityAverages);
  }

  @override
  int get hashCode => Object.hash(
        isFromCache,
        fetchedAt,
        Object.hashAll(stations),
        Object.hashAll(
          municipalityAverages.entries.map((e) => Object.hash(e.key, e.value)),
        ),
      );

  static bool _listEquals<T>(List<T> a, List<T> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static bool _mapEquals<K, V>(Map<K, V> a, Map<K, V> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (final key in a.keys) {
      if (!b.containsKey(key) || a[key] != b[key]) return false;
    }
    return true;
  }
}

/// Service contract for fetching live Madrid fuel station prices.
abstract class FuelPriceService {
  Future<FuelFetchResult> fetchMadridStations({
    required FuelType fuelType,
    List<String> municipalities = const [
      'TORREJÓN DE ARDOZ',
      'ALCALÁ DE HENARES',
    ],
    String? selectedStationId,
  });
}

/// Shared offline cache fallback and Edge/MITECO DTO JSON codec used by both
/// [EdgeFuelPriceService] and `DirectMitecoFuelPriceService`.
abstract final class FuelCacheHelper {
  /// Returns `true` when [municipalities] requests province-wide (`ALL` / `*`)
  /// results rather than the corridor offline cache.
  static bool isProvinceWideQuery(List<String> municipalities) {
    return municipalities.any((m) {
      final normalized = m.trim().toUpperCase();
      return normalized == 'ALL' || normalized == '*';
    });
  }

  /// Resolves the corridor offline fallback from [prefsStore] or throws
  /// [FuelPriceUnavailableException] for province-wide / missing / mismatched caches.
  static FuelFetchResult fallbackOrThrow({
    required LocalPrefsStore prefsStore,
    required FuelType fuelType,
    required bool isProvinceWide,
  }) {
    if (isProvinceWide) {
      throw const FuelPriceUnavailableException(
        'No se pudieron obtener las gasolineras de toda la provincia sin conexión.',
      );
    }
    return loadFromCacheOrThrow(prefsStore: prefsStore, fuelType: fuelType);
  }

  /// Loads and validates a cached corridor [FuelFetchResult] from [prefsStore].
  static FuelFetchResult loadFromCacheOrThrow({
    required LocalPrefsStore prefsStore,
    required FuelType fuelType,
  }) {
    final cachedJson = prefsStore.cachedFuelPayloadJson;
    if (cachedJson == null || cachedJson.isEmpty) {
      throw const FuelPriceUnavailableException();
    }

    final cachedFuelTypeKey = prefsStore.cachedFuelTypeKey;
    if (cachedFuelTypeKey != null && cachedFuelTypeKey != fuelType.dbValue) {
      throw const FuelPriceUnavailableException(
        'La caché local corresponde a otro tipo de combustible y no hay conexión.',
      );
    }

    try {
      return parseNormalizedPayload(
        cachedJson,
        isFromCache: true,
        overrideFetchedAt: prefsStore.cachedFuelFetchedAt,
      );
    } on Object {
      throw const FuelPriceUnavailableException(
        'La caché local de combustible no es válida y no hay conexión.',
      );
    }
  }

  /// Serializes [result] into the normalized Edge Function JSON cache shape.
  static String encodeNormalizedPayload(FuelFetchResult result) {
    return jsonEncode({
      'fetchedAt': result.fetchedAt.toUtc().toIso8601String(),
      'cached': result.isFromCache,
      'stations': result.stations.map((s) => s.toJson()).toList(growable: false),
      'municipalityAverages': result.municipalityAverages,
    });
  }

  /// Parses normalized fuel station JSON returned by the Edge Function or cache.
  static FuelFetchResult parseNormalizedPayload(
    String rawJson, {
    required bool isFromCache,
    DateTime? overrideFetchedAt,
  }) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Fuel payload root must be a JSON object.');
    }

    final stationsRaw = decoded['stations'];
    if (stationsRaw is! List<dynamic>) {
      throw const FormatException('Fuel payload missing stations list.');
    }

    final stations = stationsRaw
        .map(
          (item) => FuelStation.fromJson(
            Map<String, dynamic>.from(item as Map),
          ),
        )
        .toList(growable: false);

    final averagesRaw = decoded['municipalityAverages'];
    final averages = <String, double>{};
    if (averagesRaw is Map) {
      for (final entry in averagesRaw.entries) {
        averages[entry.key.toString()] = (entry.value as num).toDouble();
      }
    }

    final rawFetchedAt = decoded['fetchedAt'] as String?;
    final fetchedAt = overrideFetchedAt ??
        (rawFetchedAt != null ? DateTime.tryParse(rawFetchedAt) : null) ??
        DateTime.now().toUtc();

    return FuelFetchResult(
      stations: List.unmodifiable(stations),
      municipalityAverages: Map.unmodifiable(averages),
      isFromCache: isFromCache,
      fetchedAt: fetchedAt,
    );
  }
}

/// Fetches MITECO fuel prices via [customFuelEndpointUrl] (when configured,
/// e.g. `FUEL_API_URL`) or the Supabase `fuel-prices` Edge Function, with a
/// 10-second timeout and transparent [LocalPrefsStore] offline fallback.
class EdgeFuelPriceService implements FuelPriceService {
  EdgeFuelPriceService({
    required String supabaseUrl,
    required this._supabaseAnonKey,
    required this._prefsStore,
    String? customFuelEndpointUrl,
    this._onRecordSnapshot,
    DateTime Function()? clock,
    http.Client? httpClient,
    this._timeout = const Duration(seconds: 10),
  })  : _supabaseUrl = _stripTrailingSlashes(supabaseUrl),
        _customFuelEndpointUrl = _stripTrailingSlashes(
          customFuelEndpointUrl ?? '',
        ),
        _clock = clock ?? DateTime.now,
        _httpClient = httpClient ?? http.Client();

  final String _supabaseUrl;
  final String _supabaseAnonKey;
  final String _customFuelEndpointUrl;
  final LocalPrefsStore _prefsStore;
  final FutureOr<void> Function(FuelPriceSnapshot snapshot)? _onRecordSnapshot;
  final DateTime Function() _clock;
  final http.Client _httpClient;
  final Duration _timeout;

  static String _stripTrailingSlashes(String raw) {
    var result = raw.trim();
    while (result.endsWith('/')) {
      result = result.substring(0, result.length - 1);
    }
    return result;
  }

  @override
  Future<FuelFetchResult> fetchMadridStations({
    required FuelType fuelType,
    List<String> municipalities = const [
      'TORREJÓN DE ARDOZ',
      'ALCALÁ DE HENARES',
    ],
    String? selectedStationId,
  }) async {
    final isProvinceWide = FuelCacheHelper.isProvinceWideQuery(municipalities);
    final useCustomEndpoint = _customFuelEndpointUrl.isNotEmpty;
    if (!useCustomEndpoint && _supabaseUrl.isEmpty) {
      return FuelCacheHelper.fallbackOrThrow(
        prefsStore: _prefsStore,
        fuelType: fuelType,
        isProvinceWide: isProvinceWide,
      );
    }

    final queryParams = <String, String>{
      'municipalities': municipalities.join(','),
      'fuelType': fuelType.dbValue,
      if (selectedStationId != null && selectedStationId.trim().isNotEmpty)
        'stationId': selectedStationId.trim(),
    };

    final baseEndpoint = useCustomEndpoint
        ? _customFuelEndpointUrl
        : '$_supabaseUrl/functions/v1/fuel-prices';
    final uri = Uri.parse(baseEndpoint).replace(queryParameters: queryParams);

    final headers = <String, String>{
      'Accept': 'application/json',
      if (!useCustomEndpoint && _supabaseAnonKey.isNotEmpty) ...{
        'apikey': _supabaseAnonKey,
        'Authorization': 'Bearer $_supabaseAnonKey',
      },
    };

    try {
      final response = await _httpClient.get(uri, headers: headers).timeout(
            _timeout,
          );

      if (response.statusCode == 200) {
        final parsed = FuelCacheHelper.parseNormalizedPayload(
          response.body,
          isFromCache: false,
        );
        if (!isProvinceWide) {
          await _prefsStore.saveCachedFuelPayload(
            response.body,
            parsed.fetchedAt,
            fuelTypeKey: fuelType.dbValue,
          );
        }
        _recordSelectedStationSnapshot(
          result: parsed,
          fuelType: fuelType,
          selectedStationId: selectedStationId,
        );
        return parsed;
      }
    } on FuelPriceUnavailableException {
      rethrow;
    } on Exception {
      return FuelCacheHelper.fallbackOrThrow(
        prefsStore: _prefsStore,
        fuelType: fuelType,
        isProvinceWide: isProvinceWide,
      );
    } on TypeError {
      return FuelCacheHelper.fallbackOrThrow(
        prefsStore: _prefsStore,
        fuelType: fuelType,
        isProvinceWide: isProvinceWide,
      );
    }

    return FuelCacheHelper.fallbackOrThrow(
      prefsStore: _prefsStore,
      fuelType: fuelType,
      isProvinceWide: isProvinceWide,
    );
  }

  void _recordSelectedStationSnapshot({
    required FuelFetchResult result,
    required FuelType fuelType,
    required String? selectedStationId,
  }) {
    final recorder = _onRecordSnapshot;
    final trimmedStation = selectedStationId?.trim() ?? '';
    if (recorder == null || trimmedStation.isEmpty) return;

    final matched = result.findStation(trimmedStation);
    if (matched == null || !matched.price.isFinite || matched.price <= 0) {
      return;
    }

    final now = _clock();
    final snapshot = FuelPriceSnapshot(
      stationId: matched.stationId,
      fuelType: fuelType,
      price: matched.price,
      recordedDate: DateTime(now.year, now.month, now.day),
    );
    try {
      final maybeFuture = recorder(snapshot);
      if (maybeFuture is Future<dynamic>) {
        unawaited(maybeFuture.then<void>((_) {}, onError: (Object _) {}));
      }
    } on Object {
      // Non-blocking best-effort daily snapshot persistence.
    }
  }
}
