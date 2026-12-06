import 'dart:async';

import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_strings.dart';
import '../core/bcall_theme.dart';
import '../domain/bcall_models.dart';
import '../services/bcall_services.dart';
import '../services/call_launcher.dart';
import '../widgets/bcall_widgets.dart';
import 'scam_warning_screen.dart';
import 'report_number_screen.dart';
import 'unknown_number_screen.dart';
import 'verified_caller_screen.dart';

class NumberLookupScreen extends StatefulWidget {
  const NumberLookupScreen({
    super.key,
    required this.services,
    required this.phone,
  });

  final BCallServices services;
  final String phone;

  @override
  State<NumberLookupScreen> createState() => _NumberLookupScreenState();
}

class _NumberLookupScreenState extends State<NumberLookupScreen> {
  bool _isBlocked = false;
  late Future<LookupResult> _lookup = widget.services.lookupNumber(
    widget.phone,
  );

  @override
  void initState() {
    super.initState();
    unawaited(_loadBlockStatus());
  }

  Future<void> _loadBlockStatus() async {
    try {
      final blocked = await widget.services.isNumberBlocked(widget.phone);
      if (mounted) setState(() => _isBlocked = blocked);
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'number block status',
        ),
      );
    }
  }

  void _retry() {
    setState(() => _lookup = widget.services.lookupNumber(widget.phone));
  }

  Future<void> _call(String number) async {
    try {
      final launched = await CallLauncher.placeCall(number);
      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(appText(context, 'Could not start the call'))),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${appText(context, 'Could not start the call')}: $error',
            ),
          ),
        );
      }
    }
  }

  Future<void> _saveContact(CallerIdentity identity) async {
    await _saveNumberAsContact(
      number: identity.phone,
      firstName: identity.firstName,
      lastName: identity.lastName,
    );
  }

  Future<void> _saveNumberAsContact({
    required String number,
    required String firstName,
    String? lastName,
  }) async {
    try {
      final permission = await FlutterContacts.permissions.request(
        PermissionType.write,
      );
      if (permission != PermissionStatus.granted) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                appText(context, 'Contacts permission was not granted'),
              ),
            ),
          );
        }
        return;
      }
      await FlutterContacts.create(
        Contact(
          name: Name(first: firstName, last: lastName),
          phones: [Phone(number: number)],
        ),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(appText(context, 'Contact saved on this device')),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${appText(context, 'Could not save this contact')}: $error',
            ),
          ),
        );
      }
    }
  }

  Future<void> _block(String phone) async {
    try {
      final blocked = !await widget.services.isNumberBlocked(phone);
      final systemReady = await widget.services.setNumberBlocked(
        phone,
        blocked: blocked,
      );
      if (mounted) {
        setState(() => _isBlocked = blocked);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              blocked
                  ? systemReady
                        ? appText(context, 'Number blocked by your phone.')
                        : appText(
                            context,
                            'Number saved to BCall. Enable BCall call screening or Call Directory to block it on your phone.',
                          )
                  : systemReady
                  ? appText(context, 'Number unblocked.')
                  : appText(
                      context,
                      'Number removed from BCall block list. Refresh phone protection to apply.',
                    ),
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${appText(context, 'Could not save this preference')}: $error',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<LookupResult>(
    future: _lookup,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Scaffold(
          body: Center(child: BCallLoadingIndicator(radius: 16)),
        );
      }
      if (snapshot.hasError) {
        final bc = context.bc;
        return BCallScaffold(
          bottom: BBottomBar(
            label: 'Try again',
            caption: 'Check your connection and try again.',
            onPressed: _retry,
          ),
          children: [
            const BCallBackHeader(label: 'Number lookup'),
            const SizedBox(height: 24),
            const BHeading('Could not look up this number.'),
            const SizedBox(height: 12),
            Text(
              snapshot.error.toString(),
              style: context.bcText(13, color: bc.muted, height: 1.5),
            ),
            const SizedBox(height: 16),
            const BNote(
              'A failed lookup is not a safety result. Check your connection and try again.',
            ),
          ],
        );
      }

      final result = snapshot.data!;
      if (result.status == LookupStatus.identified) {
        final identity = result.identity;
        if (identity == null) {
          return Scaffold(
            body: Center(
              child: Text(
                appText(context, 'The lookup response was incomplete.'),
              ),
            ),
          );
        }
        if (result.reportCount > 0) {
          return ScamWarningScreen(
            number: widget.phone,
            reportCount: result.reportCount,
            category: result.reportCategory,
            blockLabel: _isBlocked ? 'Unblock number' : 'Block number',
            onBlock: () => unawaited(_block(widget.phone)),
            onSave: () => unawaited(_saveContact(identity)),
          );
        }
        return VerifiedCallerScreen(
          identity: identity,
          onCall: () => unawaited(_call(identity.phone)),
          onSave: () => unawaited(_saveContact(identity)),
          onBlock: () => unawaited(_block(identity.phone)),
          onReport: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ReportNumberScreen(number: identity.phone),
            ),
          ),
          blockLabel: _isBlocked ? 'Unblock' : 'Block',
        );
      }
      if (result.status == LookupStatus.pending) {
        return BCallScaffold(
          bottom: BBottomBar(
            label: 'Check again',
            caption: 'Check this number again shortly.',
            onPressed: _retry,
          ),
          children: [
            const BCallBackHeader(label: 'Number lookup'),
            const SizedBox(height: 24),
            const BHeading('Identifying…'),
            const SizedBox(height: 18),
            const Center(child: BCallLoadingIndicator(radius: 16)),
            const SizedBox(height: 18),
            Text(
              appText(
                context,
                'BCall is checking this number. You can check again shortly.',
              ),
              style: context.bcText(13, color: context.bc.muted),
            ),
            const SizedBox(height: 12),
            Text(
              widget.phone,
              style: context.bcText(16, weight: FontWeight.w600),
            ),
          ],
        );
      }
      if (result.reportCount > 0) {
        return ScamWarningScreen(
          number: widget.phone,
          reportCount: result.reportCount,
          category: result.reportCategory,
          onBlock: () => unawaited(_block(widget.phone)),
          onSave: () => unawaited(
            _saveNumberAsContact(
              number: widget.phone,
              firstName: 'Unknown caller',
            ),
          ),
          blockLabel: _isBlocked ? 'Unblock number' : 'Block number',
        );
      }
      return UnknownNumberScreen(
        number: widget.phone,
        onCall: () => unawaited(_call(widget.phone)),
        onSave: () => unawaited(
          _saveNumberAsContact(
            number: widget.phone,
            firstName: 'Unknown caller',
          ),
        ),
        onBlock: () => unawaited(_block(widget.phone)),
        blockLabel: _isBlocked ? 'Unblock' : 'Block',
      );
    },
  );
}
