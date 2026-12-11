# GasGroup Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build **GasGroup**, a real-time collaborative carpool fuel-splitting app in Flutter (native Android APK + installable Flutter Web PWA for iPhone) backed by Supabase and Spain's live MITECO fuel price API for Madrid (Torrejón de Ardoz ↔ Alcalá de Henares).

**Architecture:** Feature-organized Flutter client using `flutter_riverpod` for reactive state, `go_router` for 4-tab navigation and onboarding guards, `fl_chart` for 4 interactive charts, and `shared_preferences` for local themes/modes and offline fuel-price caching. Supabase provides PostgreSQL, Realtime table subscriptions, anonymous auth scoped by group invite code, and a Deno Edge Function (`fuel-prices`) that proxies, normalizes, caches (30 min), and snapshots MITECO fuel prices with CORS headers for Safari iOS.

**Tech Stack:** Flutter 3.x (Dart 3.x), `flutter_riverpod`, `go_router`, `supabase_flutter`, `fl_chart`, `shared_preferences`, `share_plus`, `crypto`, `intl`, Supabase (PostgreSQL + Realtime + Deno Edge Functions), Cloudflare Pages / Vercel (static HTTPS PWA hosting).

**Spec:** `C:\Users\danid\.gemini\antigravity\brain\95c79302-94ed-44e4-8868-08868d14d3fe\gasgroup-design.md` (to be copied into `C:\Antigravity\GasGroup\docs\superpowers\specs\2026-12-11-gasgroup-design.md` in Task 1).

---

## Global Constraints

- Project lives in its own dedicated directory and Git repo at `C:\Antigravity\GasGroup` (separate from `C:\Antigravity\Robot IA`).
- Targets: native Android `.apk` (`flutter build apk --release`) and iPhone installable Web PWA (`flutter build web` with Apple Touch icons, `manifest.json`, `apple-mobile-web-app-capable`).
- Budget: 0 € (Supabase free tier without credit card, free static HTTPS hosting, free MITECO REST API).
- Official live fuel endpoint: `https://sedeaplicaciones.minetur.gob.es/ServiciosRESTCarburantes/PreciosCarburantes/EstacionesTerrestres/FiltroProvincia/28`, proxied with CORS + 30-minute cache, defaulting to `TORREJÓN DE ARDOZ` and `ALCALÁ DE HENARES`.
- Defaults: route `Torrejón de Ardoz ↔ Alcalá de Henares`, `baseDistanceKm = 24.0`, `consumptionLPer100Km = 6.5`, `fuelType = FuelType.gasolina95`, initial onboarding template for 4 members (1 driver + 3 friends) with full add/archive support.
- Precision: individual trip shares stored to 4 decimal places (`NUMERIC(10,4)`); displayed and settled balances rounded to `0.01 €`.
- Frozen prices: once a trip is saved, its `fuelPricePerL` and `fuelSourceLabel` are frozen and unaffected by future fuel price updates.
- UI copy is in Spanish; themes (`Minimal`, `Neón`, `Pastel`, `Universitario`) and display modes (`Claro`, `Oscuro`, `AMOLED`, `Sistema`) persist locally per device.
- Offline resilience: fuel API failures or timeouts must never block trip creation (fall back to cached price or immediate manual edit).

## Review Focus

1. **Solo-driver trip or empty asymmetric leg:** When only the driver rides, all friends owe `0.00 €` with no divide-by-zero; when asymmetric mode is enabled and one leg has 0 selected riders, validation blocks saving or treats it strictly as a single-leg trip without `NaN`/`Infinity`. *(Pinned in Task 3)*
2. **MITECO Spanish comma-decimals, blank fuel fields, and outages:** MITECO returns `"1,489"` or `""` for unavailable fuels; parsing must convert commas, skip empty/zero entries without throwing, and the client must serve the cached last-known price when the Edge Function times out or returns 5xx. *(Pinned in Task 2 & Task 5)*
3. **Collaborative race on today's standard trip:** Two members opening `Hoy` concurrently and saving the standard trip for the same date must hit an atomic upsert backed by `UNIQUE (group_id, trip_date) WHERE NOT is_special` so no duplicate charge or raw SQL violation surfaces. *(Pinned in Task 2 & Task 5)*
4. **Post-payment edits in open/reopened months and closed-month lock:** Editing a trip after a member was marked `Pagado` must preserve `paidAmount` and compute exact `pendingDelta` (`+` or `-`); attempting to write/delete any trip in a closed month must be rejected at repository and UI levels. *(Pinned in Task 3 & Task 5)*
5. **Archived members in historical data and stale local session:** Archived members (`isActive == false`) must remain intact in past calendars, charts, and settlements, be excluded from new trip pickers, and a device storing a deleted/invalid `groupId` or `memberId` must cleanly reset to onboarding instead of looping or crashing. *(Pinned in Task 3, Task 6 & Task 7)*

---

## File Structure

