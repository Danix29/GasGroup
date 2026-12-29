<div align="center">

[![Español](https://img.shields.io/badge/Idioma-Espa%C3%B1ol-161616?style=flat-square)](README.md) [![English](https://img.shields.io/badge/Language-English-00C2B8?style=flat-square&labelColor=161616)](README.en.md)

</div>

<div align="center">

<img src="web/icons/Icon-192.png" alt="GasGroup Logo" width="110" />

# ⛽ GasGroup

**Real-time collaborative app to split fuel costs among friends**  
*Built for daily university carpooling (Torrejón de Ardoz ↔ Alcalá de Henares) — Android + iPhone PWA*

<p>
  <a href="https://gasgroup-app.pages.dev">
    <img src="https://img.shields.io/badge/🚀_Live_Demo-gasgroup--app.pages.dev-00C2B8?style=for-the-badge" alt="Live Demo" />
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
  <img src="https://img.shields.io/badge/Data-MITECO_Live-E11D48?style=flat-square" alt="MITECO Live" />
  <img src="https://img.shields.io/badge/Infra_Cost-€0%2Fmo-22C55E?style=flat-square" alt="€0 per month" />
</p>

[💡 Why GasGroup](#-why-gasgroup) ·
[📱 Visual Demo](#-visual-demo) ·
[✨ Features](#-key-features) ·
[🧮 Fuel Model](#-realistic-fuel-consumption-model) ·
[📖 Usage Guide](#-quick-usage-guide) ·
[🏗️ Architecture](#️-architecture) ·
[🛠️ Development](#️-local-development)

</div>

> [!TIP]
> Try the installable web app straight from any browser—no signup needed—at **[gasgroup-app.pages.dev](https://gasgroup-app.pages.dev)**.

---

## 💡 Why GasGroup?

Splitting fuel for daily university commutes quickly turns chaotic when headcounts shift every morning, someone rides only one way, two cars leave separately, or fuel prices change every week. **GasGroup** turns that mess into **2 taps a day**, synced in real time across Android and iPhone with a ready-to-share **WhatsApp / Bizum** settlement summary.

---

## 📱 Visual demo

<table>
  <tr>
    <td align="center" width="33%">
      <img src="docs/screenshots/hoy-amoled-neon.png" alt="Today screen in AMOLED Neon mode" width="240" /><br/>
      <b>1. Today Screen (AMOLED + Neon)</b><br/>
      <sub>Live MITECO fuel price, quick rider chips, and instant trip cost calculation.</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/por-separado.png" alt="Separate cars mode" width="240" /><br/>
      <b>2. "Separate Cars" Mode</b><br/>
      <sub>2 or more cars on the same day, each with its own driver, riders, and split.</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/calendario.png" alt="Collaborative monthly calendar" width="240" /><br/>
      <b>3. Monthly Calendar</b><br/>
      <sub>Per-person dots, "No trip" days, special trips (★), and running monthly total.</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="33%">
      <img src="docs/screenshots/graficas.png" alt="Fuel price and expense charts" width="240" /><br/>
      <b>4. Interactive Charts</b><br/>
      <sub>Fuel price trend and proportional spend per member using <code>fl_chart</code>.</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/liquidacion.png" alt="Attendance and monthly settlement" width="240" /><br/>
      <b>5. Attendance &amp; Settlement</b><br/>
      <sub>Attendance donut, monthly trend, and one-tap Bizum / WhatsApp settlement panel.</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/ajustes-claro.png" alt="Settings screen in Light theme" width="240" /><br/>
      <b>6. Profile &amp; Themes (Light Mode)</b><br/>
      <sub>Instant personal balance, 4 brightness modes (including AMOLED), and 4 color palettes.</sub>
    </td>
  </tr>
</table>

---

## ✨ Key features

| Category | What GasGroup includes |
| :--- | :--- |
| ⚡ **2-tap daily logging** | Standard trip (`Round trip`, `Outbound only`, `Return only`), split-leg riders, **`Nobody drove today`** (`€0.00`), and **`+ Special`** extra trips. |
| 🚘 **Separate cars mode** | Split any single day into **2+ simultaneous cars**, each with independent driver, rider checklist (duplicate-safe), and share. |
| 🔄 **Per-trip driver & net debts** | Anyone can drive on a given day. Cross-debts cancel out automatically so pairs settle only the net difference. |
| ⛽ **Live official MITECO prices** | Fetches real-time station prices for **Torrejón de Ardoz & Alcalá de Henares** (95/98, Diesel A, Premium, LPG) via a Cloudflare Worker with 30-min caching plus optional manual override. |
| 🧮 **Realistic consumption** | Adjusts `L/100 km` for **load** (4 riders + bags), **stop-and-go traffic**, **A/C**, **headlights**, and **open windows**. |
| 👤 **Profiles & visual themes** | 16 icons and 10 colors per member, plus **16 visual themes** (4 modes × 4 palettes including pure `#000000` AMOLED). |
| 📊 **4 charts & WhatsApp/Bizum export** | Fuel curve, spend vs. driving solo, attendance donut, monthly bars, and one-tap formatted **WhatsApp / Bizum** summary. |
| 🔄 **Wireless OTA updates** | The Android shell loads live builds from Cloudflare Pages and checks updates automatically (`v1.3.0`). |

---

## 🧮 Realistic fuel consumption model

Instead of trusting optimistic catalog figures, GasGroup calculates an adjustable real-world profile:

```text
Actual liters = (Distance_km × Base_L_per_100km / 100) × (1 + Load% + AC% + Lights% + Windows%)
                + (Traffic_minutes_total / 60) × Idle_L_per_h
```

<details>
<summary><b>🔍 View default consumption factors (click to expand)</b></summary>
<br />

| Factor | Default value | Consumption impact | Configurable |
| :--- | :---: | :---: | :---: |
| 👥 **Base load (people + bags)** | `4 people × 80 kg` | `+2.0%` per `100 kg` | ✅ Yes |
| 🚦 **Traffic / congestion per leg** | `7.5 min` *(5–10 min)* | `+0.85 L/h` idling (×2 round trip) | ✅ Yes |
| ❄️ **Air conditioning (A/C)** | On / Off | `+10.0%` | ✅ Quick toggle |
| 💡 **Low-beam headlights** | On / Off | `+1.0%` | ✅ Quick toggle |
| 🪟 **Windows down** | On / Off | `+3.0%` | ✅ Quick toggle |

> Every logged trip freezes a **price & total snapshot** at save time so future fuel hikes never rewrite past months.

</details>

---

## 📖 Quick usage guide

<details open>
<summary><b>📱 1. Install on Android (OTA) &amp; iPhone (Safari PWA)</b></summary>
<br />

- **Android:** install the GasGroup APK once; subsequent UI and feature updates arrive automatically from Cloudflare Pages.
- **iPhone / iPad:** open **[gasgroup-app.pages.dev](https://gasgroup-app.pages.dev)** in Safari → *Share* → *Add to Home Screen*.
</details>

<details>
<summary><b>👥 2. Create or join a carpool group</b></summary>
<br />

The main driver creates the group (route distance defaults to `24 km` round trip) and shares the short invite code (e.g. `GAS-482`). Friends enter the code, claim their name, and pick their profile icon/color.
</details>

<details>
<summary><b>🚗 3. Log daily trips, solo legs, or separate cars</b></summary>
<br />

In **Today**, tap who rode and hit **Save trip**. Toggle *Split outbound/return*, mark *Nobody drove today*, swap the *Driver*, or press *Separate cars* to split into 2+ vehicles.
</details>

<details>
<summary><b>💶 4. Monthly Bizum / WhatsApp settlement</b></summary>
<br />

Open **Charts → Settlement** at month-end to see compensated net balances, tap **Share summary** to send via WhatsApp/Bizum, mark members as **Paid**, and close the month.
</details>

---

## 🏗️ Architecture

```mermaid
flowchart LR
    subgraph Clients["📱 Clients"]
        A["Android App<br/>(OTA WebView Shell + Native Share)"]
        I["iPhone / Desktop<br/>(Flutter Web PWA)"]
    end

    subgraph Edge["☁️ Cloudflare (€0/mo)"]
        P["Cloudflare Pages<br/>gasgroup-app.pages.dev"]
        W["Cloudflare Worker<br/>MITECO Proxy + 30 min cache"]
    end

    subgraph Backend["🗄️ Data & APIs"]
        S[("Supabase<br/>PostgreSQL + Realtime<br/>(eu-west-3)")]
        M["Official MITECO API<br/>energia.serviciosmin.gob.es"]
    end

    A --> P
    I --> P
    P <-->|Realtime WebSocket / RPC| S
    P -->|GET /?fuelType=gasolina95| W
    W -->|Province filter 28| M
```

---

## 🛠️ Local development

```bash
flutter pub get
flutter analyze
flutter test                                               # 190 Flutter unit & widget tests
node --test supabase/functions/fuel-prices/parser_test.ts  # 10 Edge parser tests
flutter run -d chrome --dart-define=FUEL_API_URL=https://gasgroup-fuel.gasgroup-dani.workers.dev
```

---

<div align="center">

Built for the daily **Torrejón de Ardoz ↔ Alcalá de Henares** commute · Licensed under the **[MIT License](LICENSE)**.

</div>
