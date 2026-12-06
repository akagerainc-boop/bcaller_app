import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ThemePreferenceController extends ChangeNotifier {
  static const _preferenceKey = 'theme_mode';

  ThemeMode _themeMode = ThemeMode.system;
  int _revision = 0;

  ThemeMode get themeMode => _themeMode;

  ThemePreferenceController() {
    unawaited(_load());
  }

  Future<void> _load() async {
    final revision = _revision;
    try {
      final preferences = await SharedPreferences.getInstance();
      if (revision != _revision) return;

      _themeMode = switch (preferences.getString(_preferenceKey)) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };
      notifyListeners();
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'theme preference loading',
        ),
      );
    }
  }

  void setThemeMode(ThemeMode themeMode) {
    if (_themeMode == themeMode) return;

    _revision++;
    _themeMode = themeMode;
    notifyListeners();
    unawaited(_save(themeMode));
  }

  Future<void> _save(ThemeMode themeMode) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final saved = await preferences.setString(_preferenceKey, themeMode.name);
      if (!saved) {
        throw StateError('Unable to persist the selected theme mode.');
      }
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'theme preference saving',
        ),
      );
    }
  }
}

class ThemePreferenceScope
    extends InheritedNotifier<ThemePreferenceController> {
  const ThemePreferenceScope({
    super.key,
    required ThemePreferenceController controller,
    required super.child,
  }) : super(notifier: controller);

  static ThemePreferenceController of(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<ThemePreferenceScope>();
    if (scope == null) {
      throw FlutterError('ThemePreferenceScope is missing from this context.');
    }
    return scope.notifier!;
  }
}
