import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:telora/data/bcall_backend.dart';
import 'package:telora/data/local_database.dart';
import 'package:telora/data/session_store.dart';
import 'package:telora/domain/bcall_models.dart';
import 'package:telora/screens/home_screen.dart';
import 'package:telora/services/bcall_services.dart';
import 'package:telora/services/platform_protection.dart';
import 'package:telora/core/bcall_theme.dart';

import 'dart:io';

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  test(
    'refresh caches active alerts and a fetch failure preserves the cache',
    () async {
      final previous = FlutterError.onError;
      final reported = <FlutterErrorDetails>[];
      FlutterError.onError = reported.add;
      addTearDown(() => FlutterError.onError = previous);

      final cached = _alert('cached', 'Cached alert');
      final refreshed = _alert('active', 'Active alert');
      final database = _AlertDatabase()..alerts = [cached];
      final backend = _AlertBackend()..alerts = [refreshed];
      final services = _services(database, backend);

      expect(await services.cachedHomeAlerts(), [cached]);
      expect(await services.refreshHomeAlerts(), [refreshed]);
      expect(database.alerts, [refreshed]);

      backend.failure = StateError('offline');
      expect(await services.refreshHomeAlerts(), isNull);
      expect(await services.cachedHomeAlerts(), [refreshed]);
      expect(reported, hasLength(1));
      expect(reported.single.library, 'home alerts refresh');
    },
  );

  test(
    'version policy is cached and retained when the device goes offline',
    () async {
      final previous = FlutterError.onError;
      final reported = <FlutterErrorDetails>[];
      FlutterError.onError = reported.add;
      addTearDown(() => FlutterError.onError = previous);

      final policy = const AppVersionPolicy(
        platform: 'android',
        minimumBuild: 8,
        storeUrl: 'https://play.google.com/store/apps/details?id=com.bcall',
        updatedAt: null,
      );
      final database = _AlertDatabase();
      final backend = _AlertBackend()..versionPolicy = policy;
      final services = _services(database, backend);

      final refreshed = await services.refreshAppVersionPolicy('android');
      expect(refreshed?.platform, policy.platform);
      expect(refreshed?.minimumBuild, policy.minimumBuild);
      final cached = await services.cachedAppVersionPolicy('android');
      expect(cached?.platform, policy.platform);
      expect(cached?.minimumBuild, policy.minimumBuild);

      backend.failure = const SocketException('offline');
      final offline = await services.refreshAppVersionPolicy('android');
      expect(offline?.minimumBuild, policy.minimumBuild);
      expect(reported, hasLength(1));
      expect(reported.single.library, 'minimum app version refresh');

      backend.failure = null;
      backend.versionPolicy = const AppVersionPolicy(
        platform: 'android',
        minimumBuild: null,
        storeUrl: null,
        updatedAt: null,
      );
      final cleared = await services.refreshAppVersionPolicy('android');
      expect(cleared?.minimumBuild, isNull);
      expect(
        (await services.cachedAppVersionPolicy('android'))?.minimumBuild,
        isNull,
      );
    },
  );

  test(
    'language changes are cached offline and synced after reconnecting',
    () async {
      final previous = FlutterError.onError;
      FlutterError.onError = (_) {};
      addTearDown(() => FlutterError.onError = previous);

      final database = _AlertDatabase();
      final backend = _AlertBackend()
        ..failure = const SocketException('offline');
      final services = _services(database, backend);

      expect(await services.saveLanguagePreference('rw'), isFalse);
      expect(await services.cachedLanguagePreference(), 'rw');
      expect(database.settings['pending_language'], 'rw');

      backend.failure = null;
      await services.syncPendingLanguagePreference();
      expect(backend.savedSettings, {'language': 'rw'});
      expect(database.settings['pending_language'], '');
    },
  );

  testWidgets('home shows fetched alert cards and conditionally shows setup', (
    tester,
  ) async {
    final alert = _alert('momo', 'Stay alert to MoMo scams');
    await tester.pumpWidget(
      MaterialApp(
        theme: BCallTheme.light(),
        home: HomeScreen(homeAlerts: [alert], showSetupReminder: true),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(alert.title), findsOneWidget);
    expect(find.text(alert.body), findsOneWidget);
    expect(find.text('Complete setup'), findsOneWidget);
    expect(
      find.text(
        'Never share your PIN or approve a request you don’t recognize.',
      ),
      findsNothing,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: BCallTheme.light(),
        home: HomeScreen(homeAlerts: [alert], showSetupReminder: false),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(alert.title), findsOneWidget);
    expect(find.text('Complete setup'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
  });

  testWidgets('home hides an alert after its scheduled end time', (
    tester,
  ) async {
    final expiredAt = DateTime.now().toUtc().subtract(
      const Duration(minutes: 1),
    );
    final expired = HomeAlert(
      id: 'expired',
      title: 'Expired notice',
      body: 'This alert is no longer active.',
      severity: HomeAlertSeverity.warning,
      updatedAt: expiredAt,
      startsAt: expiredAt.subtract(const Duration(days: 1)),
      endsAt: expiredAt,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: BCallTheme.light(),
        home: HomeScreen(homeAlerts: [expired]),
      ),
    );

    expect(find.text(expired.title), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('home displays admin-authored alert in the selected language', (
    tester,
  ) async {
    final alert = HomeAlert(
      id: 'fr-alert',
      title: 'Service notice',
      body: 'English alert body.',
      titleFr: 'Avis de service',
      bodyFr: 'Message de service en français.',
      severity: HomeAlertSeverity.info,
      updatedAt: DateTime.now().toUtc(),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(homeAlerts: [alert], languageCode: 'fr'),
      ),
    );

    expect(find.text('Avis de service'), findsOneWidget);
    expect(find.text('Message de service en français.'), findsOneWidget);
    expect(find.text('Service notice'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

HomeAlert _alert(String id, String title) => HomeAlert(
  id: id,
  title: title,
  body: 'Admin-provided alert body.',
  severity: HomeAlertSeverity.warning,
  updatedAt: DateTime.utc(2026, 12, 4),
  startsAt: DateTime.utc(2026, 12, 1),
  endsAt: DateTime.utc(2026, 12, 10),
);

BCallServices _services(_AlertDatabase database, _AlertBackend backend) =>
    BCallServices(
      backend: backend,
      sessionStore: MemorySessionStore(),
      identityDatabase: database,
      protection: PlatformProtection(),
      notifications: BCallNotificationService(),
      initializeNative: false,
    );

class _AlertBackend extends FakeBCallBackend {
  List<HomeAlert> alerts = const [];
  AppVersionPolicy? versionPolicy;
  Object? failure;
  final Map<String, dynamic> savedSettings = {};

  @override
  Future<List<HomeAlert>> getHomeAlerts() async {
    final error = failure;
    if (error != null) throw error;
    return alerts;
  }

  @override
  Future<AppVersionPolicy?> getAppVersionPolicy(String platform) async {
    final error = failure;
    if (error != null) throw error;
    return versionPolicy;
  }

  @override
  Future<void> saveSettings(Map<String, dynamic> settings) async {
    final error = failure;
    if (error != null) throw error;
    savedSettings.addAll(settings);
  }
}

class _AlertDatabase implements IdentityDatabase {
  List<HomeAlert> alerts = const [];
  final Map<String, String> settings = {};

  @override
  Future<String?> getLocalSetting(String key) async => settings[key];

  @override
  Future<void> setLocalSetting(String key, String value) async {
    settings[key] = value;
  }

  @override
  Future<List<HomeAlert>> getHomeAlerts() async => alerts;

  @override
  Future<void> replaceHomeAlerts(List<HomeAlert> value) async {
    alerts = List.of(value);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
