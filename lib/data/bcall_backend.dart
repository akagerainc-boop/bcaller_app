import 'dart:async';
import 'dart:convert';

import 'dart:io';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/app_config.dart';
import '../domain/bcall_models.dart';
import 'api_client.dart' show ApiClient;

abstract interface class BCallBackend {
  bool get isMock;

  Future<OtpChallenge> requestOtp(String phone);
  Future<AuthSession> verifyOtp(String requestId, String code);
  Future<void> logout(String refreshToken);
  Future<void> registerPushToken(String token, String platform);
  Future<void> unregisterPushToken(String token, String platform);
  Future<List<HomeAlert>> getHomeAlerts();
  Future<AppVersionPolicy?> getAppVersionPolicy(String platform);
  Future<UserProfile> getProfile();
  Future<UserProfile> uploadPhoto(
    File image, {
    ProgressCallback? onSendProgress,
  });
  Future<void> deletePhoto();
  Future<LookupResult> lookupNumber(String e164);
  Future<LookupResult> enqueuePendingNumber(
    String e164,
    DateTime callReceivedAt, {
    String? prename,
    bool emergency = false,
  });
  Future<LookupResult> pollPendingNumber(String ticketId);
  Future<ContactSubmissionResult> submitContacts(
    List<String> phones,
    String platform, {
    bool emergency = false,
  });
  Future<List<DirectoryListing>> searchDirectory({
    String query,
    String category,
    int page,
  });
  Future<DirectoryListing> getDirectoryListing(String id);
  Future<String> submitReport({
    required String phone,
    required String category,
    String? note,
    File? image,
    File? audio,
  });
  Future<BusinessAccount> createBusiness({
    required String name,
    required String phone,
    required String category,
    required String location,
  });
  Future<OtpChallenge> requestBusinessOtp(String businessId);
  Future<BusinessAccount> verifyBusinessOtp({
    required String businessId,
    required String requestId,
    required String code,
  });
  Future<BusinessAccount> getBusiness(String businessId);
  Future<BusinessAccount> uploadBusinessEvidence(
    String businessId,
    File evidence, {
    ProgressCallback? onSendProgress,
  });
  Future<BusinessAnalytics> getBusinessAnalytics(String businessId);
  Future<Map<String, dynamic>> getSettings();
  Future<void> saveSettings(Map<String, dynamic> settings);
  Future<String> requestAccountDeletion(String otpRequestId, String code);
  Future<String> getAccountDeletionStatus(String deletionId);
  Future<void> deleteAccount();
}

class RemoteBCallBackend implements BCallBackend {
  RemoteBCallBackend(this._client);

  final ApiClient _client;

  @override
  bool get isMock => false;

  @override
  Future<OtpChallenge> requestOtp(String phone) async {
    final response = await _client.dio.post<Map<String, dynamic>>(
      _client.path('auth/otp/request'),
      data: {'phone': phone, 'deviceId': 'bcall-mobile'},
    );
    return OtpChallenge.fromJson(_requireData(response.data));
  }

  @override
  Future<AuthSession> verifyOtp(String requestId, String code) async {
    final response = await _client.dio.post<Map<String, dynamic>>(
      _client.path('auth/otp/verify'),
      data: {'requestId': requestId, 'code': code},
    );
    return AuthSession.fromJson(_requireData(response.data));
  }

  @override
  Future<void> logout(String refreshToken) async {
    await _client.dio.post<void>(
      _client.path('auth/logout'),
      data: {'refreshToken': refreshToken},
    );
  }

  @override
  Future<void> registerPushToken(String token, String platform) async {
    await _client.dio.put<void>(
      _client.path('me/push-token'),
      data: {'token': token, 'platform': platform},
    );
  }

  @override
  Future<void> unregisterPushToken(String token, String platform) async {
    await _client.dio.delete<void>(
      _client.path('me/push-token'),
      data: {'token': token, 'platform': platform},
    );
  }

  @override
  Future<List<HomeAlert>> getHomeAlerts() async {
    final response = await _client.dio.get<Map<String, dynamic>>(
      _client.path('home/alerts'),
    );
    final items = _requireData(response.data)['items'];
    if (items is! List) {
      throw const FormatException('Invalid home alerts response.');
    }
    return items
        .map((item) {
          if (item is! Map<String, dynamic>) {
            throw const FormatException('Invalid home alert item.');
          }
          return HomeAlert.fromJson(item);
        })
        .toList(growable: false);
  }

