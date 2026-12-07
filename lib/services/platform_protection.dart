import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart' as ph;

class ProtectionSetupStatus {
  const ProtectionSetupStatus({
    required this.callerIdentification,
    required this.notifications,
    required this.overlay,
    required this.backgroundSync,
  });

  final bool callerIdentification;
  final bool notifications;
  final bool overlay;
  final bool backgroundSync;

  bool get complete =>
      callerIdentification && notifications && overlay && backgroundSync;
}

class PlatformProtection {
  PlatformProtection({FlutterLocalNotificationsPlugin? notifications})
    : _notifications = notifications ?? FlutterLocalNotificationsPlugin();

  static const _channel = MethodChannel('bcall/native');
  final FlutterLocalNotificationsPlugin _notifications;

  Future<bool> getCallerIdEnabled() async {
    if (!Platform.isAndroid) return false;
    return await _channel.invokeMethod<bool>('isScreeningRoleHeld') ?? false;
  }

  Future<bool> requestCallerIdRole() async {
    if (!Platform.isAndroid) return false;
    return await _channel.invokeMethod<bool>('requestScreeningRole') ?? false;
  }

  Future<bool> getOverlayEnabled() async {
    if (!Platform.isAndroid) return false;
    return await _channel.invokeMethod<bool>('isOverlayAllowed') ?? false;
  }

  Future<bool> requestOverlayPermission() async {
    if (!Platform.isAndroid) return false;
    return await _channel.invokeMethod<bool>('requestOverlayPermission') ??
        false;
  }

  Future<bool> requestNotificationPermission() async {
    if (Platform.isAndroid) {
      final status = await ph.Permission.notification.request();
      return status.isGranted;
    }
    if (Platform.isIOS) {
      final result = await _notifications
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >()
          ?.requestPermissions(alert: true, badge: true, sound: true);
      return result ?? false;
    }
    return false;
  }

  Future<bool> getNotificationPermission() async =>
      (await ph.Permission.notification.status).isGranted;

  Future<ProtectionSetupStatus> getSetupStatus({
    required bool backgroundSyncScheduled,
  }) async {
    if (!Platform.isAndroid && !Platform.isIOS) {
      return const ProtectionSetupStatus(
        callerIdentification: true,
        notifications: true,
        overlay: true,
        backgroundSync: true,
      );
    }
    final notifications = await getNotificationPermission();
    if (Platform.isAndroid) {
      return ProtectionSetupStatus(
        callerIdentification: await getCallerIdEnabled(),
        notifications: notifications,
        overlay: await getOverlayEnabled(),
        backgroundSync: backgroundSyncScheduled,
      );
    }
    if (Platform.isIOS) {
      return ProtectionSetupStatus(
        callerIdentification: await getIosDirectoryEnabled(),
        notifications: notifications,
        overlay: true,
        backgroundSync: true,
      );
    }
    throw UnsupportedError('Caller protection is unavailable on this device.');
  }

  Future<bool> getIosDirectoryEnabled() async {
    if (!Platform.isIOS) return false;
    return await _channel.invokeMethod<bool>('isCallDirectoryEnabled') ?? false;
  }

  Future<bool> reloadIosDirectory() async {
    if (!Platform.isIOS) return false;
    return await _channel.invokeMethod<bool>('reloadCallDirectory') ?? false;
  }

  Future<String?> getIosSharedDatabasePath() async {
    if (!Platform.isIOS) return null;
    return _channel.invokeMethod<String>('getSharedDatabasePath');
  }

  Future<void> openIosCallDirectorySettings() async {
    if (!Platform.isIOS) return;
    await _channel.invokeMethod<void>('openCallDirectorySettings');
  }

  Future<void> openInternetConnectivityPanel() async {
    if (!Platform.isAndroid) return;
    await _channel.invokeMethod<void>('openInternetConnectivityPanel');
  }

  Future<void> listenForUnknownCallTaps(
    Future<void> Function(String phone) onTap,
  ) async {
    if (!Platform.isAndroid) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method != 'unknownCallTapped') return;
      final pending = await _channel.invokeMethod<String>(
        'consumePendingUnknownCall',
      );
      final phone = pending ?? call.arguments as String?;
      if (phone != null && phone.isNotEmpty) await onTap(phone);
    });
    final pending = await _channel.invokeMethod<String>(
      'consumePendingUnknownCall',
    );
    if (pending != null && pending.isNotEmpty) await onTap(pending);
  }

  void clearUnknownCallTapHandler() {
    if (Platform.isAndroid) _channel.setMethodCallHandler(null);
  }

  Future<bool> openAppSettings() => ph.openAppSettings();
}

class BCallNotificationService {
  BCallNotificationService({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  static const callerChannel = AndroidNotificationChannel(
    'caller_id',
    'Caller identification',
    description: 'Caller identification and lookup updates.',
    importance: Importance.high,
  );
  static const syncChannel = AndroidNotificationChannel(
    'sync',
    'BCall sync',
    description: 'Quiet status notifications for BCall background updates.',
    importance: Importance.low,
  );
  static const adminNotificationsChannel = AndroidNotificationChannel(
    'admin_notifications',
    'BCall notifications',
    description: 'Important messages sent to your BCall account.',
    importance: Importance.high,
  );

  Future<void> initialize({
    Future<void> Function(String? payload)? onNotificationTap,
  }) async {
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const ios = DarwinInitializationSettings();
    await _plugin.initialize(
      settings: const InitializationSettings(android: android, iOS: ios),
      onDidReceiveNotificationResponse: (response) {
        final payload = response.payload;
        if (onNotificationTap != null) {
          unawaited(onNotificationTap(payload));
        }
      },
    );
    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await androidPlugin?.createNotificationChannel(callerChannel);
    await androidPlugin?.createNotificationChannel(syncChannel);
    await androidPlugin?.createNotificationChannel(adminNotificationsChannel);
  }

  Future<void> showCallerUpdate({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'caller_id',
          'Caller identification',
          channelDescription: 'Caller identification and lookup updates.',
          importance: Importance.high,
          priority: Priority.high,
          category: AndroidNotificationCategory.call,
        ),
        iOS: DarwinNotificationDetails(),
      ),
      payload: payload,
    );
  }

  Future<void> showAdminNotification({
    required int id,
    required String title,
    required String body,
  }) async {
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'admin_notifications',
          'BCall notifications',
          channelDescription: 'Important messages sent to your BCall account.',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: false,
          presentSound: true,
        ),
      ),
    );
  }

  Future<void> cancelAll() => _plugin.cancelAll();
}
