import 'package:flutter_test/flutter_test.dart';
import 'package:telora/domain/bcall_models.dart';

void main() {
  test('caller labels identify businesses consistently across platforms', () {
    const identity = CallerIdentity(
      phone: '+250788123450',
      firstName: '',
      lastName: 'Kigali Market',
      prename: 'Retail',
      source: 'business',
      verified: true,
    );

    expect(
      formatCallerLabel(identity, CallerLabelPlatform.android),
      'Kigali Market',
    );
    expect(
      formatCallerLabel(identity, CallerLabelPlatform.ios),
      '✓ Kigali Market · Retail · Verified business',
    );
    expect(formatCallerSubtitle(identity), 'Retail');
  });

  test('personal caller labels retain both names', () {
    const identity = CallerIdentity(
      phone: '+250788123450',
      firstName: 'Aline',
      lastName: 'Mukamana',
      prename: 'Nurse',
      source: 'admin',
      verified: true,
    );

    expect(
      formatCallerLabel(identity, CallerLabelPlatform.android),
      'Aline Mukamana',
    );
    expect(
      formatCallerLabel(identity, CallerLabelPlatform.ios),
      '✓ Aline Mukamana · Nurse',
    );
  });
}
