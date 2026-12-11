import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import {
  FUEL_FIELD_MAP,
  normalizeMitecoStations,
  normalizeText,
  parseSpanishDecimal,
  type FuelTypeKey,
  type MitecoRawStation,
} from './parser.ts';

describe('parseSpanishDecimal', () => {
  it('parses Spanish comma decimal strings to numbers', () => {
    assert.equal(parseSpanishDecimal('1,489'), 1.489);
    assert.equal(parseSpanishDecimal(' 1,520 '), 1.52);
    assert.equal(parseSpanishDecimal('1.499'), 1.499);
  });

  it('returns null for empty, whitespace, zero, negative, invalid, or undefined values', () => {
    assert.equal(parseSpanishDecimal(''), null);
    assert.equal(parseSpanishDecimal('   '), null);
    assert.equal(parseSpanishDecimal('0,000'), null);
    assert.equal(parseSpanishDecimal('0'), null);
    assert.equal(parseSpanishDecimal('-1,200'), null);
    assert.equal(parseSpanishDecimal('N/A'), null);
    assert.equal(parseSpanishDecimal(undefined), null);
  });
});

describe('normalizeText', () => {
  it('normalizes case, diacritics, and surrounding/internal whitespace', () => {
    assert.equal(normalizeText('Torrejón de Ardoz'), 'TORREJON DE ARDOZ');
    assert.equal(normalizeText('  Alcalá   de Henares '), 'ALCALA DE HENARES');
    assert.equal(normalizeText('TORREJÓN DE ARDOZ'), normalizeText('torrejon de ardoz'));
  });
});

describe('FUEL_FIELD_MAP', () => {
  it('maps all 5 FuelTypeKey variants to exact MITECO JSON keys', () => {
    const expected: Record<FuelTypeKey, string> = {
      gasolina95: 'Precio Gasolina 95 E5',
      gasolina98: 'Precio Gasolina 98 E5',
      gasoleoA: 'Precio Gasoleo A',
      gasoleoPremium: 'Precio Gasoleo Premium',
      glp: 'Precio Gases licuados del petróleo',
    };

    assert.deepEqual(FUEL_FIELD_MAP, expected);
  });
});