```text
C:\Antigravity\GasGroup\
├── docs\superpowers\
│   ├── specs\2026-12-11-gasgroup-design.md
│   └── plans\2026-12-11-gasgroup-plan.md
├── supabase\
│   ├── migrations\0001_initial_schema.sql
│   └── functions\fuel-prices\
│       ├── index.ts
│       ├── parser.ts
│       └── parser_test.ts
├── web\
│   ├── index.html
│   └── manifest.json
├── .github\workflows\build-and-deploy.yml
├── pubspec.yaml
├── lib\
│   ├── main.dart
│   ├── app\
│   │   ├── app.dart
│   │   ├── router.dart
│   │   └── providers.dart
│   ├── core\
│   │   ├── theme\
│   │   │   ├── theme_models.dart
│   │   │   ├── theme_engine.dart
│   │   │   └── local_prefs_store.dart
│   │   └── utils\
│   │       ├── currency_format.dart
│   │       └── pin_hasher.dart
│   ├── domain\
│   │   ├── models\
│   │   │   ├── fuel_models.dart
│   │   │   ├── group_models.dart
│   │   │   ├── trip_models.dart
│   │   │   └── settlement_models.dart
│   │   └── services\
│   │       ├── trip_cost_calculator.dart
│   │       ├── monthly_balance_calculator.dart
│   │       └── whatsapp_summary_formatter.dart
│   ├── data\
│   │   ├── repositories\
│   │   │   ├── group_repository.dart
│   │   │   ├── trip_repository.dart
│   │   │   └── settlement_repository.dart
│   │   └── services\
│   │       └── fuel_price_service.dart
│   └── features\
│       ├── onboarding\
│       │   ├── onboarding_screen.dart
│       │   └── driver_pin_dialog.dart
│       ├── today\
│       │   ├── today_screen.dart
│       │   ├── fuel_banner.dart
│       │   ├── special_trip_sheet.dart
│       │   └── monthly_glance_card.dart
│       ├── calendar\
│       │   ├── calendar_screen.dart
│       │   └── day_detail_sheet.dart
│       ├── charts\
│       │   ├── charts_screen.dart
│       │   ├── fuel_history_chart.dart
│       │   ├── member_spend_chart.dart
│       │   ├── attendance_chart.dart
│       │   ├── monthly_trend_chart.dart
│       │   └── settlement_panel.dart
│       └── settings\
│           ├── settings_screen.dart
│           ├── theme_picker_section.dart
│           ├── car_fuel_section.dart
│           ├── station_search_sheet.dart
│           └── members_section.dart
└── test\
    ├── domain\
    │   ├── trip_cost_calculator_test.dart
    │   ├── monthly_balance_calculator_test.dart
    │   └── whatsapp_summary_formatter_test.dart
    ├── core\
    │   ├── theme_engine_test.dart
    │   └── local_prefs_store_test.dart
    ├── data\
    │   ├── fuel_price_service_test.dart
    │   └── trip_repository_test.dart
    └── features\
        ├── onboarding_screen_test.dart
        ├── today_screen_test.dart
        ├── calendar_screen_test.dart
        ├── charts_screen_test.dart
        └── settings_screen_test.dart
```

---

### Task 1: Windows Flutter Toolchain & Project Bootstrap

**Files:**
- Create: `C:\Antigravity\GasGroup\pubspec.yaml`
- Create: `C:\Antigravity\GasGroup\docs\superpowers\specs\2026-12-11-gasgroup-design.md`
- Create: `C:\Antigravity\GasGroup\docs\superpowers\plans\2026-12-11-gasgroup-plan.md`
- Create: `C:\Antigravity\GasGroup\lib\main.dart`

**Interfaces:**
- Consumes: Design spec at `C:\Users\danid\.gemini\antigravity\brain\95c79302-94ed-44e4-8868-08868d14d3fe\gasgroup-design.md`
- Produces: Initialized Flutter 3.x + Git repo at `C:\Antigravity\GasGroup` with dependencies (`flutter_riverpod`, `go_router`, `supabase_flutter`, `fl_chart`, `shared_preferences`, `share_plus`, `crypto`, `intl`, `http`, `mocktail`) and verified `flutter test` / `flutter analyze`.

- [ ] **Step 1: Verify or install Flutter SDK on Windows**
  Check `flutter --version`. If missing, install Flutter stable SDK (e.g. via `winget install Google.Flutter` or extracting official zip to `C:\src\flutter` and adding `C:\src\flutter\bin` to user `PATH`), then run `flutter doctor`. Note Android SDK status (install command-line tools + JDK 17 if building APK locally; web builds work immediately with Chrome/Edge).
