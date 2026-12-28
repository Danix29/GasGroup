<p align="center"><a href="README.md">🇪🇸 Español</a> · 🇬🇧 <b>English</b></p>

<div align="center">

<img src="web/icons/Icon-192.png" alt="GasGroup Logo" width="110" />

# ⛽ GasGroup

**Real-time collaborative app to split fuel costs among friends**<br />
*Built for daily university carpooling (Torrejón de Ardoz ↔ Alcalá de Henares) — Android + iPhone PWA*

<p>
  <a href="https://gasgroup-app.pages.dev">
    <img src="https://img.shields.io/badge/Live_Demo-gasgroup--app.pages.dev-00C2B8?style=for-the-badge" alt="Live Demo" />
  </a>
  <img src="https://img.shields.io/badge/Version-v1.3.0-7C3AED?style=for-the-badge" alt="Version v1.3.0" />
  <img src="https://img.shields.io/badge/Tests-190%20Flutter%20%2B%2010%20Edge-10B981?style=for-the-badge" alt="Tests" />
</p>

<p>
  <img src="https://img.shields.io/badge/Flutter-3.x-02569B?style=flat-square&logo=flutter&logoColor=white" alt="Flutter" />
  <img src="https://img.shields.io/badge/Dart-3.x-0175C2?style=flat-square&logo=dart&logoColor=white" alt="Dart" />
  <img src="https://img.shields.io/badge/Supabase-Realtime-3ECF8E?style=flat-square&logo=supabase&logoColor=white" alt="Supabase" />
  <img src="https://img.shields.io/badge/Cloudflare-Pages_%26_Workers-F38020?style=flat-square&logo=cloudflare&logoColor=white" alt="Cloudflare" />
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-green?style=flat-square" alt="License MIT" /></a>
</p>

</div>

---

## Why GasGroup?

Splitting fuel for daily rides gets messy fast when passenger counts change, someone rides one-way only, or fuel prices fluctuate. GasGroup tracks rides in real time, adjusts consumption realistically per car/trip, and computes the minimum number of transfers to settle up fairly.

---

## Visual demo

| Today (AMOLED) | Split per leg | Calendar |
|:---:|:---:|:---:|
| <img src="docs/screenshots/hoy-amoled-neon.png" alt="Today screen" width="220" /> | <img src="docs/screenshots/por-separado.png" alt="Separate legs" width="220" /> | <img src="docs/screenshots/calendario.png" alt="Calendar" width="220" /> |

| Charts | Settlement | Light settings |
|:---:|:---:|:---:|
| <img src="docs/screenshots/graficas.png" alt="Charts" width="220" /> | <img src="docs/screenshots/liquidacion.png" alt="Settlement" width="220" /> | <img src="docs/screenshots/ajustes-claro.png" alt="Settings light theme" width="220" /> |

---

## Key features

- **Real-time shared rides:** join a carpool group and log outbound/return trips together using Supabase Realtime.
- **Realistic fuel cost calculation:** models vehicle consumption, distance, fuel price, and exact riders on each leg.
- **Smart settlement:** summarizes balances and reduces group debts to the simplest settlement transfers.
- **Monthly calendar & analytics:** track rides, totals, and trends per person and vehicle.
- **AMOLED dark & light themes:** cross-platform UI on Android and installable iPhone/desktop PWA at **[gasgroup-app.pages.dev](https://gasgroup-app.pages.dev)**.
- **Tested:** 190 Flutter tests + 10 Edge Function tests verified in CI.

---

## Architecture

```mermaid
flowchart LR
    App["Flutter App<br/>(Android + Web PWA)"] --> Supa["Supabase<br/>Postgres + Auth + Realtime"]
    WebHost["Cloudflare Pages & Workers"] --> App
```

## Local development

```bash
flutter pub get
flutter test
flutter run -d chrome
```

## License

Licensed under the [MIT License](LICENSE).
