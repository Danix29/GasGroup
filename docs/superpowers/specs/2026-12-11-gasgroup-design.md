# Documento de Diseño — GasGroup

> **Estado:** Listo para revisión y aprobación
> **Fecha:** 2026-12-11
> **Proyecto / Carpeta destino:** `GasGroup` (`C:\Antigravity\GasGroup`)

---

## 1. Propósito y Contexto (El Porqué)

Un grupo de estudiantes universitarios en Madrid (inicialmente el conductor + 3 amigos) hace a diario el trayecto **Torrejón de Ardoz ↔ Alcalá de Henares** (ida y vuelta) en el coche del conductor. Aunque suelen ir juntos, algunos días viajan menos personas o solo el conductor, y a fin de mes dividen el coste real de la gasolina entre quienes fueron cada día concreto.

**Objetivo central:** construir **GasGroup**, una app móvil **muy rápida, visualmente atractiva y transparente**, sincronizada en tiempo real entre Android (app nativa) e iPhone (port Flutter Web PWA), que permita apuntar en pocos segundos quién viajó cada día, calcule el coste exacto con el precio en vivo de la gasolina en Madrid y facilite el cierre y cobro mensual sin discusiones.

---

## 2. Objetivos, No-Objetivos y Anti-Objetivos

### Objetivos (Goals)
- **Registro diario sin fricción:** apuntar o actualizar el viaje del día en menos de 5 segundos desde el *Modo Rápido* (1 toque por persona).
- **Colaboración en tiempo real:** todos los miembros del grupo ven y pueden editar viajes desde Android o iPhone con sincronización instantánea e historial de cambios (quién modificó qué y cuándo).
- **Coste de gasolina en tiempo real:** consulta automática gratuita a la API oficial del Ministerio (MITECO) filtrada para Madrid (`FiltroProvincia/28`), priorizando gasolineras de **Torrejón de Ardoz** y **Alcalá de Henares**, congelando el precio vigente al guardar cada viaje y permitiendo fijar puntualmente el precio de un repostaje manual.
- **Flexibilidad real del grupo y de los días:**
  - Mínimo 1 viaje estándar de uni (ida y vuelta, con opción de separar solo ida / solo vuelta) por día + posibilidad de añadir viajes **Especiales** extra ese mismo día.
  - Posibilidad de **añadir y archivar miembros** en el futuro sin perder nunca el historial ni las gráficas anteriores.
- **Diseño visual cuidado, temas y modos:** modos de pantalla (**Claro**, **Oscuro**, **Negro puro AMOLED**, **Automático del sistema**), temas de estilo/color por usuario (**Minimal**, **Neón**, **Pastel**, **Universitario**) y modos funcionales (**Modo Rápido**, **Modo Calendario**, **Vista Conductor / Pasajero**, **Modo Trayecto Especial**).
- **Gráficas claras y cierre de mes transparente:** evolución del precio del combustible, gasto mensual por persona, asistencia, ahorro por compartir, histórico mes a mes y resumen listo para WhatsApp/Bizum.

### No-Objetivos (Non-Goals)
- No es una plataforma pública tipo BlaBlaCar ni red social (sin descubrimiento de usuarios externos, sin chat integrado).
- No procesa pagos reales dentro de la app (Bizum/efectivo se hace fuera; la app calcula, genera el mensaje de cobro y lleva el control de quién ha pagado).
- No hace seguimiento GPS continuo en segundo plano ni lectura OBD-II del vehículo.
- No se publica en la App Store de Apple (en iPhone funciona como Web App Progresiva instalable en pantalla de inicio desde Safari con coste 0 €).

### Anti-Objetivos (Qué la haría fracasar aunque funcione)
- **Fricción diaria:** pedir login constante o formularios largos para apuntar un martes normal.
- **Duplicados accidentales en modo colaborativo:** que dos amigos apunten el mismo viaje diario por duplicado y descuadren el mes.
- **Opacidad:** mostrar un importe final sin poder ver día por día quién fue, cuánto costó el litro ese día y quién editó el registro.
- **Bloqueos por red/API:** si la API del Ministerio tarda o cae puntualmente, jamás impedir registrar un viaje (se usa el último precio cacheado o edición manual instantánea).

---

## 3. Restricciones y Entorno