- [ ] **Step 2: Scaffold `C:\Antigravity\GasGroup` and initialize Git**
  Run: `flutter create --org com.gasgroup --project-name gasgroup --platforms=android,web "C:\Antigravity\GasGroup"`
  Initialize Git inside `C:\Antigravity\GasGroup` and copy the approved design doc and this plan into `docs\superpowers\specs\` and `docs\superpowers\plans\`.
- [ ] **Step 3: Configure `pubspec.yaml` dependencies and assets**
  Add runtime dependencies: `flutter_riverpod`, `go_router`, `supabase_flutter`, `fl_chart`, `shared_preferences`, `share_plus`, `crypto`, `intl`, `http`; dev dependencies: `flutter_test`, `flutter_lints`, `mocktail`. Run `flutter pub get`.
- [ ] **Step 4: Verify baseline toolchain works**
  Run: `flutter analyze` and `flutter test` in `C:\Antigravity\GasGroup`.
  Expected: `No issues found!` and `All tests passed!`.
- [ ] **Step 5: Commit**
  ```powershell
  git add .
  git commit -m "chore: bootstrap GasGroup Flutter project and docs"
  ```

---

### Task 2: Supabase Schema, Realtime & MITECO `fuel-prices` Edge Function

**Files:**
- Create: `supabase\migrations\0001_initial_schema.sql`
- Create: `supabase\functions\fuel-prices\parser.ts`
- Create: `supabase\functions\fuel-prices\index.ts`
- Test: `supabase\functions\fuel-prices\parser_test.ts`

**Interfaces:**
- Consumes: MITECO REST JSON (`https://sedeaplicaciones.minetur.gob.es/ServiciosRESTCarburantes/PreciosCarburantes/EstacionesTerrestres/FiltroProvincia/28`)
- Produces:
  - Postgres tables: `groups`, `members`, `trips` (with partial unique index `UNIQUE (group_id, trip_date) WHERE NOT is_special`), `trip_participants`, `monthly_settlements`, `closed_months`, `activity_logs`, `fuel_price_history`, plus `supabase_realtime` publication and RLS policies.
  - Edge Function `GET /functions/v1/fuel-prices?municipalities=TORREJON DE ARDOZ,ALCALA DE HENARES&fuelType=gasolina95&stationId=...` returning `{ fetchedAt: string, cached: boolean, stations: FuelStationDto[], municipalityAverages: Record<string, number> }` with CORS headers (`Access-Control-Allow-Origin: *`).

- [ ] **Step 1: Write failing Deno unit tests for MITECO parser**
  In `supabase\functions\fuel-prices\parser_test.ts`, test:
  - `parseSpanishDecimal("1,489")` returns `1.489`; `parseSpanishDecimal("")` and `parseSpanishDecimal("0,000")` return `null`.
  - `normalizeMitecoStations(rawList, ["TORREJÓN DE ARDOZ", "ALCALÁ DE HENARES"], "gasolina95")` filters case/accent-insensitively to both municipalities, drops stations with missing/empty fuel price, sorts ascending by price, and computes `municipalityAverages`.
- [ ] **Step 2: Run parser tests to confirm failure**
  Run: `deno test supabase\functions\fuel-prices\parser_test.ts` (if `deno` is not installed yet, install via `winget install DenoLand.Deno` or verify via Node TypeScript runner).
  Expected: FAIL (`parser.ts` not found).
- [ ] **Step 3: Implement `parser.ts` and `index.ts`**
  - In `parser.ts`: implement `parseSpanishDecimal(value: string | undefined): number | null` and `normalizeMitecoStations(rawStations: MitecoRawStation[], municipalities: string[], fuelType: FuelTypeKey): NormalizedFuelPayload`. Map `gasolina95` → `Precio Gasolina 95 E5`, `gasolina98` → `Precio Gasolina 98 E5`, `gasoleoA` → `Precio Gasoleo A`, `gasoleoPremium` → `Precio Gasoleo Premium`, `glp` → `Precio Gases licuados del petróleo`.
  - In `index.ts`: serve `OPTIONS` + `GET` with CORS headers, cache fetched Madrid payload for 30 minutes (`1800_000 ms`), upsert 1 daily row per `(station_id, fuel_type, recorded_date)` into `fuel_price_history` when `stationId` is passed, and return HTTP 502 with structured JSON error if MITECO fails without warm cache.
- [ ] **Step 4: Run parser tests to verify pass**
  Run: `deno test supabase\functions\fuel-prices\parser_test.ts`
  Expected: PASS (all assertions green).
- [ ] **Step 5: Write `supabase\migrations\0001_initial_schema.sql`**
  Define all 8 tables from spec Section 6.2 with exact types:
  - `trips.is_special BOOLEAN NOT NULL DEFAULT false` and `CREATE UNIQUE INDEX trips_unique_standard_per_day ON trips (group_id, trip_date) WHERE NOT is_special;`
  - `members.is_active BOOLEAN NOT NULL DEFAULT true`, `members.archived_at TIMESTAMPTZ`.
  - `trip_participants.share_amount NUMERIC(10,4) NOT NULL`.
  - `monthly_settlements.paid_amount NUMERIC(10,2) NOT NULL DEFAULT 0`.
  - Trigger/check rejecting `INSERT`/`UPDATE`/`DELETE` on `trips` when `(group_id, to_char(trip_date, 'YYYY-MM'))` exists in `closed_months`.
  - Enable Realtime publication for `groups`, `members`, `trips`, `trip_participants`, `monthly_settlements`, `closed_months`, `activity_logs`, plus RLS policies scoped to authenticated/anonymous group sessions via `group_id`.
- [ ] **Step 6: Commit**
  ```powershell
  git add supabase
  git commit -m "feat(backend): add Supabase schema, closed-month guard, and MITECO fuel-prices function"
  ```

---

### Task 3: Domain Models & Pure Calculation Engine (TDD)

