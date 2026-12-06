import 'package:flutter_test/flutter_test.dart';
import 'package:telora/core/phone_normalizer.dart';

void main() {
  test('normalizes a nine-digit Rwandan mobile number entered without 0', () {
    expect(
      const PhoneNumberNormalizer().normalize('780123456'),
      '+250780123456',
    );
  });
}
