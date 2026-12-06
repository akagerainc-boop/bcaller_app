enum LookupStatus { identified, pending, notFound }

enum PhotoStatus { none, uploaded, pendingReview, approved, rejected }

enum HomeAlertSeverity { info, warning, critical }

class AppVersionPolicy {
  const AppVersionPolicy({
    required this.platform,
    required this.minimumBuild,
    required this.storeUrl,
    required this.updatedAt,
  });

  final String platform;
  final int? minimumBuild;
  final String? storeUrl;
  final DateTime? updatedAt;

  bool requiresUpdate(int installedBuild) =>
      minimumBuild != null && installedBuild < minimumBuild!;

  factory AppVersionPolicy.fromJson(Map<String, dynamic> json) {
    final platform = json['platform'];
    final minimumBuild = json['minimumBuild'];
    final storeUrl = json['storeUrl'];
    final updatedAtValue = json['updatedAt'];
    final updatedAt = updatedAtValue == null
        ? null
        : DateTime.tryParse(updatedAtValue as String);
    final uri = storeUrl is String ? Uri.tryParse(storeUrl) : null;
    if ((platform != 'android' && platform != 'ios') ||
        (minimumBuild != null && (minimumBuild is! int || minimumBuild < 1)) ||
        (minimumBuild != null && storeUrl == null) ||
        (storeUrl != null &&
            (uri == null || uri.scheme != 'https' || uri.host.isEmpty)) ||
        (updatedAtValue != null && updatedAt == null)) {
      throw const FormatException('Invalid app version policy.');
    }
    return AppVersionPolicy(
      platform: platform as String,
      minimumBuild: minimumBuild as int?,
      storeUrl: storeUrl as String?,
      updatedAt: updatedAt,
    );
  }

  Map<String, Object?> toJson() => {
    'platform': platform,
    'minimumBuild': minimumBuild,
    'storeUrl': storeUrl,
    'updatedAt': updatedAt?.toIso8601String(),
  };
}

class HomeAlert {
  const HomeAlert({
    required this.id,
    required this.title,
    required this.body,
    required this.severity,
    required this.updatedAt,
    this.titleRw,
    this.bodyRw,
    this.titleFr,
    this.bodyFr,
    this.startsAt,
    this.endsAt,
  });

  final String id;
  final String title;
  final String body;
  final HomeAlertSeverity severity;
  final DateTime updatedAt;
  final String? titleRw;
  final String? bodyRw;
  final String? titleFr;
  final String? bodyFr;
  final DateTime? startsAt;
  final DateTime? endsAt;

  String localizedTitle(String language) => switch (language) {
    'rw' => titleRw ?? title,
    'fr' => titleFr ?? title,
    _ => title,
  };

  String localizedBody(String language) => switch (language) {
    'rw' => bodyRw ?? body,
    'fr' => bodyFr ?? body,
    _ => body,
  };

  bool isActiveAt(DateTime time) =>
      (startsAt == null || !startsAt!.isAfter(time)) &&
      (endsAt == null || endsAt!.isAfter(time));