**Files:**
- Create: `lib\domain\models\fuel_models.dart`
- Create: `lib\domain\models\group_models.dart`
- Create: `lib\domain\models\trip_models.dart`
- Create: `lib\domain\models\settlement_models.dart`
- Create: `lib\domain\services\trip_cost_calculator.dart`
- Create: `lib\domain\services\monthly_balance_calculator.dart`
- Create: `lib\domain\services\whatsapp_summary_formatter.dart`
- Create: `lib\core\utils\currency_format.dart`
- Create: `lib\core\utils\pin_hasher.dart`
- Test: `test\domain\trip_cost_calculator_test.dart`
- Test: `test\domain\monthly_balance_calculator_test.dart`
- Test: `test\domain\whatsapp_summary_formatter_test.dart`

**Interfaces:**
- Consumes: None (pure Dart domain layer).
- Produces:
  - Enums: `FuelType` (`gasolina95`, `gasolina98`, `gasoleoA`, `gasoleoPremium`, `glp`), `MemberRole` (`driver`, `passenger`), `TripMode` (`roundTrip`, `outbound`, `returnOnly`, `custom`), `TripLeg` (`both`, `outbound`, `returnOnly`).
  - Immutable models (`fromJson`/`toJson`/`copyWith`): `FuelStation`, `FuelPriceSnapshot`, `GroupConfig`, `Member`, `Trip`, `TripParticipant`, `MonthlySettlement`, `ActivityLogEntry`, `MemberMonthlyBalance`.
  - `TripCostCalculator.calculate({required double baseDistanceKm, required double consumptionLPer100Km, required double fuelPricePerL, required TripMode mode, double? customDistanceKm, double? customTotalCost, required List<String> outboundMemberIds, required List<String> returnMemberIds, required String driverId}) -> TripCalculationResult` (`totalCost`, `effectiveDistanceKm`, `sharesByMemberId` with 4-decimal precision, `isValid`, `validationError`).
  - `MonthlyBalanceCalculator.compute({required String yearMonth, required List<Member> allMembers, required List<Trip> monthTrips, required List<MonthlySettlement> settlements, required String driverId}) -> MonthlyBalanceReport` (includes per-member `totalOwed`, `paidAmount`, `pendingDelta`, `tripCount`, `savingsVsSolo`, `driverSavingsVsSolo`, `totalCarSpend`, `averageFuelPrice`).
  - `WhatsappSummaryFormatter.format({required String groupName, required MonthlyBalanceReport report}) -> String`.
  - `PinHasher.hashPin(String pin, String salt) -> String` and `PinHasher.verifyPin(String pin, String salt, String expectedHash) -> bool`.

- [ ] **Step 1: Write failing tests for `TripCostCalculator`**
  In `test\domain\trip_cost_calculator_test.dart`, assert:
  - Standard round-trip (`24.0 km`, `6.5 L/100km`, `1.50 €/L`) = `2.3400 €`; 4 equal riders → each share `0.5850 €`.
  - Solo driver (`outboundMemberIds: [driver]`, `returnMemberIds: [driver]`) → `totalCost = 2.3400 €`, driver share `2.3400 €`, no friend owed anything, no `NaN`.
  - Asymmetric trip: 4 riders on outbound (`1.17 / 4 = 0.2925`), 3 riders on return (`1.17 / 3 = 0.3900`) → riders on both legs get `0.6825`, outbound-only rider gets `0.2925`.
  - Asymmetric edge case: `mode == TripMode.roundTrip` with empty `returnMemberIds` returns `isValid: false` (prevents divide-by-zero / `Infinity`).
  - `TripMode.outbound` uses `50%` distance (`12.0 km`); `TripMode.custom` honors `customTotalCost` directly or `customDistanceKm`.
- [ ] **Step 2: Write failing tests for `MonthlyBalanceCalculator` and `WhatsappSummaryFormatter`**
  In `test\domain\monthly_balance_calculator_test.dart`, assert:
  - 4-decimal accumulation across 3 trips rounds cleanly to `0.01 €` only at monthly display/settlement.
  - `savingsVsSolo` equals `sum(trip.totalCost - memberShare)` for every trip attended (both driver and passengers).
  - Post-payment adjustment: member with `isPaid: true, paidAmount: 12.40` whose recomputed month total is `13.60` yields `pendingDelta == 1.20`; if lowered to `11.00`, yields `pendingDelta == -1.40`.
  - Archived member (`isActive: false`) with historical trips still appears in `report.memberBalances` with accurate totals.
  In `test\domain\whatsapp_summary_formatter_test.dart`, assert output contains group name, Spanish month label, trip count, average `€/L`, each friend's rounded `€` total, and `Pagado` / `Pendiente` / `Ajuste` status.
- [ ] **Step 3: Run tests to verify failure**
  Run: `flutter test test/domain/`
  Expected: FAIL (files not created).
- [ ] **Step 4: Implement models, calculators, formatter, and utilities**
  Create the model files, `TripCostCalculator`, `MonthlyBalanceCalculator`, `WhatsappSummaryFormatter`, `currency_format.dart` (`es_ES` `€` and `€/L` formatters), and `PinHasher` (SHA-256 via `package:crypto`).
- [ ] **Step 5: Run domain tests and analyzer**
  Run: `flutter test test/domain/` and `flutter analyze`
  Expected: PASS, 0 analyzer issues.
