import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gasgroup/core/theme/local_prefs_store.dart';
import 'package:gasgroup/data/services/direct_miteco_fuel_service.dart';
import 'package:gasgroup/data/services/fuel_price_service.dart';
import 'package:gasgroup/domain/models/fuel_models.dart';
import 'package:http/http.dart' as http;
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockHttpClient extends Mock implements http.Client {}

void main() {
  setUpAll(() {
    registerFallbackValue(DirectMitecoFuelPriceService.madridProvinceUri);
  });

  final sampleMitecoStations = <Map<String, dynamic>>[
    {
      'IDEESS': '15900',
      'Rótulo': 'BALLENOIL',
      'Dirección': 'CALLE CIRCUNVALACION, 64',
      'Municipio': 'TORREJÓN DE ARDOZ',
      'Horario': 'L-D: 24H',
      'Precio Gasolina 95 E5': '1,519',
      'Precio Gasolina 98 E5': '1,689',
      'Precio Gasoleo A': '1,449',
      'Precio Gasoleo Premium': '',
      'Precio Gases licuados del petróleo': '',
    },
    {
      'IDEESS': '15161',
      'Rótulo': 'PLENOIL',
      'Dirección': 'AVDA CONSTITUCION, 1',
      'Municipio': 'Torrejón de Ardoz',
      'Horario': 'L-D: 06:00-23:00',
      'Precio Gasolina 95 E5': '1,489',
      'Precio Gasolina 98 E5': '',
      'Precio Gasoleo A': '1,419',
      'Precio Gasoleo Premium': '1,519',
      'Precio Gases licuados del petróleo': '0,949',
    },
    {
      'IDEESS': '99991',
      'Rótulo': 'SIN PRECIO',
      'Dirección': 'CALLE FALSA, 1',
      'Municipio': 'TORREJÓN DE ARDOZ',
      'Horario': 'L-D: 08:00-22:00',
      'Precio Gasolina 95 E5': '',
      'Precio Gasoleo A': '0,000',
    },
    {
      'IDEESS': '99992',
      'Rótulo': 'CERO GAS',
      'Dirección': 'CALLE FALSA, 2',
      'Municipio': 'ALCALÁ DE HENARES',
      'Horario': 'L-D: 08:00-22:00',
      'Precio Gasolina 95 E5': '0,000',
    },
    {
      'IDEESS': '28001',
      'Rótulo': 'REPSOL ALCALA',
      'Dirección': 'VIA COMPLUTENSE, 42',
      'Municipio': 'ALCALÁ DE HENARES',
      'Horario': 'L-D: 24H',
      'Precio Gasolina 95 E5': '1,502',
      'Precio Gasolina 98 E5': '1,699',
      'Precio Gasoleo A': '1,469',
      'Precio Gasoleo Premium': '1,569',
      'Precio Gases licuados del petróleo': '0,999',
    },
    {
      'IDEESS': '28002',
      'Rótulo': 'CEPSA ALCALA',
      'Dirección': 'AVDA MADRID, 10',
      'Municipio': 'Alcalá de Henares',
      'Horario': 'L-D: 07:00-23:00',
      'Precio Gasolina 95 E5': '1,501',
    },
    {
      'IDEESS': '10001',
      'Rótulo': 'OTRO MUNICIPIO',
      'Dirección': 'PASEO CASTELLANA, 100',
      'Municipio': 'MADRID',
      'Horario': 'L-D: 24H',
      'Precio Gasolina 95 E5': '1,399',
    },
    {
      'IDEESS': '10002',
      'Rótulo': 'SHELL COSLADA',
      'Dirección': 'AVDA CONSTITUCION, 99',
      'Municipio': 'COSLADA',
      'Horario': 'L-D: 24H',
      'Precio Gasolina 95 E5': '1,510',
    },
  ];

  String mitecoJsonBody([List<Map<String, dynamic>>? stations]) {
    return jsonEncode({
      'Fecha': '11/12/2026 10:00:00',
      'ListaEESSPrecio': stations ?? sampleMitecoStations,
      'Nota': 'Archivo de todos los productos en todas las estaciones.',
      'ResultadoConsulta': 'OK',
    });
  }

  Future<LocalPrefsStore> createPrefsStore() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    return LocalPrefsStore(prefs);
  }

  group('DirectMitecoFuelPriceService parser & helpers', () {
    test('parseSpanishDecimal handles Spanish comma strings and rejects invalid values', () {
      expect(DirectMitecoFuelPriceService.parseSpanishDecimal('1,489'), 1.489);
      expect(DirectMitecoFuelPriceService.parseSpanishDecimal(' 1,520 '), 1.52);
      expect(DirectMitecoFuelPriceService.parseSpanishDecimal('1.499'), 1.499);
      expect(DirectMitecoFuelPriceService.parseSpanishDecimal(''), isNull);
      expect(DirectMitecoFuelPriceService.parseSpanishDecimal('   '), isNull);
      expect(DirectMitecoFuelPriceService.parseSpanishDecimal('0,000'), isNull);
      expect(DirectMitecoFuelPriceService.parseSpanishDecimal('0'), isNull);
      expect(DirectMitecoFuelPriceService.parseSpanishDecimal('-1,200'), isNull);
      expect(DirectMitecoFuelPriceService.parseSpanishDecimal('N/A'), isNull);
      expect(DirectMitecoFuelPriceService.parseSpanishDecimal(null), isNull);
    });

    test('supports all 5 FuelType field mappings', () {
      expect(DirectMitecoFuelPriceService.fuelFieldMap, {
        FuelType.gasolina95: 'Precio Gasolina 95 E5',
        FuelType.gasolina98: 'Precio Gasolina 98 E5',
        FuelType.gasoleoA: 'Precio Gasoleo A',
        FuelType.gasoleoPremium: 'Precio Gasoleo Premium',
        FuelType.glp: 'Precio Gases licuados del petróleo',
      });
    });

    test(
      'filters Torrejón/Alcalá accent-insensitively, sorts ascending, and computes 3-decimal averages',
      () {
        final result = DirectMitecoFuelPriceService.normalizeMitecoStations(
          rawStations: sampleMitecoStations,
          municipalities: const ['TORREJON DE ARDOZ', 'ALCALA DE HENARES'],
          fuelType: FuelType.gasolina95,
          fetchedAt: DateTime.utc(2026, 12, 11, 10, 0),
        );

        expect(
          result.stations.map((s) => (s.stationId, s.price)).toList(),
          const [
            ('15161', 1.489),
            ('28002', 1.501),
            ('28001', 1.502),
            ('15900', 1.519),
          ],
        );

        // Torrejón: (1.489 + 1.519) / 2 = 1.504
        // Alcalá: (1.501 + 1.502) / 2 = 1.5015 -> 1.502
        expect(result.municipalityAverages, {
          'TORREJÓN DE ARDOZ': 1.504,
          'ALCALÁ DE HENARES': 1.502,
        });
      },
    );

    test(
      'preserves out-of-corridor selectedStationId in sorted stations without distorting corridor averages',
      () {
        final result = DirectMitecoFuelPriceService.normalizeMitecoStations(
          rawStations: sampleMitecoStations,
          municipalities: const ['TORREJÓN DE ARDOZ', 'ALCALÁ DE HENARES'],
          fuelType: FuelType.gasolina95,
          fetchedAt: DateTime.utc(2026, 12, 11, 10, 0),
          includeStationId: '10002',
        );

        expect(
          result.stations.map((s) => s.stationId).toList(),
          const ['15161', '28002', '28001', '10002', '15900'],
        );
        expect(result.municipalityAverages, {
          'TORREJÓN DE ARDOZ': 1.504,
          'ALCALÁ DE HENARES': 1.502,
        });
        expect(result.municipalityAverages.containsKey('COSLADA'), isFalse);
      },
    );
  });

  group('DirectMitecoFuelPriceService HTTP, caching, and offline fallback', () {
    test(
      'calls MITECO URL with required headers, decodes UTF-8 without charset, caches 30 min in memory, and records snapshot',
      () async {
        final client = _MockHttpClient();
        final prefsStore = await createPrefsStore();
        var now = DateTime.utc(2026, 12, 11, 10, 0);
        final recordedSnapshots = <FuelPriceSnapshot>[];

        final service = DirectMitecoFuelPriceService(
          prefsStore: prefsStore,
          httpClient: client,
          onRecordSnapshot: recordedSnapshots.add,
          clock: () => now,
        );

        // Omit charset=utf-8 from Content-Type intentionally to verify UTF-8 decoding.
        when(() => client.get(any(), headers: any(named: 'headers')))
            .thenAnswer(
          (_) async => http.Response.bytes(
            utf8.encode(mitecoJsonBody()),
            200,
            headers: {'content-type': 'application/json'},
          ),
        );

        final first = await service.fetchMadridStations(
          fuelType: FuelType.gasolina95,
          selectedStationId: '15161',
        );

        expect(first.isFromCache, isFalse);
        expect(first.stations.first.name, 'PLENOIL');
        expect(first.stations.first.municipality, 'Torrejón de Ardoz');
        expect(prefsStore.cachedFuelTypeKey, 'gasolina95');
        expect(recordedSnapshots, [
          FuelPriceSnapshot(
            stationId: '15161',
            fuelType: FuelType.gasolina95,
            price: 1.489,
            recordedDate: DateTime(2026, 12, 11),
          ),
        ]);

        // Verify URI and headers.
        final captured = verify(
          () => client.get(
            captureAny(),
            headers: captureAny(named: 'headers'),
          ),
        ).captured;
        expect(
          captured[0],
          DirectMitecoFuelPriceService.madridProvinceUri,
        );
        expect(captured[1], {
          'Accept': 'application/json',
          'User-Agent': 'GasGroup/1.0 (Android; Flutter)',
        });

        // Within 30 minutes, switching fuelType or querying ALL uses warm in-memory cache.
        now = now.add(const Duration(minutes: 20));
        final glpResult = await service.fetchMadridStations(
          fuelType: FuelType.glp,
          selectedStationId: '15161',
        );
        expect(glpResult.stations.map((s) => (s.stationId, s.price)), [
          ('15161', 0.949),
          ('28001', 0.999),
        ]);
        expect(prefsStore.cachedFuelTypeKey, 'glp');
        verifyNever(() => client.get(any(), headers: any(named: 'headers')));

        // After 30 minutes TTL expires, a new HTTP fetch is performed.
        now = now.add(const Duration(minutes: 11));
        await service.fetchMadridStations(
          fuelType: FuelType.gasolina95,
          selectedStationId: '15161',
        );
        verify(() => client.get(any(), headers: any(named: 'headers')))
            .called(1);
      },
    );

    test(
      'ALL and * province fetches include province stations without overwriting corridor cache and throw offline',
      () async {
        final client = _MockHttpClient();
        final prefsStore = await createPrefsStore();
        var now = DateTime.utc(2026, 12, 11, 10, 0);

        final service = DirectMitecoFuelPriceService(
          prefsStore: prefsStore,
          httpClient: client,
          clock: () => now,
        );

        when(() => client.get(any(), headers: any(named: 'headers')))
            .thenAnswer(
          (_) async => http.Response.bytes(
            utf8.encode(mitecoJsonBody()),
            200,
          ),
        );

        // Warm corridor cache with gasolina95.
        await service.fetchMadridStations(fuelType: FuelType.gasolina95);
        final savedCorridorJson = prefsStore.cachedFuelPayloadJson;
        final savedCorridorAt = prefsStore.cachedFuelFetchedAt;
        expect(savedCorridorJson, isNotNull);

        // Query ALL & * while warm -> must include Getafe/Madrid/Coslada without touching corridor cache.
        final allResult = await service.fetchMadridStations(
          fuelType: FuelType.gasolina95,
          municipalities: const ['ALL'],
        );
        expect(allResult.findStation('10001')?.municipality, 'MADRID');
        expect(allResult.findStation('10002')?.municipality, 'COSLADA');
        expect(prefsStore.cachedFuelPayloadJson, savedCorridorJson);
        expect(prefsStore.cachedFuelFetchedAt, savedCorridorAt);

        final starResult = await service.fetchMadridStations(
          fuelType: FuelType.gasolina95,
          municipalities: const ['*'],
        );
        expect(starResult.stations, hasLength(6));
        expect(prefsStore.cachedFuelPayloadJson, savedCorridorJson);

        // Expire cache and simulate HTTP 503: ALL/* throws instead of falling back to corridor cache.
        now = now.add(const Duration(minutes: 31));
        when(() => client.get(any(), headers: any(named: 'headers')))
            .thenAnswer((_) async => http.Response('Service Unavailable', 503));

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

        // Corridor query still falls back cleanly with isFromCache: true.
        final corridorFallback = await service.fetchMadridStations(
          fuelType: FuelType.gasolina95,
        );
        expect(corridorFallback.isFromCache, isTrue);
        expect(corridorFallback.stations, hasLength(4));
      },
    );

    test(
      'handles 503/timeout fallback with fuelTypeKey validation and throws when empty or mismatched',
      () async {
        final client = _MockHttpClient();
        final prefsStore = await createPrefsStore();
        var now = DateTime.utc(2026, 12, 11, 10, 0);

        final recordedSnapshots = <FuelPriceSnapshot>[];
        final service = DirectMitecoFuelPriceService(
          prefsStore: prefsStore,
          httpClient: client,
          onRecordSnapshot: recordedSnapshots.add,
          clock: () => now,
        );

        // Empty cache + TimeoutException throws FuelPriceUnavailableException.
        when(() => client.get(any(), headers: any(named: 'headers')))
            .thenThrow(TimeoutException('15s timeout'));

        await expectLater(
          () => service.fetchMadridStations(fuelType: FuelType.gasolina95),
          throwsA(isA<FuelPriceUnavailableException>()),
        );

        // Populate gasolina95 online.
        when(() => client.get(any(), headers: any(named: 'headers')))
            .thenAnswer(
          (_) async => http.Response.bytes(
            utf8.encode(mitecoJsonBody()),
            200,
          ),
        );
        await service.fetchMadridStations(
          fuelType: FuelType.gasolina95,
          selectedStationId: '15161',
        );
        expect(recordedSnapshots, hasLength(1));

        // Expire 30-min cache, then return 503.
        now = now.add(const Duration(minutes: 31));
        when(() => client.get(any(), headers: any(named: 'headers')))
            .thenAnswer((_) async => http.Response('Service Unavailable', 503));

        // Requesting gasoleoA offline when cache is gasolina95 must throw!
        await expectLater(
          () => service.fetchMadridStations(fuelType: FuelType.gasoleoA),
          throwsA(isA<FuelPriceUnavailableException>()),
        );

        // Requesting gasolina95 offline succeeds from cache (isFromCache: true)
        // and does not emit duplicate snapshot writes during offline fallback.
        final fallback = await service.fetchMadridStations(
          fuelType: FuelType.gasolina95,
          selectedStationId: '15161',
        );
        expect(fallback.isFromCache, isTrue);
        expect(fallback.findStation('15161')?.price, 1.489);
        expect(recordedSnapshots, hasLength(1));
      },
    );

    test(
      'tries energia.serviciosmin.gob.es first and falls back to sedeaplicaciones.minetur.gob.es when primary fails',
      () async {
        expect(
          DirectMitecoFuelPriceService.madridProvinceUri.host,
          'energia.serviciosmin.gob.es',
        );
        expect(
          DirectMitecoFuelPriceService.fallbackMadridProvinceUri.host,
          'sedeaplicaciones.minetur.gob.es',
        );

        final client = _MockHttpClient();
        final prefsStore = await createPrefsStore();
        final requestedUris = <Uri>[];

        when(() => client.get(any(), headers: any(named: 'headers')))
            .thenAnswer((invocation) async {
          final uri = invocation.positionalArguments.first as Uri;
          requestedUris.add(uri);
          if (uri == DirectMitecoFuelPriceService.madridProvinceUri) {
            return http.Response('Upstream error', 503);
          }
          return http.Response.bytes(
            utf8.encode(mitecoJsonBody()),
            200,
          );
        });

        final service = DirectMitecoFuelPriceService(
          prefsStore: prefsStore,
          httpClient: client,
        );

        final result = await service.fetchMadridStations(
          fuelType: FuelType.gasolina95,
          selectedStationId: '15161',
        );

        expect(requestedUris, [
          DirectMitecoFuelPriceService.madridProvinceUri,
          DirectMitecoFuelPriceService.fallbackMadridProvinceUri,
        ]);
        expect(result.isFromCache, isFalse);
        expect(result.findStation('15161')?.price, 1.489);
      },
    );
  });
}
