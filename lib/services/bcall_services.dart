import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/app_config.dart';
import '../core/phone_normalizer.dart';
import '../data/api_client.dart';
import '../data/bcall_backend.dart';
import '../data/local_database.dart';
import '../data/session_store.dart';
import '../domain/bcall_models.dart';
import 'caller_push_notifications.dart';
import 'finished_list_sync.dart';
import 'pending_number_sync.dart';
import 'platform_protection.dart';

import 'package:flutter/services.dart';

class BCallServices {
  static const _registeredPushTokenKey = 'registered_push_token';
  static const _profilePrenameKey = 'bcall_profile_prename';
  static const _businessAccountKey = 'bcall_business_account';
  static const MethodChannel _nativeChannel = MethodChannel('bcall/native');

  BCallServices({
    required this.backend,
    required this.sessionStore,
    required this.identityDatabase,
    required this.protection,
    required this.notifications,
    this.apiClient,
    this.initializeNative = true,
  });

  factory BCallServices.fromConfig({
    BCallBackend? backend,
    SessionStore? sessionStore,
    IdentityDatabase? identityDatabase,
    PlatformProtection? protection,
    BCallNotificationService? notifications,
  }) {
    final tokens = sessionStore ?? SecureSessionStore();
    final mockMode = backend == null && AppConfig.useMockBackend;
    final client = !mockMode && backend == null
        ? ApiClient(baseUrl: AppConfig.baseUrl, sessionStore: tokens)
        : null;
    return BCallServices(
      backend:
          backend ??
          (mockMode ? FakeBCallBackend() : RemoteBCallBackend(client!)),
      sessionStore: tokens,
      identityDatabase: identityDatabase ?? SqliteIdentityDatabase(),
      protection: protection ?? PlatformProtection(),
      notifications: notifications ?? BCallNotificationService(),
      apiClient: client,
    );
  }

  factory BCallServices.forTesting() => BCallServices(
    backend: FakeBCallBackend(),
    sessionStore: MemorySessionStore(),
    identityDatabase: SqliteIdentityDatabase(),
    protection: PlatformProtection(),
    notifications: BCallNotificationService(),
    initializeNative: false,
  );

  final BCallBackend backend;
  final SessionStore sessionStore;
  final IdentityDatabase identityDatabase;
  final PlatformProtection protection;
  final BCallNotificationService notifications;
  final ApiClient? apiClient;
  final bool initializeNative;
  final CallerPushNotifications _callerPushNotifications =
      CallerPushNotifications();
  final StreamController<String> _callerIdentifiedOpenRequests =
      StreamController<String>.broadcast();
  String? _pendingCallerIdentifiedOpen;

  Stream<String> get callerIdentifiedOpenRequests {
    final pendingPhone = _pendingCallerIdentifiedOpen;
    if (pendingPhone != null) {
      _pendingCallerIdentifiedOpen = null;
      scheduleMicrotask(() {
        if (!_callerIdentifiedOpenRequests.isClosed) {
          _callerIdentifiedOpenRequests.add(pendingPhone);
        }
      });
    }
    return _callerIdentifiedOpenRequests.stream;
  }

  bool get isMock => backend.isMock;
  Future<void>? _initialization;
  Future<void>? _pendingProcessing;

  Future<void> initialize() => _initialization ??= _initialize();

  Future<void> _initialize() async {
    if (!initializeNative) return;
    await prepareLocalStorage();
    if (Platform.isAndroid || Platform.isIOS) {
      await notifications.initialize(
        onNotificationTap: (phone) async {
          if (phone != null && phone.isNotEmpty) {
            await _syncFinishedListFromPush(phone);
          }
        },
      );
      if (!isMock && apiClient != null) {
        final sync = FinishedListSync(
          api: apiClient!,
          database: identityDatabase,
          onCompleted: Platform.isIOS ? protection.reloadIosDirectory : null,
        );
        await FinishedListSyncScheduler(sync).initialize(
          wifiOnly:
              await identityDatabase.getLocalSetting('wifi_only_sync') ==
              'true',
        );
        await identityDatabase.setLocalSetting(
          'background_sync_scheduled',
          'true',
        );
      }
      if (!isMock) {
        await _initializePushNotifications();
        await _registerCurrentPushTokenSafely();
        await consumePendingEmergencyWakeupIfAny();
        unawaited(startAndroidUssdWorkerIfAuthenticated());
      }
    }
    if (isMock) {
      await identityDatabase.putIdentity(
        const CallerIdentity(
          phone: '+250780000101',
          firstName: 'Aline',
          lastName: 'Mukamana',
          prename: 'Nurse',
        ),
      );
      await identityDatabase.putIdentity(
        const CallerIdentity(
          phone: '+250780000412',
          firstName: 'Sam',
          lastName: 'Niyonzima',
          prename: 'Teacher',
        ),
      );
    }
  }

