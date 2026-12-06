import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    as flutter_localizations;
import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart' as cupertino_ui;

import 'core/app_locale.dart';
import 'core/bcall_theme.dart';
import 'core/theme_preference.dart';
import 'firebase_options.dart';
import 'screens/app_entry_screen.dart';
import 'services/bcall_services.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(const MainApp());
}

class MainApp extends StatefulWidget {
  const MainApp({super.key, this.services});

  final BCallServices? services;

  @override
  State<MainApp> createState() => _MainAppState();
}

class _MainAppState extends State<MainApp> {
  late final BCallServices _services =
      widget.services ?? BCallServices.fromConfig();
  late final ThemePreferenceController _themePreferenceController =
      ThemePreferenceController();
  late final AppLocaleController _appLocaleController = AppLocaleController();

  @override
  void initState() {
    super.initState();
    unawaited(_initializeServices());
  }

  Future<void> _initializeServices() async {
    try {
      await _services.initialize();
      _appLocaleController.setLanguageCode(
        await _services.cachedLanguagePreference(),
      );
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'BCall startup',
        ),
      );
    }
  }

  @override
  void dispose() {
    _themePreferenceController.dispose();
    _appLocaleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BCallServicesScope(
      services: _services,
      child: ThemePreferenceScope(
        controller: _themePreferenceController,
        child: AppLocaleScope(
          controller: _appLocaleController,
          child: AnimatedBuilder(
            animation: Listenable.merge([
              _themePreferenceController,
              _appLocaleController,
            ]),
            builder: (context, _) => MaterialApp(
              debugShowCheckedModeBanner: false,
              title: 'BCall',
              locale: _appLocaleController.locale,
              supportedLocales: const [
                Locale('en'),
                Locale('rw'),
                Locale('fr'),
              ],
              localizationsDelegates: const [
                kinyarwandaMaterialFallback,
                kinyarwandaWidgetsFallback,
                kinyarwandaCupertinoFallback,
                GlobalMaterialLocalizations.delegate,
                flutter_localizations.GlobalWidgetsLocalizations.delegate,
                cupertino_ui.GlobalCupertinoLocalizations.delegate,
              ],
              theme: BCallTheme.light(),
              darkTheme: BCallTheme.dark(),
              themeMode: _themePreferenceController.themeMode,
              home: BCallEntryScreen(services: _services),
            ),
          ),
        ),
      ),
    );
  }
}
