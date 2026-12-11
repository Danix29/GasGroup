export type FuelTypeKey =
  | 'gasolina95'
  | 'gasolina98'
  | 'gasoleoA'
  | 'gasoleoPremium'
  | 'glp';

export const FUEL_FIELD_MAP: Record<FuelTypeKey, string> = {
  gasolina95: 'Precio Gasolina 95 E5',
  gasolina98: 'Precio Gasolina 98 E5',
  gasoleoA: 'Precio Gasoleo A',
  gasoleoPremium: 'Precio Gasoleo Premium',
  glp: 'Precio Gases licuados del petróleo',
};

export interface MitecoRawStation {
  IDEESS?: string;
  Rótulo?: string;
  Dirección?: string;
  Direccion?: string;
  Municipio?: string;
  Horario?: string;
  'Precio Gasolina 95 E5'?: string;
  'Precio Gasolina 98 E5'?: string;
  'Precio Gasoleo A'?: string;
  'Precio Gasoleo Premium'?: string;
  'Precio Gases licuados del petróleo'?: string;
  [key: string]: string | undefined;
}

export interface FuelStationDto {
  stationId: string;
  name: string;
  address: string;
  municipality: string;
  price: number;
  schedule: string;
}

export interface NormalizedFuelPayload {
  fetchedAt: string;
  cached: boolean;
  stations: FuelStationDto[];
  municipalityAverages: Record<string, number>;
}

export interface NormalizeOptions {
  fetchedAt?: string;
  cached?: boolean;
  includeStationId?: string;
}

export function isFuelTypeKey(value: string): value is FuelTypeKey {
  return Object.prototype.hasOwnProperty.call(FUEL_FIELD_MAP, value);
}

/**
 * Normalizes Spanish text for accent- and case-insensitive matching.
 */
export function normalizeText(s: string): string {
  return s
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .replace(/\s+/g, ' ')
    .trim()
    .toUpperCase();
}

/**
 * Parses a Spanish comma-formatted decimal string (e.g. "1,489") into a positive
 * number, returning null for missing, blank, zero, negative, or invalid values.
 */
export function parseSpanishDecimal(value: string | undefined): number | null {
  if (value === undefined || value === null) {
    return null;
  }
  const trimmed = value.trim();
  if (trimmed.length === 0) {
    return null;
  }
  if (!/^[+-]?\d+(?:[.,]\d+)?$/.test(trimmed)) {
    return null;
  }
  const parsed = Number(trimmed.replace(',', '.'));
  if (!Number.isFinite(parsed) || parsed <= 0) {
    return null;
  }
  return parsed;
}

/**
 * Filters raw MITECO stations by target municipalities (accent/case-insensitive),
 * drops stations without a valid positive price for `fuelType`, sorts ascending
 * by price, and computes 3-decimal municipality averages.
 *
 * When `includeStationId` is provided (either via `options.includeStationId` or
 * directly as the 4th/5th parameter), a valid-priced station matching that ID
 * is always included in `stations` even if its municipality is outside
 * `municipalities`, without affecting `municipalityAverages`.
 */
export function normalizeMitecoStations(
  rawStations: MitecoRawStation[],
  municipalities: string[],
  fuelType: FuelTypeKey,
  optionsOrIncludeStationId?: NormalizeOptions | string,
  includeStationIdArg?: string,
): NormalizedFuelPayload {
  const options: NormalizeOptions | undefined =
    typeof optionsOrIncludeStationId === 'string'
      ? { includeStationId: optionsOrIncludeStationId }
      : optionsOrIncludeStationId;
  const fetchedAt = options?.fetchedAt ?? new Date().toISOString();
  const cached = options?.cached ?? false;
  const includeStationId = (
    includeStationIdArg ??
    options?.includeStationId ??
    ''
  ).trim();
  const priceField = FUEL_FIELD_MAP[fuelType];

  const includeAllMunicipalities = municipalities.some((m) => {
    const cleaned = normalizeText(m);
    return cleaned === 'ALL' || cleaned === '*';
  });

  const targetKeys: string[] = [];
  const displayLabels = new Map<string, string>();
  const accumulators = new Map<string, { sumMilli: number; count: number }>();

  if (!includeAllMunicipalities) {
    for (const municipality of municipalities) {
      const cleaned = municipality.replace(/\s+/g, ' ').trim();
      if (!cleaned) continue;
      const normKey = normalizeText(cleaned);
      const upperCleaned = cleaned.toUpperCase();
      const existingLabel = displayLabels.get(normKey);
      if (!existingLabel) {
        targetKeys.push(normKey);
        displayLabels.set(normKey, upperCleaned);
      } else if (existingLabel === normKey && upperCleaned !== normKey) {
        displayLabels.set(normKey, upperCleaned);
      }
      if (!accumulators.has(normKey)) {
        accumulators.set(normKey, { sumMilli: 0, count: 0 });
      }
    }

    if (targetKeys.length === 0 && !includeStationId) {
      return {
        fetchedAt,
        cached,
        stations: [],
        municipalityAverages: {},
      };
    }
  }

  const stations: FuelStationDto[] = [];

  for (const raw of rawStations) {
    const stationId = String(raw.IDEESS ?? '').trim();
    if (!stationId) continue;

    const rawMunicipality = (raw.Municipio ?? '').replace(/\s+/g, ' ').trim();
    const normKey = rawMunicipality ? normalizeText(rawMunicipality) : '';
    const isIncludedByMunicipality =
      includeAllMunicipalities ||
      (normKey.length > 0 && displayLabels.has(normKey));
    const isForcedInclude =
      includeStationId.length > 0 && stationId === includeStationId;

    if (!isIncludedByMunicipality && !isForcedInclude) continue;
    if (isIncludedByMunicipality && !rawMunicipality) continue;

    const price = parseSpanishDecimal(raw[priceField]);
    if (price === null) continue;

    if (isIncludedByMunicipality) {
      const rawUpper = rawMunicipality.toUpperCase();
      if (!displayLabels.has(normKey)) {
        targetKeys.push(normKey);
        displayLabels.set(normKey, rawUpper);
        accumulators.set(normKey, { sumMilli: 0, count: 0 });
      } else {
        // Upgrade display key if MITECO provides diacritics while caller omitted them.
        const currentLabel = displayLabels.get(normKey)!;
        if (currentLabel === normKey && rawUpper !== normKey) {
          displayLabels.set(normKey, rawUpper);
        }
      }

      const acc = accumulators.get(normKey)!;
      acc.sumMilli += Math.round(price * 1000);
      acc.count += 1;
    }

    stations.push({
      stationId,
      name: (raw.Rótulo ?? '').trim(),
      address: (raw.Dirección ?? raw.Direccion ?? '').trim(),
      municipality: rawMunicipality,
      price,
      schedule: (raw.Horario ?? '').trim(),
    });
  }

  stations.sort(
    (a, b) =>
      a.price - b.price ||
      a.name.localeCompare(b.name) ||
      a.stationId.localeCompare(b.stationId),
  );

  const municipalityAverages: Record<string, number> = {};
  for (const normKey of targetKeys) {
    const acc = accumulators.get(normKey);
    if (acc && acc.count > 0) {
      const label = displayLabels.get(normKey)!;
      municipalityAverages[label] = Math.round(acc.sumMilli / acc.count) / 1000;
    }
  }

  return {
    fetchedAt,
    cached,
    stations,
    municipalityAverages,
  };
}