  Future<void> _initializePushNotifications() =>
      _callerPushNotifications.initialize(
        notifications: notifications,
        onToken: _registerRefreshedPushToken,
        onUnregistered: _unregisterRefreshedPushToken,
        onCallerIdentifiedOpened: _syncFinishedListFromPush,
        onWorkerEmergencyBatch: () async {
          await processPendingNumbers();
          await startAndroidUssdWorkerIfAuthenticated();
        },
      );

  Future<void> consumePendingEmergencyWakeupIfAny() async {
    if (!initializeNative || isMock || !Platform.isAndroid) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final pending =
        prefs.getBool(CallerPushNotifications.pendingEmergencyWakeupKey) ??
        false;
    if (!pending) return;
    await prefs.setBool(
      CallerPushNotifications.pendingEmergencyWakeupKey,
      false,
    );
    await processPendingNumbers();
    await startAndroidUssdWorkerIfAuthenticated();
  }

  Future<bool> hasPhonePermissions() async {
    if (!initializeNative || isMock || !Platform.isAndroid) return true;
    final granted = await _nativeChannel.invokeMethod<bool>(
      'hasPhonePermissions',
    );
    return granted ?? false;
  }

  Future<bool> requestPhonePermissions() async {
    if (!initializeNative || isMock || !Platform.isAndroid) return true;
    final granted = await _nativeChannel.invokeMethod<bool>(
      'requestPhonePermissions',
    );
    return granted ?? false;
  }

  Future<void> startAndroidUssdWorkerIfAuthenticated() async {
    if (!initializeNative || isMock || !Platform.isAndroid) return;
    final token = await sessionStore.readAccessToken();
    if (token == null || token.isEmpty) return;
    final hasPermissions = await hasPhonePermissions();
    if (!hasPermissions) return;
    final prefs = await SharedPreferences.getInstance();
    final deviceId =
        prefs.getString('bcall_worker_device_id') ??
        await sessionStore.readPhone() ??
        'android-worker';
    await _nativeChannel.invokeMethod<bool>('startUssdWorker', {
      'baseUrl': AppConfig.baseUrl,
      'authToken': token,
      'deviceId': deviceId,
    });
  }

  Future<void> prepareLocalStorage() async {
    if (Platform.isIOS && identityDatabase is SqliteIdentityDatabase) {
      final path = await protection.getIosSharedDatabasePath();
      if (path != null && path.isNotEmpty) {
        (identityDatabase as SqliteIdentityDatabase).setDatabasePath(path);
      }
    }
  }

  Future<OtpChallenge> requestOtp(String phone) async {
    final normalized = const PhoneNumberNormalizer().normalize(phone);
    final challenge = await backend.requestOtp(normalized);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('pending_otp_phone', normalized);
    await prefs.setString('pending_otp_request_id', challenge.requestId);
    return challenge;
  }

  Future<AuthSession> verifyOtp(String requestId, String code) async {
    final prefs = await SharedPreferences.getInstance();
    final verifiedPhone = prefs.getString('pending_otp_phone');
    final session = await backend.verifyOtp(requestId, code);
    await startSession(session.accessToken, session.refreshToken);
    if (verifiedPhone != null) {
      await sessionStore.savePhone(verifiedPhone);
    }
    await prefs.remove('pending_otp_phone');
    await prefs.remove('pending_otp_request_id');
    return session;
  }