  @override
  Future<AppVersionPolicy?> getAppVersionPolicy(String platform) async {
    final response = await _client.dio.get<Map<String, dynamic>>(
      _client.path('app/version'),
      queryParameters: {'platform': platform},
    );
    return AppVersionPolicy.fromJson(_requireData(response.data));
  }

  @override
  Future<UserProfile> getProfile() async {
    final response = await _client.dio.get<Map<String, dynamic>>(
      _client.path('me'),
    );
    return UserProfile.fromJson(_requireData(response.data));
  }

  @override
  Future<UserProfile> uploadPhoto(
    File image, {
    ProgressCallback? onSendProgress,
  }) async {
    final response = await _client.dio.post<Map<String, dynamic>>(
      _client.path('me/photo'),
      data: FormData.fromMap({
        'file': await MultipartFile.fromFile(
          image.path,
          filename: 'profile.jpg',
        ),
      }),
      onSendProgress: onSendProgress,
    );
    final uploaded = _requireData(response.data);
    return getProfile().then(
      (profile) => UserProfile(
        phone: profile.phone,
        firstName: profile.firstName,
        lastName: profile.lastName,
        prename: profile.prename,
        photoUrl: uploaded['url'] as String? ?? profile.photoUrl,
        photoStatus: switch (uploaded['status']) {
          'approved' => PhotoStatus.approved,
          'rejected' => PhotoStatus.rejected,
          _ => PhotoStatus.pendingReview,
        },
        profileComplete: profile.profileComplete,
        consentAcceptedAt: profile.consentAcceptedAt,
      ),
    );
  }

  @override
  Future<void> deletePhoto() async {
    await _client.dio.delete<void>(_client.path('me/photo'));
  }

  @override
  Future<LookupResult> lookupNumber(String e164) async {
    final response = await _client.dio.get<Map<String, dynamic>>(
      _client.path('numbers/${Uri.encodeComponent(e164)}'),
    );
    return LookupResult.fromJson(_requireData(response.data));
  }

  @override
  Future<LookupResult> enqueuePendingNumber(
    String e164,
    DateTime callReceivedAt, {
    String? prename,
    bool emergency = false,
  }) async {
    final response = await _client.dio.post<Map<String, dynamic>>(
      _client.path('pending-numbers'),
      data: {
        'phone': e164,
        'callReceivedAt': callReceivedAt.toUtc().toIso8601String(),
        'prename': ?prename,
        if (emergency) 'emergency': true,
      },
    );
    return LookupResult.fromJson(_requireData(response.data));
  }

  @override
  Future<LookupResult> pollPendingNumber(String ticketId) async {
    final response = await _client.dio.get<Map<String, dynamic>>(
      _client.path('pending-numbers/${Uri.encodeComponent(ticketId)}'),
      queryParameters: const {'wait': 25},
    );
    return LookupResult.fromJson(_requireData(response.data));
  }

  @override
  Future<ContactSubmissionResult> submitContacts(
    List<String> phones,
    String platform, {
    bool emergency = false,
  }) async {
    final response = await _client.dio.post<Map<String, dynamic>>(
      _client.path('contacts/submit'),
      data: {
        'consent': true,
        'platform': platform,
        if (emergency) 'emergency': true,
        'contacts': phones.map((phone) => {'phone': phone}).toList(),
      },
    );
    return ContactSubmissionResult.fromJson(_requireData(response.data));
  }

  @override
  Future<List<DirectoryListing>> searchDirectory({
    String query = '',
    String category = '',
    int page = 1,
  }) async {
    final response = await _client.dio.get<Map<String, dynamic>>(
      _client.path('directory'),
      queryParameters: {'query': query, 'category': category, 'page': page},
    );
    final items = _requireData(response.data)['items'];
    if (items is! List) {
      throw const FormatException('Invalid directory response.');
    }
    return items
        .whereType<Map<String, dynamic>>()
        .map(DirectoryListing.fromJson)
        .toList(growable: false);
  }

  @override
  Future<DirectoryListing> getDirectoryListing(String id) async {
    final response = await _client.dio.get<Map<String, dynamic>>(
      _client.path('directory/${Uri.encodeComponent(id)}'),
    );
    return DirectoryListing.fromJson(_requireData(response.data));
  }

