import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart' as cupertino_ui;

import 'package:flutter_localizations/flutter_localizations.dart'
    as flutter_localizations;

class AppLocaleController extends ChangeNotifier {
  Locale _locale = const Locale('en');

  Locale get locale => _locale;
  String get languageCode => _locale.languageCode;

  void setLanguageCode(String languageCode) {
    if (!const {'en', 'rw', 'fr'}.contains(languageCode)) {
      throw ArgumentError.value(languageCode, 'languageCode');
    }
    if (_locale.languageCode == languageCode) return;
    _locale = Locale(languageCode);
    notifyListeners();
  }
}

class AppLocaleScope extends InheritedNotifier<AppLocaleController> {
  const AppLocaleScope({
    required AppLocaleController controller,
    required super.child,
    super.key,
  }) : super(notifier: controller);

  static AppLocaleController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppLocaleScope>()?.notifier;
}

class KinyarwandaEnglishFallbackDelegate<T> extends LocalizationsDelegate<T> {
  const KinyarwandaEnglishFallbackDelegate(this.delegate);

  final LocalizationsDelegate<T> delegate;

  @override
  bool isSupported(Locale locale) => locale.languageCode == 'rw';

  @override
  Future<T> load(Locale locale) => delegate.load(const Locale('en'));

  @override
  bool shouldReload(KinyarwandaEnglishFallbackDelegate<T> old) => false;
}

const kinyarwandaMaterialFallback =
    KinyarwandaEnglishFallbackDelegate<MaterialLocalizations>(
      GlobalMaterialLocalizations.delegate,
    );

const kinyarwandaWidgetsFallback =
    KinyarwandaEnglishFallbackDelegate<WidgetsLocalizations>(
      flutter_localizations.GlobalWidgetsLocalizations.delegate,
    );

const kinyarwandaCupertinoFallback =
    KinyarwandaEnglishFallbackDelegate<cupertino_ui.CupertinoLocalizations>(
      cupertino_ui.GlobalCupertinoLocalizations.delegate,
    );
