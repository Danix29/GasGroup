<div align="center">

[![Español](https://img.shields.io/badge/Idioma-Espa%C3%B1ol-00C2B8?style=flat-square&labelColor=161616)](README.md) [![English](https://img.shields.io/badge/Language-English-161616?style=flat-square)](README.en.md)

</div>

<div align="center">

<img src="web/icons/Icon-192.png" alt="GasGroup Logo" width="110" />

# ⛽ GasGroup

**App colaborativa en tiempo real para repartir el gasto de gasolina entre amigos**  
*Diseñada para viajes diarios a la universidad (Torrejón de Ardoz ↔ Alcalá de Henares) — Android + iPhone PWA*

<p>
  <a href="https://gasgroup-app.pages.dev">
    <img src="https://img.shields.io/badge/🚀_Demo_en_vivo-gasgroup--app.pages.dev-00C2B8?style=for-the-badge" alt="Demo en vivo" />
  </a>
  <img src="https://img.shields.io/badge/Versión-v1.3.0-7C3AED?style=for-the-badge" alt="Versión v1.3.0" />
  <img src="https://img.shields.io/badge/Tests-190%20Flutter%20%2B%2010%20Edge-10B981?style=for-the-badge" alt="Tests" />
</p>

<p>
  <img src="https://img.shields.io/badge/Flutter-3.x-02569B?style=flat-square&logo=flutter&logoColor=white" alt="Flutter" />
  <img src="https://img.shields.io/badge/Dart-3.x-0175C2?style=flat-square&logo=dart&logoColor=white" alt="Dart" />
  <img src="https://img.shields.io/badge/Supabase-Realtime-3ECF8E?style=flat-square&logo=supabase&logoColor=white" alt="Supabase" />
  <img src="https://img.shields.io/badge/Cloudflare-Pages_%26_Workers-F38020?style=flat-square&logo=cloudflare&logoColor=white" alt="Cloudflare" />
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-green?style=flat-square" alt="License MIT" /></a>
  <img src="https://img.shields.io/badge/Datos-MITECO_en_directo-E11D48?style=flat-square" alt="MITECO" />
  <img src="https://img.shields.io/badge/Coste_Infra-0€%2Fmes-22C55E?style=flat-square" alt="0 euros al mes" />
</p>

[💡 Motivos](#-por-qué-nace-gasgroup) ·
[📱 Demo visual](#-demo-visual) ·
[✨ Funcionalidades](#-funcionalidades-principales) ·
[🧮 Consumo realista](#-cálculo-de-consumo-realista) ·
[📖 Guía de uso](#-guía-de-uso) ·
[🏗️ Arquitectura](#️-arquitectura) ·
[🛠️ Desarrollo](#️-desarrollo-local-y-despliegue)

</div>

---

## 💡 ¿Por qué nace GasGroup?

Cuando compartes coche todos los días con tus amigos para ir a la universidad (en nuestro caso, la ruta **Torrejón de Ardoz ↔ Alcalá de Henares**, en Madrid), dividir la gasolina **"a ojo"** o en un grupo de WhatsApp acaba siendo un caos:

- 📅 **No todos vamos todos los días:** un día vamos los 4, otro día solo 2, otro día alguien va solo a la ida y vuelve en tren, y otro día no va nadie.
- 🚗 **A veces conduce otro amigo o vamos en 2 coches:** si hoy lleva el coche otro compañero o nos repartimos en dos coches distintos (*"Vamos por separado"*), las cuentas cruzadas se vuelven imposibles de llevar de cabeza.
- ⛽ **La gasolina cambia cada semana:** usar un precio fijo queda desactualizado; necesitábamos el **precio real de nuestras gasolineras** (datos oficiales del Ministerio — MITECO).
- 🌬️ **El consumo homologado no es real:** ir 4 personas con mochilas, 5–10 minutos de atasco en cada trayecto, aire acondicionado, luces de cruce o ventanillas bajadas aumenta el consumo real del coche.
- 📱 **Android + iPhone sin fricción:** en el grupo hay móviles Android y iPhone, y nadie quiere instalar APKs cada semana ni pagar suscripciones.

**GasGroup** resuelve todo esto en **2 toques al día**, sincronizado en tiempo real entre los 4 móviles y con un resumen listo para enviar por **WhatsApp / Bizum** a final de mes.

---

## 📱 Demo visual

> Puedes probar la aplicación directamente desde el navegador o instalarla en tu móvil en **[gasgroup-app.pages.dev](https://gasgroup-app.pages.dev)**.

<table>
  <tr>
    <td align="center" width="33%">
      <img src="docs/screenshots/hoy-amoled-neon.png" alt="Pantalla Hoy en modo AMOLED Neón" width="240" /><br/>
      <b>1. Pantalla Hoy (AMOLED + Neón)</b><br/>
      <sub>Precio MITECO en directo, chips rápidos de asistencia y cálculo inmediato del viaje.</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/por-separado.png" alt="Modo Vamos por separado con 2 coches" width="240" /><br/>
      <b>2. Modo «Vamos por separado»</b><br/>
      <sub>2 o más coches el mismo día, cada uno con su propio conductor, pasajeros y reparto.</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/calendario.png" alt="Calendario mensual colaborativo" width="240" /><br/>
      <b>3. Calendario mensual</b><br/>
      <sub>Puntos por persona, días «Sin viaje», viajes especiales (★) y total acumulado del mes.</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="33%">
      <img src="docs/screenshots/graficas.png" alt="Gráficas de evolución de gasolina y gasto" width="240" /><br/>
      <b>4. Gráficas interactivas</b><br/>
      <sub>Evolución del precio de la gasolina y reparto proporcional por persona con <code>fl_chart</code>.</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/liquidacion.png" alt="Asistencia y liquidación mensual" width="240" /><br/>
      <b>5. Asistencia y Liquidación</b><br/>
      <sub>Donut de asistencia, evolución mensual y panel de cobros por Bizum / WhatsApp.</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/ajustes-claro.png" alt="Ajustes en modo Claro y selector de temas" width="240" /><br/>
      <b>6. Mi Perfil y Temas (Modo Claro)</b><br/>
      <sub>Saldo personal instantáneo, 4 modos (incluido AMOLED) y 4 paletas de color.</sub>
    </td>
  </tr>
</table>

---

## ✨ Funcionalidades principales

| Categoría | Qué incluye GasGroup |
| :--- | :--- |
| ⚡ **Registro en 2 toques** | Viaje estándar diario (`Ida y vuelta`, `Solo ida`, `Solo vuelta`), opción de separar ida/vuelta por persona, botón **`Hoy no fue nadie`** (`0,00 €`) y **`+ Especial`** para viajes extra. |
| 🚘 **Vamos por separado** | Permite dividir un mismo día en **2 o más coches** simultáneos, cada uno con su conductor, su lista de pasajeros (sin duplicados accidentales) y su coste independiente. |
| 🔄 **Conductor por viaje y deudas cruzadas** | Cualquier miembro puede conducir un día concreto. El motor de balance compensa automáticamente las deudas cruzadas entre pares (si Ana condujo un día y Dani cinco, se liquida solo la diferencia neta). |
| ⛽ **Precio oficial MITECO en directo** | Consulta en tiempo real las gasolineras de **Torrejón de Ardoz y Alcalá de Henares** (Gasolina 95, 98, Diésel A, Premium y GLP) mediante un Cloudflare Worker con caché de 30 min, más override manual opcional. |
| 🧮 **Consumo realista** | Ajusta automáticamente los litros consumidos según **carga real** (4 personas + mochilas), **atasco** (5–10 min/trayecto), **aire acondicionado**, **luces de cruce** y **ventanillas bajadas**. |
| 👤 **Mi Perfil e iconos** | Selector visual de **16 iconos y 10 colores** por persona. Cada miembro ve su tarjeta de perfil sabiendo quién es, cuánto debe y exactamente a quién. |
| 📊 **4 gráficas y liquidación** | Evolución del precio del combustible, gasto/ahorro frente a ir solo, donut de asistencia y evolución mensual. Exporta el resumen del mes con un toque para **WhatsApp / Bizum**. |
| 🎨 **16 combinaciones visuales** | **4 modos** (`Claro`, `Oscuro`, `AMOLED #000000`, `Sistema`) × **4 temas** (`Minimal`, `Neón`, `Pastel`, `Universitario`). |
| 🔄 **Actualizaciones OTA sin APKs** | La app de Android carga el frontend vivo desde Cloudflare Pages, muestra la versión instalada en Ajustes (`v1.3.0`) y comprueba nuevas versiones al arrancar y bajo demanda. |

---

## 🧮 Cálculo de consumo realista

En lugar de usar únicamente los `L/100 km` de catálogo, GasGroup aplica un **perfil de consumo real** configurable en *Ajustes*:

```text
Litros reales = (Distancia_km × Consumo_base / 100) × (1 + %Peso + %A/C + %Luces + %Ventanillas)
              + (Minutos_atasco_totales / 60) × Consumo_ralentí_L_h
```

<details>
<summary><b>🔍 Ver tabla completa de factores por defecto (haz clic para desplegar)</b></summary>

<br/>

| Factor | Valor por defecto | Impacto en consumo | Configurable |
| :--- | :---: | :---: | :---: |
| 👥 **Carga base (personas + mochilas)** | `4 personas × 80 kg` | `+2,0 %` por cada `100 kg` | ✅ Sí |
| 🚦 **Tráfico / atasco por trayecto** | `7,5 min` *(rango 5–10 min)* | `+0,85 L/h` al ralentí (×2 en ida y vuelta) | ✅ Sí |
| ❄️ **Aire acondicionado (A/C)** | Activado / Desactivado | `+10,0 %` | ✅ Toggle rápido |
| 💡 **Luces de cruce** | Activado / Desactivado | `+1,0 %` | ✅ Toggle rápido |
| 🪟 **Ventanillas bajadas** | Activado / Desactivado | `+3,0 %` | ✅ Toggle rápido |

> Cada viaje guarda una **instantánea congelada** del precio del litro y del coste total en el momento de registrarlo, de modo que futuras subidas de la gasolina nunca alteran los viajes ya cerrados.

</details>

---

## 📖 Guía de uso

<details open>
<summary><b>📱 1. Cómo instalarla en Android y en iPhone</b></summary>

<br/>

- **Android (APK con auto-actualización):**
  1. Instala el APK de GasGroup en tu móvil (solo se instala **una vez**).
  2. A partir de ahí, todas las mejoras de interfaz y funciones se actualizan solas desde el servidor sin volver a descargar APKs.
  3. Puedes verificar la versión actual abajo del todo en **Ajustes → Versión y actualizaciones**.
- **iPhone / iPad (PWA en Safari):**
  1. Abre **[https://gasgroup-app.pages.dev](https://gasgroup-app.pages.dev)** en **Safari**.
  2. Pulsa el botón **Compartir** (cuadrado con flecha hacia arriba).
  3. Toca **«Añadir a pantalla de inicio»** → **Añadir**.
  4. Aparecerá con su icono en tu pantalla de inicio y se abrirá a pantalla completa como una app nativa.
- **Ordenador / Navegador:**
  - Abre directamente **[https://gasgroup-app.pages.dev](https://gasgroup-app.pages.dev)**.

</details>

<details>
<summary><b>👥 2. Crear tu grupo o unirte con tus amigos</b></summary>

<br/>

1. **El conductor principal** abre la app, elige **Crear grupo**, introduce el nombre del grupo (ej. *Uni Torrejón ↔ Alcalá*), los kilómetros de ida y vuelta (`24 km` por defecto) y los nombres de los amigos.
2. La app genera un **código de invitación** corto (ej. `GAS-482`).
3. **Los demás amigos** abren GasGroup en su Android o iPhone, pulsan **Unirse con código**, introducen el código y eligen **quiénes son** en la lista.
4. En **Ajustes → Mi perfil**, cada persona puede elegir su **icono** (16 opciones) y su **color** (10 opciones).

</details>

<details>
<summary><b>🚗 3. Registrar el día a día (Normal, Nadie, Otro conductor o Por separado)</b></summary>

<br/>

- **Día normal:** entra en **Hoy**, marca con un toque quién ha venido y pulsa **Guardar viaje**.
- **Alguien solo vino a la ida o solo a la vuelta:** activa **«Separar ida y vuelta por persona»** y marca cada trayecto independientemente.
- **Hoy no fue nadie:** pulsa **«Hoy no fue nadie»** para dejar registrado el día a `0,00 €`.
- **Hoy conduce otro amigo:** toca su nombre en el selector **Conductor** de la tarjeta del día.
- **Vamos en 2 o más coches:** pulsa **«Vamos por separado»**, elige el conductor y los pasajeros del **Coche 2** (puedes añadir Coche 3, etc.) y pulsa **Guardar 2 coches**.

</details>

<details>
<summary><b>💶 4. Liquidación mensual por Bizum / WhatsApp</b></summary>

<br/>

1. Al llegar a fin de mes, entra en la pestaña **Gráficas** y baja hasta **Liquidación**.
2. Verás el saldo neto exacto de cada persona (con compensación automática si varios habéis conducido).
3. Pulsa **Compartir resumen** para copiar o enviar por **WhatsApp** el desglose listo para pagar por **Bizum**.
4. Conforme te paguen, marca cada persona como **Pagado** y opcionalmente pulsa **Cerrar mes** para archivar el histórico.

</details>

---

## 🏗️ Arquitectura

GasGroup está diseñado para costar **0 €/mes** manteniendo sincronización en tiempo real, precios oficiales actualizados y entregas instantáneas tanto en Android como en iPhone:

```mermaid
flowchart LR
    subgraph Clientes["📱 Clientes"]
        A["Android App\n(WebView Shell OTA + Share nativo)"]
        I["iPhone / Web\n(Flutter Web PWA)"]
    end

    subgraph Edge["☁️ Cloudflare (0 €/mes)"]
        P["Cloudflare Pages\ngasgroup-app.pages.dev"]
        W["Cloudflare Worker\nProxy MITECO + Caché 30 min"]
    end

    subgraph Backend["🗄️ Datos y APIs"]
        S[("Supabase\nPostgreSQL + Realtime\n(eu-west-3)")]
        M["API Oficial MITECO\nenergia.serviciosmin.gob.es"]
    end

    A --> P
    I --> P
    P <-->|WebSocket Realtime / RPC| S
    P -->|GET /?fuelType=gasolina95| W
    W -->|FiltroProvincia/28| M
```

<details>
<summary><b>📂 Estructura del proyecto (haz clic para explorar)</b></summary>

```text
GasGroup/
├── lib/
│   ├── core/               # Temas (4×4), formateadores, actualización OTA, widgets comunes
│   ├── data/
│   │   ├── local/          # Motor offline-first (LocalGasGroupStore en SharedPreferences)
│   │   ├── repositories/   # Repositorios Supabase + Local para grupos, viajes y liquidaciones
│   │   └── services/       # Cliente MITECO (Cloudflare Worker + fallback directo)
│   ├── domain/
│   │   ├── calculators/    # Reparto por trayecto, consumo realista y compensación cruzada
│   │   └── models/         # Modelos inmutables (GroupConfig, Member, Trip, ConsumptionProfile)
│   ├── features/           # Pantallas: onboarding, today, calendar, charts, profile, settings
│   └── providers/          # Estado reactivo con Riverpod
├── android/                # Shell Android con carga OTA y puente nativo de Compartir
├── web/                    # Manifiesto PWA, iconos iOS y limpieza de caché/SW
├── supabase/
│   ├── migrations/         # Migraciones SQL (esquema, RLS, conductor por viaje, consumo)
│   └── functions/          # Código y tests del parser MITECO
├── docs/screenshots/       # Capturas reales de la demo usadas en este README
└── test/                   # 190 tests unitarios y de widgets en Flutter
```

</details>

---

## 🛠️ Desarrollo local y despliegue

### Requisitos previos
- **Flutter 3.x** / **Dart 3.x**
- **Node.js 20+** *(para tests del parser MITECO)*
- *(Opcional)* Proyecto en **Supabase** si quieres sincronización en la nube (sin variables `SUPABASE_*`, la app arranca automáticamente en **Modo Local** totalmente funcional).

### Comandos rápidos

```bash
# 1. Instalar dependencias
flutter pub get

# 2. Ejecutar análisis estático y toda la suite de tests (190 Flutter + 10 Edge)
flutter analyze
flutter test
node --test supabase/functions/fuel-prices/parser_test.ts

# 3. Arrancar en modo local (sin necesidad de configurar Supabase)
flutter run -d chrome --dart-define=FUEL_API_URL=https://gasgroup-fuel.gasgroup-dani.workers.dev
```

<details>
<summary><b>🚀 Compilar para producción (Web PWA + Android APK + Supabase)</b></summary>

<br/>

```bash
# Compilar Flutter Web conectado a Supabase + Worker MITECO
flutter build web --release --pwa-strategy=none \
  --dart-define=SUPABASE_URL=https://TU_PROYECTO.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=TU_PUBLISHABLE_KEY \
  --dart-define=FUEL_API_URL=https://gasgroup-fuel.gasgroup-dani.workers.dev

# Compilar APK release para Android
flutter build apk --release
```

Las migraciones de base de datos se encuentran en [`supabase/migrations/`](supabase/migrations/) en orden secuencial (`0001` a `0004`).

</details>

---

<div align="center">

Hecho con ❤️ para los viajes diarios **Torrejón de Ardoz ↔ Alcalá de Henares**  
<sub>Si te resulta útil para tu grupo de coche compartido, ¡dale una ⭐ al repositorio!</sub>

</div>
