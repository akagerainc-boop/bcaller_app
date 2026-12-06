import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart' as ph;

import '../core/bcall_theme.dart';
import '../core/app_locale.dart';
import '../core/app_strings.dart';
import '../services/bcall_services.dart';
import '../widgets/bcall_widgets.dart';
import '../Authontication/androidprotection.dart';
import '../Authontication/iphone_protection.dart';
import 'language_appearance_screen.dart';

/// Figma 17 — Settings.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    this.themeMode,
    this.onThemeChanged,
    this.services,
  });

  final ThemeMode? themeMode;
  final ValueChanged<ThemeMode>? onThemeChanged;
  final BCallServices? services;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  BCallServices? _services;
  AppLocaleController? _localeController;
  bool _started = false;
  bool _loading = true;
  bool _saving = false;
  Object? _error;
  bool _wifiOnlySync = false;
  bool _uploadUnknownNumbers = false;
  bool _notificationsEnabled = false;
  bool _showCallerNamesOnLockScreen = false;
  bool _callerIdEnabled = false;
  String _language = 'en';
  String _profileVisibility = 'nobody';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _localeController = AppLocaleScope.maybeOf(context);
    if (_started) return;
    _started = true;
    _services = widget.services ?? BCallServicesScope.maybeOf(context);
    unawaited(_loadSettings());
  }

  Future<void> _loadSettings() async {
    final services = _services;
    if (services == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final localLanguage = await services.cachedLanguagePreference();
      final settings = await services.backend.getSettings();
      final language = const {'en', 'rw', 'fr'}.contains(settings['language'])
          ? settings['language'] as String
          : localLanguage;
      await services.identityDatabase.setLocalSetting('language', language);
      _localeController?.setLanguageCode(language);
      final localUnknownConsent = await services.identityDatabase
          .getLocalSetting('upload_unknown_numbers');
      final localWifiOnly = await services.identityDatabase.getLocalSetting(
        'wifi_only_sync',
      );
      final localNotifications = await services.identityDatabase
          .getLocalSetting('notifications_enabled');
      final localShowCallerNames = await services.identityDatabase
          .getLocalSetting('show_caller_names_on_lock_screen');
      var callerIdEnabled = false;
      if (Platform.isAndroid) {
        callerIdEnabled = await services.protection.getCallerIdEnabled();
      } else if (Platform.isIOS) {
        callerIdEnabled = await services.protection.getIosDirectoryEnabled();
      }
      final notificationStatus = Platform.isAndroid || Platform.isIOS
          ? await ph.Permission.notification.status
          : ph.PermissionStatus.denied;
      final notificationsEnabled = localNotifications == null
          ? settings['notificationsEnabled'] == true &&
                notificationStatus.isGranted
          : localNotifications == 'true' && notificationStatus.isGranted;
      if (localNotifications == null) {
        await services.initializeNotificationPreference(notificationsEnabled);
      }
      if (!mounted) return;
      setState(() {
        _wifiOnlySync = localWifiOnly == null
            ? settings['wifiOnlySync'] == true
            : localWifiOnly == 'true';
        _uploadUnknownNumbers = localUnknownConsent == null
            ? settings['uploadUnknownNumbers'] == true
            : localUnknownConsent == 'true';
        _notificationsEnabled = notificationsEnabled;
        _showCallerNamesOnLockScreen = localShowCallerNames == null
            ? settings['showCallerNamesOnLockScreen'] == true
            : localShowCallerNames == 'true';
        _callerIdEnabled = callerIdEnabled;
        _profileVisibility =
            settings['profileVisibility'] as String? ?? 'nobody';
        _language = language;
        _loading = false;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error;
          _loading = false;
        });
      }
    }
  }

  Future<bool> _saveLanguagePreference(String language) async {
    final services = _services;
    if (services == null) return false;
    setState(() => _saving = true);
    try {
      final synced = await services.saveLanguagePreference(language);
      _localeController?.setLanguageCode(language);
      if (mounted) {
        setState(() => _language = language);
        if (!synced) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Language saved on this device. It will sync when you are online.',
              ),
            ),
          );
        }
      }
      return synced;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _openLanguageAppearance(ThemeMode themeMode) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => LanguageAppearanceScreen(
          initialThemeMode: themeMode,
          initialLanguage: _language,
          onLanguageChanged: _saveLanguagePreference,
          onThemeChanged: widget.onThemeChanged,
        ),
      ),
    );
  }

  Future<void> _saveBoolean(String key, bool value) async {
    final services = _services;
    if (services == null || _saving) return;
    setState(() => _saving = true);
    try {
      await services.saveSetting(key, value);
      if (mounted) {
        setState(() {
          if (key == 'wifiOnlySync') _wifiOnlySync = value;
          if (key == 'uploadUnknownNumbers') _uploadUnknownNumbers = value;
          if (key == 'notificationsEnabled') _notificationsEnabled = value;
          if (key == 'showCallerNamesOnLockScreen') {
            _showCallerNamesOnLockScreen = value;
          }
        });
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save this setting: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _setNotifications(bool enabled) async {
    final services = _services;
    if (services == null) return;
    if (enabled) {
      final granted = await services.protection.requestNotificationPermission();
      if (!granted) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Allow notifications in device settings to enable alerts.',
              ),
            ),
          );
        }
        return;
      }
    }
    await _saveBoolean('notificationsEnabled', enabled);
  }

  void _openProtection() {
    final page = Platform.isIOS
        ? const IphoneProtectionScreen()
        : const AndroidProtectionScreen();
    Navigator.push(context, MaterialPageRoute(builder: (_) => page)).then((_) {
      unawaited(_loadSettings());
    });
  }

  Future<void> _changeProfileVisibility() async {
    final options = <(String, String)>[
      ('nobody', 'Nobody'),
      ('contacts', 'My contacts'),
      ('everyone', 'Everyone'),
    ];
    final selected = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: context.bc.bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const BSectionLabel('Who can find your name?'),
              const SizedBox(height: 8),
              for (final option in options)
                BOptionRow(
                  title: option.$2,
                  selected: _profileVisibility == option.$1,
                  onTap: () => Navigator.pop(sheetContext, option.$1),
                ),
            ],
          ),
        ),
      ),
    );
    if (selected == null || selected == _profileVisibility) return;
    final services = _services;
    if (services == null) return;
    setState(() => _saving = true);
    try {
      await services.backend.saveSettings({'profileVisibility': selected});
      if (mounted) setState(() => _profileVisibility = selected);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not update profile visibility: $error'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bc = context.bc;
    final themeMode = widget.themeMode ?? ThemeMode.system;
    return BCallScaffold(
      children: [
        const BCallBackHeader(label: 'BCall'),
        const SizedBox(height: 20),
        BHeading(
          appText(context, 'Settings'),
          subtitle: appText(context, 'Keep BCall working the way you want.'),
        ),
        const SizedBox(height: 20),
        if (_loading)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: BCallLoadingIndicator(radius: 16),
            ),
          )
        else if (_error != null)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              BNote('Could not load preferences: $_error'),
              TextButton.icon(
                onPressed: _loadSettings,
                icon: const Icon(Icons.refresh),
                label: const Text('Try again'),
              ),
            ],
          )
        else ...[
          BCard(
            padding: const EdgeInsets.fromLTRB(21, 21, 21, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const BSectionLabel('Protection'),
                const SizedBox(height: 12),
                BListRow(
                  icon: BIcons.shield,
                  title: 'Caller identification',
                  subtitle: _callerIdEnabled
                      ? 'Enabled on this device'
                      : 'Not enabled',
                  onTap: _openProtection,
                ),
                BListRow(
                  icon: BIcons.support,
                  title: 'Notifications',
                  subtitle: _notificationsEnabled ? 'On' : 'Off',
                  trailing: BSwitch(
                    value: _notificationsEnabled,
                    onChanged: _saving ? (_) {} : _setNotifications,
                  ),
                ),
                BListRow(
                  icon: BIcons.eye,
                  title: appText(context, 'Show caller names on lock screen'),
                  subtitle: appText(
                    context,
                    _showCallerNamesOnLockScreen
                        ? 'Names and occupations are visible'
                        : 'Hide caller details until BCall opens',
                  ),
                  trailing: BSwitch(
                    value: _showCallerNamesOnLockScreen,
                    onChanged: _saving
                        ? (_) {}
                        : (value) => _saveBoolean(
                            'showCallerNamesOnLockScreen',
                            value,
                          ),
                  ),
                ),
                if (Platform.isAndroid)
                  BListRow(
                    icon: BIcons.question,
                    title: 'Identify unknown callers',
                    subtitle: _uploadUnknownNumbers
                        ? 'Optional sharing · On'
                        : 'Optional sharing · Off',
                    trailing: BSwitch(
                      value: _uploadUnknownNumbers,
                      onChanged: _saving
                          ? (_) {}
                          : (value) =>
                                _saveBoolean('uploadUnknownNumbers', value),
                    ),
                  ),
                if (Platform.isAndroid)
                  BListRow(
                    icon: BIcons.clock,
                    title: 'Download on Wi-Fi only',
                    subtitle: _wifiOnlySync ? 'On' : 'Off',
                    trailing: BSwitch(
                      value: _wifiOnlySync,
                      onChanged: _saving
                          ? (_) {}
                          : (value) => _saveBoolean('wifiOnlySync', value),
                    ),
                  ),
                const SizedBox(height: 8),
                Text(
                  'Unknown caller numbers are shared only when enabled. Contacts and call logs are never uploaded.',
                  style: context.bcText(11, color: bc.muted, height: 1.5),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          BCard(
            padding: const EdgeInsets.fromLTRB(21, 21, 21, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const BSectionLabel('Preferences'),
                const SizedBox(height: 12),
                BListRow(
                  icon: BIcons.lock,
                  title: 'Profile visibility',
                  subtitle: switch (_profileVisibility) {
                    'contacts' => 'My contacts',
                    'everyone' => 'Everyone',
                    _ => 'Nobody · Private by default',
                  },
                  onTap: _changeProfileVisibility,
                ),
                BListRow(
                  icon: BIcons.globe,
                  title: appText(context, 'App language'),
                  subtitle: switch (_language) {
                    'rw' => appText(context, 'Kinyarwanda'),
                    'fr' => appText(context, 'French'),
                    _ => appText(context, 'English'),
                  },
                  onTap: () => _openLanguageAppearance(themeMode),
                ),
                BListRow(
                  icon: BIcons.sun,
                  title: appText(context, 'Appearance'),
                  subtitle: switch (themeMode) {
                    ThemeMode.system => appText(context, 'Use device setting'),
                    ThemeMode.light => appText(context, 'Light'),
                    ThemeMode.dark => appText(context, 'Dark'),
                  },
                  onTap: () => _openLanguageAppearance(themeMode),
                ),
                const BListRow(
                  icon: BIcons.plan,
                  title: 'Subscription',
                  subtitle: 'Free · Paid plans are not available',
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          BCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Privacy & support',
                  style: context.bcText(14, weight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Text(
                  'BCall does not upload your contacts or call logs. Review the privacy policy before enabling optional caller-number sharing.',
                  style: context.bcText(12, color: bc.muted, height: 1.5),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 20),
        Text(
          'BCALL 1.0',
          style: context.bcText(
            9,
            weight: FontWeight.w500,
            color: bc.muted,
            spacing: 1.2,
          ),
        ),
      ],
    );
  }
}