- **Plataforma elegida:** **Flutter** (un único código Dart para Android nativo APK + Flutter Web PWA para iPhone).
- **Carpeta del proyecto:** `C:\Antigravity\GasGroup` (separada del espacio de trabajo actual `Robot IA`).
- **Entorno actual (Windows):** actualmente dispone de `Node.js`, `npm`, `Git` y `Python`, sin Flutter SDK ni Android SDK/Java instalados aún. El plan de implementación incluirá la instalación y verificación del entorno Flutter + Android toolchain (y despliegue de la compilación Web para iPhone).
- **Presupuesto 0 €:** base de datos en tiempo real, función proxy de gasolina y hosting HTTPS de la PWA de iPhone deben operar en capas gratuitas sin tarjeta obligatoria.
- **Fuente oficial de gasolina (España / Madrid):** API REST pública y sin clave de MITECO:
  `https://sedeaplicaciones.minetur.gob.es/ServiciosRESTCarburantes/PreciosCarburantes/EstacionesTerrestres/FiltroProvincia/28`
  Consultada vía función intermedia (proxy con CORS y caché de 30 minutos) para garantizar velocidad y compatibilidad total con Safari iOS / Flutter Web.
- **Distribución iPhone sin cuenta Apple Developer ($99/año):** acceso mediante URL HTTPS fija de Flutter Web optimizada como PWA (*Safari → Compartir → Añadir a pantalla de inicio*: icono propio, pantalla completa y actualizaciones automáticas).

---

## 4. Enfoques Evaluados y Decisión

| Enfoque | Resumen | Contrapartida principal |
|---------|---------|-------------------------|
| **Opción 1: PWA React + TypeScript + Capacitor** *(recomendada inicialmente)* | Código web móvil optimizado, instalable en iPhone y empaquetable en APK Android aprovechando Node.js ya instalado. | Android usa contenedor web en lugar de renderizado nativo. |
| **Opción 2: React Native + Expo** | APK nativo en Android vía EAS Build y acceso en iPhone mediante Expo Go. | En iPhone sin pagar 99 $/año depende de abrirse dentro de Expo Go (sin icono propio independiente) y cada cambio requiere recompilar. |
| **Opción 3: Flutter (Android nativo + Web PWA para iPhone)** *(Elegida por el usuario)* | Un único código Dart con UI/animaciones/gráficas de alto nivel, APK nativo real en Android y versión Web PWA instalable en iPhone. | Exige instalar Flutter SDK y Android SDK en Windows antes de compilar el APK local, y cuidar el peso/carga inicial en Safari iOS. |

**Decisión:** **Opción 3 — Flutter (Android nativo + Web PWA para iPhone).**

---

## 5. Diseño Funcional y de Experiencia

> Las decisiones marcadas como **[Decisión de diseño]** fueron completadas para cerrar huecos técnicos sin cambiar tu idea; revísalas al leer por si quieres ajustar alguna.

### 5.1 Incorporación, Acceso y Miembros Dinámicos
- **Acceso rápido por código de grupo `[Decisión de diseño]`:**
  - **Conductor:** pulsa *"Crear grupo"*, elige nombre (p. ej. `GasGroup UAH`), configura el coche/ruta y los integrantes iniciales (por defecto él + 3 amigos, cada uno con nombre, color y avatar). La app genera un código de 6 caracteres (p. ej. `GAS-429`).
  - **Amigos (Android o iPhone):** pulsan *"Unirse con código"*, escriben el código y seleccionan su perfil. La sesión queda guardada en el dispositivo para abrir directo a "Hoy".
  - El conductor puede activar opcionalmente un **PIN de 4 dígitos** para proteger los ajustes del coche y el cierre de mes frente a toques accidentales.
- **Miembros dinámicos (añadir y archivar):**
  - Desde Ajustes, el conductor puede **añadir nuevos miembros** en cualquier momento o **archivar** a alguien que deje de ir al coche.
  - Los miembros archivados (`is_active = false`, `archived_at`) desaparecen del selector de viajes nuevos, pero se conservan íntegros en todos los viajes pasados, gráficas históricas y liquidaciones.
  - Toda la interfaz de selección (`Hoy`) y resúmenes usa diseño adaptable (`Wrap` / scroll suave) para escalar limpiamente de 2 a 6+ personas.

