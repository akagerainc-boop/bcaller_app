import 'dart:async';
import 'dart:io';

import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:internet_connection_checker_plus/internet_connection_checker_plus.dart';

import '../core/bcall_theme.dart';
import '../core/app_strings.dart';
import '../core/phone_normalizer.dart';
import '../widgets/bcall_widgets.dart';
import '../widgets/connection_status_indicator.dart';
import '../data/local_database.dart';
import '../domain/bcall_models.dart';
import '../services/bcall_services.dart';
import '../services/call_launcher.dart';
import 'number_lookup_screen.dart';

/// Figma 12 — Recent calls (tab screen: nav bar is supplied by AppShell).
class RecentCallsScreen extends StatefulWidget {
  const RecentCallsScreen({
    super.key,
    this.connectionStatus,
    this.connectionStatusError = false,
    this.loadContacts,
    this.onCallContact,
    this.services,
    this.contactsOnly = false,
  });

  final InternetStatus? connectionStatus;
  final bool connectionStatusError;
  final Future<List<Contact>> Function()? loadContacts;
  final Future<void> Function(String number)? onCallContact;
  final BCallServices? services;
  final bool contactsOnly;

  @override
  State<RecentCallsScreen> createState() => _RecentCallsScreenState();
}

class _RecentCallsScreenState extends State<RecentCallsScreen> {
  static const _contactProperties = {ContactProperty.phone};