  factory HomeAlert.fromJson(Map<String, dynamic> json) {
    final severity = switch (json['severity']) {
      'info' => HomeAlertSeverity.info,
      'warning' => HomeAlertSeverity.warning,
      'critical' => HomeAlertSeverity.critical,
      _ => throw const FormatException('Unknown home alert severity.'),
    };
    final updatedAt = DateTime.tryParse(json['updatedAt'] as String? ?? '');
    if (updatedAt == null) {
      throw const FormatException('Invalid home alert update time.');
    }
    final startsAtValue = json['startsAt'];
    final endsAtValue = json['endsAt'];
    final startsAt = startsAtValue == null
        ? null
        : DateTime.tryParse(startsAtValue as String);
    final endsAt = endsAtValue == null
        ? null
        : DateTime.tryParse(endsAtValue as String);
    if ((startsAtValue != null && startsAt == null) ||
        (endsAtValue != null && endsAt == null) ||
        (startsAt != null && endsAt != null && !endsAt.isAfter(startsAt))) {
      throw const FormatException('Invalid home alert schedule.');
    }
    final id = json['id'];
    final title = json['title'];
    final body = json['body'];
    final titleRw = json['titleRw'];
    final bodyRw = json['bodyRw'];
    final titleFr = json['titleFr'];
    final bodyFr = json['bodyFr'];
    if (id is! String ||
        id.isEmpty ||
        title is! String ||
        title.isEmpty ||
        body is! String ||
        body.isEmpty ||
        (titleRw != null && titleRw is! String) ||
        (bodyRw != null && bodyRw is! String) ||
        (titleFr != null && titleFr is! String) ||
        (bodyFr != null && bodyFr is! String)) {
      throw const FormatException('Invalid home alert content.');
    }
    return HomeAlert(
      id: id,
      title: title,
      body: body,
      severity: severity,
      updatedAt: updatedAt,
      titleRw: titleRw as String?,
      bodyRw: bodyRw as String?,
      titleFr: titleFr as String?,
      bodyFr: bodyFr as String?,
      startsAt: startsAt,
      endsAt: endsAt,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'body': body,
    'severity': severity.name,
    'updatedAt': updatedAt.toIso8601String(),
    'titleRw': titleRw,
    'bodyRw': bodyRw,
    'titleFr': titleFr,
    'bodyFr': bodyFr,
    'startsAt': startsAt?.toIso8601String(),
    'endsAt': endsAt?.toIso8601String(),
  };
}

class CallerIdentity {
  const CallerIdentity({
    required this.phone,
    required this.firstName,
    required this.lastName,
    required this.prename,
    this.photoUrl,
    this.photoRevision = 0,
    this.verified = true,
    this.source = 'admin',
  });

  final String phone;
  final String firstName;
  final String lastName;
  final String prename;
  final String? photoUrl;
  final int photoRevision;
  final bool verified;
  final String source;

  String get fullName => '$firstName $lastName'.trim();

  factory CallerIdentity.fromJson(Map<String, dynamic> json) => CallerIdentity(
    phone: json['phone'] as String? ?? json['phone_e164'] as String? ?? '',
    firstName:
        json['firstName'] as String? ?? json['first_name'] as String? ?? '',
    lastName: json['lastName'] as String? ?? json['last_name'] as String? ?? '',
    prename: json['prename'] as String? ?? '',
    photoUrl: json['photoUrl'] as String? ?? json['photo_url'] as String?,
    photoRevision: (json['photoRev'] as num? ?? json['photo_rev'] as num? ?? 0)
        .toInt(),
    verified: json['verified'] as bool? ?? json['isVerified'] as bool? ?? true,
    source: json['source'] as String? ?? 'admin',
  );

  Map<String, Object?> toJson() => {
    'phone': phone,
    'firstName': firstName,
    'lastName': lastName,
    'prename': prename,
    'photoUrl': photoUrl,
    'photoRev': photoRevision,
    'verified': verified,
    'source': source,
  };
}

enum CallerLabelPlatform { android, ios }

String formatCallerLabel(
  CallerIdentity identity,
  CallerLabelPlatform platform,
) {
  final name = identity.source == 'business'
      ? identity.lastName.trim()
      : identity.fullName;
  final details = identity.source == 'business'
      ? [identity.prename.trim(), 'Verified business']
      : [identity.prename.trim()];
  final label = platform == CallerLabelPlatform.ios
      ? [
          if (name.isNotEmpty) name,
          ...details.where((part) => part.isNotEmpty),
        ].join(' · ')
      : name;
  final displayName = label.isNotEmpty ? label : identity.phone;
  return platform == CallerLabelPlatform.ios && identity.verified
      ? '✓ $displayName'
      : displayName;
}

String formatCallerSubtitle(CallerIdentity identity) => identity.prename;

class LookupResult {
  const LookupResult({
    required this.status,
    this.identity,
    this.reportCount = 0,
    this.reportCategory,
    this.ticketId,
    this.retryAfterSec,
  });