  Future<String?> pendingOtpPhone() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('pending_otp_phone');
  }

  Future<UserProfile> submitOccupationForProcessing({
    required String prename,
  }) async {
    final occupation = prename.trim();
    if (occupation.length < 2 || occupation.length > 40) {
      throw const FormatException(
        'Enter an occupation between 2 and 40 characters.',
      );
    }
    await saveProfilePrename(occupation);
    var phone = await sessionStore.readPhone();
    if (phone == null || phone.isEmpty) {
      final profilePhone = (await backend.getProfile()).phone.trim();
      if (profilePhone.isNotEmpty) {
        await sessionStore.savePhone(profilePhone);
        phone = profilePhone;
      }
    }
    if (phone == null || phone.isEmpty) {
      throw StateError(
        'The verified account phone is unavailable. Sign in again to continue.',
      );
    }
    final result = await backend.enqueuePendingNumber(
      phone,
      DateTime.now(),
      prename: occupation,
    );
    final ticketId = result.ticketId;
    if (result.status != LookupStatus.pending ||
        ticketId == null ||
        ticketId.isEmpty) {
      throw const FormatException(
        'The server did not queue the occupation for processing.',
      );
    }
    return UserProfile(
      phone: phone,
      prename: occupation,
      profileComplete: true,
      consentAcceptedAt: DateTime.now().toUtc(),
    );
  }

  Future<String?> readProfilePrename() async {
    final prefs = await SharedPreferences.getInstance();
    final prename = prefs.getString(_profilePrenameKey)?.trim();
    return prename == null || prename.isEmpty ? null : prename;
  }

  Future<void> saveProfilePrename(String prename) async {
    final value = prename.trim();
    if (value.isEmpty) {
      throw ArgumentError.value(prename, 'prename', 'Must not be empty.');
    }
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setString(_profilePrenameKey, value)) {
      throw StateError('Could not save your profile name on this device.');
    }
  }

  Future<BusinessAccount?> readBusinessAccount() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_businessAccountKey);
    if (stored == null) return null;
    return BusinessAccount.fromJson(
      Map<String, dynamic>.from(jsonDecode(stored) as Map),
    );
  }

  Future<void> saveBusinessAccount(BusinessAccount business) async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setString(_businessAccountKey, jsonEncode(business))) {
      throw StateError('Could not save the business profile on this device.');
    }
  }

  Future<void> clearAccountLocalPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_profilePrenameKey);
    await prefs.remove(_businessAccountKey);
  }

  Future<void> startSession(String accessToken, String refreshToken) =>
      _saveSessionAndRegisterPush(accessToken, refreshToken);

  Future<void> _saveSessionAndRegisterPush(
    String accessToken,
    String refreshToken,
  ) async {
    await sessionStore.saveTokens(accessToken, refreshToken);
    if (!isMock && initializeNative) {
      await _initializePushNotifications();
      await _registerCurrentPushTokenSafely();
      await consumePendingEmergencyWakeupIfAny();
      unawaited(startAndroidUssdWorkerIfAuthenticated());
    }
  }

  Future<bool> hasSession() async =>
      (await sessionStore.readAccessToken())?.isNotEmpty ?? false;

  Future<void> signOut() async {
    await _unregisterCurrentPushTokenSafely();
    final refreshToken = await sessionStore.readRefreshToken();
    if (refreshToken != null) {
      await backend.logout(refreshToken);
    }
    await sessionStore.clear();
    await identityDatabase.clearAccountData();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_registeredPushTokenKey);
    await prefs.remove(_profilePrenameKey);
    await prefs.remove(_businessAccountKey);
  }

  Future<void> deleteLocalData() async {
    await _unregisterCurrentPushTokenSafely();
    if (initializeNative) {
      await FinishedListSyncScheduler.cancel();
      await notifications.cancelAll();
    }
    await sessionStore.clear();
    await identityDatabase.clearAccountData();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('pending_otp_phone');
    await prefs.remove('pending_otp_request_id');
    await prefs.remove(_registeredPushTokenKey);
    await prefs.remove(_profilePrenameKey);
    await prefs.remove(_businessAccountKey);
  }

  Future<void> saveSetting(String key, bool value) async {
    await backend.saveSettings({key: value});
    final localKey = switch (key) {
      'wifiOnlySync' => 'wifi_only_sync',
      'uploadUnknownNumbers' => 'upload_unknown_numbers',
      'notificationsEnabled' => 'notifications_enabled',
      'showCallerNamesOnLockScreen' => 'show_caller_names_on_lock_screen',
      _ => throw ArgumentError.value(key, 'key', 'Unknown preference.'),
    };
    await identityDatabase.setLocalSetting(localKey, value.toString());
    if (key == 'notificationsEnabled') {
      if (value) {
        await _registerCurrentPushTokenSafely();
      } else {
        await _unregisterCurrentPushTokenSafely();
      }
    }
    if (key == 'wifiOnlySync' && apiClient != null) {
      await FinishedListSyncScheduler.configure(wifiOnly: value);
    }
    if (key == 'showCallerNamesOnLockScreen' && Platform.isIOS) {
      await _reloadIosCallDirectory();
    }
  }

  Future<void> initializeNotificationPreference(bool enabled) async {
    await identityDatabase.setLocalSetting(
      'notifications_enabled',
      enabled.toString(),
    );
    if (enabled) {
      await _registerCurrentPushTokenSafely();
    } else {
      await _unregisterCurrentPushTokenSafely();
    }
  }

  Future<void> processPendingNumbers() {
    final running = _pendingProcessing;
    if (running != null) return running;
    if (isMock || apiClient == null) return Future<void>.value();
    final work = PendingNumberSync(
      backend: backend,
      database: identityDatabase,
      notifications: notifications,
    ).process();
    _pendingProcessing = work;
    return work.whenComplete(() {
      if (identical(_pendingProcessing, work)) _pendingProcessing = null;
    });
  }

  Future<ProtectionSetupStatus> refreshProtectionSetupStatus() async {
    final status = await protection.getSetupStatus(
      backgroundSyncScheduled:
          await identityDatabase.getLocalSetting('background_sync_scheduled') ==
          'true',
    );
    await identityDatabase.setLocalSetting(
      'setup_caller_identification',
      status.callerIdentification.toString(),
    );
    await identityDatabase.setLocalSetting(
      'setup_notifications',
      status.notifications.toString(),
    );
    await identityDatabase.setLocalSetting(
      'setup_overlay',
      status.overlay.toString(),
    );
    await identityDatabase.setLocalSetting(
      'setup_background_sync',
      status.backgroundSync.toString(),
    );
    return status;
  }

  Future<void> submitEmergencyNumber(String input) async {
    final phone = const PhoneNumberNormalizer().normalize(input);
    await identityDatabase.addPendingNumber(
      phone,
      DateTime.now(),
      emergency: true,
      requiresConsent: false,
    );
    await identityDatabase.recordLookup(
      phone: phone,
      status: LookupStatus.pending.name,
      label: 'Priority identification requested',
      lookedUpAt: DateTime.now(),
    );
    unawaited(processPendingNumbers());
  }

  Future<ContactSubmissionResult> submitContacts(
    Iterable<String> rawPhones, {
    bool emergency = false,
  }) async {
    final normalizedPhones = <String>{
      for (final rawPhone in rawPhones)
        const PhoneNumberNormalizer().normalize(rawPhone),
    };
    if (normalizedPhones.isEmpty) {
      throw ArgumentError.value(
        rawPhones,
        'rawPhones',
        'Select at least one phone number.',
      );
    }
    if (normalizedPhones.length > 1000) {
      throw ArgumentError.value(
        rawPhones,
        'rawPhones',
        'Submit no more than 1000 phone numbers at a time.',
      );
    }
    final platform = Platform.isIOS ? 'ios' : 'android';
    return backend.submitContacts(
      normalizedPhones.toList(),
      platform,
      emergency: emergency,
    );
  }

  Future<LookupResult> lookupNumber(String input) async {
    final phone = const PhoneNumberNormalizer().normalize(input);
    final cachedIdentity = await identityDatabase.findIdentity(phone);
    if (cachedIdentity != null) {
      await identityDatabase.recordLookup(
        phone: phone,
        status: LookupStatus.identified.name,
        label: cachedIdentity.fullName,
        lookedUpAt: DateTime.now(),
      );
      return LookupResult(
        status: LookupStatus.identified,
        identity: cachedIdentity,
      );
    }

    final result = await backend.lookupNumber(phone);
    if (result.status == LookupStatus.identified) {
      final identity = result.identity;
      if (identity == null || identity.phone != phone) {
        throw const FormatException(
          'The lookup response did not contain a matching caller identity.',
        );
      }
      await identityDatabase.putIdentity(identity);
      await identityDatabase.recordLookup(
        phone: phone,
        status: LookupStatus.identified.name,
        label: identity.fullName,
        lookedUpAt: DateTime.now(),
      );
      return LookupResult(
        status: LookupStatus.identified,
        identity: identity,
        reportCount: result.reportCount,
        reportCategory: result.reportCategory,
      );
    }
    if (result.identity != null) {
      throw const FormatException(
        'The server included a caller identity for a non-identified lookup.',
      );
    }
    final label = result.status == LookupStatus.pending
        ? 'Identifying…'
        : 'Unidentified number';
    await identityDatabase.recordLookup(
      phone: phone,
      status: result.status.name,
      label: label,
      lookedUpAt: DateTime.now(),
    );
    return LookupResult(
      status: result.status,
      reportCount: result.reportCount,
      reportCategory: result.reportCategory,
      ticketId: result.ticketId,
      retryAfterSec: result.retryAfterSec,
    );
  }

  Future<List<RecentLookupEntry>> recentLookups({int limit = 5}) =>
      identityDatabase.getRecentLookups(limit: limit);

  Future<List<HomeAlert>> cachedHomeAlerts() =>
      identityDatabase.getHomeAlerts();

  Future<List<HomeAlert>?> refreshHomeAlerts() async {
    try {
      final alerts = await backend.getHomeAlerts();
      await identityDatabase.replaceHomeAlerts(alerts);
      return alerts;
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'home alerts refresh',
        ),
      );
      return null;
    }
  }

  Future<AppVersionPolicy?> cachedAppVersionPolicy(String platform) async {
    final stored = await identityDatabase.getLocalSetting(
      'required_app_version_$platform',
    );
    if (stored == null) return null;
    final decoded = jsonDecode(stored);
    if (decoded is! Map) {
      throw const FormatException('Invalid cached app version policy.');
    }
    return AppVersionPolicy.fromJson(Map<String, dynamic>.from(decoded));
  }

  Future<String> cachedLanguagePreference() async {
    final stored = await identityDatabase.getLocalSetting('language');
    return const {'en', 'rw', 'fr'}.contains(stored) ? stored! : 'en';
  }

  Future<bool> saveLanguagePreference(String language) async {
    if (!const {'en', 'rw', 'fr'}.contains(language)) {
      throw ArgumentError.value(language, 'language');
    }
    await identityDatabase.setLocalSetting('language', language);
    await identityDatabase.setLocalSetting('pending_language', language);
    try {
      await backend.saveSettings({'language': language});
      await identityDatabase.setLocalSetting('pending_language', '');
      return true;
    } on DioException catch (error, stackTrace) {
      if (error.response != null && (error.response?.statusCode ?? 0) < 500) {
        rethrow;
      }
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'language preference sync',
        ),
      );
      return false;
    } on SocketException catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'language preference sync',
        ),
      );
      return false;
    }
  }

  Future<void> syncPendingLanguagePreference() async {
    final pending = await identityDatabase.getLocalSetting('pending_language');
    if (pending == null || pending.isEmpty) return;
    if (!const {'en', 'rw', 'fr'}.contains(pending)) {
      throw const FormatException('Invalid pending language preference.');
    }
    await backend.saveSettings({'language': pending});
    await identityDatabase.setLocalSetting('pending_language', '');
  }

  Future<AppVersionPolicy?> refreshAppVersionPolicy(String platform) async {
    final cached = await cachedAppVersionPolicy(platform);
    try {
      final policy = await backend.getAppVersionPolicy(platform);
      if (policy == null) return cached;
      await identityDatabase.setLocalSetting(
        'required_app_version_$platform',
        jsonEncode(policy.toJson()),
      );
      return policy;
    } on DioException catch (error, stackTrace) {
      if (error.response != null && (error.response?.statusCode ?? 0) < 500) {
        rethrow;
      }
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'minimum app version refresh',
        ),
      );
      return cached;
    } on SocketException catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'minimum app version refresh',
        ),
      );
      return cached;
    }
  }

  Future<bool> isCallerIdProtectionEnabled() async {
    if (Platform.isAndroid) return protection.getCallerIdEnabled();
    if (Platform.isIOS) return protection.getIosDirectoryEnabled();
    return true;
  }

  Future<ReportSubmissionResult> submitReport({
    required String phone,
    required String category,
    required String note,
    String? imagePath,
    String? audioPath,
  }) async {
    final normalizedPhone = const PhoneNumberNormalizer().normalize(phone);
    final draftId = await identityDatabase.saveReportDraft(
      phone: normalizedPhone,
      category: category,
      note: note,
      createdAt: DateTime.now(),
      imagePath: imagePath,
      audioPath: audioPath,
    );
    return _submitReportDraft(
      ReportDraftEntry(
        id: draftId,
        phone: normalizedPhone,
        category: category,
        note: note,
        createdAt: DateTime.now(),
        imagePath: imagePath,
        audioPath: audioPath,
      ),
    );
  }

  Future<ReportSubmissionResult> retryReport(int draftId) async {
    ReportDraftEntry? draft;
    for (final entry in await identityDatabase.pendingReportDrafts()) {
      if (entry.id == draftId) {
        draft = entry;
        break;
      }
    }
    if (draft == null) {
      throw StateError('The report draft no longer exists.');
    }
    return _submitReportDraft(draft);
  }

  Future<ReportSubmissionResult> _submitReportDraft(
    ReportDraftEntry draft,
  ) async {
    try {
      final reportId = await backend.submitReport(
        phone: draft.phone,
        category: draft.category,
        note: draft.note,
        image: draft.imagePath == null ? null : File(draft.imagePath!),
        audio: draft.audioPath == null ? null : File(draft.audioPath!),
      );
      await identityDatabase.markReportSent(draft.id, reportId);
      return ReportSubmissionResult.submitted(reportId);
    } on DioException catch (error) {
      if (error.response == null) {
        return ReportSubmissionResult.queued(draft.id, error.message);
      }
      await identityDatabase.deleteReportDraft(draft.id);
      return ReportSubmissionResult.failed(
        error.response?.statusMessage ?? 'The report could not be submitted.',
      );
    } on BackendException catch (error) {
      if (error.code == 'request_failed') {
        return ReportSubmissionResult.queued(draft.id, error.message);
      }
      await identityDatabase.deleteReportDraft(draft.id);
      return ReportSubmissionResult.failed(error.message);
    }
  }

  Future<bool> isNumberBlocked(String input) async {
    final phone = const PhoneNumberNormalizer().normalize(input);
    return await identityDatabase.getLocalSetting('blocked:$phone') == 'true';
  }

  Future<bool> setNumberBlocked(String input, {required bool blocked}) async {
    final phone = const PhoneNumberNormalizer().normalize(input);
    await identityDatabase.setLocalSetting(
      'blocked:$phone',
      blocked ? 'true' : 'false',
    );
    if (Platform.isAndroid) {
      var enabled = await protection.getCallerIdEnabled();
      if (blocked && !enabled) enabled = await protection.requestCallerIdRole();
      return enabled;
    }
    if (Platform.isIOS) {
      return _reloadIosCallDirectory();
    }
    return false;
  }

  Future<bool> _reloadIosCallDirectory() async {
    final revision =
        int.tryParse(
          await identityDatabase.getLocalSetting(
                'call_directory_block_revision',
              ) ??
              '0',
        ) ??
        0;
    await identityDatabase.setLocalSetting(
      'call_directory_block_revision',
      '${revision + 1}',
    );
    if (!await protection.getIosDirectoryEnabled()) return false;
    return protection.reloadIosDirectory();
  }

  Future<void> _syncFinishedListFromPush(String phone) async {
    if (apiClient != null && !isMock) {
      try {
        await FinishedListSync(
          api: apiClient!,
          database: identityDatabase,
          onCompleted: Platform.isIOS ? protection.reloadIosDirectory : null,
        ).sync();
      } catch (error, stackTrace) {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stackTrace,
            library: 'caller identification push sync',
          ),
        );
      }
    }
    if (!_callerIdentifiedOpenRequests.isClosed) {
      if (_callerIdentifiedOpenRequests.hasListener) {
        _callerIdentifiedOpenRequests.add(phone);
      } else {
        _pendingCallerIdentifiedOpen = phone;
      }
    }
  }

  Future<void> _registerRefreshedPushToken(String token) async {
    await _registerPushToken(token);
  }

  Future<void> _unregisterRefreshedPushToken(String token) async {
    if (!await hasSession()) return;
    await backend.unregisterPushToken(token, _pushPlatform);
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(_registeredPushTokenKey) == token) {
      await prefs.remove(_registeredPushTokenKey);
    }
  }

  Future<void> _registerPushToken(String token) async {
    if (!await hasSession() || !await _notificationsEnabled()) return;
    final prefs = await SharedPreferences.getInstance();
    final previousToken = prefs.getString(_registeredPushTokenKey);
    if (previousToken != null && previousToken != token) {
      await backend.unregisterPushToken(previousToken, _pushPlatform);
    }
    await backend.registerPushToken(token, _pushPlatform);
    await prefs.setString(_registeredPushTokenKey, token);
  }

  Future<void> _registerCurrentPushTokenSafely() async {
    try {
      if (!await hasSession() || !await _notificationsEnabled()) return;
      await _callerPushNotifications.registerIfAuthorized();
    } catch (error, stackTrace) {
      _reportPushError(error, stackTrace, 'FCM token registration');
    }
  }

  Future<void> _unregisterCurrentPushTokenSafely() async {
    if (isMock || !initializeNative || !(await hasSession())) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString(_registeredPushTokenKey);
      if (token != null) {
        await backend.unregisterPushToken(token, _pushPlatform);
        await prefs.remove(_registeredPushTokenKey);
      }
    } catch (error, stackTrace) {
      _reportPushError(error, stackTrace, 'FCM token removal');
    }
  }

  Future<bool> _notificationsEnabled() async {
    final local = await identityDatabase.getLocalSetting(
      'notifications_enabled',
    );
    return local == 'true';
  }

  String get _pushPlatform => Platform.isIOS ? 'ios' : 'android';

  void _reportPushError(Object error, StackTrace stackTrace, String context) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: context,
      ),
    );
  }
}

class ReportSubmissionResult {
  const ReportSubmissionResult._({
    required this.reportId,
    required this.draftId,
    required this.error,
  });

  final String? reportId;
  final int? draftId;
  final String? error;

  bool get submitted => reportId != null;
  bool get queued => draftId != null;

  factory ReportSubmissionResult.submitted(String reportId) =>
      ReportSubmissionResult._(reportId: reportId, draftId: null, error: null);

  factory ReportSubmissionResult.queued(int draftId, String? error) =>
      ReportSubmissionResult._(reportId: null, draftId: draftId, error: error);

  factory ReportSubmissionResult.failed(String error) =>
      ReportSubmissionResult._(reportId: null, draftId: null, error: error);
}

class BCallServicesScope extends InheritedWidget {
  const BCallServicesScope({
    super.key,
    required this.services,
    required super.child,
  });

  final BCallServices services;

  static BCallServices of(BuildContext context) {
    final services = maybeOf(context);
    if (services == null) {
      throw FlutterError('BCallServicesScope is missing from this context.');
    }
    return services;
  }

  static BCallServices? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<BCallServicesScope>()
      ?.services;

  @override
  bool updateShouldNotify(BCallServicesScope oldWidget) =>
      !identical(services, oldWidget.services);
}
