import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/phone_normalizer.dart';
import '../services/bcall_services.dart';
import '../widgets/bcall_widgets.dart';

class SubmitContactsScreen extends StatefulWidget {
  const SubmitContactsScreen({super.key, required this.services});

  final BCallServices? services;

  @override
  State<SubmitContactsScreen> createState() => _SubmitContactsScreenState();
}

class _SubmitContactsScreenState extends State<SubmitContactsScreen> {
  List<_ContactNumber> _contacts = const [];
  final Set<String> _selected = {};
  bool _emergency = false;
  bool _loading = false;
  bool _submitting = false;
  String? _error;
  String? _result;

  Future<void> _chooseContacts() async {
    setState(() {
      _loading = true;
      _error = null;
      _result = null;
    });
    try {
      final permission = await FlutterContacts.permissions.request(
        PermissionType.read,
      );
      if (!mounted) return;
      if (permission != PermissionStatus.granted &&
          permission != PermissionStatus.limited) {
        setState(() {
          _error = 'Allow contacts access to choose numbers to submit.';
          _loading = false;
        });
        return;
      }

      final contacts = await FlutterContacts.getAll(
        properties: const {ContactProperty.phone},
      );
      final byPhone = <String, _ContactNumber>{};
      for (final contact in contacts) {
        for (final phone in contact.phones) {
          try {
            final normalized = const PhoneNumberNormalizer().normalize(
              phone.number,
            );
            byPhone.putIfAbsent(
              normalized,
              () => _ContactNumber(
                name: (contact.displayName ?? '').trim(),
                phone: normalized,
              ),
            );
          } on FormatException {
            continue;
          }
        }
      }
      if (!mounted) return;
      setState(() {
        _contacts = byPhone.values.toList()
          ..sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          );
        _selected.clear();
        _loading = false;
      });
    } on MissingPluginException {
      if (mounted) {
        setState(() {
          _error = 'Contacts access is unavailable on this device.';
          _loading = false;
        });
      }
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'contact submission picker',
        ),
      );
      if (mounted) {
        setState(() {
          _error = 'Could not load contacts. Please try again.';
          _loading = false;
        });
      }
    }
  }

  Future<void> _submitSelected() async {
    final services = widget.services;
    if (services == null || _selected.isEmpty || _submitting) return;
    final consent = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Submit selected numbers?'),
        content: Text(
          _emergency
              ? 'BCall will send ${_selected.length} selected phone numbers with emergency priority for processing. Contact names and the rest of your address book will not be sent. Continue only if you have permission to share these numbers.'
              : 'BCall will send ${_selected.length} selected phone numbers to its service for processing. Contact names and the rest of your address book will not be sent. Continue only if you have permission to share these numbers.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('I agree and submit'),
          ),
        ],
      ),
    );
    if (consent != true || !mounted) return;

    setState(() {
      _submitting = true;
      _error = null;
      _result = null;
    });
    try {
      final result = await services.submitContacts(
        _selected,
        emergency: _emergency,
      );
      if (mounted) {
        setState(() {
          _result =
              '${result.submitted} sent for processing${_emergency ? ' (emergency priority)' : ''}; ${result.alreadyIdentified} already identified.';
          _selected.clear();
          _emergency = false;
        });
      }
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'contact submission',
        ),
      );
      if (mounted) {
        setState(() => _error = 'Could not submit contacts: $error');
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) => BCallScaffold(
    bottom: BBottomBar(
      label: _loading
          ? 'Loading contacts…'
          : _submitting
          ? 'Submitting…'
          : _contacts.isEmpty
          ? 'Choose contacts'
          : 'Submit ${_selected.length} selected',
      caption: 'Only selected phone numbers are sent; names are not uploaded.',
      onPressed: _loading || _submitting
          ? null
          : _contacts.isEmpty
          ? _chooseContacts
          : _submitSelected,
      enabled:
          !_loading &&
          !_submitting &&
          (_contacts.isEmpty || _selected.isNotEmpty),
    ),
    children: [
      const BCallBackHeader(label: 'Share contacts'),
      const SizedBox(height: 24),
      const BHeading('Choose numbers to process'),
      const SizedBox(height: 12),
      const BNote(
        'BCall only reads contacts after you allow access. You choose which numbers to submit, and contact names are not uploaded.',
      ),
      if (_contacts.isNotEmpty) ...[
        const SizedBox(height: 12),
        SwitchListTile(
          value: _emergency,
          onChanged: _submitting
              ? null
              : (value) => setState(() => _emergency = value),
          title: const Text('Emergency batch priority'),
          subtitle: const Text(
            'Prioritize all selected numbers in this batch ahead of standard items.',
          ),
          contentPadding: EdgeInsets.zero,
        ),
      ],
      const SizedBox(height: 16),
      if (_contacts.isEmpty && !_loading)
        const BNote(
          'Tap “Choose contacts” to select numbers from your address book.',
        )
      else
        for (final contact in _contacts)
          CheckboxListTile(
            value: _selected.contains(contact.phone),
            onChanged: _submitting
                ? null
                : (selected) => setState(() {
                    if (selected == true) {
                      if (_selected.length >= 100) {
                        _error = 'You can submit up to 100 numbers at a time.';
                        return;
                      }
                      _selected.add(contact.phone);
                    } else {
                      _selected.remove(contact.phone);
                    }
                    _error = null;
                  }),
            title: Text(
              contact.name.isEmpty ? contact.phone : contact.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(contact.phone),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
          ),
      if (_error != null) ...[const SizedBox(height: 12), BNote(_error!)],
      if (_result != null) ...[const SizedBox(height: 12), BNote(_result!)],
      const SizedBox(height: 28),
    ],
  );
}

class _ContactNumber {
  const _ContactNumber({required this.name, required this.phone});

  final String name;
  final String phone;
}