  final LookupStatus status;
  final CallerIdentity? identity;
  final int reportCount;
  final String? reportCategory;
  final String? ticketId;
  final int? retryAfterSec;

  factory LookupResult.fromJson(Map<String, dynamic> json) {
    final status = switch (json['status']) {
      'identified' => LookupStatus.identified,
      'pending' => LookupStatus.pending,
      'not_found' => LookupStatus.notFound,
      _ => throw const FormatException('Unknown number lookup status.'),
    };
    final identityJson = json['identity'];
    if (identityJson != null &&
        (status != LookupStatus.identified ||
            identityJson is! Map<String, dynamic>)) {
      throw const FormatException(
        'Invalid identity in number lookup response.',
      );
    }
    if (status == LookupStatus.identified && identityJson == null) {
      throw const FormatException(
        'Identified lookup response is missing identity data.',
      );
    }
    return LookupResult(
      status: status,
      identity: identityJson is Map<String, dynamic>
          ? CallerIdentity.fromJson(identityJson)
          : null,
      reportCount: (json['risk']?['reports'] as num?)?.toInt() ?? 0,
      reportCategory: json['risk']?['category'] as String?,
      ticketId: json['ticketId'] as String?,
      retryAfterSec: (json['retryAfterSec'] as num?)?.toInt(),
    );
  }
}

class OtpChallenge {
  const OtpChallenge({
    required this.requestId,
    required this.resendAfterSec,
    required this.expiresInSec,
    this.channel = 'sms',
    this.demoCode,
  });

  final String requestId;
  final int resendAfterSec;
  final int expiresInSec;
  final String channel;
  final String? demoCode;

  factory OtpChallenge.fromJson(Map<String, dynamic> json) => OtpChallenge(
    requestId: json['requestId'] as String,
    resendAfterSec: (json['resendAfterSec'] as num?)?.toInt() ?? 60,
    expiresInSec: (json['expiresInSec'] as num?)?.toInt() ?? 300,
    channel: json['channel'] as String? ?? 'sms',
  );
}

class AuthSession {
  const AuthSession({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresInSec,
    required this.isNewUser,
    required this.profileComplete,
  });

  final String accessToken;
  final String refreshToken;
  final int expiresInSec;
  final bool isNewUser;
  final bool profileComplete;

  factory AuthSession.fromJson(Map<String, dynamic> json) => AuthSession(
    accessToken: json['accessToken'] as String,
    refreshToken: json['refreshToken'] as String,
    expiresInSec: (json['expiresInSec'] as num?)?.toInt() ?? 3600,
    isNewUser: json['isNewUser'] as bool? ?? false,
    profileComplete: json['profileComplete'] as bool? ?? false,
  );
}

class UserProfile {
  const UserProfile({
    required this.phone,
    this.firstName = '',
    this.lastName = '',
    this.prename = '',
    this.photoUrl,
    this.photoStatus = PhotoStatus.none,
    this.photoRejectReason,
    this.profileComplete = false,
    this.consentAcceptedAt,
  });

  final String phone;
  final String firstName;
  final String lastName;
  final String prename;
  final String? photoUrl;
  final PhotoStatus photoStatus;
  final String? photoRejectReason;
  final bool profileComplete;
  final DateTime? consentAcceptedAt;

  String get displayName =>
      [firstName, lastName].where((part) => part.isNotEmpty).join(' ');

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    final photo = json['photo'] as Map<String, dynamic>? ?? const {};
    return UserProfile(
      phone: json['phone'] as String? ?? '',
      firstName: json['firstName'] as String? ?? '',
      lastName: json['lastName'] as String? ?? '',
      prename: json['prename'] as String? ?? '',
      photoUrl: photo['url'] as String?,
      photoStatus: switch (photo['status']) {
        'uploaded' => PhotoStatus.uploaded,
        'pending_review' => PhotoStatus.pendingReview,
        'approved' => PhotoStatus.approved,
        'rejected' => PhotoStatus.rejected,
        _ => PhotoStatus.none,
      },
      photoRejectReason: photo['rejectReason'] as String?,
      profileComplete: json['profileComplete'] as bool? ?? false,
      consentAcceptedAt: DateTime.tryParse(
        json['consentAcceptedAt'] as String? ?? '',
      ),
    );
  }