- [ ] **Step 6: Commit**
  ```powershell
  git add lib/domain lib/core/utils test/domain
  git commit -m "feat(domain): add models, fuel split calculator, settlement deltas, and WhatsApp formatter"
  ```

---

### Task 4: Theme & Display Mode System + Local Preferences

**Files:**
- Create: `lib\core\theme\theme_models.dart`
- Create: `lib\core\theme\theme_engine.dart`
- Create: `lib\core\theme\local_prefs_store.dart`
- Test: `test\core\theme_engine_test.dart`
- Test: `test\core\local_prefs_store_test.dart`

**Interfaces:**
- Consumes: `shared_preferences`.
- Produces:
  - Enums: `AppDisplayMode` (`light`, `dark`, `amoled`, `system`), `AppColorTheme` (`minimal`, `neon`, `pastel`, `university`), `StartTabPreference` (`today`, `calendar`), `ActiveViewRole` (`driver`, `passenger`).
  - `ThemeEngine.buildTheme({required AppColorTheme colorTheme, required AppDisplayMode displayMode, required Brightness platformBrightness}) -> ThemeData` (pure `#000000` scaffold/canvas in `amoled`, distinct color palettes for all 4 themes, Material 3 tokens + custom `GasGroupThemeExtension` for semantic fuel up/down/savings colors).
  - `LocalPrefsStore` reading/writing `displayMode`, `colorTheme`, `startTab`, `activeGroupId`, `activeMemberId`, `cachedFuelPayloadJson`, `cachedFuelFetchedAt`.

- [ ] **Step 1: Write failing tests for `ThemeEngine` and `LocalPrefsStore`**
  - In `test\core\theme_engine_test.dart`: verify `AppDisplayMode.amoled` produces `scaffoldBackgroundColor == Color(0xFF000000)` and `Brightness.dark`; `AppDisplayMode.system` respects `platformBrightness`; each of the 4 `AppColorTheme` values produces a distinct `colorScheme.primary`.
  - In `test\core\local_prefs_store_test.dart`: using `SharedPreferences.setMockInitialValues({})`, verify round-trip persistence for theme/mode/session/cached fuel payload and clean defaults on first run.
- [ ] **Step 2: Run tests to verify failure**
  Run: `flutter test test/core/`
  Expected: FAIL.
- [ ] **Step 3: Implement `theme_models.dart`, `theme_engine.dart`, and `local_prefs_store.dart`**
  Define crisp Material 3 themes for `Minimal` (steel blue/graphite), `Neón` (cyan/violet high-contrast), `Pastel` (lavender/mint/peach), and `Universitario` (burgundy/gold campus accent), plus `amoled` pure black surface overrides and `LocalPrefsStore`.
- [ ] **Step 4: Run tests to verify pass**
  Run: `flutter test test/core/`
  Expected: PASS.
- [ ] **Step 5: Commit**
  ```powershell
  git add lib/core/theme test/core
  git commit -m "feat(theme): add 4 color themes, light/dark/AMOLED modes, and local prefs store"
  ```

---

### Task 5: Data Layer, Supabase Realtime & Resilient Fuel Service

**Files:**
- Create: `lib\data\services\fuel_price_service.dart`
- Create: `lib\data\repositories\group_repository.dart`
- Create: `lib\data\repositories\trip_repository.dart`
- Create: `lib\data\repositories\settlement_repository.dart`
- Create: `lib\app\providers.dart`
- Test: `test\data\fuel_price_service_test.dart`
- Test: `test\data\trip_repository_test.dart`

**Interfaces:**
- Consumes: Task 3 domain models & calculators; Task 4 `LocalPrefsStore`; Supabase tables & `fuel-prices` Edge Function from Task 2.
- Produces:
  - `FuelPriceService.fetchMadridStations({required FuelType fuelType, List<String> municipalities = const ['TORREJÓN DE ARDOZ', 'ALCALÁ DE HENARES'], String? selectedStationId}) -> Future<FuelFetchResult>` (`stations`, `municipalityAverages`, `isFromCache`, `fetchedAt`).
  - `GroupRepository`: `createGroup(...)`, `findGroupByInviteCode(String code)`, `watchGroup(String groupId)`, `watchMembers(String groupId)`, `updateGroupConfig(GroupConfig)`, `addMember(...)`, `updateMember(...)`, `archiveMember(String memberId)` / `reactivateMember(String memberId)`.
  - `TripRepository`: `watchMonthTrips(String groupId, String yearMonth)`, `watchAllTrips(String groupId)`, `upsertStandardTrip(Trip, List<TripParticipant>, String actorMemberId)`, `createSpecialTrip(Trip, List<TripParticipant>, String actorMemberId)`, `updateTrip(...)`, `deleteTrip(String tripId, String actorMemberId)`, `watchActivityLogs(String groupId)`.
  - `SettlementRepository`: `watchSettlements(String groupId, String yearMonth)`, `setMemberPaid({required String groupId, required String yearMonth, required String memberId, required bool isPaid, required double paidAmount})`, `watchClosedMonths(String groupId)`, `setMonthClosed(String groupId, String yearMonth, bool closed, String driverId)`, `fetchFuelHistory(String stationId, FuelType fuelType)`.
  - Riverpod providers in `lib\app\providers.dart` wiring repositories, live streams, current session, and derived `MonthlyBalanceReport`.

