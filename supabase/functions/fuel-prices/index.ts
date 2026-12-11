import { createClient } from 'npm:@supabase/supabase-js@2';
import {
  isFuelTypeKey,
  normalizeMitecoStations,
  parseSpanishDecimal,
  FUEL_FIELD_MAP,
  type FuelTypeKey,
  type MitecoRawStation,
} from './parser.ts';

const MITECO_PROVINCE_28_URLS = [
  'https://energia.serviciosmin.gob.es/ServiciosRESTCarburantes/PreciosCarburantes/EstacionesTerrestres/FiltroProvincia/28',
  'https://sedeaplicaciones.minetur.gob.es/ServiciosRESTCarburantes/PreciosCarburantes/EstacionesTerrestres/FiltroProvincia/28',
];

const DEFAULT_MUNICIPALITIES = ['TORREJÓN DE ARDOZ', 'ALCALÁ DE HENARES'];
const CACHE_TTL_MS = 1_800_000; // 30 minutes
const FETCH_TIMEOUT_MS = 12_000;

const CORS_HEADERS: Record<string, string> = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers':
    'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'GET, OPTIONS',
};

interface CachedMadridStations {
  rawStations: MitecoRawStation[];
  fetchedAtMs: number;
  fetchedAtIso: string;
}

interface MitecoResponseShape {
  ListaEESSPrecio?: MitecoRawStation[];
  ListaEESSTerrestres?: MitecoRawStation[];
}

let cacheEntry: CachedMadridStations | null = null;
let inFlightFetch: Promise<CachedMadridStations> | null = null;

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...CORS_HEADERS,
      'Content-Type': 'application/json; charset=utf-8',
    },
  });
}

function getMadridDateString(date: Date = new Date()): string {
  return new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Europe/Madrid',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).format(date);
}

async function fetchMadridStationsFromMiteco(): Promise<CachedMadridStations> {
  let lastError: unknown = null;

  for (const endpointUrl of MITECO_PROVINCE_28_URLS) {
    const controller = new AbortController();
    const timeoutId = setTimeout(() => controller.abort(), FETCH_TIMEOUT_MS);

    try {
      const response = await fetch(endpointUrl, {
        method: 'GET',
        headers: {
          Accept: 'application/json',
          'User-Agent': 'GasGroup-Edge/1.0',
        },
        signal: controller.signal,
      });

      if (!response.ok) {
        throw new Error(`MITECO HTTP ${response.status} ${response.statusText}`);
      }

      const payload = (await response.json()) as MitecoResponseShape;
      const list = Array.isArray(payload.ListaEESSPrecio)
        ? payload.ListaEESSPrecio
        : Array.isArray(payload.ListaEESSTerrestres)
          ? payload.ListaEESSTerrestres
          : null;

      if (!list) {
        throw new Error('MITECO payload missing ListaEESSPrecio array');
      }

      const now = Date.now();
      const entry: CachedMadridStations = {
        rawStations: list,
        fetchedAtMs: now,
        fetchedAtIso: new Date(now).toISOString(),
      };
      cacheEntry = entry;
      return entry;
    } catch (err) {
      lastError = err;
    } finally {
      clearTimeout(timeoutId);
    }
  }

  throw lastError instanceof Error
    ? lastError
    : new Error('All MITECO province 28 endpoints failed.');
}

async function getMadridStations(): Promise<{
  entry: CachedMadridStations;
  fromCache: boolean;
}> {
  const now = Date.now();
  if (cacheEntry && now - cacheEntry.fetchedAtMs < CACHE_TTL_MS) {
    return { entry: cacheEntry, fromCache: true };
  }

  try {
    if (!inFlightFetch) {
      inFlightFetch = fetchMadridStationsFromMiteco().finally(() => {
        inFlightFetch = null;
      });
    }
    const fresh = await inFlightFetch;
    return { entry: fresh, fromCache: false };
  } catch (err) {
    if (cacheEntry) {
      console.warn('MITECO fetch failed; serving stale cached stations:', err);
      return { entry: cacheEntry, fromCache: true };
    }
    throw err;
  }
}

async function upsertStationPriceSnapshot(
  rawStations: MitecoRawStation[],
  stationId: string,
  fuelType: FuelTypeKey,
): Promise<void> {
  const supabaseUrl = Deno.env.get('SUPABASE_URL');
  const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (!supabaseUrl || !serviceRoleKey) {
    return;
  }

  const matched = rawStations.find(
    (station) => String(station.IDEESS ?? '').trim() === stationId,
  );
  if (!matched) {
    return;
  }

  const price = parseSpanishDecimal(matched[FUEL_FIELD_MAP[fuelType]]);
  if (price === null) {
    return;
  }

  try {
    const recordedDate = getMadridDateString();
    const client = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });

    const { error } = await client
      .from('fuel_price_history')
      .upsert(
        {
          station_id: stationId,
          fuel_type: fuelType,
          price,
          recorded_date: recordedDate,
        },
        { onConflict: 'station_id,fuel_type,recorded_date' },
      );

    if (error) {
      console.error('Failed to upsert fuel_price_history snapshot:', error);
    }
  } catch (err) {
    console.error('Unexpected error upserting fuel_price_history snapshot:', err);
  }
}

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { status: 200, headers: CORS_HEADERS });
  }

  if (req.method !== 'GET') {
    return jsonResponse(
      {
        error: 'METHOD_NOT_ALLOWED',
        message: 'Only GET and OPTIONS requests are supported.',
      },
      405,
    );
  }

  const url = new URL(req.url);
  const fuelTypeRaw = url.searchParams.get('fuelType')?.trim() ?? '';
  const fuelTypeParam = fuelTypeRaw.length > 0 ? fuelTypeRaw : 'gasolina95';
  if (!isFuelTypeKey(fuelTypeParam)) {
    return jsonResponse(
      {
        error: 'INVALID_FUEL_TYPE',
        message: `Unsupported fuelType "${fuelTypeParam}".`,
        allowedFuelTypes: Object.keys(FUEL_FIELD_MAP),
      },
      400,
    );
  }

  const municipalitiesRaw = url.searchParams.get('municipalities') ?? '';
  const parsedMunicipalities = municipalitiesRaw
    .split(',')
    .map((m) => m.trim())
    .filter((m) => m.length > 0);
  const municipalities =
    parsedMunicipalities.length > 0
      ? parsedMunicipalities
      : DEFAULT_MUNICIPALITIES;

  const stationId = (url.searchParams.get('stationId') ?? '').trim();

  try {
    const { entry, fromCache } = await getMadridStations();
    const normalized = normalizeMitecoStations(
      entry.rawStations,
      municipalities,
      fuelTypeParam,
      {
        fetchedAt: entry.fetchedAtIso,
        cached: fromCache,
        includeStationId: stationId || undefined,
      },
    );

    if (stationId) {
      await upsertStationPriceSnapshot(
        entry.rawStations,
        stationId,
        fuelTypeParam,
      );
    }

    return jsonResponse(normalized, 200);
  } catch (err) {
    const detail = err instanceof Error ? err.message : String(err);
    console.error('MITECO upstream error without warm cache:', detail);
    return jsonResponse(
      {
        error: 'MITECO_UNAVAILABLE',
        message:
          'Could not retrieve live fuel prices from MITECO and no cached data is available.',
        detail,
      },
      502,
    );
  }
});
