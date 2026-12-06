import 'package:phone_numbers_parser/phone_numbers_parser.dart';

class PhoneNumberNormalizer {
  const PhoneNumberNormalizer();

  String normalize(String input, {IsoCode region = IsoCode.RW}) {
    final trimmed = input.trim();
    if (trimmed.isEmpty || RegExp(r'[*#]').hasMatch(trimmed)) {
      throw const FormatException('Enter a valid phone number.');
    }

    try {
      final digits = trimmed.replaceAll(RegExp(r'\D'), '');
      final nationalInput =
          region == IsoCode.RW &&
              !trimmed.startsWith('+') &&
              !trimmed.startsWith('00') &&
              digits.length == 9 &&
              !digits.startsWith('250')
          ? '0$digits'
          : trimmed;
      final parsed = PhoneNumber.parse(
        nationalInput,
        destinationCountry: region,
      );
      if (!parsed.isValid()) {
        throw const FormatException('Enter a valid phone number.');
      }
      return parsed.international;
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException('Enter a valid phone number.');
    }
  }
}
