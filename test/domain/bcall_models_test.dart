import 'package:flutter_test/flutter_test.dart';
import 'package:telora/domain/bcall_models.dart';

void main() {
  group('ContactSubmissionResult', () {
    test('parses server counts', () {
      final result = ContactSubmissionResult.fromJson({
        'submitted': 2,
        'alreadyIdentified': 1,
        'duplicatesRemoved': 3,
        'selfNumbersSkipped': 1,
      });

      expect(result.submitted, 2);
      expect(result.alreadyIdentified, 1);
      expect(result.duplicatesRemoved, 3);
      expect(result.selfNumbersSkipped, 1);
    });

    test('rejects missing or invalid count fields', () {
      expect(
        () => ContactSubmissionResult.fromJson({
          'submitted': 0,
          'alreadyIdentified': 0,
          'duplicatesRemoved': 0,
        }),
        throwsFormatException,
      );
    });
  });

  group('AppVersionPolicy', () {
    test(
      'requires an update only when the installed build is below minimum',
      () {
        final policy = AppVersionPolicy.fromJson({
          'platform': 'android',
          'minimumBuild': 12,
          'storeUrl': 'https://play.google.com/store/apps/details?id=com.bcall',
          'updatedAt': '2026-12-04T11:00:00Z',
        });

        expect(policy.requiresUpdate(11), isTrue);
        expect(policy.requiresUpdate(12), isFalse);
        expect(policy.requiresUpdate(13), isFalse);
      },
    );

    test('accepts an unconfigured platform policy', () {
      final policy = AppVersionPolicy.fromJson({
        'platform': 'ios',
        'minimumBuild': null,
        'storeUrl': null,
        'updatedAt': null,
      });

      expect(policy.requiresUpdate(1), isFalse);
    });

    test('rejects invalid build numbers and insecure store links', () {
      expect(
        () => AppVersionPolicy.fromJson({
          'platform': 'android',
          'minimumBuild': 0,
          'storeUrl': 'https://play.google.com',
        }),
        throwsFormatException,
      );
      expect(
        () => AppVersionPolicy.fromJson({
          'platform': 'android',
          'minimumBuild': 4,
          'storeUrl': 'http://play.google.com',
        }),
        throwsFormatException,
      );
      expect(
        () => AppVersionPolicy.fromJson({
          'platform': 'android',
          'minimumBuild': 4,
          'storeUrl': null,
        }),
        throwsFormatException,
      );
    });
  });

  group('HomeAlert.fromJson', () {
    test('parses an active alert contract', () {
      final alert = HomeAlert.fromJson({
        'id': 'alert-1',
        'title': 'Payment scam warning',
        'body': 'Do not share your PIN.',
        'severity': 'critical',
        'updatedAt': '2026-12-04T11:00:00Z',
      });

      expect(alert.id, 'alert-1');
      expect(alert.severity, HomeAlertSeverity.critical);
      expect(alert.updatedAt, DateTime.utc(2026, 12, 4, 11));
    });

    test('parses translations and falls back to English when missing', () {
      final alert = HomeAlert.fromJson({
        'id': 'alert-1',
        'title': 'Payment scam warning',
        'body': 'Do not share your PIN.',
        'titleRw': 'Itangazo ry’uburiganya',
        'bodyRw': 'Ntugatange umubare w’ibanga.',
        'bodyFr': 'Ne partagez pas votre code secret.',
        'severity': 'critical',
        'updatedAt': '2026-12-04T11:00:00Z',
      });

      expect(alert.localizedTitle('rw'), 'Itangazo ry’uburiganya');
      expect(alert.localizedBody('fr'), 'Ne partagez pas votre code secret.');
      expect(alert.localizedTitle('fr'), 'Payment scam warning');
      expect(alert.localizedBody('fr'), 'Ne partagez pas votre code secret.');
    });

    test('rejects unknown alert severity values', () {
      expect(
        () => HomeAlert.fromJson({
          'id': 'alert-1',
          'title': 'Warning',
          'body': 'Details',
          'severity': 'urgent',
          'updatedAt': '2026-12-04T11:00:00Z',
        }),
        throwsFormatException,
      );
    });
  });

  group('LookupResult.fromJson', () {
    test('parses the explicit not-found status', () {
      final result = LookupResult.fromJson({'status': 'not_found'});

      expect(result.status, LookupStatus.notFound);
      expect(result.identity, isNull);
    });

    test('rejects an unknown status instead of treating it as not found', () {
      expect(
        () => LookupResult.fromJson({'status': 'unexpected'}),
        throwsFormatException,
      );
    });

    test('requires identity data for identified results', () {
      expect(
        () => LookupResult.fromJson({'status': 'identified'}),
        throwsFormatException,
      );
    });

    test('does not accept identity data for pending results', () {
      expect(
        () => LookupResult.fromJson({
          'status': 'pending',
          'identity': {'phone': '+250780000001'},
        }),
        throwsFormatException,
      );
    });
  });
}