- [ ] **Step 1: Write failing tests for `FuelPriceService` and `TripRepository`**
  - In `test\data\fuel_price_service_test.dart` (mocking `http.Client` + `LocalPrefsStore`):
    - Successful HTTP 200 parses stations, caches JSON in `LocalPrefsStore`, and returns `isFromCache: false`.
    - HTTP 500 or `TimeoutException` returns last cached payload with `isFromCache: true` instead of throwing.
    - HTTP failure with empty cache throws a typed `FuelPriceUnavailableException` so UI enables immediate manual entry.
  - In `test\data\trip_repository_test.dart` (mocking backend client interface):
    - `upsertStandardTrip` uses conflict target `(group_id, trip_date)` for non-special trips and writes an `activity_logs` entry.
    - Attempting `upsertStandardTrip`, `createSpecialTrip`, or `deleteTrip` when `yearMonth` is closed throws `MonthClosedException` before mutating.
- [ ] **Step 2: Run data tests to verify failure**
  Run: `flutter test test/data/`
  Expected: FAIL.
- [ ] **Step 3: Implement `FuelPriceService`, repositories, and `providers.dart`**
  Wrap Supabase queries cleanly behind repository interfaces so widget tests can override providers with fakes/mocks. Ensure `upsertStandardTrip` updates `trip_participants` atomically and appends a Spanish human-readable entry to `activity_logs`.
- [ ] **Step 4: Run tests and analyzer**
  Run: `flutter test test/data/` and `flutter analyze`
  Expected: PASS, 0 analyzer issues.
- [ ] **Step 5: Commit**
  ```powershell
  git add lib/data lib/app/providers.dart test/data
  git commit -m "feat(data): add Supabase Realtime repositories and cached MITECO fuel service"
  ```

---

### Task 6: App Shell, GoRouter, Onboarding & Driver PIN Gate

**Files:**
- Create: `lib\app\router.dart`
- Create: `lib\app\app.dart`
- Modify: `lib\main.dart`
- Create: `lib\features\onboarding\onboarding_screen.dart`
- Create: `lib\features\onboarding\driver_pin_dialog.dart`
- Test: `test\features\onboarding_screen_test.dart`

**Interfaces:**
- Consumes: Task 4 `ThemeEngine` & `LocalPrefsStore`; Task 5 `GroupRepository` & Riverpod providers.
- Produces:
  - 4-tab `StatefulShellRoute` navigation shell (`/today`, `/calendar`, `/charts`, `/settings`) + `/onboarding`.
  - Session restore guard that validates stored `activeGroupId` / `activeMemberId` against Supabase and falls back cleanly to `/onboarding` if stale/missing.
  - `showDriverPinDialog(BuildContext context, {required String groupId, required String? pinHash}) -> Future<bool>`.

- [ ] **Step 1: Write failing widget tests for onboarding and stale-session fallback**
  In `test\features\onboarding_screen_test.dart`:
  - Renders "Crear grupo" and "Unirse con código" paths.
  - Creating a group defaults to 4 member fields (driver + 3 friends), `24.0 km`, `6.5 L/100km`, and navigates to the preferred start tab on submit.
  - Joining with code `GAS-429` fetches active members (excluding archived ones) and saves selected `memberId` in `LocalPrefsStore`.
  - When `LocalPrefsStore` holds an invalid/deleted `groupId`, router redirects cleanly to `/onboarding` without throwing.
- [ ] **Step 2: Run test to verify failure**
  Run: `flutter test test/features/onboarding_screen_test.dart`
  Expected: FAIL.
- [ ] **Step 3: Implement `onboarding_screen.dart`, `driver_pin_dialog.dart`, `router.dart`, `app.dart`, and `main.dart`**
  Initialize Supabase from `--dart-define=SUPABASE_URL=...` and `--dart-define=SUPABASE_ANON_KEY=...` (with clear dev-config error state if omitted), wire `ThemeEngine` reactively to `MaterialApp.router`, and implement the 4-tab bottom navigation bar (`Hoy`, `Calendario`, `Gráficas`, `Ajustes`).
- [ ] **Step 4: Run tests and analyzer**
  Run: `flutter test test/features/onboarding_screen_test.dart` and `flutter analyze`
  Expected: PASS.
- [ ] **Step 5: Commit**
  ```powershell
  git add lib/main.dart lib/app lib/features/onboarding test/features/onboarding_screen_test.dart
  git commit -m "feat(onboarding): add group creation/join flow, session guard, and 4-tab shell"
  ```

---

### Task 7: "Hoy" Screen (Modo Rápido, Asymmetric Legs & `+ Especial`)

**Files:**
- Create: `lib\features\today\today_screen.dart`
- Create: `lib\features\today\fuel_banner.dart`
- Create: `lib\features\today\special_trip_sheet.dart`
- Create: `lib\features\today\monthly_glance_card.dart`
- Test: `test\features\today_screen_test.dart`