### 5.2 Viajes Diarios, Viajes Especiales y Cálculo de Gasolina
- **Modelo por día (antiduplicados + viajes extra):**
  - Cada fecha del calendario admite **1 viaje estándar de universidad** (único por fecha) + **N viajes Especiales adicionales** mediante el botón `+ Especial`.
  - Cuando cualquiera de los miembros abre la pestaña **Hoy** (o selecciona una fecha), si ya existe el viaje estándar de ese día, la pantalla lo carga automáticamente en **modo edición/actualización** — evitando así que dos amigos dupliquen el mismo martes por accidente.
  - El botón `+ Especial` permite añadir uno o más viajes adicionales ese mismo día (p. ej. otro trayecto o un desvío extraordinario con km manuales o coste fijo).
- **Parámetros base del coche y combustible (editables por el conductor):**
  - Trayecto estándar: **Torrejón de Ardoz ↔ Alcalá de Henares**.
  - Distancia ida y vuelta configurable (`24,0 km` por defecto `[Decisión de diseño]`, editable).
  - Consumo medio configurable (`6,5 L/100 km` por defecto `[Decisión de diseño]`, editable).
  - Combustible: `Gasolina 95 E5` *(por defecto)*, `Gasolina 98 E5`, `Gasóleo A`, `Gasóleo Premium`, `GLP`.
  - Fuente en vivo: buscador de gasolineras reales de **Torrejón de Ardoz** y **Alcalá de Henares** (con rótulo, dirección y precio actual) o **media del municipio**.
  - Interruptor rápido opcional *"Usar precio manual (último repostaje)"* para fijar un precio €/L propio cuando se quiera, volviendo a tiempo real con un toque.
- **Fórmula de cálculo y reparto:**
  - `km_efectivos`: Ida y vuelta = `100%` de km base; Solo ida o Solo vuelta = `50%`; Especial = km manuales (o importe directo).
  - `coste_trayecto = (km_efectivos / 100) * consumo_L_100km * precio_litro_vigente`.
  - **Precio congelado:** al guardar un viaje se almacena el `precio_litro` vigente de ese día y la gasolinera utilizada. Cambios posteriores nunca alteran el histórico.
  - **Reparto estándar y trayectos asimétricos `[Decisión de diseño]`:**
    - Por defecto todos los marcados hacen el mismo trayecto y el coste se divide a partes iguales entre todos los ocupantes **incluido el conductor** (si viaja solo el conductor, nadie paga nada).
    - Desplegable opcional *"Separar ida y vuelta por persona"*: permite marcar quién fue a la **Ida** (50% del coste repartido entre los de ida) y quién volvió a la **Vuelta** (50% repartido entre los de vuelta), manteniendo el flujo normal en 1 toque.
  - **Precisión `[Decisión de diseño]`:** las cuotas individuales se almacenan con 4 decimales y el saldo mensual se redondea a `0,01 €` al mostrar/liquidar.

### 5.3 Colaboración, Historial y Cierre Mensual
- **Colaborativo:** cualquier miembro activo puede crear, editar o borrar viajes en cualquier mes abierto.
- **Registro de actividad `[Decisión de diseño]`:** cada alta, cambio o borrado genera una entrada automática (`"Ana actualizó Hoy (Ida y vuelta · 3 personas)"`) visible en el detalle del día y en el historial reciente.
- **Liquidación mensual y gestión de `Pagado` `[Decisión de diseño]`:**
  - El conductor puede marcar a cada amigo como `Pagado` y cerrar/reabrir un mes (cerrar bloquea ediciones accidentales sobre ese mes).
  - Al marcar `Pagado`, se guarda la fecha (`paid_at`) y el importe exacto liquidado en ese momento (`paid_amount`).
  - Si un mes abierto (o reabierto por el conductor) sufre cambios posteriores que alteran el saldo de alguien que ya aparecía como pagado, la tarjeta muestra automáticamente el estado con el delta exacto (p. ej. `"Pagado 12,40 € · Ajuste pendiente: +1,20 €"`) en lugar de ocultar el descuadre o borrar el pago previo.
- **Exportación WhatsApp / Bizum `[Decisión de diseño]`:** botón *"Compartir resumen del mes"* que genera un texto limpio con el mes, total de viajes, precio medio del litro y el importe de cada amigo listo para pegar en el grupo de WhatsApp.

