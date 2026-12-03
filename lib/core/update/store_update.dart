import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Where this build gets its updates from. Only the stores' own mechanisms
/// are used: Play's in-app updates on Android, Apple's public lookup on iOS
/// and macOS. Everything else has no updates to offer.
enum UpdateSource { play, appStore, macAppStore, none }

UpdateSource updateSourceFor({
  required bool isWeb,
  required TargetPlatform platform,
}) {
  if (isWeb) return UpdateSource.none;
  return switch (platform) {
    TargetPlatform.android => UpdateSource.play,
    TargetPlatform.iOS => UpdateSource.appStore,
    TargetPlatform.macOS => UpdateSource.macAppStore,
    _ => UpdateSource.none,
  };
}

UpdateSource get currentUpdateSource =>
    updateSourceFor(isWeb: kIsWeb, platform: defaultTargetPlatform);

/// Compares dotted versions such as `1.4.0` and `1.10`: negative when [a]
/// is older, zero when equal, positive when newer. A build number (`+21`) or
/// pre-release tag (`-beta`) is ignored, missing parts count as 0 and
/// anything that isn't a number counts as 0.
int compareVersions(String a, String b) {
  List<int> parts(String v) => v
      .trim()
      .split(RegExp(r'[+\-\s]'))
      .first
      .split('.')
      .map((p) => int.tryParse(p) ?? 0)
      .toList();
  final x = parts(a);
  final y = parts(b);
  final n = x.length > y.length ? x.length : y.length;
  for (var i = 0; i < n; i++) {
    final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
    if (d != 0) return d.sign;
  }
  return 0;
}

/// A version on the App Store newer than the installed one.
class StoreRelease {
  final String version;

  /// The store page, as Apple's lookup gives it (`https://apps.apple.com/...`).
  final Uri storeUrl;

  const StoreRelease({required this.version, required this.storeUrl});

  /// The store page in the form that opens the store app directly:
  /// `itms-apps://` on iOS, `macappstore://` on macOS.
  Uri get storeAppUrl => switch (defaultTargetPlatform) {
    TargetPlatform.iOS => storeUrl.replace(scheme: 'itms-apps'),
    TargetPlatform.macOS => storeUrl.replace(scheme: 'macappstore'),
    _ => storeUrl,
  };
}

/// Fetches and decodes JSON; throws or returns null on any failure.
typedef FetchJson = Future<Object?> Function(Uri uri);

/// Asks Apple's public lookup whether the App Store (or Mac App Store) has a
/// newer version, and remembers a "Later" per version for [snoozeFor].
class AppleUpdateChecker {
  static const snoozeFor = Duration(days: 3);
  static const laterVersionKey = 'store_update_later_version';
  static const laterAtKey = 'store_update_later_at';

  final FetchJson fetchJson;
  final Future<String> Function() installedVersion;
  final Future<SharedPreferences> Function() prefs;
  final DateTime Function() now;
  final String bundleId;

  /// The Mac App Store record; the iOS one can carry a different version.
  final bool mac;

  AppleUpdateChecker({
    required this.fetchJson,
    required this.installedVersion,
    required this.prefs,
    DateTime Function()? now,
    this.bundleId = 'com.vecvel.salescheck',
    this.mac = false,
  }) : now = now ?? DateTime.now;

  /// The live checker for this device, or null where there is no App Store.
  static AppleUpdateChecker? forCurrentPlatform() {
    final source = currentUpdateSource;
    if (source != UpdateSource.appStore && source != UpdateSource.macAppStore) {
      return null;
    }
    return AppleUpdateChecker(
      fetchJson: fetchJsonWithTimeout,
      installedVersion: () async => (await PackageInfo.fromPlatform()).version,
      prefs: SharedPreferences.getInstance,
      mac: source == UpdateSource.macAppStore,
    );
  }

  Uri lookupUri({String? country}) => Uri.https('itunes.apple.com', '/lookup', {
    'bundleId': bundleId,
    'country': ?country,
    if (mac) 'entity': 'desktopSoftware',
  });

  /// The newer release to offer, or null when there is none, it was put off
  /// recently, or anything fails.
  Future<StoreRelease?> findUpdate() async {
    try {
      final release = await _lookup();
      if (release == null) return null;
      final installed = await installedVersion();
      if (compareVersions(release.version, installed) <= 0) return null;
      if (isSnoozed(await prefs(), release.version)) return null;
      return release;
    } catch (_) {
      return null;
    }
  }

  /// "Later": don't offer [version] again for [snoozeFor]. A newer version
  /// is still offered straight away.
  Future<void> snooze(String version) async {
    final p = await prefs();
    await p.setString(laterVersionKey, version);
    await p.setInt(laterAtKey, now().millisecondsSinceEpoch);
  }

  bool isSnoozed(SharedPreferences p, String version) {
    if (p.getString(laterVersionKey) != version) return false;
    final at = p.getInt(laterAtKey);
    if (at == null) return false;
    final since = now().difference(DateTime.fromMillisecondsSinceEpoch(at));
    return since >= Duration.zero && since < snoozeFor;
  }

  Future<StoreRelease?> _lookup() async {
    var results = _results(await fetchJson(lookupUri()));
    // Apps not sold in the US storefront only show up in their own country.
    if (results.isEmpty) {
      results = _results(await fetchJson(lookupUri(country: 'in')));
    }
    for (final r in results) {
      if (r is! Map) continue;
      final version = r['version'];
      final url = r['trackViewUrl'];
      if (version is! String || url is! String) continue;
      final uri = Uri.tryParse(url);
      if (uri == null || !uri.hasScheme) continue;
      return StoreRelease(version: version, storeUrl: uri);
    }
    return null;
  }

  static List<Object?> _results(Object? json) {
    if (json is Map && json['results'] is List) {
      return (json['results'] as List).cast<Object?>();
    }
    return const [];
  }
}

/// GETs [uri] and decodes the JSON body, giving up after a few seconds.
Future<Object?> fetchJsonWithTimeout(Uri uri) async {
  final response = await http.get(uri).timeout(const Duration(seconds: 6));
  if (response.statusCode != 200) return null;
  return jsonDecode(utf8.decode(response.bodyBytes));
}

/// What Play's in-app update check found.
enum PlayUpdateState {
  /// Nothing to do: up to date, not installed from Play, or an error.
  none,

  /// Play's own dialog was shown; the download runs in the background.
  started,

  /// A download is already running.
  downloading,

  /// Downloaded earlier and waiting for a restart to install.
  downloaded,
}

/// Play in-app updates (flexible flow) over the `salescheck/update` channel
/// that `MainActivity.kt` serves. Every failure reads as
/// [PlayUpdateState.none].
class PlayUpdates {
  final MethodChannel _channel;

  PlayUpdates({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('salescheck/update');

  /// Calls [onDownloaded] whenever Android reports a finished download.
  void listen(VoidCallback onDownloaded) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'downloaded') onDownloaded();
      return null;
    });
  }

  /// Checks Play and, when a flexible update is available, starts it.
  Future<PlayUpdateState> check() async {
    try {
      final answer = await _channel.invokeMethod<String>('check');
      return switch (answer) {
        'started' => PlayUpdateState.started,
        'downloading' => PlayUpdateState.downloading,
        'downloaded' => PlayUpdateState.downloaded,
        _ => PlayUpdateState.none,
      };
    } catch (_) {
      return PlayUpdateState.none;
    }
  }

  /// Installs the downloaded update; Android restarts the app.
  Future<void> complete() async {
    try {
      await _channel.invokeMethod<void>('complete');
    } catch (_) {}
  }
}