**Interfaces:**
- Consumes: Task 3 `TripCostCalculator`; Task 5 `TripRepository`, `FuelPriceService`, Riverpod providers.
- Produces: `TodayScreen` widget supporting 1-tap standard trip create/update, asymmetric ida/vuelta toggle, `+ Especial` bottom sheet, and role-aware `MonthlyGlanceCard` (Conductor vs Pasajero).

- [ ] **Step 1: Write failing widget tests for `TodayScreen`**
  In `test\features\today_screen_test.dart`, verify:
  - Displays live fuel pill (`€/L` + station name + cached/offline badge when `isFromCache == true`) and never blocks saving when fuel service fails.
  - Only active (`isActive == true`) members appear in the wrapping 1-tap avatar chips; archived members are omitted.
  - If a standard trip already exists for the selected date, loads its participants and shows `"Actualizar viaje"` instead of creating a duplicate.
  - Toggling `"Separar ida y vuelta por persona"` exposes separate Ida/Vuelta chips and updates live per-person cost preview via `TripCostCalculator`.
  - Tapping `+ Especial` opens `SpecialTripSheet` and saves a trip with `isSpecial: true`.
  - `MonthlyGlanceCard` displays `"Te deben: ..."` in Conductor view and `"Tu acumulado..."` in Pasajero view.
- [ ] **Step 2: Run test to verify failure**
  Run: `flutter test test/features/today_screen_test.dart`
  Expected: FAIL.
- [ ] **Step 3: Implement `fuel_banner.dart`, `special_trip_sheet.dart`, `monthly_glance_card.dart`, and `today_screen.dart`**
  Use `Wrap` for member chips (scaling cleanly beyond 4 members), animated live cost preview, date stepper (`< Hoy >` + date picker), closed-month read-only banner when viewing a date in a closed month, and quick manual fuel price tap on the fuel pill.
- [ ] **Step 4: Run tests and analyzer**
  Run: `flutter test test/features/today_screen_test.dart` and `flutter analyze`
  Expected: PASS.
- [ ] **Step 5: Commit**
  ```powershell
  git add lib/features/today test/features/today_screen_test.dart
  git commit -m "feat(today): implement quick-tap daily logging, asymmetric legs, and special trips"
  ```

---

### Task 8: "Calendario" Screen (Modo Calendario & Day Detail Sheet)

**Files:**
- Create: `lib\features\calendar\calendar_screen.dart`
- Create: `lib\features\calendar\day_detail_sheet.dart`
- Test: `test\features\calendar_screen_test.dart`

**Interfaces:**
- Consumes: Task 5 `TripRepository`, `SettlementRepository`, Riverpod providers.
- Produces: `CalendarScreen` (monthly grid with colored member dots, special-trip badge, daily total, Open/Closed month header) and `DayDetailSheet` (cards for standard + special trips, edit/duplicate/delete actions, per-day activity log).

- [ ] **Step 1: Write failing widget tests for `CalendarScreen` and `DayDetailSheet`**
  In `test\features\calendar_screen_test.dart`, verify:
  - Month grid renders member color dots and daily total for days with trips, plus a special-trip badge when a day has `isSpecial == true` entries.
  - Tapping a day opens `DayDetailSheet` listing both the standard trip and any special trips for that date, showing frozen `€/L`, participant shares (including archived members from historical trips), and activity log entries.
  - When month is closed, edit/delete actions are disabled and a `"Mes cerrado"` badge is shown.
- [ ] **Step 2: Run test to verify failure**
  Run: `flutter test test/features/calendar_screen_test.dart`
  Expected: FAIL.
- [ ] **Step 3: Implement `calendar_screen.dart` and `day_detail_sheet.dart`**
  Build a responsive 7-column Monday-first Spanish calendar grid (`L M X J V S D`) with smooth month switching and a bottom sheet linking `"Editar"` cleanly back to the trip editor / `Hoy` date selection.
- [ ] **Step 4: Run tests and analyzer**
  Run: `flutter test test/features/calendar_screen_test.dart` and `flutter analyze`
  Expected: PASS.
- [ ] **Step 5: Commit**
  ```powershell
  git add lib/features/calendar test/features/calendar_screen_test.dart
  git commit -m "feat(calendar): add monthly trip calendar and day detail bottom sheet"
  ```

---

### Task 9: "Gráficas y Balance" Screen (4 Interactive Charts & Monthly Settlement)

**Files:**
- Create: `lib\features\charts\charts_screen.dart`
- Create: `lib\features\charts\fuel_history_chart.dart`
- Create: `lib\features\charts\member_spend_chart.dart`
- Create: `lib\features\charts\attendance_chart.dart`
- Create: `lib\features\charts\monthly_trend_chart.dart`
- Create: `lib\features\charts\settlement_panel.dart`
- Test: `test\features\charts_screen_test.dart`

**Interfaces:**
- Consumes: Task 3 `MonthlyBalanceCalculator`, `WhatsappSummaryFormatter`; Task 5 `SettlementRepository` & Riverpod providers; Task 6 `showDriverPinDialog`.
- Produces: `ChartsScreen` with period selector (`Mes actual`, `3 meses`, `Todo el curso`), 4 `fl_chart` interactive cards, and `SettlementPanel` (per-member `Pagado` toggle with `pendingDelta` badge, `Cerrar/Reabrir mes`, and WhatsApp/clipboard share button).