### 5.4 Pantallas, Modos y Bocetos de Interfaz

Barra de navegación inferior con **4 pestañas**: **Hoy**, **Calendario**, **Gráficas**, **Ajustes**.

#### 1. Pestaña "Hoy" (Modo Rápido)
```text
+------------------------------------------+
|  GasGroup · UAH  [Vista Conductor v]     |
|  ⛽ Plenoil Torrejón · 1,489 €/L ↓-0,02  |
+------------------------------------------+
|  <   Hoy · Jue 11 Dic   >   [+ Especial] |
|                                          |
|  Viaje estándar (editando guardado)      |
|  (✓ Tú)  (✓ Ana)  (✓ Hugo)  (  Leo )     |
|                                          |
|  [ Ida y vuelta ] [ Solo ida ] [ Vuelta ]|
|  ▸ Separar ida y vuelta por persona      |
|                                          |
|  Coste: 2,32 €  ·  0,77 € / persona      |
|  [       Actualizar viaje de hoy       ] |
+------------------------------------------+
|  Viajes especiales hoy (0) · [+ Añadir]  |
+------------------------------------------+
|  Resumen de Diciembre                    |
|  Te deben: 34,80 €  (12 viajes · 0/3)    |
|  Ana 12,40€ · Hugo 12,40€ · Leo 10,00€   |
+------------------------------------------+
|  [Hoy]   [Calendario]  [Gráficas] [Más]  |
+------------------------------------------+
```
*(En **Vista Pasajero**, el bloque inferior destaca primero tu saldo personal: `"Tu acumulado en Diciembre: 12,40 € · 10 viajes · Pendiente"`, manteniendo el registro rápido colaborativo arriba).*

#### 2. Pestaña "Calendario" (Modo Calendario)
- Vista mensual con indicadores de color de los asistentes, badge si hay viajes especiales adicionales y coste acumulado del día.
- Al pulsar un día se abre un *bottom sheet* con la lista de viajes de esa fecha (tarjeta del viaje estándar + tarjetas de viajes especiales, cada una con sus participantes, precio congelado, reparto, editar/duplicar/eliminar e historial de cambios).
- Selector de mes en cabecera con etiqueta `Abierto` / `Cerrado`.

#### 3. Pestaña "Gráficas y Balance"
- **Selector de periodo:** Mes actual · Últimos 3 meses · Todo el curso.
- **4 gráficas interactivas (`fl_chart`):**
  1. **Evolución del precio de la gasolina (€/L):** línea suavizada con los precios reales diarios de su gasolinera/zona (mínimo, máximo y media).
  2. **Gasto mensual por persona:** barras comparativas + indicador de **ahorro por compartir `[Decisión de diseño]`**, calculado respecto a hacer esos mismos viajes yendo solo en coche (`coste_total_viaje - parte_propia`, visible tanto para el conductor como para cada pasajero).
  3. **Asistencia y reparto de viajes:** gráfico de anillo/barras con número de viajes compartidos por miembro.
  4. **Evolución mes a mes:** gasto total del coche y coste medio por viaje durante el curso.
- **Panel de liquidación mensual:** saldo de cada amigo, control `Pagado` con detección automática de ajustes pendientes, botón `Cerrar/Reabrir mes` y botón `Compartir resumen WhatsApp`.

#### 4. Pestaña "Ajustes, Temas y Modos"
- **Modos de pantalla (local por dispositivo):** `Claro` · `Oscuro` · `Negro puro (AMOLED)` · `Automático del sistema`.
- **Temas de color y estilo (local por dispositivo, vista previa al instante):**
  - **Minimal:** superficies limpias, acento azul acero/grafito.
  - **Neón:** alto contraste con acentos cian y violeta luminosos (ideal en AMOLED).
  - **Pastel:** paleta suave moderna (lavanda/menta/melocotón).
  - **Universitario:** tonos cálidos académicos (burdeos/dorado o azul campus).