  bool _missedOnly = false;
  bool _showContacts = false;
  bool _loadingContacts = false;
  String _contactSearch = '';
  List<Contact> _contacts = const [];
  Map<String, CallerIdentity> _matchedIdentities = const {};
  PermissionStatus? _contactPermission;
  Object? _contactLoadError;
  List<CallHistoryEntry> _calls = const [];
  bool _loadingCalls = true;
  Object? _callLoadError;
  BCallServices? _services;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _services = widget.services ?? BCallServicesScope.maybeOf(context);
    if (widget.contactsOnly) {
      _showContacts = true;
      unawaited(_selectContacts());
    } else {
      unawaited(_loadCalls());
    }
  }

  Future<void> _loadCalls() async {
    final services = _services;
    if (services == null) {
      if (mounted) setState(() => _loadingCalls = false);
      return;
    }
    setState(() {
      _loadingCalls = true;
      _callLoadError = null;
    });
    try {
      final calls = await services.identityDatabase.getCallHistory(
        missedOnly: _missedOnly,
      );
      if (mounted) setState(() => _calls = calls);
    } catch (error, stackTrace) {
      if (mounted) setState(() => _callLoadError = error);
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'BCall call history',
        ),
      );
    } finally {
      if (mounted) setState(() => _loadingCalls = false);
    }
  }

  String _callSubtitle(CallHistoryEntry call) {
    final local = call.receivedAt.toLocal();
    final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    final period = local.hour < 12 ? 'AM' : 'PM';
    final time = '$hour:$minute $period';
    final date = DateTime.now();
    final isToday =
        local.year == date.year &&
        local.month == date.month &&
        local.day == date.day;
    final when = isToday
        ? '${appText(context, 'Today')} · $time'
        : '${local.month}/${local.day} · $time';
    final occupation = call.identity == null
        ? null
        : formatCallerSubtitle(call.identity!);
    return [
      if (occupation != null && occupation.isNotEmpty) occupation,
      appText(context, call.direction),
      when,
      appText(context, call.result),
    ].join(' · ');
  }

  Future<void> _openCall(CallHistoryEntry call) async {
    final services = _services;
    if (services == null) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            NumberLookupScreen(services: services, phone: call.phone),
      ),
    );
    await _loadCalls();
  }

  Future<void> _selectContacts() async {
    setState(() {
      _showContacts = true;
      _missedOnly = false;
    });
    if (_contacts.isNotEmpty ||
        _contactPermission != null ||
        _loadingContacts) {
      return;
    }

    await _loadContacts();
  }

  Future<void> _loadContacts() async {
    setState(() {
      _loadingContacts = true;
      _contactLoadError = null;
      _contactPermission = null;
    });

    try {
      if (widget.loadContacts != null) {
        final contacts = await widget.loadContacts!();
        await _showContactsWithMatches(contacts, PermissionStatus.granted);
        return;
      }

      final permission = await FlutterContacts.permissions.request(
        PermissionType.read,
      );
      if (!mounted) return;
      if (permission != PermissionStatus.granted &&
          permission != PermissionStatus.limited) {
        setState(() {
          _contactPermission = permission;
          _loadingContacts = false;
        });
        return;
      }

      final contacts = await FlutterContacts.getAll(
        properties: _contactProperties,
      );
      await _showContactsWithMatches(contacts, permission);
    } on MissingPluginException catch (error) {
      if (mounted) {
        setState(() {
          _contactLoadError = error;
          _loadingContacts = false;
        });
      }
    } catch (error, stackTrace) {
      if (mounted) {
        setState(() {
          _contactLoadError = error;
          _loadingContacts = false;
        });
      }
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'device contacts',
        ),
      );
    }
  }

  Future<void> _showContactsWithMatches(
    List<Contact> contacts,
    PermissionStatus permission,
  ) async {
    final sortedContacts = List<Contact>.of(contacts)
      ..sort(
        (a, b) => (a.displayName ?? '').toLowerCase().compareTo(
          (b.displayName ?? '').toLowerCase(),
        ),
      );
    final normalizedPhones = <String>{};
    for (final contact in sortedContacts) {
      for (final phone in contact.phones) {
        try {
          normalizedPhones.add(
            const PhoneNumberNormalizer().normalize(phone.number),
          );
        } on FormatException {
          continue;
        }
      }
    }
    final services = _services;
    final matches = services == null
        ? const <String, CallerIdentity>{}
        : await services.identityDatabase.findIdentities(normalizedPhones);
    if (!mounted) return;
    setState(() {
      _contacts = sortedContacts;
      _matchedIdentities = matches;
      _contactPermission = permission;
      _loadingContacts = false;
    });
  }

  Future<void> _callContact(String number) async {
    try {
      final onCallContact = widget.onCallContact;
      if (onCallContact != null) {
        await onCallContact(number);
        return;
      }

      final launched = await CallLauncher.placeCall(number);
      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(appText(context, 'Could not start the call'))),
        );
      }
    } on PlatformException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(appText(context, 'Could not start the call'))),
        );
      }
    } on FormatException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  Widget _filter(String label, bool active, VoidCallback onTap) {
    final bc = context.bc;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.only(right: 22),
        child: Column(
          children: [
            Text(
              appText(context, label),
              style: context.bcText(
                13,
                weight: active ? FontWeight.w700 : FontWeight.w500,
                color: active ? bc.text : bc.muted,
              ),
            ),
            const SizedBox(height: 4),
            Container(
              height: 2,
              width: 22,
              color: active ? bc.text : Colors.transparent,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BCallScaffold(
      children: [
        Row(
          children: [
            Text(
              appText(
                context,
                widget.contactsOnly ? 'Contacts' : 'Recent calls',
              ),
              style: context.bcText(30, weight: FontWeight.w700, spacing: -0.6),
            ),
            const Spacer(),
            ConnectionStatusIndicator(
              status: widget.connectionStatus,
              hasError: widget.connectionStatusError,
            ),
          ],
        ),
        const SizedBox(height: 18),
        if (!widget.contactsOnly)
          Row(
            children: [
              _filter('All calls', !_showContacts && !_missedOnly, () {
                setState(() {
                  _showContacts = false;
                  _missedOnly = false;
                });
                unawaited(_loadCalls());
              }),
              _filter('Missed', !_showContacts && _missedOnly, () {
                setState(() {
                  _showContacts = false;
                  _missedOnly = true;
                });
                unawaited(_loadCalls());
              }),
              _filter('Contacts', _showContacts, _selectContacts),
            ],
          ),
        if (_showContacts) ...[
          const SizedBox(height: 16),
          BSearchField(
            key: const ValueKey('contacts-search'),
            hint: appText(context, 'Search contacts'),
            onChanged: (value) => setState(() => _contactSearch = value.trim()),
          ),
          const SizedBox(height: 16),
          ..._buildContactsContent(context),
        ] else ...[
          const SizedBox(height: 16),
          if (_loadingCalls)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: BCallLoadingIndicator(radius: 16)),
            )
          else if (_callLoadError != null)
            BNote('Could not load call history: $_callLoadError')
          else if (_calls.isEmpty)
            BNote(
              _missedOnly
                  ? 'No missed calls screened by BCall.'
                  : 'Calls screened by BCall will appear here.',
            )
          else ...[
            const BSectionLabel('Call history'),
            const SizedBox(height: 8),
            for (final call in _calls)
              BLookupRow(
                icon: call.identity == null
                    ? BIcons.question
                    : BIcons.shieldCheck,
                leading: call.identity?.photoUrl != null
                    ? ClipOval(
                        child: Image.network(
                          call.identity!.photoUrl!,
                          width: 44,
                          height: 44,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) =>
                              BIconTile(BIcons.shieldCheck),
                        ),
                      )
                    : null,
                title: call.identity == null
                    ? call.phone
                    : formatCallerLabel(
                        call.identity!,
                        Platform.isIOS
                            ? CallerLabelPlatform.ios
                            : CallerLabelPlatform.android,
                      ),
                subtitle: _callSubtitle(call),
                trailing: call.identity?.verified == true
                    ? BVerifiedBadge(
                        label: call.identity!.source == 'business'
                            ? 'Verified business'
                            : 'Verified caller',
                        size: 10,
                      )
                    : null,
                onTap: () => unawaited(_openCall(call)),
              ),
          ],
          const SizedBox(height: 16),
          if (_callLoadError != null)
            TextButton.icon(
              onPressed: _loadCalls,
              icon: const Icon(Icons.refresh),
              label: const Text('Try again'),
            ),
        ],
      ],
    );
  }

  List<Widget> _buildContactsContent(BuildContext context) {
    if (_loadingContacts) {
      return const [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 32),
          child: Center(child: BCallLoadingIndicator(radius: 16)),
        ),
      ];
    }

    if (_contactLoadError != null) {
      return [
        BNote(
          _contactLoadError is MissingPluginException
              ? 'Contacts support is not registered in this app build. Fully stop and restart the app so the native plugin can load, then try again.'
              : 'Could not load contacts. Please try again.',
        ),
        const SizedBox(height: 12),
        TextButton.icon(
          onPressed: _loadContacts,
          icon: const Icon(Icons.refresh),
          label: const Text('Try again'),
        ),
      ];
    }

    if (_contactPermission != null &&
        _contactPermission != PermissionStatus.granted &&
        _contactPermission != PermissionStatus.limited) {
      final permanentlyDenied =
          _contactPermission == PermissionStatus.permanentlyDenied;
      return [
        BNote(
          permanentlyDenied
              ? 'Contacts access is off. Allow it in your device settings to view and call your contacts.'
              : 'Allow contacts access to search your phone contacts and call them.',
        ),
        const SizedBox(height: 12),
        TextButton.icon(
          onPressed: permanentlyDenied
              ? FlutterContacts.permissions.openSettings
              : _loadContacts,
          icon: Icon(
            permanentlyDenied
                ? Icons.settings_outlined
                : Icons.contacts_outlined,
          ),
          label: Text(permanentlyDenied ? 'Open settings' : 'Allow contacts'),
        ),
        if (permanentlyDenied)
          TextButton(
            onPressed: _loadContacts,
            child: const Text('Refresh contacts'),
          ),
        const SizedBox(height: 8),
      ];
    }

    final query = _contactSearch.toLowerCase();
    final entries = [
      for (final contact in _contacts)
        for (final phone in contact.phones)
          if (query.isEmpty ||
              (contact.displayName ?? '').toLowerCase().contains(query) ||
              phone.number.toLowerCase().contains(query))
            (contact, phone),
    ];

    if (entries.isEmpty) {
      return [
        BNote(
          _contacts.isEmpty
              ? 'No contacts with phone numbers were found on this device.'
              : 'No contacts match your search.',
        ),
      ];
    }

    return [
      const BSectionLabel('Phone contacts'),
      const SizedBox(height: 8),
      for (final (contact, phone) in entries) _contactRow(contact, phone),
    ];
  }

  Widget _contactRow(Contact contact, Phone phone) {
    String? normalized;
    try {
      normalized = const PhoneNumberNormalizer().normalize(phone.number);
    } on FormatException {
      normalized = null;
    }
    final identity = normalized == null ? null : _matchedIdentities[normalized];
    return BLookupRow(
      key: ValueKey('${contact.id}_${phone.number}'),
      icon: identity == null ? Icons.person_outline : BIcons.shieldCheck,
      title: contact.displayName?.isNotEmpty == true
          ? contact.displayName!
          : appText(context, 'Unnamed contact'),
      subtitle: identity == null
          ? '${phone.number} · ${appText(context, 'Not in BCall directory')}'
          : '${phone.number} · ${appText(context, 'Verified caller')}',
      onTap: () => unawaited(_callContact(phone.number)),
    );
  }
}