- [ ] **Step 1: Write failing widget tests for `ChartsScreen` and `SettlementPanel`**
  In `test\features\charts_screen_test.dart`, verify:
  - Renders all 4 chart sections (`Evolución gasolina`, `Gasto y ahorro`, `Asistencia`, `Evolución mensual`) and switches dataset when changing period selector.
  - Displays `"Ahorro por compartir"` for both driver and friends.
  - Shows `"Pagado 12,40 € · Ajuste pendiente: +1,20 €"` when a paid member's balance increased after payment.
  - Tapping `"Compartir resumen WhatsApp"` invokes the formatter with the active month report; toggling `Pagado` or `Cerrar mes` is enabled for Driver role (respecting optional PIN) and read-only for Passenger role.
- [ ] **Step 2: Run test to verify failure**
  Run: `flutter test test/features/charts_screen_test.dart`
  Expected: FAIL.
- [ ] **Step 3: Implement the 4 chart widgets, `settlement_panel.dart`, and `charts_screen.dart`**
  Style all `fl_chart` graphs dynamically using `Theme.of(context)` so they look crisp in `Claro`, `Oscuro`, `AMOLED`, and all 4 color themes, with empty-state placeholders when a new group has 0 trips.
- [ ] **Step 4: Run tests and analyzer**
  Run: `flutter test test/features/charts_screen_test.dart` and `flutter analyze`
  Expected: PASS.
- [ ] **Step 5: Commit**
  ```powershell
  git add lib/features/charts test/features/charts_screen_test.dart
  git commit -m "feat(charts): add 4 interactive fl_chart visualizations and monthly settlement panel"
  ```

---

### Task 10: "Ajustes, Temas y Modos" + Android APK & iPhone PWA Distribution

**Files:**
- Create: `lib\features\settings\settings_screen.dart`
- Create: `lib\features\settings\theme_picker_section.dart`
- Create: `lib\features\settings\car_fuel_section.dart`
- Create: `lib\features\settings\station_search_sheet.dart`
- Create: `lib\features\settings\members_section.dart`
- Modify: `web\index.html`
- Modify: `web\manifest.json`
- Create: `.github\workflows\build-and-deploy.yml`
- Test: `test\features\settings_screen_test.dart`

**Interfaces:**
- Consumes: Task 4 `ThemeEngine` & `LocalPrefsStore`; Task 5 `GroupRepository`, `FuelPriceService`; Task 6 `showDriverPinDialog`.
- Produces: Complete `SettingsScreen` + production-ready Android APK build and iPhone-installable Flutter Web PWA + GitHub Actions CI build workflow.

- [ ] **Step 1: Write failing widget tests for `SettingsScreen`**
  In `test\features\settings_screen_test.dart`, verify:
  - Selecting `AMOLED` + `Neón` immediately updates the live theme provider and persists to `LocalPrefsStore`.
  - Searching `"Plenoil"` in `StationSearchSheet` filters Torrejón/Alcalá stations live and updates `GroupConfig.stationId`/`stationName`.
  - Toggling manual fuel price override saves `manualPriceOverride` and updates live cost calculations.
  - Adding a new member and archiving an existing member updates `GroupRepository` without deleting historical data; Passenger view sees car config as read-only while still able to change local themes/modes.
- [ ] **Step 2: Run test to verify failure**
  Run: `flutter test test/features/settings_screen_test.dart`
  Expected: FAIL.
- [ ] **Step 3: Implement `SettingsScreen` and its 4 modular sections**
  Include instant visual theme preview swatches, preferred start tab (`Hoy` vs `Calendario`), active view switcher, invite code copy button, optional 4-digit driver PIN setup, and member add/edit/archive/reactivate controls.
- [ ] **Step 4: Configure iPhone PWA metadata (`web\index.html` & `web\manifest.json`) and CI workflow**
  - Add `apple-mobile-web-app-capable`, `apple-mobile-web-app-status-bar-style` (`black-translucent`), `apple-touch-icon`, `viewport-fit=cover`, Spanish `name`/`short_name: GasGroup`, standalone display mode, and crisp app icons.
  - Add `.github\workflows\build-and-deploy.yml` to run `flutter analyze`, `flutter test`, `flutter build web --release`, and `flutter build apk --release` (uploading the APK artifact as a fallback/convenience release build).
- [ ] **Step 5: Run full test suite, analyzer, and production builds**
  Run:
  - `flutter analyze` → Expected: `No issues found!`
  - `flutter test` → Expected: all domain, core, data, and widget tests PASS.
  - `flutter build web --release` → Expected: `build\web` generated cleanly.
  - `flutter build apk --release` (if Android SDK is installed locally; otherwise verify via CI workflow) → Expected: `build\app\outputs\flutter-apk\app-release.apk` generated cleanly.
- [ ] **Step 6: Commit**
  ```powershell
  git add lib/features/settings test/features/settings_screen_test.dart web .github
  git commit -m "feat(settings,deploy): complete themes/car/member settings, iOS PWA config, and build pipeline"
  ```