  @override
  Future<String> submitReport({
    required String phone,
    required String category,
    String? note,
    File? image,
    File? audio,
  }) async {
    final form = FormData.fromMap({
      'phone': phone,
      'category': category.toLowerCase(),
      if (note?.isNotEmpty == true) 'note': note,
      if (image != null)
        'image': await MultipartFile.fromFile(
          image.path,
          filename: image.uri.pathSegments.last,
        ),
      if (audio != null)
        'audio': await MultipartFile.fromFile(
          audio.path,
          filename: audio.uri.pathSegments.last,
        ),
    });
    final response = await _client.dio.post<Map<String, dynamic>>(
      _client.path('reports/evidence'),
      data: form,
    );
    return _requireData(response.data)['reportId'] as String;
  }

  @override
  Future<BusinessAccount> createBusiness({
    required String name,
    required String phone,
    required String category,
    required String location,
  }) async {
    final response = await _client.dio.post<Map<String, dynamic>>(
      _client.path('businesses'),
      data: {
        'name': name,
        'phone': phone,
        'category': category,
        'location': location,
      },
    );
    return _businessFromJson(_requireData(response.data));
  }

  @override
  Future<OtpChallenge> requestBusinessOtp(String businessId) async {
    final response = await _client.dio.post<Map<String, dynamic>>(
      _client.path(
        'businesses/${Uri.encodeComponent(businessId)}/verify/otp/request',
      ),
    );
    return OtpChallenge.fromJson(_requireData(response.data));
  }

  @override
  Future<BusinessAccount> verifyBusinessOtp({
    required String businessId,
    required String requestId,
    required String code,
  }) async {
    final response = await _client.dio.post<Map<String, dynamic>>(
      _client.path('businesses/${Uri.encodeComponent(businessId)}/verify'),
      data: {'requestId': requestId, 'code': code},
    );
    return _businessFromJson(_requireData(response.data));
  }

  @override
  Future<BusinessAccount> getBusiness(String businessId) async {
    final response = await _client.dio.get<Map<String, dynamic>>(
      _client.path('businesses/${Uri.encodeComponent(businessId)}'),
    );
    return _businessFromJson(_requireData(response.data));
  }

  @override
  Future<BusinessAccount> uploadBusinessEvidence(
    String businessId,
    File evidence, {
    ProgressCallback? onSendProgress,
  }) async {
    final response = await _client.dio.post<Map<String, dynamic>>(
      _client.path('businesses/${Uri.encodeComponent(businessId)}/evidence'),
      data: FormData.fromMap({
        'file': await MultipartFile.fromFile(evidence.path),
      }),
      onSendProgress: onSendProgress,
    );
    return _businessFromJson(_requireData(response.data));
  }

  @override
  Future<BusinessAnalytics> getBusinessAnalytics(String businessId) async {
    final response = await _client.dio.get<Map<String, dynamic>>(
      _client.path('businesses/${Uri.encodeComponent(businessId)}/analytics'),
      queryParameters: const {'range': '7d'},
    );
    final data = _requireData(response.data);
    return BusinessAnalytics(
      profileViews: (data['profileViews'] as num?)?.toInt() ?? 0,
      callTaps: (data['callTaps'] as List? ?? const [])
          .whereType<num>()
          .map((value) => value.toInt())
          .toList(growable: false),
    );
  }

  @override
  Future<Map<String, dynamic>> getSettings() async {
    final response = await _client.dio.get<Map<String, dynamic>>(
      _client.path('settings'),
    );
    return _requireData(response.data);
  }

  @override
  Future<void> saveSettings(Map<String, dynamic> settings) async {
    await _client.dio.put<void>(_client.path('settings'), data: settings);
  }

  @override
  Future<String> requestAccountDeletion(
    String otpRequestId,
    String code,
  ) async {
    final response = await _client.dio.delete<Map<String, dynamic>>(
      _client.path('me'),
      data: {'otpRequestId': otpRequestId, 'code': code},
    );
    return _requireData(response.data)['deletionId'] as String;
  }

  @override
  Future<String> getAccountDeletionStatus(String deletionId) async {
    final response = await _client.dio.get<Map<String, dynamic>>(
      _client.path('me/deletion/${Uri.encodeComponent(deletionId)}'),
    );
    return _requireData(response.data)['status'] as String;
  }

  @override
  Future<void> deleteAccount() async {
    await _client.dio.delete<void>(_client.path('me'));
  }

