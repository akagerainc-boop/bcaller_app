import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'platform_protection.dart';

const MethodChannel _backgroundNativeChannel = MethodChannel('bcall/native');

Future<void> _wakeAndroidWorkerFromBackground() async {
  if (!Platform.isAndroid) return;
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  await prefs.setBool(CallerPushNotifications.pendingEmergencyWakeupKey, true);
  final baseUrl = prefs.getString('flutter.bcall_worker_base_url')?.trim();
  final authToken = prefs.getString('flutter.bcall_worker_auth_token')?.trim();
  final deviceId = prefs.getString('flutter.bcall_worker_device_id')?.trim();
  if (baseUrl != null &&
      baseUrl.isNotEmpty &&
      authToken != null &&
      authToken.isNotEmpty &&
      deviceId != null &&
      deviceId.isNotEmpty) {
    try {
      await _backgroundNativeChannel.invokeMethod<bool>('startUssdWorker', {
        'baseUrl': baseUrl,
        'authToken': authToken,
        'deviceId': deviceId,
      });
    } catch (_) {
      // Main isolate or next app launch will consume pendingEmergencyWakeupKey.
    }
  }
}

@pragma('vm:entry-point')
Future<void> bcallFirebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
  } catch (_) {
    // Firebase may already be initialized in this isolate.
  }
  if (kIsWeb || !Platform.isAndroid) return;
  if (message.data['type'] != 'worker_emergency_batch') return;
  await _wakeAndroidWorkerFromBackground();
}

class CallerPushNotifications {
  static const pendingEmergencyWakeupKey = 'bcall_pending_emergency_wakeup';
  bool _initialized = false;

  Future<void> initialize({
    required BCallNotificationService notifications,
    required Future<void> Function(String token) onToken,
    required Future<void> Function(String token) onUnregistered,
    required Future<void> Function(String phone) onCallerIdentifiedOpened,
    Future<void> Function()? onWorkerEmergencyBatch,
  }) async {
    if (_initialized || kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      return;
    }
    _initialized = true;
    FirebaseMessaging.onBackgroundMessage(
      bcallFirebaseMessagingBackgroundHandler,
    );
    FirebaseMessaging.onMessage.listen((message) {
      final type = message.data['type'];
      if (type == 'worker_emergency_batch') {
        if (Platform.isAndroid && onWorkerEmergencyBatch != null) {
          unawaited(_runWorkerEmergencyWakeup(onWorkerEmergencyBatch));
        }
        return;
      }
      if (type == 'admin_notification') {
        unawaited(_showAdminNotification(notifications, message));
        return;
      }
      if (type != 'caller_identified') return;
      unawaited(_showForegroundMessage(notifications, message));
    });
    FirebaseMessaging.onMessageOpenedApp.listen((message) {
      final type = message.data['type'];
      if (type == 'worker_emergency_batch') {
        if (Platform.isAndroid && onWorkerEmergencyBatch != null) {
          unawaited(_runWorkerEmergencyWakeup(onWorkerEmergencyBatch));
        }
        return;
      }
      if (type != 'caller_identified') return;
      final phone = message.data['phone'];
      if (phone is String && phone.isNotEmpty) {
        unawaited(onCallerIdentifiedOpened(phone));
      }
    });
    final messaging = FirebaseMessaging.instance;
    final initialMessage = await messaging.getInitialMessage();
    final initialType = initialMessage?.data['type'];
    if (initialType == 'worker_emergency_batch' &&
        Platform.isAndroid &&
        onWorkerEmergencyBatch != null) {
      await _runWorkerEmergencyWakeup(onWorkerEmergencyBatch);
    }
    final initialPhone = initialMessage?.data['phone'];
    if (initialType == 'caller_identified' &&
        initialPhone is String &&
        initialPhone.isNotEmpty) {
      await onCallerIdentifiedOpened(initialPhone);
    }
    messaging.onRegistered.listen(
      (token) => unawaited(_registerRefreshedToken(token, onToken)),
      onError: (Object error, StackTrace stackTrace) {
        _reportError(error, stackTrace, 'FCM registration');
      },
    );
    messaging.onUnregistered.listen(
      (token) => unawaited(_unregisterRefreshedToken(token, onUnregistered)),
      onError: (Object error, StackTrace stackTrace) {
        _reportError(error, stackTrace, 'FCM unregistration');
      },
    );
  }

  Future<void> registerIfAuthorized() async {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return;
    final messaging = FirebaseMessaging.instance;
    final settings = await messaging.getNotificationSettings();
    if (settings.authorizationStatus != AuthorizationStatus.authorized &&
        settings.authorizationStatus != AuthorizationStatus.provisional) {
      return;
    }
    await messaging.register();
  }

  Future<void> _runWorkerEmergencyWakeup(
    Future<void> Function() onWorkerEmergencyBatch,
  ) async {
    try {
      await onWorkerEmergencyBatch();
    } catch (error, stackTrace) {
      _reportError(error, stackTrace, 'worker emergency batch wakeup');
    }
  }

  Future<void> _showForegroundMessage(
    BCallNotificationService notifications,
    RemoteMessage message,
  ) async {
    try {
      await notifications.showCallerUpdate(
        id: message.messageId?.hashCode ?? DateTime.now().millisecondsSinceEpoch,
        title: message.notification?.title ?? 'Caller identified',
        body: message.notification?.body ??
            (message.data['phone'] as String?) ??
            'A caller has been added to the verified list.',
        payload: message.data['phone'] as String?,
      );
    } catch (error, stackTrace) {
      _reportError(error, stackTrace, 'foreground caller notification');
    }
  }

  Future<void> _showAdminNotification(
    BCallNotificationService notifications,
    RemoteMessage message,
  ) async {
    final title = message.notification?.title ?? message.data['title'];
    final body = message.notification?.body ?? message.data['body'];
    if (title is! String || title.isEmpty || body is! String || body.isEmpty) {
      _reportError(
        const FormatException('Admin push notification is missing its title or body.'),
        StackTrace.current,
        'admin push notification',
      );
      return;
    }
    try {
      await notifications.showAdminNotification(
        id: message.messageId?.hashCode ??
            message.data['notificationId']?.hashCode ??
            DateTime.now().millisecondsSinceEpoch,
        title: title,
        body: body,
      );
    } catch (error, stackTrace) {
      _reportError(error, stackTrace, 'foreground admin notification');
    }
  }

  Future<void> _registerRefreshedToken(
    String token,
    Future<void> Function(String token) onToken,
  ) async {
    try {
      await onToken(token);
    } catch (error, stackTrace) {
      _reportError(error, stackTrace, 'FCM token registration');
    }
  }

  Future<void> _unregisterRefreshedToken(
    String token,
    Future<void> Function(String token) onUnregistered,
  ) async {
    try {
      await onUnregistered(token);
    } catch (error, stackTrace) {
      _reportError(error, stackTrace, 'FCM token removal');
    }
  }

  void _reportError(Object error, StackTrace stackTrace, String context) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: context,
      ),
    );
  }
}