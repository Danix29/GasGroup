import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gasgroup/core/theme/local_prefs_store.dart';
import 'package:gasgroup/data/services/fuel_price_service.dart';
import 'package:gasgroup/domain/models/fuel_models.dart';
import 'package:http/http.dart' as http;
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockHttpClient extends Mock implements http.Client {}

void main() {
  setUpAll(() {
    registerFallbackValue(Uri.parse('https://example.supabase.co'));
  });

  const supabaseUrl = 'https://example.supabase.co';
  const supabaseAnonKey = 'test-anon-key';

  String buildSamplePayload({
    String fetchedAt = '2026-12-11T10:30:00.000Z',
    bool cached = false,
    double price1 = 1.489,
    double price2 = 1.529,
  }) {
    return jsonEncode({
      'fetchedAt': fetchedAt,
      'cached': cached,
      'stations': [
        {
          'stationId': '1001',
          'name': 'PLENOIL TORREJÓN',
          'address': 'Av. de la Constitución 12',
          'municipality': 'Torrejón de Ardoz',
          'price': price1,
          'schedule': 'L-D: 24H',
        },
        {
          'stationId': '2002',
          'name': 'REPSOL ALCALÁ',
          'address': 'Vía Complutense 44',
          'municipality': 'Alcalá de Henares',
          'price': price2,
          'schedule': 'L-D: 06:00-23:00',
        },
      ],
      'municipalityAverages': {
        'TORREJÓN DE ARDOZ': price1,
        'ALCALÁ DE HENARES': price2,
      },
    });
  }

  Future<LocalPrefsStore> createPrefsStore([
    Map<String, Object> initialValues = const {},
  ]) async {
    SharedPreferences.setMockInitialValues(initialValues);
    final prefs = await SharedPreferences.getInstance();
    return LocalPrefsStore(prefs);
  }

  group('EdgeFuelPriceService', () {
    test(
      'HTTP 200 parses stations & municipalityAverages, caches raw JSON, and returns isFromCache: false',
      () async {
        final client = _MockHttpClient();
        final prefsStore = await createPrefsStore();
        final service = EdgeFuelPriceService(
          supabaseUrl: supabaseUrl,
          supabaseAnonKey: supabaseAnonKey,
          prefsStore: prefsStore,
          httpClient: client,
        );

        final payload = buildSamplePayload();
        when(
          () => client.get(any(), headers: any(named: 'headers')),
        ).thenAnswer((_) async => http.Response(payload, 200));

        final result = await service.fetchMadridStations(
          fuelType: FuelType.gasolina95,
          selectedStationId: '1001',
        );

        expect(result.isFromCache, isFalse);
        expect(
          result.fetchedAt,
          DateTime.parse('2026-12-11T10:30:00.000Z'),
        );
        expect(result.stations, hasLength(2));
        expect(result.stations.first.stationId, '1001');
        expect(result.stations.first.name, 'PLENOIL TORREJÓN');
        expect(result.stations.first.price, 1.489);
        expect(result.municipalityAverages['TORREJÓN DE ARDOZ'], 1.489);
        expect(result.municipalityAverages['ALCALÁ DE HENARES'], 1.529);

        expect(prefsStore.cachedFuelPayloadJson, payload);
        expect(
          prefsStore.cachedFuelFetchedAt,
          DateTime.parse('2026-12-11T10:30:00.000Z'),
        );
        expect(prefsStore.cachedFuelTypeKey, 'gasolina95');

        final captured = verify(
          () => client.get(
            captureAny(),
            headers: captureAny(named: 'headers'),
          ),
        ).captured;
        final uri = captured[0] as Uri;
        final headers = captured[1] as Map<String, String>;

        expect(uri.path, '/functions/v1/fuel-prices');
        expect(
          uri.queryParameters['municipalities'],
          'TORREJÓN DE ARDOZ,ALCALÁ DE HENARES',
        );
        expect(uri.queryParameters['fuelType'], 'gasolina95');
        expect(uri.queryParameters['stationId'], '1001');
        expect(headers['apikey'], supabaseAnonKey);
        expect(headers['Authorization'], 'Bearer $supabaseAnonKey');
      },
    );

    test(
      'HTTP 500 falls back to LocalPrefsStore cached payload with isFromCache: true',
      () async {
        final client = _MockHttpClient();
        final cachedAt = DateTime.utc(2026, 12, 11, 8, 15);
        final cachedJson = buildSamplePayload(
          fetchedAt: cachedAt.toIso8601String(),
          price1: 1.455,
          price2: 1.495,
        );
        final prefsStore = await createPrefsStore();
        await prefsStore.saveCachedFuelPayload(cachedJson, cachedAt);

        final service = EdgeFuelPriceService(
          supabaseUrl: supabaseUrl,
          supabaseAnonKey: supabaseAnonKey,
          prefsStore: prefsStore,
          httpClient: client,
        );

        when(
          () => client.get(any(), headers: any(named: 'headers')),
        ).thenAnswer((_) async => http.Response('Internal Server Error', 500));

        final result = await service.fetchMadridStations(
          fuelType: FuelType.gasolina95,
        );

        expect(result.isFromCache, isTrue);
        expect(result.fetchedAt, cachedAt);
        expect(result.stations, hasLength(2));
        expect(result.stations.first.price, 1.455);
        expect(result.municipalityAverages['TORREJÓN DE ARDOZ'], 1.455);
        expect(prefsStore.cachedFuelPayloadJson, cachedJson);
      },
    );

    test(
      'TimeoutException falls back to cached payload with isFromCache: true',
      () async {
        final client = _MockHttpClient();
        final cachedAt = DateTime.utc(2026, 12, 11, 7, 0);
        final cachedJson = buildSamplePayload(
          fetchedAt: cachedAt.toIso8601String(),
          price1: 1.469,
          price2: 1.509,
        );
        final prefsStore = await createPrefsStore();
        await prefsStore.saveCachedFuelPayload(cachedJson, cachedAt);

        final service = EdgeFuelPriceService(
          supabaseUrl: supabaseUrl,
          supabaseAnonKey: supabaseAnonKey,
          prefsStore: prefsStore,
          httpClient: client,
        );

        when(
          () => client.get(any(), headers: any(named: 'headers')),
        ).thenThrow(TimeoutException('Request timed out'));

        final result = await service.fetchMadridStations(
          fuelType: FuelType.gasolina95,
        );

        expect(result.isFromCache, isTrue);
        expect(result.fetchedAt, cachedAt);
        expect(result.stations.first.price, 1.469);
      },
    );

    test(
      'ClientException falls back to cached payload with isFromCache: true',
      () async {
        final client = _MockHttpClient();
        final cachedAt = DateTime.utc(2026, 12, 11, 6, 45);
        final cachedJson = buildSamplePayload(
          fetchedAt: cachedAt.toIso8601String(),
          price1: 1.444,
          price2: 1.484,
        );
        final prefsStore = await createPrefsStore();
        await prefsStore.saveCachedFuelPayload(cachedJson, cachedAt);

        final service = EdgeFuelPriceService(
          supabaseUrl: supabaseUrl,
          supabaseAnonKey: supabaseAnonKey,
          prefsStore: prefsStore,
          httpClient: client,
        );

        when(
          () => client.get(any(), headers: any(named: 'headers')),
        ).thenThrow(http.ClientException('Network unreachable'));

        final result = await service.fetchMadridStations(
          fuelType: FuelType.gasoleoA,
        );

        expect(result.isFromCache, isTrue);
        expect(result.stations.first.price, 1.444);
      },
    );

    test(
      'HTTP failure with empty cache throws FuelPriceUnavailableException',
      () async {
        final client = _MockHttpClient();
        final prefsStore = await createPrefsStore();
        final service = EdgeFuelPriceService(
          supabaseUrl: supabaseUrl,
          supabaseAnonKey: supabaseAnonKey,
          prefsStore: prefsStore,
          httpClient: client,
        );

        when(
          () => client.get(any(), headers: any(named: 'headers')),
        ).thenAnswer((_) async => http.Response('{"error":"MITECO_UNAVAILABLE"}', 502));

        await expectLater(
          () => service.fetchMadridStations(fuelType: FuelType.gasolina95),
          throwsA(isA<FuelPriceUnavailableException>()),
        );
      },
    );

    test(
      'TimeoutException with empty cache throws FuelPriceUnavailableException',
      () async {
        final client = _MockHttpClient();
        final prefsStore = await createPrefsStore();
        final service = EdgeFuelPriceService(
          supabaseUrl: supabaseUrl,
          supabaseAnonKey: supabaseAnonKey,
          prefsStore: prefsStore,
          httpClient: client,
        );

        when(
          () => client.get(any(), headers: any(named: 'headers')),
        ).thenThrow(TimeoutException('Timed out'));

        await expectLater(
          () => service.fetchMadridStations(fuelType: FuelType.gasolina95),
          throwsA(isA<FuelPriceUnavailableException>()),
        );
      },
    );

    test(
      'ALL-province fetch on HTTP 200 does not overwrite corridor LocalPrefsStore cache',
      () async {
        final client = _MockHttpClient();
        final corridorCachedAt = DateTime.utc(2026, 12, 11, 8, 15);
        final corridorCachedJson = buildSamplePayload(
          fetchedAt: corridorCachedAt.toIso8601String(),
          price1: 1.455,
          price2: 1.495,
        );
        final prefsStore = await createPrefsStore();
        await prefsStore.saveCachedFuelPayload(
          corridorCachedJson,
          corridorCachedAt,
        );

        final service = EdgeFuelPriceService(
          supabaseUrl: supabaseUrl,
          supabaseAnonKey: supabaseAnonKey,
          prefsStore: prefsStore,
          httpClient: client,
        );

        final provincePayload = jsonEncode({
          'fetchedAt': '2026-12-11T11:00:00.000Z',
          'cached': false,
          'stations': [
            {
              'stationId': '3001',
              'name': 'COSTCO GETAFE',
              'address': 'C/ Agustín de Betancourt 17',
              'municipality': 'GETAFE',
              'price': 1.389,
              'schedule': 'L-S: 07:00-22:00',
            },
            {
              'stationId': '1001',
              'name': 'PLENOIL TORREJÓN',
              'address': 'Av. de la Constitución 12',
              'municipality': 'Torrejón de Ardoz',
              'price': 1.489,
              'schedule': 'L-D: 24H',
            },
          ],
          'municipalityAverages': {
            'GETAFE': 1.389,
            'TORREJÓN DE ARDOZ': 1.489,
          },
        });

        when(
          () => client.get(any(), headers: any(named: 'headers')),
        ).thenAnswer((_) async => http.Response(provincePayload, 200));

        final result = await service.fetchMadridStations(
          fuelType: FuelType.gasolina95,
          municipalities: const ['ALL'],
        );

        expect(result.isFromCache, isFalse);
        expect(result.stations, hasLength(2));
        expect(result.findStation('3001')?.name, 'COSTCO GETAFE');
        expect(prefsStore.cachedFuelPayloadJson, corridorCachedJson);
        expect(prefsStore.cachedFuelFetchedAt, corridorCachedAt);

        final wildcardResult = await service.fetchMadridStations(
          fuelType: FuelType.gasolina95,
          municipalities: const ['*'],
        );
        expect(wildcardResult.stations, hasLength(2));
        expect(prefsStore.cachedFuelPayloadJson, corridorCachedJson);
      },
    );

    test(
      'ALL-province fetch throws FuelPriceUnavailableException on error instead of falling back to corridor cache',
      () async {
        final client = _MockHttpClient();
        final corridorCachedAt = DateTime.utc(2026, 12, 11, 8, 15);
        final corridorCachedJson = buildSamplePayload(
          fetchedAt: corridorCachedAt.toIso8601String(),
          price1: 1.455,
          price2: 1.495,
        );
        final prefsStore = await createPrefsStore();
        await prefsStore.saveCachedFuelPayload(
          corridorCachedJson,
          corridorCachedAt,
        );

        final service = EdgeFuelPriceService(
          supabaseUrl: supabaseUrl,
          supabaseAnonKey: supabaseAnonKey,
          prefsStore: prefsStore,
          httpClient: client,
        );

        when(
          () => client.get(any(), headers: any(named: 'headers')),
        ).thenThrow(http.ClientException('Network unreachable'));

        await expectLater(
          () => service.fetchMadridStations(
            fuelType: FuelType.gasolina95,
            municipalities: const ['ALL'],
          ),
          throwsA(isA<FuelPriceUnavailableException>()),
        );

        await expectLater(
          () => service.fetchMadridStations(
            fuelType: FuelType.gasolina95,
            municipalities: const ['*'],
          ),
          throwsA(isA<FuelPriceUnavailableException>()),
        );

        // Corridor offline fallback remains intact and untouched.
        final corridorFallback = await service.fetchMadridStations(
          fuelType: FuelType.gasolina95,
        );
        expect(corridorFallback.isFromCache, isTrue);
        expect(corridorFallback.stations, hasLength(2));
        expect(corridorFallback.stations.first.price, 1.455);
        expect(prefsStore.cachedFuelPayloadJson, corridorCachedJson);
      },
    );

    test(
      'rejects cached gasolina95 payload when requesting gasoleoA offline',
      () async {
        final client = _MockHttpClient();
        final prefsStore = await createPrefsStore();
        final service = EdgeFuelPriceService(
          supabaseUrl: supabaseUrl,
          supabaseAnonKey: supabaseAnonKey,
          prefsStore: prefsStore,
          httpClient: client,
        );

        final g95Payload = buildSamplePayload(
          fetchedAt: '2026-12-11T10:30:00.000Z',
          price1: 1.489,
          price2: 1.529,
        );

        when(
          () => client.get(any(), headers: any(named: 'headers')),
        ).thenAnswer((_) async => http.Response(g95Payload, 200));

        await service.fetchMadridStations(fuelType: FuelType.gasolina95);
        expect(prefsStore.cachedFuelTypeKey, 'gasolina95');

        // Go offline and request gasoleoA -> must NOT return gasolina95 cache.
        when(
          () => client.get(any(), headers: any(named: 'headers')),
        ).thenThrow(http.ClientException('Network unreachable'));

        await expectLater(
          () => service.fetchMadridStations(fuelType: FuelType.gasoleoA),
          throwsA(isA<FuelPriceUnavailableException>()),
        );

        // Requesting gasolina95 offline still succeeds from matching cache.
        final matchingFallback = await service.fetchMadridStations(
          fuelType: FuelType.gasolina95,
        );
        expect(matchingFallback.isFromCache, isTrue);
        expect(matchingFallback.stations.first.price, 1.489);
      },
    );

    test(
      'uses customFuelEndpointUrl (FUEL_API_URL) without Supabase auth headers and invokes non-blocking onRecordSnapshot',
      () async {
        final client = _MockHttpClient();
        final prefsStore = await createPrefsStore();
        final recordedSnapshots = <FuelPriceSnapshot>[];

        final service = EdgeFuelPriceService(
          supabaseUrl: '',
          supabaseAnonKey: supabaseAnonKey,
          customFuelEndpointUrl: 'https://gasgroup-fuel.gasgroup-dani.workers.dev/',
          prefsStore: prefsStore,
          httpClient: client,
          clock: () => DateTime(2026, 12, 11, 12, 0),
          onRecordSnapshot: (snapshot) async {
            recordedSnapshots.add(snapshot);
            throw StateError('Simulated non-blocking RLS failure');
          },
        );

        final payload = buildSamplePayload();
        when(
          () => client.get(any(), headers: any(named: 'headers')),
        ).thenAnswer((_) async => http.Response(payload, 200));

        final result = await service.fetchMadridStations(
          fuelType: FuelType.gasolina95,
          selectedStationId: '1001',
        );

        expect(result.isFromCache, isFalse);
        expect(result.stations.first.price, 1.489);
        expect(recordedSnapshots, [
          FuelPriceSnapshot(
            stationId: '1001',
            fuelType: FuelType.gasolina95,
            price: 1.489,
            recordedDate: DateTime(2026, 12, 11),
          ),
        ]);

        final captured = verify(
          () => client.get(
            captureAny(),
            headers: captureAny(named: 'headers'),
          ),
        ).captured;
        final uri = captured[0] as Uri;
        final headers = captured[1] as Map<String, String>;

        expect(uri.host, 'gasgroup-fuel.gasgroup-dani.workers.dev');
        expect(uri.path, isEmpty);
        expect(uri.queryParameters['fuelType'], 'gasolina95');
        expect(uri.queryParameters['stationId'], '1001');
        expect(headers.containsKey('apikey'), isFalse);
        expect(headers.containsKey('Authorization'), isFalse);
      },
    );
  });
}
