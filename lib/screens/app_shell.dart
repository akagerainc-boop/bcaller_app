import 'dart:async';
import 'dart:io';

import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:internet_connection_checker_plus/internet_connection_checker_plus.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:flutter/rendering.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/app_locale.dart';
import '../core/app_strings.dart';
import '../Authontication/androidprotection.dart';
import '../Authontication/iphone_protection.dart';
import '../widgets/bottom_navbar.dart';
import '../widgets/call_now_panel.dart';
import 'business_directory_screen.dart';
import 'home_screen.dart';
import 'my_profile_screen.dart';
import 'number_lookup_screen.dart';
import 'recent_calls_screen.dart';
import '../core/phone_normalizer.dart';
import '../data/local_database.dart';
import '../domain/bcall_models.dart';
import '../services/bcall_services.dart';
import '../services/platform_protection.dart';
import '../widgets/bcall_widgets.dart';

/// Hosts the four tab screens (07 Home, 12 Calls, 13 Directory, 15 Profile)
/// above your existing HomeBottomNavBar.
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    this.initialIndex = 0,
    this.userName = 'BCall user',
    this.services,
  });

  final int initialIndex;
  final String userName;
  final BCallServices? services;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  late int _index = widget.initialIndex;
  bool _dialerOpen = false;
  InternetStatus? _connectionStatus;
  bool _connectionStatusError = false;
  StreamSubscription<InternetStatus>? _connectionSubscription;
  StreamSubscription<String>? _callerIdentifiedOpenSubscription;
  Timer? _homeAlertExpiryTimer;
  BCallServices? _services;
  AppLocaleController? _localeController;
  List<RecentLookupEntry> _recentLookups = const [];
  List<HomeAlert> _homeAlerts = const [];
  ProtectionSetupStatus? _protectionSetupStatus;
  bool _loadedRecentLookups = false;
  bool _contactSyncActive = false;
  bool _versionCheckReady = false;
  bool _versionCheckRunning = false;
  int? _installedBuildNumber;
  AppVersionPolicy? _appVersionPolicy;
  Object? _versionCheckError;
  String _languageCode = 'en';
  String _userName = 'BCall user';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _localeController = AppLocaleScope.maybeOf(context);
    if (_loadedRecentLookups) return;
    _loadedRecentLookups = true;
    _services = widget.services ?? BCallServicesScope.maybeOf(context);
    final services = _services;
    if (services != null) {
      unawaited(_loadProfilePrename(services));
      unawaited(_loadRecentLookups(services));
      unawaited(_processPendingNumbers(services));
      unawaited(_loadHomeAlerts(services));
      unawaited(_refreshProtectionSetupStatus(services));
      unawaited(_listenForUnknownCallTaps(services));
      _listenForCallerIdentifiedOpens(services);
      unawaited(_refreshAppVersionPolicy(services));
      unawaited(_loadLanguagePreference(services));
    } else {
      _versionCheckReady = true;
    }
  }

  @override
  void initState() {
    super.initState();
    _userName = widget.userName.trim().isEmpty
        ? 'BCall user'
        : widget.userName.trim();
    WidgetsBinding.instance.addObserver(this);
    _connectionSubscription = InternetConnection().onStatusChange.listen(
      (status) {
        if (!mounted) return;
        setState(() {
          _connectionStatus = status;
          _connectionStatusError = false;
        });
        if (status == InternetStatus.connected && _services != null) {
          unawaited(_loadProfilePrename(_services!));
          unawaited(_processPendingNumbers(_services!));
          unawaited(_refreshHomeAlerts(_services!));
          unawaited(_refreshAppVersionPolicy(_services!));
          unawaited(_loadLanguagePreference(_services!));
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        if (!mounted) return;
        setState(() => _connectionStatusError = true);
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stackTrace,
            library: 'internet connection monitor',
          ),
        );
      },
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _services != null) {
      unawaited(_loadProfilePrename(_services!));
      unawaited(_refreshProtectionSetupStatus(_services!));
      unawaited(_refreshHomeAlerts(_services!));
      unawaited(_refreshAppVersionPolicy(_services!));
      unawaited(_loadLanguagePreference(_services!));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final subscription = _connectionSubscription;
    if (subscription != null) unawaited(subscription.cancel());
    final callerIdentifiedSubscription = _callerIdentifiedOpenSubscription;
    if (callerIdentifiedSubscription != null) {
      unawaited(callerIdentifiedSubscription.cancel());
    }
    _services?.protection.clearUnknownCallTapHandler();
    _homeAlertExpiryTimer?.cancel();
    super.dispose();
  }

  void _setDialerOpen(bool open) {
    if (_dialerOpen == open) return;
    setState(() => _dialerOpen = open);
  }

  void _listenForCallerIdentifiedOpens(BCallServices services) {
    _callerIdentifiedOpenSubscription = services.callerIdentifiedOpenRequests
        .listen((phone) {
          if (mounted) unawaited(_openLookup(phone));
        });
  }

  void _goToHomeTab() {
    Navigator.of(context).popUntil((route) => route.isFirst);
    _setDialerOpen(false);
    if (_index != 0) setState(() => _index = 0);
  }

  Future<void> _loadRecentLookups(BCallServices services) async {
    try {
      final lookups = await services.recentLookups();
      if (mounted) setState(() => _recentLookups = lookups);
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'recent number lookups',
        ),
      );
    }
  }

  Future<void> _processPendingNumbers(BCallServices services) async {
    try {
      await services.processPendingNumbers();
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'pending caller identification',
        ),
      );
    }
  }

  Future<void> _loadProfilePrename(BCallServices services) async {
    try {
      var prename = await services.readProfilePrename();
      if (prename == null && await InternetConnection().hasInternetAccess) {
        final profilePrename = (await services.backend.getProfile()).prename
            .trim();
        if (profilePrename.isNotEmpty) {
          prename = profilePrename;
          await services.saveProfilePrename(profilePrename);
        }
      }
      final displayName = prename;
      if (displayName != null && displayName.isNotEmpty && mounted) {
        setState(() => _userName = displayName);
      }
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'profile greeting',
        ),
      );
    }
  }

  void _handlePrenameChanged(String prename) {
    final value = prename.trim();
    if (value.isEmpty || !mounted) return;
    setState(() => _userName = value);
  }

  Future<void> _listenForUnknownCallTaps(BCallServices services) async {
    try {
      await services.protection.listenForUnknownCallTaps(
        _scheduleUnknownCallTap,
      );
    } catch (error, stackTrace) {
      _reportHomeError(error, stackTrace, 'unknown call notification handler');
    }
  }

  Future<void> _loadHomeAlerts(BCallServices services) async {
    try {
      final cached = await services.cachedHomeAlerts();
      if (mounted) {
        setState(() => _homeAlerts = cached);
        _scheduleHomeAlertExpiry(cached);
      }
    } catch (error, stackTrace) {
      _reportHomeError(error, stackTrace, 'cached home alerts');
    }
    await _refreshHomeAlerts(services);
  }

  Future<void> _refreshHomeAlerts(BCallServices services) async {
    final alerts = await services.refreshHomeAlerts();
    if (mounted && alerts != null) {
      setState(() => _homeAlerts = alerts);
      _scheduleHomeAlertExpiry(alerts);
    }
  }

  Future<void> _refreshAppVersionPolicy(BCallServices services) async {
    if (_versionCheckRunning) return;
    if (!Platform.isAndroid && !Platform.isIOS) {
      if (mounted) setState(() => _versionCheckReady = true);
      return;
    }
    _versionCheckRunning = true;
    final platform = Platform.isAndroid ? 'android' : 'ios';
    try {
      final packageInfo = await PackageInfo.fromPlatform();
      final installedBuild = int.tryParse(packageInfo.buildNumber);
      if (installedBuild == null || installedBuild < 1) {
        throw const FormatException(
          'The installed app build number is invalid.',
        );
      }
      final cached = await services.cachedAppVersionPolicy(platform);
      if (mounted) {
        setState(() {
          _installedBuildNumber = installedBuild;
          _appVersionPolicy = cached;
          _versionCheckReady = true;
          _versionCheckError = null;
        });
      }
      final latest = await services.refreshAppVersionPolicy(platform);
      if (mounted) {
        setState(() {
          _appVersionPolicy = latest ?? cached;
          _versionCheckError = null;
        });
      }
    } catch (error, stackTrace) {
      _reportHomeError(error, stackTrace, 'minimum app version policy');
      if (mounted) {
        setState(() {
          _versionCheckReady = true;
          _versionCheckError = error;
        });
      }
    } finally {
      _versionCheckRunning = false;
      if (mounted &&
          _versionCheckReady &&
          _versionCheckError == null &&
          _appVersionPolicy?.requiresUpdate(_installedBuildNumber ?? 0) !=
              true) {
        unawaited(_maybeSyncPhoneContacts(services));
      }
    }
  }

  Future<void> _maybeSyncPhoneContacts(BCallServices services) async {
    if (!mounted ||
        _contactSyncActive ||
        (!Platform.isAndroid && !Platform.isIOS) ||
        services.isMock ||
        !_versionCheckReady ||
        _versionCheckError != null ||
        _appVersionPolicy?.requiresUpdate(_installedBuildNumber ?? 0) == true) {
      return;
    }
    _contactSyncActive = true;
    try {
      final accountPhone = await services.sessionStore.readPhone();
      if (accountPhone == null || accountPhone.isEmpty) return;

      final preferences = await SharedPreferences.getInstance();
      final consentKey =
          'bcall_${Platform.operatingSystem}_contacts_'
          '${accountPhone.replaceAll(RegExp(r'[^0-9]'), '')}';
      final consentState = preferences.getString(consentKey);
      if (consentState == 'complete' || consentState == 'declined') return;

      if (consentState != 'accepted') {
        if (!mounted) return;
        final accepted = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (context) => AlertDialog(
            title: const Text('Share your phone contacts with BCall?'),
            content: const Text(
              "BCall can upload all phone numbers available in your address "
              "book to its processing service to identify callers. Contact "
              "names, photos, and email addresses are not uploaded. This is a "
              "one-time sync. Continue only if you are authorized to share "
              "these numbers.",
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Not now'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Continue'),
              ),
            ],
          ),
        );
        if (!mounted) return;
        if (accepted != true) {
          await preferences.setString(consentKey, 'declined');
          return;
        }
        await preferences.setString(consentKey, 'accepted');
      }

      if (!await InternetConnection().hasInternetAccess) return;

      final permission = await FlutterContacts.permissions.request(
        PermissionType.read,
      );
      if (!mounted) return;
      if (permission != PermissionStatus.granted &&
          permission != PermissionStatus.limited) {
        await preferences.setString(consentKey, 'declined');
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Contacts permission was not granted. No contacts were uploaded.',
            ),
          ),
        );
        return;
      }

      final contacts = await FlutterContacts.getAll(
        properties: const {ContactProperty.phone},
      );
      final numbers = <String>{};
      for (final contact in contacts) {
        for (final phone in contact.phones) {
          try {
            numbers.add(const PhoneNumberNormalizer().normalize(phone.number));
          } on FormatException {
            continue;
          }
        }
      }

      if (numbers.isEmpty) {
        await preferences.setString(consentKey, 'complete');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('No valid phone numbers were found.')),
          );
        }
        return;
      }

      if (!mounted) return;
      final sortedNumbers = numbers.toList()..sort();
      final progress = ValueNotifier<String>('Preparing phone numbers...');
      final progressRoute = showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (context) => PopScope(
          canPop: false,
          child: AlertDialog(
            title: const Text('Sharing contacts'),
            content: ValueListenableBuilder<String>(
              valueListenable: progress,
              builder: (context, message, _) => Row(
                children: [
                  const SizedBox(
                    width: 22,
                    height: 22,
                    child: BCallLoadingIndicator(radius: 10),
                  ),
                  const SizedBox(width: 16),
                  Expanded(child: Text(message)),
                ],
              ),
            ),
          ),
        ),
      );
      await Future<void>.delayed(Duration.zero);

      var submitted = 0;
      var alreadyIdentified = 0;
      var skipped = 0;
      const batchSize = 1000;
      try {
        for (var start = 0; start < sortedNumbers.length; start += batchSize) {
          if (start > 0) {
            await Future<void>.delayed(const Duration(seconds: 12));
          }
          final end = start + batchSize < sortedNumbers.length
              ? start + batchSize
              : sortedNumbers.length;
          progress.value =
              'Uploading ${start + 1}-$end of ${sortedNumbers.length} numbers...';
          final result = await services.submitContacts(
            sortedNumbers.sublist(start, end),
          );
          submitted += result.submitted;
          alreadyIdentified += result.alreadyIdentified;
          skipped += result.duplicatesRemoved + result.selfNumbersSkipped;
        }
      } finally {
        if (mounted) Navigator.of(context, rootNavigator: true).pop();
        await progressRoute;
        progress.dispose();
      }

      await preferences.setString(consentKey, 'complete');
      if (mounted) {
        final skippedSummary = skipped == 0 ? '.' : ', $skipped skipped.';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '$submitted numbers sent for processing; '
              '$alreadyIdentified already identified$skippedSummary',
            ),
          ),
        );
      }
    } catch (error, stackTrace) {
      _reportHomeError(error, stackTrace, 'phone contacts sync');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Contact upload did not finish. BCall will retry when you are online.',
            ),
          ),
        );
      }
    } finally {
      _contactSyncActive = false;
    }
  }

  Future<void> _loadLanguagePreference(BCallServices services) async {
    try {
      final cached = await services.cachedLanguagePreference();
      if (mounted) {
        setState(() => _languageCode = cached);
        _localeController?.setLanguageCode(cached);
      }
      await services.syncPendingLanguagePreference();
      final settings = await services.backend.getSettings();
      final remoteLanguage = settings['language'];
      if (remoteLanguage == null) return;
      if (remoteLanguage is! String ||
          !const {'en', 'rw', 'fr'}.contains(remoteLanguage)) {
        throw const FormatException('Invalid language preference response.');
      }
      await services.identityDatabase.setLocalSetting(
        'language',
        remoteLanguage,
      );
      if (mounted) {
        setState(() => _languageCode = remoteLanguage);
        _localeController?.setLanguageCode(remoteLanguage);
      }
    } catch (error, stackTrace) {
      _reportHomeError(error, stackTrace, 'language preference refresh');
    }
  }

  Future<void> _openRequiredStore() async {
    final storeUrl = _appVersionPolicy?.storeUrl;
    if (storeUrl == null) return;
    try {
      final launched = await launchUrl(
        Uri.parse(storeUrl),
        mode: LaunchMode.externalApplication,
      );
      if (!launched) throw StateError('The app store could not be opened.');
    } catch (error, stackTrace) {
      _reportHomeError(error, stackTrace, 'app store launch');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              appText(
                context,
                'Could not open the app store. Try again later.',
              ),
            ),
          ),
        );
      }
    }
  }

  Widget _buildMandatoryUpdate() {
    final minimumBuild = _appVersionPolicy?.minimumBuild;
    final storeUrl = _appVersionPolicy?.storeUrl;
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.system_update_alt_rounded,
                      size: 54,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(height: 22),
                    Text(
                      appText(context, 'Update required'),
                      style: Theme.of(context).textTheme.headlineSmall,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      appText(
                        context,
                        'This version of BCall is no longer supported. Update to continue using the app.',
                      ),
                      textAlign: TextAlign.center,
                    ),
                    if (minimumBuild != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        '${appText(context, 'Required build:')} $minimumBuild',
                      ),
                    ],
                    if (storeUrl == null) ...[
                      const SizedBox(height: 16),
                      Text(
                        appText(
                          context,
                          'The update link is temporarily unavailable. Connect to the internet and try again.',
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: () {
                          final services = _services;
                          if (services != null) {
                            unawaited(_refreshAppVersionPolicy(services));
                          }
                        },
                        child: Text(appText(context, 'Retry')),
                      ),
                    ] else ...[
                      const SizedBox(height: 24),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _openRequiredStore,
                          icon: const Icon(Icons.open_in_new),
                          label: Text(appText(context, 'Update app')),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _scheduleHomeAlertExpiry(List<HomeAlert> alerts) {
    _homeAlertExpiryTimer?.cancel();
    final now = DateTime.now();
    DateTime? nextExpiry;
    for (final alert in alerts) {
      final endsAt = alert.endsAt;
      if (endsAt != null &&
          endsAt.isAfter(now) &&
          (nextExpiry == null || endsAt.isBefore(nextExpiry))) {
        nextExpiry = endsAt;
      }
    }
    if (nextExpiry == null) return;
    _homeAlertExpiryTimer = Timer(nextExpiry.difference(now), () {
      if (!mounted) return;
      setState(() {});
      _scheduleHomeAlertExpiry(_homeAlerts);
    });
  }

  Future<void> _refreshProtectionSetupStatus(BCallServices services) async {
    try {
      final status = await services.refreshProtectionSetupStatus();
      if (mounted) setState(() => _protectionSetupStatus = status);
    } catch (error, stackTrace) {
      _reportHomeError(error, stackTrace, 'caller protection setup status');
      if (mounted) {
        setState(
          () => _protectionSetupStatus = const ProtectionSetupStatus(
            callerIdentification: false,
            notifications: false,
            overlay: false,
            backgroundSync: false,
          ),
        );
      }
    }
  }

  List<String> get _missingSetupItems {
    final status = _protectionSetupStatus;
    if (status == null) return const [];
    final missing = <String>[];
    if (!status.callerIdentification) {
      missing.add(Platform.isIOS ? 'callDirectory' : 'callerIdentification');
    }
    if (!status.notifications) missing.add('notifications');
    if (Platform.isAndroid && !status.overlay) missing.add('overlay');
    if (Platform.isAndroid && !status.backgroundSync) {
      missing.add('backgroundSync');
    }
    return missing;
  }

  Future<void> _scheduleUnknownCallTap(String phone) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_handleUnknownCallTap(phone));
    });
    return Future<void>.value();
  }

  Future<void> _handleUnknownCallTap(String phone) async {
    final services = _services;
    if (services == null) return;
    try {
      await services.submitEmergencyNumber(phone);
      if (_connectionStatus == InternetStatus.connected) {
        await _openLookup(phone);
      } else {
        await services.protection.openInternetConnectivityPanel();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                appText(
                  context,
                  'The number is queued and will be sent when you are online.',
                ),
              ),
            ),
          );
        }
      }
    } catch (error, stackTrace) {
      _reportHomeError(error, stackTrace, 'unknown call notification');
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }

  Future<void> _openIdentificationGuide() async {
    String? candidate;
    String? clipboardError;
    final services = _services;
    final pageContext = context;
    await showDialog<void>(
      context: pageContext,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogBuilderContext, setDialogState) => AlertDialog(
          title: Text(appText(dialogBuilderContext, 'Identify this number')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  appText(
                    dialogBuilderContext,
                    'Open the Phone app and tap Recents.',
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  appText(
                    dialogBuilderContext,
                    'Touch and hold the missed number, then choose Copy.',
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  appText(
                    dialogBuilderContext,
                    'Return here, paste the number, check it, then submit.',
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  appText(
                    dialogBuilderContext,
                    'iPhone may ask for permission to paste. Choose Allow.',
                  ),
                ),
                if (candidate != null) ...[
                  const SizedBox(height: 14),
                  SelectableText(candidate!),
                ],
                if (clipboardError != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    clipboardError!,
                    style: TextStyle(
                      color: Theme.of(dialogBuilderContext).colorScheme.error,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () async {
                try {
                  final text = (await Clipboard.getData(Clipboard.kTextPlain))
                      ?.text
                      ?.trim();
                  if (text == null || text.isEmpty) {
                    throw const FormatException('No phone number was copied.');
                  }
                  final phone = const PhoneNumberNormalizer().normalize(text);
                  setDialogState(() {
                    candidate = phone;
                    clipboardError = null;
                  });
                } on FormatException catch (error) {
                  setDialogState(() => clipboardError = error.message);
                } on PlatformException catch (error, stackTrace) {
                  _reportHomeError(
                    error,
                    stackTrace,
                    'iPhone call number clipboard',
                  );
                  setDialogState(
                    () => clipboardError =
                        error.message ?? 'Could not read the number.',
                  );
                }
              },
              child: Text(appText(dialogBuilderContext, 'Paste from Recents')),
            ),
            if (candidate != null && services != null)
              FilledButton(
                onPressed: () async {
                  final phone = candidate!;
                  try {
                    await services.submitEmergencyNumber(phone);
                    if (dialogContext.mounted) {
                      Navigator.of(dialogContext).pop();
                    }
                    if (_connectionStatus == InternetStatus.connected &&
                        mounted) {
                      unawaited(_openLookup(phone));
                    } else if (pageContext.mounted) {
                      ScaffoldMessenger.of(pageContext).showSnackBar(
                        SnackBar(
                          content: Text(
                            appText(
                              pageContext,
                              'The number is queued and will be sent when you are online.',
                            ),
                          ),
                        ),
                      );
                    }
                  } catch (error, stackTrace) {
                    _reportHomeError(
                      error,
                      stackTrace,
                      'iPhone unknown number submission',
                    );
                    setDialogState(() => clipboardError = error.toString());
                  }
                },
                child: Text(
                  appText(dialogBuilderContext, 'Submit for identification'),
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _reportHomeError(Object error, StackTrace stackTrace, String library) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: library,
      ),
    );
  }

  Future<void> _openProtectionSetup() async {
    final services = _services;
    if (services == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Caller ID setup is not available.')),
      );
      return;
    }
    final page = Platform.isIOS
        ? const IphoneProtectionScreen(returnToPreviousScreen: true)
        : AndroidProtectionScreen(
            returnToPreviousScreen: true,
            onNotNow: () => Navigator.of(context).pop(),
          );
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => BCallServicesScope(services: services, child: page),
      ),
    );
    if (mounted) await _refreshProtectionSetupStatus(services);
  }

  Future<void> _openSetupItem(String item) async {
    final services = _services;
    if (services == null) return;
    try {
      switch (item) {
        case 'callerIdentification':
        case 'callDirectory':
          await _openProtectionSetup();
          return;
        case 'notifications':
          if (!await services.protection.requestNotificationPermission()) {
            await services.protection.openAppSettings();
          }
          break;
        case 'overlay':
          await services.protection.requestOverlayPermission();
          break;
        case 'backgroundSync':
          await services.protection.openAppSettings();
          break;
      }
      if (mounted) await _refreshProtectionSetupStatus(services);
    } catch (error, stackTrace) {
      _reportHomeError(error, stackTrace, 'caller protection setup action');
    }
  }

  Future<void> _openLookup(String input) async {
    final services = _services;
    if (services == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Number lookup is not available.')),
      );
      return;
    }
    late final String phone;
    try {
      phone = const PhoneNumberNormalizer().normalize(input);
    } on FormatException catch (error) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
      return;
    }
    _setDialerOpen(false);
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => NumberLookupScreen(services: services, phone: phone),
      ),
    );
    await _loadRecentLookups(services);
  }

  @override
  Widget build(BuildContext context) {
    if (!_versionCheckReady) {
      return const Scaffold(
        body: Center(child: BCallLoadingIndicator(radius: 16)),
      );
    }
    if (_versionCheckError != null && _appVersionPolicy == null) {
      return PopScope(
        canPop: false,
        child: Scaffold(
          body: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline, size: 48),
                    const SizedBox(height: 16),
                    Text(
                      appText(context, 'Could not verify this app version.'),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () {
                        final services = _services;
                        if (services != null) {
                          unawaited(_refreshAppVersionPolicy(services));
                        }
                      },
                      child: Text(appText(context, 'Retry')),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    if (_appVersionPolicy?.requiresUpdate(_installedBuildNumber ?? 0) == true) {
      return _buildMandatoryUpdate();
    }
    final keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 0;
    return PopScope(
      canPop: !_dialerOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _setDialerOpen(false);
      },
      child: Scaffold(
        body: NotificationListener<UserScrollNotification>(
          onNotification: (notification) {
            if (notification.direction == ScrollDirection.reverse) {
              _setDialerOpen(false);
            }
            return false;
          },
          child: IndexedStack(
            index: _index,
            children: [
              HomeScreen(
                userName: _userName,
                connectionStatus: _connectionStatus,
                connectionStatusError: _connectionStatusError,
                recentLookups: _recentLookups,
                homeAlerts: _homeAlerts,
                languageCode: _languageCode,
                missingSetupItems: _missingSetupItems,
                onCompleteSetup: _openProtectionSetup,
                onSetupItemTap: _openSetupItem,
                showIosUnknownCallGuide: Platform.isIOS,
                onOpenIosIdentificationGuide: _openIdentificationGuide,
                onSearch: _openLookup,
                onLookupTap: _openLookup,
                onSeeAll: () {
                  _setDialerOpen(false);
                  setState(() => _index = 1);
                },
              ),
              RecentCallsScreen(
                connectionStatus: _connectionStatus,
                connectionStatusError: _connectionStatusError,
                services: _services,
                contactsOnly: Platform.isIOS,
              ),
              BusinessDirectoryScreen(
                services: _services,
                onGoHome: _goToHomeTab,
              ),
              MyProfileScreen(
                services: _services,
                onPrenameChanged: _handlePrenameChanged,
                onGoHome: _goToHomeTab,
              ),
            ],
          ),
        ),
        bottomNavigationBar: keyboardVisible
            ? null
            : SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CallNowPanel(
                      expanded: _dialerOpen,
                      onExpandedChanged: _setDialerOpen,
                    ),
                    HomeBottomNavBar(
                      currentIndex: _index,
                      isIos: Platform.isIOS,
                      onSelected: (index) {
                        _setDialerOpen(false);
                        setState(() => _index = index);
                      },
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
