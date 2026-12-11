import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/theme/local_prefs_store.dart';
import '../../domain/models/fuel_models.dart';
import 'fuel_price_service.dart';

/// Callback used to record a daily fuel price snapshot locally.
typedef FuelSnapshotRecorder = void Function(FuelPriceSnapshot snapshot);

class _CachedRawStations {
  const _CachedRawStations({
    required this.rawStations,
    required this.fetchedAtUtc,
  });

  final List<Map<String, dynamic>> rawStations;
  final DateTime fetchedAtUtc;
}

class _MunicipalityAccumulator {
  int sumMilli = 0;
  int count = 0;
}

/// Direct client for Spain's official MITECO REST Carburantes API (Madrid
/// province 28) with a 15s timeout, 30-minute in-memory raw station cache,
/// Spanish comma-decimal parsing, [LocalPrefsStore] offline corridor fallback,
/// and optional daily snapshot recording.
class DirectMitecoFuelPriceService implements FuelPriceService {
  DirectMitecoFuelPriceService({
    required this._prefsStore,
    http.Client? httpClient,
    this._timeout = const Duration(seconds: 15),
    this._cacheTtl = const Duration(minutes: 30),
    this._onRecordSnapshot,
    DateTime Function()? clock,
  })  : _httpClient = httpClient ?? http.Client(),
        _clock = clock ?? DateTime.now;

  /// Primary official MITECO endpoint returning all land fuel stations in Madrid (28).
  static final Uri madridProvinceUri = Uri.parse(
    'https://energia.serviciosmin.gob.es/ServiciosRESTCarburantes/PreciosCarburantes/EstacionesTerrestres/FiltroProvincia/28',
  );

  /// Secondary MITECO endpoint used if [madridProvinceUri] fails.
  static final Uri fallbackMadridProvinceUri = Uri.parse(
    'https://sedeaplicaciones.minetur.gob.es/ServiciosRESTCarburantes/PreciosCarburantes/EstacionesTerrestres/FiltroProvincia/28',
  );

  /// Ordered official MITECO endpoints tried in sequence for province 28.
  static final List<Uri> madridProvinceEndpoints = <Uri>[
    madridProvinceUri,
    fallbackMadridProvinceUri,
  ];

  /// Standard request headers sent to the MITECO REST endpoint.
  static const Map<String, String> requestHeaders = {
    'Accept': 'application/json',
    'User-Agent': 'GasGroup/1.0 (Android; Flutter)',
  };

  /// Mapping from [FuelType] enum to MITECO raw station JSON price field names.
  static const Map<FuelType, String> fuelFieldMap = {
    FuelType.gasolina95: 'Precio Gasolina 95 E5',
    FuelType.gasolina98: 'Precio Gasolina 98 E5',
    FuelType.gasoleoA: 'Precio Gasoleo A',
    FuelType.gasoleoPremium: 'Precio Gasoleo Premium',
    FuelType.glp: 'Precio Gases licuados del petróleo',
  };

  static const Map<String, String> _accentReplacements = {
    'á': 'a',
    'à': 'a',
    'ä': 'a',
    'â': 'a',
    'ã': 'a',
    'å': 'a',
    'Á': 'A',
    'À': 'A',
    'Ä': 'A',
    'Â': 'A',
    'Ã': 'A',
    'Å': 'A',
    'é': 'e',
    'è': 'e',
    'ë': 'e',
    'ê': 'e',
    'É': 'E',
    'È': 'E',
    'Ë': 'E',
    'Ê': 'E',
    'í': 'i',
    'ì': 'i',
    'ï': 'i',
    'î': 'i',
    'Í': 'I',
    'Ì': 'I',
    'Ï': 'I',
    'Î': 'I',
    'ó': 'o',
    'ò': 'o',
    'ö': 'o',
    'ô': 'o',
    'õ': 'o',
    'Ó': 'O',
    'Ò': 'O',
    'Ö': 'O',
    'Ô': 'O',
    'Õ': 'O',
    'ú': 'u',
    'ù': 'u',
    'ü': 'u',
    'û': 'u',
    'Ú': 'U',
    'Ù': 'U',
    'Ü': 'U',
    'Û': 'U',
    'ñ': 'n',
    'Ñ': 'N',
    'ç': 'c',
    'Ç': 'C',
  };

  static final RegExp _combiningDiacriticsRegex = RegExp(r'[\u0300-\u036f]');
  static final RegExp _multiWhitespaceRegex = RegExp(r'\s+');
  static final RegExp _spanishDecimalRegex = RegExp(r'^[+-]?\d+(?:[.,]\d+)?$');

