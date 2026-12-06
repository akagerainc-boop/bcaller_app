import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_phone_direct_caller/flutter_phone_direct_caller.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/phone_normalizer.dart';

class CallLauncher {
  CallLauncher._();

  static const _emergencyNumbers = {'112', '911'};
  static final _normalizer = PhoneNumberNormalizer();

  static Future<bool> placeCall(String input) async {
    final trimmed = input.trim();
    if (_emergencyNumbers.contains(trimmed)) {
      return _openDialer(trimmed);
    }

    final number = _normalizer.normalize(trimmed);
    if (!kIsWeb && Platform.isAndroid) {
      final permission = await Permission.phone.request();
      if (permission.isPermanentlyDenied) {
        await openAppSettings();
        return false;
      }
      if (permission.isGranted) {
        try {
          if (await FlutterPhoneDirectCaller.callNumber(number) == true) {
            return true;
          }
        } on PlatformException {
          return _openDialer(number);
        }
      }
    }
    return _openDialer(number);
  }

  static Future<bool> _openDialer(String number) =>
      launchUrl(Uri(scheme: 'tel', path: number));
}