describe('normalizeMitecoStations', () => {
  const sampleStations: MitecoRawStation[] = [
    {
      IDEESS: '15900',
      Rótulo: 'BALLENOIL',
      Dirección: 'CALLE CIRCUNVALACION, 64',
      Municipio: 'TORREJÓN DE ARDOZ',
      Horario: 'L-D: 24H',
      'Precio Gasolina 95 E5': '1,519',
      'Precio Gasolina 98 E5': '1,689',
      'Precio Gasoleo A': '1,449',
      'Precio Gasoleo Premium': '',
      'Precio Gases licuados del petróleo': '',
    },
    {
      IDEESS: '15161',
      Rótulo: 'PLENOIL',
      Dirección: 'AVDA CONSTITUCION, 1',
      Municipio: 'Torrejón de Ardoz',
      Horario: 'L-D: 06:00-23:00',
      'Precio Gasolina 95 E5': '1,489',
      'Precio Gasolina 98 E5': '',
      'Precio Gasoleo A': '1,419',
      'Precio Gasoleo Premium': '1,519',
      'Precio Gases licuados del petróleo': '0,949',
    },
    {
      IDEESS: '99991',
      Rótulo: 'SIN PRECIO',
      Dirección: 'CALLE FALSA, 1',
      Municipio: 'TORREJÓN DE ARDOZ',
      Horario: 'L-D: 08:00-22:00',
      'Precio Gasolina 95 E5': '',
      'Precio Gasoleo A': '0,000',
    },
    {
      IDEESS: '99992',
      Rótulo: 'CERO GAS',
      Dirección: 'CALLE FALSA, 2',
      Municipio: 'ALCALÁ DE HENARES',
      Horario: 'L-D: 08:00-22:00',
      'Precio Gasolina 95 E5': '0,000',
    },
    {
      IDEESS: '28001',
      Rótulo: 'REPSOL ALCALA',
      Dirección: 'VIA COMPLUTENSE, 42',
      Municipio: 'ALCALÁ DE HENARES',
      Horario: 'L-D: 24H',
      'Precio Gasolina 95 E5': '1,502',
      'Precio Gasolina 98 E5': '1,699',
      'Precio Gasoleo A': '1,469',
      'Precio Gasoleo Premium': '1,569',
      'Precio Gases licuados del petróleo': '0,999',
    },
    {
      IDEESS: '28002',
      Rótulo: 'CEPSA ALCALA',
      Dirección: 'AVDA MADRID, 10',
      Municipio: 'Alcalá de Henares',
      Horario: 'L-D: 07:00-23:00',
      'Precio Gasolina 95 E5': '1,501',
    },
    {
      IDEESS: '10001',
      Rótulo: 'OTRO MUNICIPIO',
      Dirección: 'PASEO CASTELLANA, 100',
      Municipio: 'MADRID',
      Horario: 'L-D: 24H',
      'Precio Gasolina 95 E5': '1,399',
    },
  ];

  it('filters case/accent-insensitively, drops missing/zero prices, sorts ascending, and computes 3-decimal municipality averages', () => {
    const result = normalizeMitecoStations(
      sampleStations,
      ['TORREJON DE ARDOZ', 'ALCALA DE HENARES'],
      'gasolina95',
    );

    assert.equal(result.cached, false);
    assert.ok(Date.parse(result.fetchedAt) > 0);
    assert.equal(result.stations.length, 4);

    assert.deepEqual(
      result.stations.map((s) => ({
        stationId: s.stationId,
        name: s.name,
        price: s.price,
      })),
      [
        { stationId: '15161', name: 'PLENOIL', price: 1.489 },
        { stationId: '28002', name: 'CEPSA ALCALA', price: 1.501 },
        { stationId: '28001', name: 'REPSOL ALCALA', price: 1.502 },
        { stationId: '15900', name: 'BALLENOIL', price: 1.519 },
      ],
    );

    // Torrejón: (1.489 + 1.519) / 2 = 1.504
    // Alcalá: (1.501 + 1.502) / 2 = 1.5015 -> rounded to 3 decimals = 1.502
    assert.deepEqual(result.municipalityAverages, {
      'TORREJÓN DE ARDOZ': 1.504,
      'ALCALÁ DE HENARES': 1.502,
    });
  });

  it('supports every FuelTypeKey mapping including glp, gasoleoA, gasoleoPremium, and gasolina98', () => {
    const glpResult = normalizeMitecoStations(
      sampleStations,
      ['TORREJÓN DE ARDOZ', 'ALCALÁ DE HENARES'],
      'glp',
    );
    assert.deepEqual(
      glpResult.stations.map((s) => ({ stationId: s.stationId, price: s.price })),
      [
        { stationId: '15161', price: 0.949 },
        { stationId: '28001', price: 0.999 },
      ],
    );

    const g98Result = normalizeMitecoStations(
      sampleStations,
      ['TORREJON DE ARDOZ', 'ALCALA DE HENARES'],
      'gasolina98',
    );
    assert.deepEqual(
      g98Result.stations.map((s) => ({ stationId: s.stationId, price: s.price })),
      [
        { stationId: '15900', price: 1.689 },
        { stationId: '28001', price: 1.699 },
      ],
    );

    const dieselResult = normalizeMitecoStations(
      sampleStations,
      ['TORREJON DE ARDOZ'],
      'gasoleoA',
    );
    assert.deepEqual(
      dieselResult.stations.map((s) => ({ stationId: s.stationId, price: s.price })),
      [
        { stationId: '15161', price: 1.419 },
        { stationId: '15900', price: 1.449 },
      ],
    );

    const dieselPremiumResult = normalizeMitecoStations(
      sampleStations,
      ['TORREJON DE ARDOZ', 'ALCALA DE HENARES'],
      'gasoleoPremium',
    );
    assert.deepEqual(
      dieselPremiumResult.stations.map((s) => ({ stationId: s.stationId, price: s.price })),
      [
        { stationId: '15161', price: 1.519 },
        { stationId: '28001', price: 1.569 },
      ],
    );
  });

  it('handles empty input or non-matching municipalities gracefully', () => {
    const emptyResult = normalizeMitecoStations(sampleStations, ['GETAFE'], 'gasolina95');
    assert.deepEqual(emptyResult.stations, []);
    assert.deepEqual(emptyResult.municipalityAverages, {});
  });

  it('omits municipalities with zero valid stations from municipalityAverages', () => {
    const partialResult = normalizeMitecoStations(
      sampleStations,
      ['TORREJÓN DE ARDOZ', 'GETAFE'],
      'gasolina95',
    );
    assert.equal(partialResult.stations.length, 2);
    assert.deepEqual(partialResult.municipalityAverages, {
      'TORREJÓN DE ARDOZ': 1.504,
    });
  });

  it('includes all valid Madrid province stations when municipalities includes ALL', () => {
    const allResult = normalizeMitecoStations(
      sampleStations,
      ['ALL'],
      'gasolina95',
    );
    assert.equal(allResult.stations.length, 5);
    assert.equal(allResult.stations[0].stationId, '10001');
    assert.equal(allResult.municipalityAverages.MADRID, 1.399);
  });

  it('includes out-of-corridor includeStationId sorted by price without polluting corridor municipalityAverages', () => {
    const stationsWithCoslada: MitecoRawStation[] = [
      ...sampleStations,
      {
        IDEESS: '10002',
        Rótulo: 'SHELL COSLADA',
        Dirección: 'AVDA CONSTITUCION, 99',
        Municipio: 'COSLADA',
        Horario: 'L-D: 24H',
        'Precio Gasolina 95 E5': '1,510',
      },
    ];

    const madridIncluded = normalizeMitecoStations(
      stationsWithCoslada,
      ['TORREJÓN DE ARDOZ', 'ALCALÁ DE HENARES'],
      'gasolina95',
      { includeStationId: '10001' },
    );

    assert.deepEqual(
      madridIncluded.stations.map((s) => ({
        stationId: s.stationId,
        municipality: s.municipality,
        price: s.price,
      })),
      [
        { stationId: '10001', municipality: 'MADRID', price: 1.399 },
        { stationId: '15161', municipality: 'Torrejón de Ardoz', price: 1.489 },
        { stationId: '28002', municipality: 'Alcalá de Henares', price: 1.501 },
        { stationId: '28001', municipality: 'ALCALÁ DE HENARES', price: 1.502 },
        { stationId: '15900', municipality: 'TORREJÓN DE ARDOZ', price: 1.519 },
      ],
    );
    assert.deepEqual(madridIncluded.municipalityAverages, {
      'TORREJÓN DE ARDOZ': 1.504,
      'ALCALÁ DE HENARES': 1.502,
    });
    assert.equal(madridIncluded.municipalityAverages.MADRID, undefined);

    // Also supports passing includeStationId directly as 4th string argument.
    const cosladaIncluded = normalizeMitecoStations(
      stationsWithCoslada,
      ['TORREJÓN DE ARDOZ', 'ALCALÁ DE HENARES'],
      'gasolina95',
      '10002',
    );
    assert.deepEqual(
      cosladaIncluded.stations.map((s) => s.stationId),
      ['15161', '28002', '28001', '10002', '15900'],
    );
    assert.deepEqual(cosladaIncluded.municipalityAverages, {
      'TORREJÓN DE ARDOZ': 1.504,
      'ALCALÁ DE HENARES': 1.502,
    });
    assert.equal(cosladaIncluded.municipalityAverages.COSLADA, undefined);
  });
});
