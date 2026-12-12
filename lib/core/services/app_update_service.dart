import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'app_update_platform.dart';

const String kAppVersion = String.fromEnvironment(
  'APP_VERSION',
  defaultValue: '1.2.0',
);
const String kAppBuildNumber = String.fromEnvironment(
  'APP_BUILD_NUMBER',
  defaultValue: '2',
);

String get kFormattedAppVersion => 'v$kAppVersion (Build $kAppBuildNumber)';

const String kDefaultVersionUrl = 'https://gasgroup-app.pages.dev/version.json';

enum AppUpdateStatus {
  idle,
  checking,
  upToDate,
  updateAvailable,
  updating,
  error,
}

class AppUpdateState {
  const AppUpdateState({
    this.status = AppUpdateStatus.idle,
    this.currentVersion = kAppVersion,
    this.currentBuild = kAppBuildNumber,
    this.remoteVersion,
    this.remoteBuild,
    this.lastCheckedAt,
    this.errorMessage,
  });

  final AppUpdateStatus status;
  final String currentVersion;
  final String currentBuild;
  final String? remoteVersion;
  final String? remoteBuild;
  final DateTime? lastCheckedAt;
  final String? errorMessage;

  String get currentDisplayLabel => 'v$currentVersion (Build $currentBuild)';

  String? get remoteDisplayLabel => remoteVersion == null
      ? null
      : remoteBuild == null || remoteBuild!.isEmpty
          ? 'v$remoteVersion'
          : 'v$remoteVersion (Build $remoteBuild)';

  AppUpdateState copyWith({
    AppUpdateStatus? status,
    String? currentVersion,
    String? currentBuild,
    String? remoteVersion,
    String? remoteBuild,
    DateTime? lastCheckedAt,
    String? errorMessage,
  }) {
    return AppUpdateState(
      status: status ?? this.status,
      currentVersion: currentVersion ?? this.currentVersion,
      currentBuild: currentBuild ?? this.currentBuild,
      remoteVersion: remoteVersion ?? this.remoteVersion,
      remoteBuild: remoteBuild ?? this.remoteBuild,
      lastCheckedAt: lastCheckedAt ?? this.lastCheckedAt,
      errorMessage: errorMessage,
    );
  }
}

class AppUpdateService {
  AppUpdateService({
    http.Client? httpClient,
    this._versionEndpoint,
    Future<bool> Function()? reloadCallback,
  })  : _httpClient = httpClient ?? http.Client(),
        _reloadCallback = reloadCallback ?? performWebCacheBustReload;

  final http.Client _httpClient;
  final String? _versionEndpoint;
  final Future<bool> Function() _reloadCallback;

  Uri _buildVersionUri(DateTime now) {
    final base = _versionEndpoint ?? (kIsWeb ? 'version.json' : kDefaultVersionUrl);
    final parsed = Uri.parse(base);
    final params = Map<String, String>.from(parsed.queryParameters)
      ..['t'] = now.millisecondsSinceEpoch.toString();
    return parsed.replace(queryParameters: params);
  }

  /// Compares semantic versions (`major.minor.patch`) and integer `build_number`.
  static bool isRemoteNewer({
    required String currentVersion,
    required String currentBuild,
    required String remoteVersion,
    required String remoteBuild,
  }) {
    final curParts = _parseVersionParts(currentVersion);
    final remParts = _parseVersionParts(remoteVersion);
    for (var i = 0; i < 3; i++) {
      if (remParts[i] > curParts[i]) return true;
      if (remParts[i] < curParts[i]) return false;
    }
    final curB = int.tryParse(currentBuild.trim()) ?? 0;
    final remB = int.tryParse(remoteBuild.trim()) ?? 0;
    return remB > curB;
  }

  static List<int> _parseVersionParts(String version) {
    final cleaned = version.split('+').first.trim();
    final raw = cleaned.split('.');
    return List<int>.generate(
      3,
      (i) => i < raw.length ? (int.tryParse(raw[i].trim()) ?? 0) : 0,
    );
  }

  Future<AppUpdateState> checkForUpdate({
    String currentVersion = kAppVersion,
    String currentBuild = kAppBuildNumber,
  }) async {
    final now = DateTime.now();
    try {
      final response = await _httpClient
          .get(
            _buildVersionUri(now),
            headers: const {
              'Cache-Control': 'no-cache, no-store, must-revalidate',
              'Pragma': 'no-cache',
            },
          )
          .timeout(const Duration(seconds: 8));

      if (response.statusCode != 200) {
        return AppUpdateState(
          status: AppUpdateStatus.error,
          currentVersion: currentVersion,
          currentBuild: currentBuild,
          lastCheckedAt: now,
          errorMessage: 'El servidor devolvió HTTP ${response.statusCode}.',
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        return AppUpdateState(
          status: AppUpdateStatus.error,
          currentVersion: currentVersion,
          currentBuild: currentBuild,
          lastCheckedAt: now,
          errorMessage: 'Respuesta de versión no válida.',
        );
      }

      final remoteVersion = (decoded['version'] as String? ?? '').trim();
      final remoteBuild = (decoded['build_number']?.toString() ?? '').trim();
      if (remoteVersion.isEmpty) {
        return AppUpdateState(
          status: AppUpdateStatus.error,
          currentVersion: currentVersion,
          currentBuild: currentBuild,
          lastCheckedAt: now,
          errorMessage: 'Falta el número de versión en version.json.',
        );
      }

      final newer = isRemoteNewer(
        currentVersion: currentVersion,
        currentBuild: currentBuild,
        remoteVersion: remoteVersion,
        remoteBuild: remoteBuild,
      );

      return AppUpdateState(
        status: newer ? AppUpdateStatus.updateAvailable : AppUpdateStatus.upToDate,
        currentVersion: currentVersion,
        currentBuild: currentBuild,
        remoteVersion: remoteVersion,
        remoteBuild: remoteBuild,
        lastCheckedAt: now,
      );
    } on TimeoutException {
      return AppUpdateState(
        status: AppUpdateStatus.error,
        currentVersion: currentVersion,
        currentBuild: currentBuild,
        lastCheckedAt: now,
        errorMessage: 'Tiempo de espera agotado al comprobar actualizaciones.',
      );
    } on Object {
      return AppUpdateState(
        status: AppUpdateStatus.error,
        currentVersion: currentVersion,
        currentBuild: currentBuild,
        lastCheckedAt: now,
        errorMessage: 'No se pudo conectar con el servidor de actualizaciones.',
      );
    }
  }

  Future<bool> applyUpdate() => _reloadCallback();
}