- **Modos de uso (local por dispositivo):** pantalla inicial preferida (*Modo Rápido* vs. *Calendario*) y vista activa (*Conductor* vs. *Pasajero*).
- **Configuración del coche y grupo (sincronizada, editable por conductor):**
  - Distancia Torrejón ↔ Alcalá, consumo L/100 km, combustible, buscador en vivo de gasolineras de Torrejón/Alcalá, interruptor de precio manual de último repostaje.
  - Gestión de miembros (añadir, renombrar, avatar/color, archivar/reactivar), código de invitación y PIN opcional de conductor.

---

## 6. Arquitectura Técnica de Alto Nivel

### 6.1 Cliente Flutter (`C:\Antigravity\GasGroup`)
- **Targets:** Android APK nativo (`flutter build apk --release`) + Flutter Web PWA (`flutter build web`) configurada para iPhone (`manifest.json`, `apple-touch-icon`, `apple-mobile-web-app-capable`, `safe-area`).
- **Capas:** `ui/` (pantallas, componentes y sistema de temas/modos) → `logic/` (estado reactivo, motor de cálculo de repartos, formateador de WhatsApp) → `data/` (repositorios Supabase Realtime, servicio de gasolina y caché local `shared_preferences`).
- **Resiliencia:** caché local del último precio válido de gasolina y preferencias de usuario para arranque instantáneo y uso ininterrumpido si MITECO falla temporalmente.

### 6.2 Backend en Tiempo Real (Supabase — Capa Gratuita)
- **PostgreSQL + Supabase Realtime:** sincronización instantánea entre los 4+ móviles.
- **Tablas principales:**
  - `groups`: `id`, `invite_code`, `name`, `base_distance_km`, `consumption_l_per_100km`, `fuel_type`, `station_id`, `station_name`, `manual_price_override`, `driver_pin_hash`.
  - `members`: `id`, `group_id`, `name`, `role` (`driver` | `passenger`), `color_hex`, `avatar_icon`, `is_active`, `archived_at`.
  - `trips`: `id`, `group_id`, `trip_date`, `is_special`, `mode` (`round_trip` | `outbound` | `return` | `custom`), `distance_km`, `fuel_price_per_l`, `fuel_source_label`, `total_cost`, `notes`, `created_by`, `updated_by`, `updated_at`.
    - Restricción clave: `UNIQUE (group_id, trip_date) WHERE NOT is_special` (garantiza 1 viaje estándar único por día + múltiples viajes especiales permitidos).
  - `trip_participants`: `id`, `trip_id`, `member_id`, `leg` (`both` | `outbound` | `return`), `share_amount` (`NUMERIC(10,4)`).
  - `monthly_settlements`: `id`, `group_id`, `year_month`, `member_id`, `is_paid`, `paid_amount` (`NUMERIC(10,2)`), `paid_at`.
  - `closed_months`: `group_id`, `year_month`, `closed_by`, `closed_at`.
  - `activity_logs`: `id`, `group_id`, `trip_id`, `actor_member_id`, `action`, `summary`, `created_at`.
  - `fuel_price_history`: `id`, `station_id`, `fuel_type`, `price`, `recorded_date` (snapshot diario para la gráfica histórica).
- **Supabase Edge Function `fuel-prices`:**
  - Consulta MITECO (`FiltroProvincia/28`), filtra por municipios (por defecto Torrejón de Ardoz y Alcalá de Henares, ampliable), normaliza decimales españoles a números, cachea 30 minutos, guarda snapshot diario en `fuel_price_history` y responde con cabeceras CORS aptas para Safari iOS / Flutter Web.

### 6.3 Distribución Gratuita
- **Android:** archivo `.apk` release instalable directamente en Android.
- **iPhone:** despliegue estático HTTPS gratuito de `build/web` (Cloudflare Pages o Vercel) para añadir a pantalla de inicio desde Safari.

---

## 7. Decisiones Dejadas al Implementador (Plan Técnico)

- Librería de estado concreta en Flutter (`flutter_riverpod` vs. `provider`), configuración exacta de `go_router` y set de iconos/animaciones.
- Políticas exactas de seguridad (RLS) en Supabase ligadas a sesión anónima + `group_id`/`invite_code`.
- Selección de renderizador web óptimo en Flutter para Safari iOS (`canvaskit` / `wasm` fallback) y optimización de tamaño inicial.
- Estrategia paso a paso de instalación de Flutter SDK / Android toolchain en Windows (o compilación APK asistida vía GitHub Actions si se prefiere evitar instalar Android Studio completo).