  final LocalPrefsStore _prefsStore;
  final http.Client _httpClient;
  final Duration _timeout;
  final Duration _cacheTtl;
  final FuelSnapshotRecorder? _onRecordSnapshot;
  final DateTime Function() _clock;

  _CachedRawStations? _rawCache;
  Future<_CachedRawStations>? _inFlightFetch;

  /// Normalizes Spanish text for accent- and case-insensitive matching.
  static String normalizeText(String input) {
    final strippedCombining = input.replaceAll(_combiningDiacriticsRegex, '');
    final buffer = StringBuffer();
    for (var i = 0; i < strippedCombining.length; i++) {
      final ch = strippedCombining[i];
      buffer.write(_accentReplacements[ch] ?? ch);
    }
    return buffer
        .toString()
        .replaceAll(_multiWhitespaceRegex, ' ')
        .trim()
        .toUpperCase();
  }

  /// Parses a Spanish comma-formatted decimal string (e.g. `"1,489"`) into a
  /// positive finite double, returning `null` for blank, zero, negative, or
  /// invalid values.
  static double? parseSpanishDecimal(Object? value) {
    if (value == null) return null;
    if (value is num) {
      final asDouble = value.toDouble();
      return (asDouble.isFinite && asDouble > 0) ? asDouble : null;
    }

    final trimmed = value.toString().trim();
    if (trimmed.isEmpty) return null;
    if (!_spanishDecimalRegex.hasMatch(trimmed)) return null;

    final parsed = double.tryParse(trimmed.replaceAll(',', '.'));
    if (parsed == null || !parsed.isFinite || parsed <= 0) {
      return null;
    }
    return parsed;
  }

