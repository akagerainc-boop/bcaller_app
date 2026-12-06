import 'package:flutter_test/flutter_test.dart';
import 'package:telora/core/app_strings.dart';

void main() {
  test('renders manually authored strings for supported locales', () {
    for (final (language, expected) in const [
      ('rw', 'Birakenewe kuvugurura'),
      ('fr', 'Mise à jour requise'),
      ('en', 'Update required'),
    ]) {
      expect(appTextForLanguage(language, 'Update required'), expected);
    }
  });
}
