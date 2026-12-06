import 'dart:async';

import 'package:internet_connection_checker_plus/internet_connection_checker_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../core/bcall_theme.dart';
import '../core/app_strings.dart';
import '../core/network_retry.dart';
import '../core/theme_preference.dart';
import '../domain/bcall_models.dart';
import '../services/bcall_services.dart';
import '../widgets/bcall_widgets.dart';
import 'delete_data_screen.dart';
import 'profile_photo_screen.dart';
import 'register_business_screen.dart';
import 'settings_screen.dart';
import 'submit_contacts_screen.dart';
import '../Authontication/welcome.dart';
import 'business_dashboard_screen.dart';

/// Figma 15 — My profile (tab screen).
class MyProfileScreen extends StatefulWidget {
  const MyProfileScreen({
    super.key,
    this.services,
    this.hasInternetAccess,
    this.onPrenameChanged,
    this.onGoHome,
  });

  final BCallServices? services;
  final Future<bool> Function()? hasInternetAccess;
  final ValueChanged<String>? onPrenameChanged;
  final VoidCallback? onGoHome;

  @override
  State<MyProfileScreen> createState() => _MyProfileScreenState();
}

class _MyProfileScreenState extends State<MyProfileScreen> {
  BCallServices? _services;
  UserProfile? _profile;
  bool _loading = true;
  bool _offline = false;
  bool _started = false;
  bool _openingBusiness = false;
  Object? _error;
  BusinessAccount? _business;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _services = widget.services ?? BCallServicesScope.maybeOf(context);
    unawaited(_loadProfile());
    if (_services != null) unawaited(_loadSavedBusiness(_services!));
  }

  Future<void> _loadSavedBusiness(BCallServices services) async {
    try {
      final business = await services.readBusinessAccount();
      if (mounted) setState(() => _business = business);
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'saved business profile',
        ),
      );
    }
  }

  Future<void> _loadProfile() async {
    final services = _services;
    if (services == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    setState(() {
      _loading = true;
      _offline = false;
      _error = null;
    });
    try {
      final profile = await retryNetworkRequest(services.backend.getProfile);
      if (mounted) setState(() => _profile = profile);
    } catch (error) {
      if (mounted) {
        final offline = isNetworkRequestFailure(error);
        setState(() {
          _offline = offline;
          _error = offline ? null : error;
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<bool> _isCurrentlyOffline() async {
    try {
      final hasInternet =
          await (widget.hasInternetAccess?.call() ??
              InternetConnection().hasInternetAccess);
      return !hasInternet;
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'profile internet check',
        ),
      );
      return false;
    }
  }

  void _go(Widget page) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  Future<void> _editProfile() async {
    final services = _services;
    final profile = _profile;
    if (services == null || profile == null) return;

    final prename = TextEditingController(text: profile.prename);
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(appText(context, 'Edit profile')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: prename,
                decoration: InputDecoration(
                  labelText: appText(context, 'Occupation'),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(appText(context, 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(appText(context, 'Save')),
          ),
        ],
      ),
    );
    if (saved != true || !mounted) {
      prename.dispose();
      return;
    }

    try {
      final updated = await services.submitOccupationForProcessing(
        prename: prename.text.trim(),
      );
      if (mounted) {
        setState(() => _profile = updated);
        widget.onPrenameChanged?.call(updated.prename);
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${appText(context, 'Could not update your profile')}: $error',
            ),
          ),
        );
      }
    } finally {
      prename.dispose();
    }
  }

  Future<void> _signOut() async {
    final services = _services;
    if (services == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(appText(context, 'Sign out?')),
        content: Text(
          appText(context, 'Your BCall account will remain active.'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(appText(context, 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(appText(context, 'Sign out')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await services.signOut();
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const WelcomeScreen()),
        (_) => false,
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${appText(context, 'Could not sign out')}: $error'),
          ),
        );
      }
    }
  }

  Future<void> _openBusiness() async {
    final services = _services;
    if (_openingBusiness) return;
    setState(() => _openingBusiness = true);
    try {
      var business = await services?.readBusinessAccount();
      if (business == null) {
        _go(
          RegisterBusinessScreen(services: services, onGoHome: widget.onGoHome),
        );
        return;
      }

      if (!await _isCurrentlyOffline() && services != null) {
        try {
          business = await services.backend.getBusiness(business.id);
          await services.saveBusinessAccount(business);
        } catch (error) {
          if (!await _isCurrentlyOffline() && mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Could not refresh the business status. Showing the saved status: $error',
                ),
              ),
            );
          }
        }
      }
      if (!mounted) return;
      setState(() => _business = business);
      _go(
        BusinessDashboardScreen(
          business: business,
          services: services,
          onGoHome: widget.onGoHome,
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not open your business profile: $error'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _openingBusiness = false);
    }
  }

  String _businessSubtitle(BuildContext context) {
    final business = _business;
    if (business == null) return 'Register or manage a business';
    final status = switch (business.status) {
      'draft' => 'Phone verification pending',
      'submitted' => 'Pending business documents',
      'under_review' => 'Pending admin review',
      'approved' =>
        business.verified ? 'Business verified' : 'Business approved',
      'rejected' => 'More documents requested',
      _ => 'Business application',
    };
    return '${appText(context, status)} · ${appText(context, 'Open dashboard')}';
  }

  String _photoStatus(UserProfile profile) => switch (profile.photoStatus) {
    PhotoStatus.none => 'No photo added',
    PhotoStatus.uploaded => 'Photo uploaded',
    PhotoStatus.pendingReview => 'Photo awaiting review',
    PhotoStatus.approved => 'Photo approved',
    PhotoStatus.rejected =>
      'Photo rejected${profile.photoRejectReason == null ? '' : ': ${profile.photoRejectReason}'}',
  };

  @override
  Widget build(BuildContext context) {
    final bc = context.bc;
    final profile = _profile;
    return BCallScaffold(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                appText(context, 'My profile'),
                style: context.bcText(
                  30,
                  weight: FontWeight.w700,
                  spacing: -0.6,
                ),
              ),
            ),
            Icon(BIcons.shield, size: 24, color: bc.text),
          ],
        ),
        const SizedBox(height: 20),
        if (_loading)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: BCallLoadingIndicator(radius: 16),
            ),
          )
        else if (_offline && profile == null)
          BOfflineRetryButton(onRetry: _loadProfile)
        else if (_error != null)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              BNote('Could not load your profile: $_error'),
              TextButton.icon(
                onPressed: _loadProfile,
                icon: const Icon(Icons.refresh),
                label: Text(appText(context, 'Try again')),
              ),
            ],
          )
        else if (profile != null) ...[
          if (_offline) BOfflineRetryButton(onRetry: _loadProfile),
          BCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const BSectionLabel('Your private profile'),
                const SizedBox(height: 14),
                Text(
                  profile.prename.isEmpty
                      ? appText(context, 'Occupation pending')
                      : profile.prename,
                  style: context.bcText(
                    24,
                    weight: FontWeight.w700,
                    spacing: -0.4,
                  ),
                ),
                const SizedBox(height: 12),
                Text(profile.phone, style: context.bcText(14, color: bc.muted)),
                const SizedBox(height: 10),
                Text(
                  appText(context, _photoStatus(profile)),
                  style: context.bcText(12, color: bc.muted),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 18,
                  children: [
                    TextButton(
                      onPressed: _editProfile,
                      child: Text(appText(context, 'Edit profile')),
                    ),
                    TextButton(
                      onPressed: () =>
                          _go(ProfilePhotoScreen(profile: profile)),
                      child: Text(appText(context, 'Edit photo')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 18),
        BCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const BSectionLabel('Privacy'),
              const SizedBox(height: 14),
              BListRow(
                icon: BIcons.lock,
                title: 'Profile visibility',
                subtitle: profile?.profileComplete == true
                    ? 'Manage in Settings'
                    : 'Private by default',
                onTap: () => _go(
                  SettingsScreen(
                    themeMode: ThemePreferenceScope.of(context).themeMode,
                    onThemeChanged: ThemePreferenceScope.of(context)
                        .setThemeMode,
                    services: _services,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                appText(
                  context,
                  'Contacts stay on your device unless you choose specific numbers to submit.',
                ),
                style: context.bcText(11.5, color: bc.muted),
              ),
              const SizedBox(height: 8),
              BListRow(
                icon: Icons.contacts_outlined,
                title: 'Submit selected contacts',
                subtitle: 'Choose numbers to request identification processing',
                onTap: () => _go(SubmitContactsScreen(services: _services)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        BCard(
          padding: const EdgeInsets.symmetric(horizontal: 21, vertical: 14),
          child: Column(
            children: [
              BListRow(
                icon: BIcons.building,
                title: 'My business',
                subtitle: _businessSubtitle(context),
                onTap: _openingBusiness ? null : _openBusiness,
              ),
              BListRow(
                icon: BIcons.shield,
                title: 'Settings',
                subtitle: 'Protection, language and appearance',
                onTap: () {
                  final themePreferences = ThemePreferenceScope.of(context);
                  _go(
                    SettingsScreen(
                      themeMode: themePreferences.themeMode,
                      onThemeChanged: themePreferences.setThemeMode,
                      services: _services,
                    ),
                  );
                },
              ),
              BListRow(
                icon: Icons.logout,
                title: 'Sign out',
                subtitle: 'Sign out without deleting your account',
                onTap: _signOut,
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        BCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const BSectionLabel('Your data belongs to you'),
              const SizedBox(height: 10),
              BListRow(
                icon: BIcons.trash,
                title: 'Delete my data',
                subtitle: 'Permanently remove my profile',
                onTap: () => _go(DeleteDataScreen(services: _services)),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