  /// Normalizes raw MITECO station maps into a sorted [FuelFetchResult]
  /// mirroring `supabase/functions/fuel-prices/parser.ts`.
  static FuelFetchResult normalizeMitecoStations({
    required List<Map<String, dynamic>> rawStations,
    required List<String> municipalities,
    required FuelType fuelType,
    required DateTime fetchedAt,
    bool isFromCache = false,
    String? includeStationId,
  }) {
    final normalizedStationId = (includeStationId ?? '').trim();
    final priceField = fuelFieldMap[fuelType]!;
    final includeAllMunicipalities =
        FuelCacheHelper.isProvinceWideQuery(municipalities);

    final targetKeys = <String>[];
    final displayLabels = <String, String>{};
    final accumulators = <String, _MunicipalityAccumulator>{};

    if (!includeAllMunicipalities) {
      for (final municipality in municipalities) {
        final cleaned =
            municipality.replaceAll(_multiWhitespaceRegex, ' ').trim();
        if (cleaned.isEmpty) continue;

        final normKey = normalizeText(cleaned);
        final upperCleaned = cleaned.toUpperCase();
        final existingLabel = displayLabels[normKey];
        if (existingLabel == null) {
          targetKeys.add(normKey);
          displayLabels[normKey] = upperCleaned;
        } else if (existingLabel == normKey && upperCleaned != normKey) {
          displayLabels[normKey] = upperCleaned;
        }
        accumulators.putIfAbsent(normKey, _MunicipalityAccumulator.new);
      }

      if (targetKeys.isEmpty && normalizedStationId.isEmpty) {
        return FuelFetchResult(
          stations: const <FuelStation>[],
          municipalityAverages: const <String, double>{},
          isFromCache: isFromCache,
          fetchedAt: fetchedAt,
        );
      }
    }

    final stations = <FuelStation>[];

    for (final raw in rawStations) {
      final stationId = (raw['IDEESS'] ?? '').toString().trim();
      if (stationId.isEmpty) continue;

      final rawMunicipality = (raw['Municipio'] ?? '')
          .toString()
          .replaceAll(_multiWhitespaceRegex, ' ')
          .trim();
      final normKey =
          rawMunicipality.isNotEmpty ? normalizeText(rawMunicipality) : '';

      final isIncludedByMunicipality = includeAllMunicipalities ||
          (normKey.isNotEmpty && displayLabels.containsKey(normKey));
      final isForcedInclude = normalizedStationId.isNotEmpty &&
          stationId == normalizedStationId;

      if (!isIncludedByMunicipality && !isForcedInclude) continue;
      if (isIncludedByMunicipality && rawMunicipality.isEmpty) continue;

      final price = parseSpanishDecimal(raw[priceField]);
      if (price == null) continue;

      if (isIncludedByMunicipality) {
        final rawUpper = rawMunicipality.toUpperCase();
        if (!displayLabels.containsKey(normKey)) {
          targetKeys.add(normKey);
          displayLabels[normKey] = rawUpper;
          accumulators[normKey] = _MunicipalityAccumulator();
        } else {
          final currentLabel = displayLabels[normKey]!;
          if (currentLabel == normKey && rawUpper != normKey) {
            displayLabels[normKey] = rawUpper;
          }
        }

        final acc = accumulators[normKey]!;
        acc.sumMilli += (price * 1000).round();
        acc.count += 1;
      }

      final rawName = (raw['Rótulo'] ?? raw['Rotulo'] ?? '').toString().trim();
      final rawAddress =
          (raw['Dirección'] ?? raw['Direccion'] ?? '').toString().trim();
      final rawSchedule = (raw['Horario'] ?? '').toString().trim();

      stations.add(
        FuelStation(
          stationId: stationId,
          name: rawName,
          address: rawAddress,
          municipality: rawMunicipality,
          price: price,
          schedule: rawSchedule,
        ),
      );
    }

    stations.sort((a, b) {
      final priceCmp = a.price.compareTo(b.price);
      if (priceCmp != 0) return priceCmp;
      final nameCmp = a.name.compareTo(b.name);
      if (nameCmp != 0) return nameCmp;
      return a.stationId.compareTo(b.stationId);
    });

    final municipalityAverages = <String, double>{};
    for (final normKey in targetKeys) {
      final acc = accumulators[normKey];
      if (acc != null && acc.count > 0) {
        final label = displayLabels[normKey]!;
        municipalityAverages[label] = (acc.sumMilli / acc.count).round() / 1000;
      }
    }

    return FuelFetchResult(
      stations: List<FuelStation>.unmodifiable(stations),
      municipalityAverages: Map<String, double>.unmodifiable(
        municipalityAverages,
      ),
      isFromCache: isFromCache,
      fetchedAt: fetchedAt,
    );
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

    try {
      final entry = await _getRawMadridStations();
      final result = normalizeMitecoStations(
        rawStations: entry.rawStations,
        municipalities: municipalities,
        fuelType: fuelType,
        fetchedAt: entry.fetchedAtUtc,
        isFromCache: false,
        includeStationId: selectedStationId,
      );

      if (!isProvinceWide) {
        await _prefsStore.saveCachedFuelPayload(
          FuelCacheHelper.encodeNormalizedPayload(result),
          result.fetchedAt,
          fuelTypeKey: fuelType.dbValue,
        );
      }

      _recordSelectedStationSnapshot(
        result: result,
        fuelType: fuelType,
        selectedStationId: selectedStationId,
      );

      return result;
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
  }

  Future<_CachedRawStations> _getRawMadridStations() async {
    final existing = _rawCache;
    final nowUtc = _clock().toUtc();
    if (existing != null &&
        !nowUtc.isBefore(existing.fetchedAtUtc) &&
        nowUtc.difference(existing.fetchedAtUtc) < _cacheTtl) {
      return existing;
    }

    final activeFetch = _inFlightFetch;
    if (activeFetch != null) {
      return activeFetch;
    }

    final future = _fetchFromMiteco();
    _inFlightFetch = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlightFetch, future)) {
        _inFlightFetch = null;
      }
    }
  }

  Future<_CachedRawStations> _fetchFromMiteco() async {
    Object? lastError;

    for (final endpointUri in madridProvinceEndpoints) {
      try {
        final response = await _httpClient
            .get(endpointUri, headers: requestHeaders)
            .timeout(_timeout);

        if (response.statusCode != 200) {
          throw http.ClientException(
            'MITECO HTTP ${response.statusCode}',
            endpointUri,
          );
        }

        final bodyText = utf8.decode(response.bodyBytes);
        final decoded = jsonDecode(bodyText);
        if (decoded is! Map<String, dynamic>) {
          throw const FormatException(
            'MITECO payload root must be a JSON object.',
          );
        }

        final rawList =
            decoded['ListaEESSPrecio'] ?? decoded['ListaEESSTerrestres'];
        if (rawList is! List) {
          throw const FormatException(
            'MITECO payload missing ListaEESSPrecio array.',
          );
        }

        final rawStations = rawList
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList(growable: false);

        final entry = _CachedRawStations(
          rawStations: rawStations,
          fetchedAtUtc: _clock().toUtc(),
        );
        _rawCache = entry;
        return entry;
      } on Object catch (error) {
        lastError = error;
      }
    }

    if (lastError is Exception) {
      throw lastError;
    }
    throw http.ClientException(
      lastError?.toString() ?? 'MITECO endpoints unavailable',
      madridProvinceUri,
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
    if (matched == null || matched.price <= 0) return;

    final now = _clock();
    recorder(
      FuelPriceSnapshot(
        stationId: matched.stationId,
        fuelType: fuelType,
        price: matched.price,
        recordedDate: DateTime(now.year, now.month, now.day),
      ),
    );
  }
}
