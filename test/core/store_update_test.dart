import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vecvel_daily_sales/core/update/store_update.dart';

Map<String, Object?> _lookup(List<Map<String, Object?>> results) => {
  'resultCount': results.length,
  'results': results,
};

Map<String, Object?> _app(String version) => {
  'version': version,
  'trackViewUrl': 'https://apps.apple.com/us/app/salescheck/id6795532886?uo=4',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('compareVersions', () {
    test('orders by each number, not as text', () {
      expect(compareVersions('1.10.0', '1.9.0'), greaterThan(0));
      expect(compareVersions('1.4.0', '1.4.1'), lessThan(0));
      expect(compareVersions('2.0', '1.99.99'), greaterThan(0));
    });

    test('treats missing parts as zero', () {
      expect(compareVersions('1.4', '1.4.0'), 0);
      expect(compareVersions('1.4.0.1', '1.4'), greaterThan(0));
    });

    test('ignores build numbers and pre-release tags', () {
      expect(compareVersions('1.4.0+21', '1.4.0'), 0);
      expect(compareVersions('1.4.0', '1.4.0+22'), 0);
      expect(compareVersions('1.5.0-beta', '1.4.9'), greaterThan(0));
    });

    test('reads junk as zero instead of throwing', () {
      expect(compareVersions('', '0'), 0);
      expect(compareVersions('abc', '0.0.1'), lessThan(0));
      expect(compareVersions(' 1.2.3 ', '1.2.3'), 0);
    });
  });

  group('updateSourceFor', () {
    test('maps each platform to its store', () {
      expect(
        updateSourceFor(isWeb: false, platform: TargetPlatform.android),
        UpdateSource.play,
      );
      expect(
        updateSourceFor(isWeb: false, platform: TargetPlatform.iOS),
        UpdateSource.appStore,
      );
      expect(
        updateSourceFor(isWeb: false, platform: TargetPlatform.macOS),
        UpdateSource.macAppStore,
      );
      for (final p in [
        TargetPlatform.windows,
        TargetPlatform.linux,
        TargetPlatform.fuchsia,
      ]) {
        expect(updateSourceFor(isWeb: false, platform: p), UpdateSource.none);
      }
      expect(
        updateSourceFor(isWeb: true, platform: TargetPlatform.android),
        UpdateSource.none,
      );
    });
  });

  group('AppleUpdateChecker', () {
    late DateTime clock;
    late List<Uri> fetched;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      clock = DateTime(2026, 12, 2, 10);
      fetched = [];
    });

    AppleUpdateChecker checker({
      required Object? Function(Uri uri) respond,
      String installed = '1.4.0',
      bool mac = false,
    }) => AppleUpdateChecker(
      fetchJson: (uri) async {
        fetched.add(uri);
        return respond(uri);
      },
      installedVersion: () async => installed,
      prefs: SharedPreferences.getInstance,
      now: () => clock,
      mac: mac,
    );

    test('offers a newer store version', () async {
      final c = checker(respond: (_) => _lookup([_app('1.5.0')]));
      final release = await c.findUpdate();
      expect(release?.version, '1.5.0');
      expect(release?.storeUrl.host, 'apps.apple.com');
      expect(fetched.single.queryParameters, {
        'bundleId': 'com.vecvel.salescheck',
      });
    });

    test('offers nothing when the store is the same or older', () async {
      expect(
        await checker(respond: (_) => _lookup([_app('1.4.0')])).findUpdate(),
        isNull,
      );
      expect(
        await checker(respond: (_) => _lookup([_app('1.3.9')])).findUpdate(),
        isNull,
      );
    });

    test(
      'asks the Indian storefront only when the first lookup is empty',
      () async {
        final c = checker(
          respond: (uri) => uri.queryParameters['country'] == 'in'
              ? _lookup([_app('1.5.0')])
              : _lookup([]),
        );
        expect((await c.findUpdate())?.version, '1.5.0');
        expect(fetched, hasLength(2));
        expect(fetched.last.queryParameters['country'], 'in');

        fetched.clear();
        await checker(respond: (_) => _lookup([_app('1.5.0')])).findUpdate();
        expect(fetched, hasLength(1));
      },
    );

    test('looks up the Mac record on macOS', () async {
      final c = checker(respond: (_) => _lookup([_app('1.5.0')]), mac: true);
      await c.findUpdate();
      expect(fetched.single.queryParameters['entity'], 'desktopSoftware');
    });

    test('stays quiet on network errors and odd responses', () async {
      expect(
        await checker(respond: (_) => throw Exception('offline')).findUpdate(),
        isNull,
      );
      expect(await checker(respond: (_) => null).findUpdate(), isNull);
      expect(await checker(respond: (_) => 'nope').findUpdate(), isNull);
      expect(
        await checker(
          respond: (_) => _lookup([
            {'version': 2},
          ]),
        ).findUpdate(),
        isNull,
      );
    });

    test('"Later" hides that version for three days', () async {
      final c = checker(respond: (_) => _lookup([_app('1.5.0')]));
      await c.snooze('1.5.0');
      expect(await c.findUpdate(), isNull);

      clock = clock.add(const Duration(days: 2, hours: 23));
      expect(await c.findUpdate(), isNull);

      clock = clock.add(const Duration(hours: 1));
      expect((await c.findUpdate())?.version, '1.5.0');
    });

    test('"Later" on one version does not hide a newer one', () async {
      final c = checker(respond: (_) => _lookup([_app('1.6.0')]));
      await c.snooze('1.5.0');
      expect((await c.findUpdate())?.version, '1.6.0');
    });

    test('a clock moved backwards does not snooze forever', () async {
      final c = checker(respond: (_) => _lookup([_app('1.5.0')]));
      await c.snooze('1.5.0');
      clock = clock.subtract(const Duration(days: 30));
      expect((await c.findUpdate())?.version, '1.5.0');
    });
  });

  group('PlayUpdates', () {
    const channel = MethodChannel('salescheck/update');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    test('maps the Android answers', () async {
      for (final entry in {
        'started': PlayUpdateState.started,
        'downloading': PlayUpdateState.downloading,
        'downloaded': PlayUpdateState.downloaded,
        'none': PlayUpdateState.none,
        'something new': PlayUpdateState.none,
      }.entries) {
        messenger.setMockMethodCallHandler(channel, (call) async {
          expect(call.method, 'check');
          return entry.key;
        });
        expect(await PlayUpdates().check(), entry.value);
      }
    });

    test('reads a missing channel or an error as nothing to do', () async {
      expect(await PlayUpdates().check(), PlayUpdateState.none);
      messenger.setMockMethodCallHandler(
        channel,
        (_) async => throw PlatformException(code: 'boom'),
      );
      expect(await PlayUpdates().check(), PlayUpdateState.none);
      await PlayUpdates().complete();
    });
  });
}
