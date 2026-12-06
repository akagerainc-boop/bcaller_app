import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/bcall_theme.dart';
import '../services/bcall_services.dart';
import '../widgets/bcall_widgets.dart';
import '../Authontication/welcome.dart';

/// Figma 16 — Delete my data. The button stays disabled until confirmed.
class DeleteDataScreen extends StatefulWidget {
  const DeleteDataScreen({super.key, this.onDelete, this.services});

  final Future<void> Function()? onDelete;
  final BCallServices? services;

  @override
  State<DeleteDataScreen> createState() => _DeleteDataScreenState();
}

class _DeleteDataScreenState extends State<DeleteDataScreen> {
  bool _confirmed = false;
  bool _busy = false;
  String? _error;

  Future<String?> _requestCode(String phone, String demoCode) async {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Confirm your number'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Enter the verification code sent to $phone.'),
            if (demoCode.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('DEMO CODE · $demoCode'),
            ],
            TextField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              maxLength: 6,
              decoration: const InputDecoration(hintText: '6-digit code'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text('Continue'),
          ),
        ],
      ),
    ).whenComplete(controller.dispose);
  }

  Future<void> _delete() async {
    if (!_confirmed || _busy) return;
    final services = widget.services ?? BCallServicesScope.maybeOf(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final onDelete = widget.onDelete;
      if (onDelete != null) {
        await onDelete();
        return;
      }
      if (services == null) {
        throw StateError('Account deletion is unavailable.');
      }
      final profile = await services.backend.getProfile();
      if (profile.phone.isEmpty) {
        throw StateError('Your account phone number could not be loaded.');
      }
      final challenge = await services.requestOtp(profile.phone);
      if (!mounted) return;
      final code = await _requestCode(profile.phone, challenge.demoCode ?? '');
      if (!mounted || code == null) return;
      final deletionId = await services.backend.requestAccountDeletion(
        challenge.requestId,
        code,
      );
      final stopwatch = Stopwatch()..start();
      var status = 'processing';
      while (stopwatch.elapsed < const Duration(minutes: 3)) {
        status = await services.backend.getAccountDeletionStatus(deletionId);
        if (status == 'completed') break;
        if (status == 'failed') {
          throw StateError('The server could not complete account deletion.');
        }
        await Future<void>.delayed(const Duration(seconds: 2));
      }
      if (status != 'completed') {
        throw TimeoutException('Account deletion is still processing.');
      }
      await services.deleteLocalData();
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const WelcomeScreen()),
        (_) => false,
      );
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bc = context.bc;
    return BCallScaffold(
      bottom: BBottomBar(
        label: _busy ? 'Deleting…' : 'Delete my data',
        caption: 'Cancel, keep my account',
        enabled: _confirmed && !_busy,
        onPressed: _delete,
        onCaptionTap: () => Navigator.maybePop(context),
      ),
      children: [
        const BCallBackHeader(label: 'BCall'),
        const SizedBox(height: 24),
        const BHeading(
          'Delete your data?',
          subtitle: 'This is permanent. Take a moment to review what will be removed.',
        ),
        const SizedBox(height: 22),
        BCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(BIcons.trash, size: 40, color: bc.text),
              const SizedBox(height: 14),
              Text(
                'Leave no profile behind.',
                style: context.bcText(
                  22,
                  weight: FontWeight.w700,
                  spacing: -0.3,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Deleting your account removes:',
                style: context.bcText(13, weight: FontWeight.w600),
              ),
              const SizedBox(height: 10),
              const BBulletLine('Your name, number and profile'),
              const BBulletLine('Labels you have contributed'),
              const BBulletLine('Your saved account preferences'),
            ],
          ),
        ),
        const SizedBox(height: 18),
        BCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _busy
                    ? null
                    : () => setState(() => _confirmed = !_confirmed),
                child: Row(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: _confirmed ? bc.inverse : Colors.transparent,
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(
                          color: _confirmed ? bc.inverse : bc.track,
                          width: 1.5,
                        ),
                      ),
                      child: _confirmed
                          ? Icon(BIcons.check, size: 15, color: bc.onInverse)
                          : null,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'I understand this can’t be undone.',
                        style: context.bcText(13, weight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Confirm your phone number in the next step to protect your account.',
                style: context.bcText(12, color: bc.muted, height: 1.5),
              ),
            ],
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 16),
          Text(_error!, style: context.bcText(12, color: bc.danger)),
        ],
        if (_busy) ...[
          const SizedBox(height: 16),
          const Center(child: BCallLoadingIndicator(radius: 16)),
        ],
        const SizedBox(height: 18),
        const BNote(
          'Your phone’s call history is not deleted. If you return later, you’ll need to create a new BCall account.',
        ),
      ],
    );
  }
}
