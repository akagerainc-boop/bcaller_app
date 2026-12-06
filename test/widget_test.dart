import 'dart:io';

import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:internet_connection_checker_plus/internet_connection_checker_plus.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:telora/data/bcall_backend.dart';
import 'package:telora/data/local_database.dart';
import 'package:telora/data/session_store.dart';
import 'package:telora/domain/bcall_models.dart';
import 'package:telora/main.dart' as app;
import 'package:telora/screens/app_shell.dart';
import 'package:telora/screens/business_dashboard_screen.dart';
import 'package:telora/screens/business_directory_screen.dart';
import 'package:telora/screens/my_profile_screen.dart';
import 'package:telora/screens/recent_calls_screen.dart';
import 'package:telora/services/bcall_services.dart';
import 'package:telora/services/platform_protection.dart';
import 'package:telora/widgets/call_now_panel.dart';
import 'package:telora/widgets/connection_status_indicator.dart';

Finder _findTimeGreeting() {
  final hour = DateTime.now().hour;
  final greeting = hour < 12
      ? 'Good morning'
      : hour < 17
      ? 'Good afternoon'
      : 'Good evening';
  return find.text(greeting);
}

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  testWidgets('onboarding connects welcome, number, and verification screens', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(app.MainApp(services: _testServices()));
    await tester.pumpAndSettle();

    expect(find.text('Get started'), findsOneWidget);
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    expect(find.text('Phone number'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '780123456');
    await tester.pump();
    await tester.tap(find.text('Send verification code'));
    await tester.pumpAndSettle();

    expect(find.textContaining('+250780123456.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '123456');
    await tester.pump();
    await tester.tap(find.text('Verify & continue'));
    await tester.pumpAndSettle();

    if (find.text('Not now').evaluate().isNotEmpty) {
      await tester.ensureVisible(find.text('Not now'));
      await tester.tap(find.text('Not now'));
    } else if (find.text('I’ve enabled BCall').evaluate().isNotEmpty) {
      await tester.ensureVisible(find.text('I’ve enabled BCall'));
      await tester.tap(find.text('I’ve enabled BCall'));
    } else {
      await tester.ensureVisible(find.text('Continue'));
      await tester.tap(find.text('Continue'));
    }
    await tester.pumpAndSettle();

    expect(find.text('04 / 04 · MAKE IT YOURS'), findsOneWidget);
    expect(find.text('First name'), findsNothing);
    expect(find.text('Last name'), findsNothing);
    await tester.enterText(find.byType(TextField), 'Nurse');
    await tester.pump();
    await tester.ensureVisible(find.byType(Checkbox));
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.tap(find.text('Finish setup'));
    await tester.pumpAndSettle();

    expect(find.text('One more thing'), findsOneWidget);
    await tester.tap(find.text('Skip for now'));
    await tester.pumpAndSettle();
    expect(_findTimeGreeting(), findsOneWidget);
    expect(find.textContaining('Nurse'), findsNothing);
    expect(
      (await SharedPreferences.getInstance()).getString(
        'bcall_profile_prename',
      ),
      'Nurse',
    );

    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).last, const Offset(0, -180));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Appearance'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).last, const Offset(0, -180));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark'));
    await tester.pump();
    await tester.tap(find.text('Save preferences'));
    await tester.pumpAndSettle();

    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.dark,
    );
    expect(
      (await SharedPreferences.getInstance()).getString('theme_mode'),
      'dark',
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pumpWidget(app.MainApp(services: _testServices()));
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.dark,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('dashboard without business data shows an honest empty state', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: BusinessDashboardScreen()));

    await tester.pumpAndSettle();

    expect(find.text('Business analytics are not available.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('home greeting uses the time of day instead of profile names', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({'bcall_profile_prename': 'Aline'});
    await tester.pumpWidget(
      MaterialApp(
        home: AppShell(userName: 'Alex', services: _testServices()),
      ),
    );
    await tester.pumpAndSettle();

    expect(_findTimeGreeting(), findsOneWidget);
    expect(find.textContaining('Aline'), findsNothing);
    expect(find.textContaining('Alex'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('My business opens its saved dashboard and review status', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final services = _testServices();
    await services.saveBusinessAccount(
      const BusinessAccount(
        id: 'business-1',
        name: 'Kigali Market',
        phone: '+250788123456',
        category: 'Retail',
        location: 'Kigali',
        status: 'under_review',
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: MyProfileScreen(
          services: services,
          hasInternetAccess: () async => false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('My business'));
    await tester.pumpAndSettle();

    expect(
      find.text('Your business documents are waiting for admin confirmation.'),
      findsOneWidget,
    );
    expect(
      find.text(
        'An admin must approve your business before the verified badge appears.',
      ),
      findsOneWidget,
    );
    expect(find.text('Verified business'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('business dashboard back returns to the home tab', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final services = _testServices();
    await services.saveBusinessAccount(
      const BusinessAccount(
        id: 'business-1',
        name: 'Kigali Market',
        phone: '+250788123456',
        category: 'Retail',
        location: 'Kigali',
        status: 'under_review',
      ),
    );
    await tester.pumpWidget(MaterialApp(home: AppShell(services: services)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    await tester.drag(
      find.descendant(
        of: find.byType(MyProfileScreen),
        matching: find.byType(ListView),
      ),
      const Offset(0, -500),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('My business'));
    await tester.pumpAndSettle();
    expect(
      find.text('Your business documents are waiting for admin confirmation.'),
      findsOneWidget,
    );

    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();

    expect(find.text('Search a number'), findsOneWidget);
    expect(
      find.text('Your business documents are waiting for admin confirmation.'),
      findsNothing,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('business owner sees approval after refreshing status', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MaterialApp(
        home: BusinessDashboardScreen(
          business: const BusinessAccount(
            id: 'business-1',
            name: 'Kigali Market',
            phone: '+250788123456',
            category: 'Retail',
            location: 'Kigali',
            status: 'under_review',
          ),
          services: _testServices(backend: _ApprovedBusinessBackend()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Refresh application status'));
    await tester.pumpAndSettle();

    expect(
      find.text('Your business is approved and verified.'),
      findsOneWidget,
    );
    expect(find.text('Verified business'), findsOneWidget);
  });

  testWidgets('business badge appears only after admin approval', (
    WidgetTester tester,
  ) async {
    const pendingBusiness = BusinessAccount(
      id: 'business-1',
      name: 'Kigali Market',
      phone: '+250788123456',
      category: 'Retail',
      location: 'Kigali',
      status: 'under_review',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: BusinessDashboardScreen(
          business: pendingBusiness,
          services: _testServices(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Your business documents are waiting for admin confirmation.'),
      findsOneWidget,
    );
    expect(
      find.text(
        'An admin must approve your business before the verified badge appears.',
      ),
      findsOneWidget,
    );
    expect(find.text('Verified business'), findsNothing);
    expect(find.text('Upload another document'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('directory loads listings directly from the backend', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: BusinessDirectoryScreen(services: _testServices())),
    );
    await tester.pumpAndSettle();

    expect(find.text('Kivu Clinic'), findsOneWidget);
    expect(find.text('You are offline'), findsNothing);
  });

  testWidgets('directory retries a network failure before showing offline', (
    WidgetTester tester,
  ) async {
    final backend = _FailingDirectoryBackend();
    await tester.pumpWidget(
      MaterialApp(
        home: BusinessDirectoryScreen(
          services: _testServices(backend: backend),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(backend.searchAttempts, 2);
    expect(find.text('You are offline'), findsOneWidget);
    expect(find.textContaining('Could not load businesses'), findsNothing);
  });

  testWidgets(
    'profile loads successfully without trusting a false offline check',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(
        MaterialApp(
          home: MyProfileScreen(
            services: _testServices(),
            hasInternetAccess: () async => false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('You are offline'), findsNothing);
      expect(find.text('YOUR PRIVATE PROFILE'), findsOneWidget);
    },
  );

  testWidgets('profile retries network failures before showing offline', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final backend = _FailingProfileBackend();
    await tester.pumpWidget(
      MaterialApp(
        home: MyProfileScreen(
          services: _testServices(backend: backend),
          hasInternetAccess: () async => true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(backend.profileAttempts, 2);
    expect(find.text('You are offline'), findsOneWidget);
  });

  testWidgets('a restored session opens directly on the home tab', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final services = _testServices();
    await services.startSession('access-token', 'refresh-token');

    await tester.pumpWidget(app.MainApp(services: services));
    await tester.pumpAndSettle();

    expect(find.text('Get started'), findsNothing);
    expect(find.text('Finish setup'), findsNothing);
    expect(find.text('Home'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('connection indicator shows online and offline states', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: ConnectionStatusIndicator(status: InternetStatus.connected),
      ),
    );
    expect(find.text('Online'), findsOneWidget);
    expect(find.byIcon(Icons.cloud_done_outlined), findsOneWidget);
    await tester.pumpAndSettle();

    await tester.pumpWidget(
      const MaterialApp(
        home: ConnectionStatusIndicator(status: InternetStatus.disconnected),
      ),
    );
    expect(find.text('Offline'), findsOneWidget);
    expect(find.byIcon(Icons.cloud_off_outlined), findsOneWidget);
    await tester.pumpAndSettle();
  });

  testWidgets('call panel keypad supports entry and backspace', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var expanded = false;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) => Scaffold(
            bottomNavigationBar: CallNowPanel(
              expanded: expanded,
              onExpandedChanged: (value) => setState(() => expanded = value),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Call Now'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2').first);
    await tester.tap(find.text('0').first);
    await tester.pump();
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('call-now-number'))).data,
      '20',
    );

    await tester.tap(find.byKey(const ValueKey('call-now-backspace')));
    await tester.pump();
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('call-now-number'))).data,
      '2',
    );

    await tester.tap(find.text('Call Now'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('call-now-number')), findsNothing);
  });

  testWidgets('app shell collapses dialer on tab switch and system back', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(home: AppShell()));
    await tester.tap(find.text('Call Now'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('call-now-number')), findsOneWidget);

    await tester.tap(find.text('Calls'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('call-now-number')), findsNothing);

    await tester.tap(find.text('Call Now'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('call-now-number')), findsNothing);

    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Call Now'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('call-now-number')), findsOneWidget);

    await tester.drag(find.byType(ListView).first, const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('call-now-number')), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
  });

  testWidgets('app shell hides bottom controls while keyboard is open', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(home: AppShell()));
    expect(find.text('Call Now'), findsOneWidget);

    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pump();
    expect(find.text('Call Now'), findsNothing);
    expect(find.text('Calls'), findsNothing);

    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pump();
    expect(find.text('Call Now'), findsOneWidget);
    expect(find.text('Calls'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
  });

  testWidgets('Calls screen has searchable contacts that can be dialed', (
    WidgetTester tester,
  ) async {
    final calledNumbers = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RecentCallsScreen(
            loadContacts: () async => const [
              Contact(
                id: 'ada',
                displayName: 'Ada Lovelace',
                phones: [Phone(number: '+250780000001')],
              ),
              Contact(
                id: 'grace',
                displayName: 'Grace Hopper',
                phones: [Phone(number: '+250780000002')],
              ),
            ],
            onCallContact: (number) async => calledNumbers.add(number),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Contacts'));
    await tester.pumpAndSettle();
    expect(find.text('Ada Lovelace'), findsOneWidget);
    expect(find.text('Grace Hopper'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('contacts-search')),
      'Ada',
    );
    await tester.pumpAndSettle();
    expect(find.text('Ada Lovelace'), findsOneWidget);
    expect(find.text('Grace Hopper'), findsNothing);

    await tester.tap(find.textContaining('+250780000001'));
    await tester.pump();
    expect(calledNumbers, ['+250780000001']);
  });

  testWidgets('iPhone contacts tab does not expose call history', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RecentCallsScreen(
            contactsOnly: true,
            loadContacts: () async => const [],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Contacts'), findsOneWidget);
    expect(find.text('All calls'), findsNothing);
    expect(find.text('Missed'), findsNothing);
    expect(find.text('Call history'), findsNothing);
  });

  testWidgets('missing contacts plugin shows restart guidance', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RecentCallsScreen(
            loadContacts: () async =>
                throw MissingPluginException('Contacts plugin not registered'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Contacts'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Fully stop and restart the app'),
      findsOneWidget,
    );
  });
}

BCallServices _testServices({BCallBackend? backend}) => BCallServices(
  backend: backend ?? FakeBCallBackend(),
  sessionStore: MemorySessionStore(),
  identityDatabase: _MemoryIdentityDatabase(),
  protection: PlatformProtection(),
  notifications: BCallNotificationService(),
  initializeNative: false,
);

class _FailingDirectoryBackend extends FakeBCallBackend {
  int searchAttempts = 0;

  @override
  Future<List<DirectoryListing>> searchDirectory({
    String query = '',
    String category = '',
    int page = 1,
  }) async {
    searchAttempts++;
    throw const SocketException('directory unavailable');
  }
}

class _FailingProfileBackend extends FakeBCallBackend {
  int profileAttempts = 0;

  @override
  Future<UserProfile> getProfile() async {
    profileAttempts++;
    throw const SocketException('profile unavailable');
  }
}

class _ApprovedBusinessBackend extends FakeBCallBackend {
  @override
  Future<BusinessAccount> getBusiness(String businessId) async =>
      const BusinessAccount(
        id: 'business-1',
        name: 'Kigali Market',
        phone: '+250788123456',
        category: 'Retail',
        location: 'Kigali',
        status: 'approved',
        verified: true,
      );
}

class _MemoryIdentityDatabase implements IdentityDatabase {
  final Map<String, String> _settings = {};

  @override
  Future<String?> getLocalSetting(String key) async => _settings[key];

  @override
  Future<void> setLocalSetting(String key, String value) async {
    _settings[key] = value;
  }

  @override
  Future<List<RecentLookupEntry>> getRecentLookups({int limit = 5}) async =>
      const [];

  @override
  Future<List<HomeAlert>> getHomeAlerts() async => const [];

  @override
  Future<void> replaceHomeAlerts(List<HomeAlert> alerts) async {}

  @override
  Future<List<CallHistoryEntry>> getCallHistory({
    bool missedOnly = false,
  }) async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