  static Map<String, dynamic> _requireData(Map<String, dynamic>? data) {
    if (data == null) {
      throw const FormatException('The server returned no data.');
    }
    return data;
  }
}

class FakeBCallBackend implements BCallBackend {
  FakeBCallBackend() {
    _directory = [
      const DirectoryListing(
        id: 'kivu-clinic',
        name: 'Kivu Clinic',
        category: 'Healthcare',
        location: 'Kacyiru, Kigali',
        phone: '+250780000101',
        hours: 'Mon–Sat · 8:00–18:00',
        about: 'Friendly healthcare, close to home.',
        verified: true,
      ),
      const DirectoryListing(
        id: 'imizi-cafe',
        name: 'Imizi Café',
        category: 'Food & drink',
        location: 'Kimihurura, Kigali',
        phone: '+250780000202',
        verified: true,
      ),
      const DirectoryListing(
        id: 'kigali-express',
        name: 'Kigali Express',
        category: 'Delivery',
        location: 'Nyarugenge, Kigali',
        phone: '+250780000303',
        verified: true,
      ),
    ];
  }

  static const _profileKey = 'mock_bcall_profile';
  static const _settingsKey = 'mock_bcall_settings';
  final Map<String, CallerIdentity> _identities = {
    '+250780000101': const CallerIdentity(
      phone: '+250780000101',
      firstName: 'Aline',
      lastName: 'Mukamana',
      prename: 'Nurse',
    ),
    '+250780000412': const CallerIdentity(
      phone: '+250780000412',
      firstName: 'Sam',
      lastName: 'Niyonzima',
      prename: 'Teacher',
    ),
  };
  late final List<DirectoryListing> _directory;
  final Map<String, String> _tickets = {};
  final Map<String, String> _pendingOccupations = {};
  final Map<String, BusinessAccount> _businesses = {};
  final Map<String, String> _businessOtpRequests = {};
  final List<Map<String, Object>> _submittedContactBatches = [];
  UserProfile? _profile;
  String? _activeRequestId;
  String? _phone;
  int _requestCounter = 0;
  int _reportCounter = 0;

  List<Map<String, Object>> get submittedContactBatches =>
      List.unmodifiable(_submittedContactBatches);

  @override
  bool get isMock => true;