  Map<String, Object?> toJson() => {
    'phone': phone,
    'firstName': firstName,
    'lastName': lastName,
    'prename': prename,
    'photo': {
      'url': photoUrl,
      'status': switch (photoStatus) {
        PhotoStatus.none => 'none',
        PhotoStatus.uploaded => 'uploaded',
        PhotoStatus.pendingReview => 'pending_review',
        PhotoStatus.approved => 'approved',
        PhotoStatus.rejected => 'rejected',
      },
      'rejectReason': photoRejectReason,
    },
    'profileComplete': profileComplete,
    'consentAcceptedAt': consentAcceptedAt?.toIso8601String(),
  };
}

class DirectoryListing {
  const DirectoryListing({
    required this.id,
    required this.name,
    required this.category,
    required this.location,
    required this.phone,
    this.hours = '',
    this.about = '',
    this.verified = false,
  });

  final String id;
  final String name;
  final String category;
  final String location;
  final String phone;
  final String hours;
  final String about;
  final bool verified;

  factory DirectoryListing.fromJson(Map<String, dynamic> json) =>
      DirectoryListing(
        id: json['id'] as String,
        name: json['name'] as String? ?? '',
        category: json['category'] as String? ?? '',
        location: json['location'] as String? ?? '',
        phone: json['phone'] as String? ?? '',
        hours: json['hours'] as String? ?? '',
        about: json['about'] as String? ?? '',
        verified: json['verified'] as bool? ?? false,
      );
}

class BusinessAnalytics {
  const BusinessAnalytics({required this.profileViews, required this.callTaps});
  final int profileViews;
  final List<int> callTaps;
}

class BusinessAccount {
  const BusinessAccount({
    required this.id,
    required this.name,
    required this.phone,
    required this.category,
    required this.location,
    required this.status,
    this.verified = false,
    this.rejectReason,
  });

  final String id;
  final String name;
  final String phone;
  final String category;
  final String location;
  final String status;
  final bool verified;
  final String? rejectReason;

  factory BusinessAccount.fromJson(Map<String, dynamic> json) =>
      BusinessAccount(
        id: json['businessId'] as String? ?? json['id'] as String? ?? '',
        name: json['name'] as String? ?? '',
        phone: json['phone'] as String? ?? '',
        category: json['category'] as String? ?? '',
        location: json['location'] as String? ?? '',
        status: json['status'] as String? ?? 'draft',
        verified:
            json['verified'] as bool? ??
            json['verifiedBadge'] as bool? ??
            false,
        rejectReason: json['rejectReason'] as String?,
      );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'phone': phone,
    'category': category,
    'location': location,
    'status': status,
    'verified': verified,
    'rejectReason': rejectReason,
  };
}

class ContactSubmissionResult {
  const ContactSubmissionResult({
    required this.submitted,
    required this.alreadyIdentified,
    required this.duplicatesRemoved,
    required this.selfNumbersSkipped,
  });

  final int submitted;
  final int alreadyIdentified;
  final int duplicatesRemoved;
  final int selfNumbersSkipped;

  factory ContactSubmissionResult.fromJson(Map<String, dynamic> json) {
    int readCount(String key) {
      final value = json[key];
      if (value is! int || value < 0) {
        throw FormatException(
          'Invalid contact submission response field: $key.',
        );
      }
      return value;
    }

    return ContactSubmissionResult(
      submitted: readCount('submitted'),
      alreadyIdentified: readCount('alreadyIdentified'),
      duplicatesRemoved: readCount('duplicatesRemoved'),
      selfNumbersSkipped: readCount('selfNumbersSkipped'),
    );
  }
}
