import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/app.dart';
import 'app/providers.dart';
import 'core/theme/local_prefs_store.dart';
import 'core/theme/theme_engine.dart';
import 'core/theme/theme_models.dart';
import 'data/local/local_gasgroup_store.dart';
import 'data/services/direct_miteco_fuel_service.dart';
import 'data/services/fuel_price_service.dart';

const String _supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const String _supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
const String _fuelApiUrl = String.fromEnvironment('FUEL_API_URL');

/// Builds the root [GasGroupApp] configured for device-local persistence and
/// MITECO fuel price lookups (via `FUEL_API_URL` if set, otherwise directly)
/// when Supabase credentials are omitted.
Widget buildLocalGasGroupApp(SharedPreferences prefs) {
  final prefsStore = LocalPrefsStore(prefs);
  final localStore = LocalGasGroupStore(prefs);
  final customFuelUrl = _fuelApiUrl.trim();

  return ProviderScope(
    overrides: [
      isLocalModeProvider.overrideWithValue(true),
      localPrefsStoreProvider.overrideWithValue(prefsStore),
      groupRepositoryProvider.overrideWithValue(localStore.groups),
      tripRepositoryProvider.overrideWithValue(localStore.trips),
      settlementRepositoryProvider.overrideWithValue(localStore.settlements),
      fuelPriceServiceProvider.overrideWith(
        (ref) => customFuelUrl.isNotEmpty
            ? EdgeFuelPriceService(
                supabaseUrl: _supabaseUrl,
                supabaseAnonKey: _supabaseAnonKey,
                prefsStore: prefsStore,
                customFuelEndpointUrl: customFuelUrl,
                onRecordSnapshot: localStore.recordFuelSnapshot,
                httpClient: ref.watch(httpClientProvider),
              )
            : DirectMitecoFuelPriceService(
                prefsStore: prefsStore,
                httpClient: ref.watch(httpClientProvider),
                onRecordSnapshot: localStore.recordFuelSnapshot,
              ),
      ),
    ],
    child: const GasGroupApp(),
  );
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();

  if (_supabaseUrl.isEmpty || _supabaseAnonKey.isEmpty) {
    runApp(buildLocalGasGroupApp(prefs));
    return;
  }

  await Supabase.initialize(
    url: _supabaseUrl,
    publishableKey: _supabaseAnonKey,
  );

  runApp(
    ProviderScope(
      overrides: [
        localPrefsStoreProvider.overrideWithValue(LocalPrefsStore(prefs)),
      ],
      child: const GasGroupApp(),
    ),
  );
}

/// Developer-friendly Spanish setup screen shown when Supabase `--dart-define`
/// keys are omitted at compile/launch time.
class MissingSupabaseConfigApp extends StatelessWidget {
  const MissingSupabaseConfigApp({
    super.key,
    this.hasUrl = false,
    this.hasAnonKey = false,
  });

  final bool hasUrl;
  final bool hasAnonKey;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GasGroup · Configuración',
      debugShowCheckedModeBanner: false,
      theme: ThemeEngine.buildTheme(
        colorTheme: AppColorTheme.minimal,
        displayMode: AppDisplayMode.light,
        platformBrightness: Brightness.light,
      ),
      darkTheme: ThemeEngine.buildTheme(
        colorTheme: AppColorTheme.minimal,
        displayMode: AppDisplayMode.dark,
        platformBrightness: Brightness.dark,
      ),
      themeMode: ThemeMode.system,
      home: _MissingSupabaseConfigScreen(
        hasUrl: hasUrl,
        hasAnonKey: hasAnonKey,
      ),
    );
  }
}

class _MissingSupabaseConfigScreen extends StatelessWidget {
  const _MissingSupabaseConfigScreen({
    required this.hasUrl,
    required this.hasAnonKey,
  });

  final bool hasUrl;
  final bool hasAnonKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      CircleAvatar(
                        radius: 28,
                        backgroundColor: colorScheme.errorContainer,
                        child: Icon(
                          Icons.settings_input_component_rounded,
                          size: 28,
                          color: colorScheme.onErrorContainer,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Falta la configuración de Supabase',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Para arrancar GasGroup en desarrollo o compilación, '
                        'pasa las variables de entorno de tu proyecto Supabase mediante '
                        '`--dart-define`.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      _EnvStatusRow(
                        name: 'SUPABASE_URL',
                        isConfigured: hasUrl,
                      ),
                      const SizedBox(height: 8),
                      _EnvStatusRow(
                        name: 'SUPABASE_ANON_KEY',
                        isConfigured: hasAnonKey,
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const SelectableText(
                          'flutter run '
                          '--dart-define=SUPABASE_URL=https://tu-proyecto.supabase.co '
                          '--dart-define=SUPABASE_ANON_KEY=tu-clave-anon',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EnvStatusRow extends StatelessWidget {
  const _EnvStatusRow({
    required this.name,
    required this.isConfigured,
  });

  final String name;
  final bool isConfigured;

  @override
  Widget build(BuildContext context) {
    final ext = GasGroupThemeExtension.of(context);
    final statusColor = isConfigured ? ext.paidColor : ext.fuelUpColor;
    final statusText = isConfigured ? 'Configurada' : 'Pendiente';

    return Row(
      children: [
        Icon(
          isConfigured ? Icons.check_circle_rounded : Icons.error_outline_rounded,
          size: 18,
          color: statusColor,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            name,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Text(
          statusText,
          style: TextStyle(
            color: statusColor,
            fontWeight: FontWeight.w600,
            fontSize: 12,
          ),
        ),
      ],
    );
  }
}