  @override
  Future<OtpChallenge> requestOtp(String phone) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    _phone = phone;
    _activeRequestId = 'mock-otp-${++_requestCounter}';
    return OtpChallenge(
      requestId: _activeRequestId!,
      resendAfterSec: 1,
      expiresInSec: 300,
      channel: 'demo',
      demoCode: AppConfig.mockOtp,
    );
  }

  @override
  Future<AuthSession> verifyOtp(String requestId, String code) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (requestId != _activeRequestId || code != AppConfig.mockOtp) {
      throw const BackendException(
        'otp_invalid',
        'That verification code is incorrect.',
      );
    }
    return const AuthSession(
      accessToken: 'mock-access-token',
      refreshToken: 'mock-refresh-token',
      expiresInSec: 3600,
      isNewUser: true,
      profileComplete: false,
    );
  }

  @override
  Future<void> logout(String refreshToken) async {}

  @override
  Future<void> registerPushToken(String token, String platform) async {}

  @override
  Future<void> unregisterPushToken(String token, String platform) async {}

  @override
  Future<List<HomeAlert>> getHomeAlerts() async => const [];

  @override
  Future<AppVersionPolicy?> getAppVersionPolicy(String platform) async => null;

  @override
  Future<UserProfile> getProfile() async {
    if (_profile != null) return _profile!;
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_profileKey);
    if (stored != null) {
      _profile = UserProfile.fromJson(
        Map<String, dynamic>.from(
          (jsonDecode(stored) as Map).cast<String, dynamic>(),
        ),
      );
    }
    return _profile ?? UserProfile(phone: _phone ?? '');
  }

  @override
  Future<UserProfile> uploadPhoto(
    File image, {
    ProgressCallback? onSendProgress,
  }) async {
    if (!await image.exists() || await image.length() > 5 * 1024 * 1024) {
      throw const BackendException(
        'photo_invalid',
        'Choose an image smaller than 5 MB.',
      );
    }
    onSendProgress?.call(await image.length(), await image.length());
    final current = await getProfile();
    _profile = UserProfile(
      phone: current.phone,
      firstName: current.firstName,
      lastName: current.lastName,
      prename: current.prename,
      photoUrl: image.path,
      photoStatus: PhotoStatus.pendingReview,
      profileComplete: current.profileComplete,
      consentAcceptedAt: current.consentAcceptedAt,
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_profileKey, jsonEncode(_profile!.toJson()));
    return _profile!;
  }

  @override
  Future<void> deletePhoto() async {
    final current = await getProfile();
    _profile = UserProfile(
      phone: current.phone,
      firstName: current.firstName,
      lastName: current.lastName,
      prename: current.prename,
      profileComplete: current.profileComplete,
      consentAcceptedAt: current.consentAcceptedAt,
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_profileKey, jsonEncode(_profile!.toJson()));
  }

  @override
  Future<LookupResult> lookupNumber(String e164) async {
    await Future<void>.delayed(const Duration(milliseconds: 350));
    final identity = _identities[e164];
    return identity == null
        ? const LookupResult(status: LookupStatus.notFound)
        : LookupResult(status: LookupStatus.identified, identity: identity);
  }

  @override
  Future<LookupResult> enqueuePendingNumber(
    String e164,
    DateTime callReceivedAt, {
    String? prename,
    bool emergency = false,
  }) async {
    if (prename != null) {
      _pendingOccupations[e164] = prename;
    }
    final local = _identities[e164];
    if (local != null) {
      return LookupResult(status: LookupStatus.identified, identity: local);
    }
    final ticket = 'mock-ticket-${Random().nextInt(1 << 31)}';
    _tickets[ticket] = e164;
    return LookupResult(
      status: LookupStatus.pending,
      ticketId: ticket,
      retryAfterSec: 5,
    );
  }

  @override
  Future<LookupResult> pollPendingNumber(String ticketId) async {
    if (!_tickets.containsKey(ticketId)) {
      throw const BackendException(
        'ticket_not_found',
        'This lookup has expired.',
      );
    }
    return const LookupResult(status: LookupStatus.pending, retryAfterSec: 5);
  }

  @override
  Future<ContactSubmissionResult> submitContacts(
    List<String> phones,
    String platform, {
    bool emergency = false,
  }) async {
    _submittedContactBatches.add({
      'phones': List<String>.from(phones),
      'platform': platform,
      'emergency': emergency,
    });
    return ContactSubmissionResult(
      submitted: phones.length,
      alreadyIdentified: 0,
      duplicatesRemoved: 0,
      selfNumbersSkipped: 0,
    );
  }

  @override
  Future<List<DirectoryListing>> searchDirectory({
    String query = '',
    String category = '',
    int page = 1,
  }) async {
    final normalizedQuery = query.trim().toLowerCase();
    return _directory
        .where(
          (listing) =>
              (category.isEmpty ||
                  listing.category.toLowerCase().contains(
                    category.toLowerCase(),
                  )) &&
              (normalizedQuery.isEmpty ||
                  '${listing.name} ${listing.category} ${listing.location}'
                      .toLowerCase()
                      .contains(normalizedQuery)),
        )
        .toList(growable: false);
  }

  @override
  Future<DirectoryListing> getDirectoryListing(String id) async {
    return _directory.firstWhere(
      (item) => item.id == id,
      orElse: () => throw const BackendException(
        'not_found',
        'Business listing not found.',
      ),
    );
  }

  @override
  Future<String> submitReport({
    required String phone,
    required String category,
    String? note,
    File? image,
    File? audio,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    return 'mock-report-${++_reportCounter}';
  }

  @override
  Future<BusinessAccount> createBusiness({
    required String name,
    required String phone,
    required String category,
    required String location,
  }) async {
    final business = BusinessAccount(
      id: 'mock-business-${DateTime.now().microsecondsSinceEpoch}',
      name: name,
      phone: phone,
      category: category,
      location: location,
      status: 'draft',
    );
    _businesses[business.id] = business;
    return business;
  }

  @override
  Future<OtpChallenge> requestBusinessOtp(String businessId) async {
    final business = _businesses[businessId];
    if (business == null) {
      throw const BackendException('not_found', 'Business not found.');
    }
    final requestId = 'mock-business-otp-${++_requestCounter}';
    _businessOtpRequests[requestId] = businessId;
    return OtpChallenge(
      requestId: requestId,
      resendAfterSec: 1,
      expiresInSec: 300,
      channel: 'demo',
      demoCode: AppConfig.mockOtp,
    );
  }

  @override
  Future<BusinessAccount> verifyBusinessOtp({
    required String businessId,
    required String requestId,
    required String code,
  }) async {
    if (_businessOtpRequests[requestId] != businessId ||
        code != AppConfig.mockOtp) {
      throw const BackendException(
        'otp_invalid',
        'That verification code is incorrect.',
      );
    }
    final business = _businesses[businessId];
    if (business == null) {
      throw const BackendException('not_found', 'Business not found.');
    }
    final verified = BusinessAccount(
      id: business.id,
      name: business.name,
      phone: business.phone,
      category: business.category,
      location: business.location,
      status: 'submitted',
      verified: business.verified,
      rejectReason: business.rejectReason,
    );
    _businesses[businessId] = verified;
    _businessOtpRequests.remove(requestId);
    return verified;
  }

  @override
  Future<BusinessAccount> getBusiness(String businessId) async {
    final business = _businesses[businessId];
    if (business == null) {
      throw const BackendException('not_found', 'Business not found.');
    }
    return business;
  }

  @override
  Future<BusinessAccount> uploadBusinessEvidence(
    String businessId,
    File evidence, {
    ProgressCallback? onSendProgress,
  }) async {
    if (!await evidence.exists()) {
      throw const BackendException(
        'file_missing',
        'The selected file is missing.',
      );
    }
    final business = await getBusiness(businessId);
    onSendProgress?.call(await evidence.length(), await evidence.length());
    if (!{'submitted', 'under_review', 'rejected'}.contains(business.status)) {
      throw const BackendException(
        'business_not_reviewable',
        'Business evidence can no longer be changed.',
      );
    }
    final updated = BusinessAccount(
      id: business.id,
      name: business.name,
      phone: business.phone,
      category: business.category,
      location: business.location,
      status: business.status == 'submitted' || business.status == 'rejected'
          ? 'under_review'
          : business.status,
      verified: business.verified,
    );
    _businesses[businessId] = updated;
    return updated;
  }

  @override
  Future<BusinessAnalytics> getBusinessAnalytics(String businessId) async =>
      const BusinessAnalytics(profileViews: 0, callTaps: []);

  @override
  Future<Map<String, dynamic>> getSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final settings = prefs.getString(_settingsKey);
    return settings == null
        ? <String, dynamic>{'wifiOnlySync': false, 'overlayEnabled': false}
        : Map<String, dynamic>.from(jsonDecode(settings) as Map);
  }

  @override
  Future<void> saveSettings(Map<String, dynamic> settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_settingsKey, jsonEncode(settings));
  }

  @override
  Future<String> requestAccountDeletion(
    String otpRequestId,
    String code,
  ) async {
    if (otpRequestId != _activeRequestId || code != AppConfig.mockOtp) {
      throw const BackendException(
        'otp_invalid',
        'That verification code is incorrect.',
      );
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_profileKey);
    await prefs.remove(_settingsKey);
    _profile = null;
    _phone = null;
    return 'mock-deletion-${DateTime.now().microsecondsSinceEpoch}';
  }

  @override
  Future<String> getAccountDeletionStatus(String deletionId) async =>
      'completed';

  @override
  Future<void> deleteAccount() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_profileKey);
    await prefs.remove(_settingsKey);
    _profile = null;
    _phone = null;
  }
}

class BackendException implements Exception {
  const BackendException(this.code, this.message, {this.retryAfterSec});

  final String code;
  final String message;
  final int? retryAfterSec;

  @override
  String toString() => message;

  factory BackendException.fromDio(DioException error) {
    final body = error.response?.data;
    if (body is Map && body['error'] is Map) {
      final data = body['error'] as Map;
      return BackendException(
        data['code'] as String? ?? 'request_failed',
        data['message'] as String? ?? 'The request could not be completed.',
        retryAfterSec: (data['retryAfterSec'] as num?)?.toInt(),
      );
    }
    final status = error.response?.statusCode;
    final message = switch (status) {
      401 => 'Your session expired. Please sign in again.',
      429 => 'Too many requests. Please wait and try again.',
      _ =>
        error.type == DioExceptionType.connectionError ||
                error.type == DioExceptionType.connectionTimeout
            ? 'Could not connect. Check your internet connection and try again.'
            : 'The request failed. Please try again.',
    };
    return BackendException('request_failed', message);
  }
}

BusinessAccount _businessFromJson(Map<String, dynamic> json) =>
    BusinessAccount.fromJson(json);
