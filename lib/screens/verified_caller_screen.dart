import 'package:material_ui/material_ui.dart';

import '../domain/bcall_models.dart';
import '../core/app_strings.dart';
import '../core/bcall_theme.dart';
import '../widgets/bcall_widgets.dart';

/// Figma 08 — Verified caller.
class VerifiedCallerScreen extends StatelessWidget {
  const VerifiedCallerScreen({
    super.key,
    this.identity,
    this.onCall,
    this.onSave,
    this.onBlock,
    this.onReport,
    this.blockLabel = 'Block',
  });

  final CallerIdentity? identity;
  final VoidCallback? onCall;
  final VoidCallback? onSave;
  final VoidCallback? onBlock;
  final VoidCallback? onReport;
  final String blockLabel;

  @override
  Widget build(BuildContext context) {
    final bc = context.bc;
    return BCallScaffold(
      bottom: BBottomBar(
        label: 'Call this number',
        caption: 'Your phone will ask how to place the call.',
        onPressed: onCall,
      ),
      children: [
        const BCallBackHeader(label: 'Caller information'),
        const SizedBox(height: 24),
        const BHeading('Caller details'),
        const SizedBox(height: 22),
        if (identity == null)
          const BNote('Caller details are not available.')
        else
          BCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (identity!.photoUrl case final photoUrl?)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: Image.network(
                      photoUrl,
                      width: 96,
                      height: 96,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) =>
                          Icon(Icons.person_outline, size: 56, color: bc.text),
                    ),
                  )
                else
                  Icon(Icons.person_outline, size: 48, color: bc.text),
                const SizedBox(height: 14),
                if (identity!.verified)
                  BVerifiedBadge(
                    label: identity!.source == 'business'
                        ? 'Verified business'
                        : 'Verified caller',
                  ),
                const SizedBox(height: 14),
                Text(
                  identity!.source == 'business'
                      ? identity!.lastName
                      : identity!.fullName,
                  style: context.bcText(
                    28,
                    weight: FontWeight.w700,
                    spacing: -0.4,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  identity!.source == 'business'
                      ? identity!.prename
                      : identity!.prename,
                  style: context.bcText(14, weight: FontWeight.w600),
                ),
                const SizedBox(height: 14),
                Text(
                  identity!.phone,
                  style: context.bcText(16, weight: FontWeight.w500),
                ),
              ],
            ),
          ),
        const SizedBox(height: 22),
        if (identity != null)
          BActionRow(
            onCall: onCall,
            onSave: onSave,
            onBlock: onBlock,
            blockLabel: blockLabel,
          ),
        if (identity != null && onReport != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: onReport,
              icon: const Icon(Icons.flag_outlined),
              label: const Text('Report this number as a scam'),
            ),
          ),
        const SizedBox(height: 22),
        BCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const BSectionLabel('Why this name?'),
              const SizedBox(height: 14),
              Text(
                appText(context, 'Shared by a verified BCall user'),
                style: context.bcText(16, weight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              Text(
                appText(
                  context,
                  'Caller details come from the BCall verified identity list.',
                ),
                style: context.bcText(12.5, color: bc.muted, height: 1.5),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        const BSectionLabel('Good to know'),
        const SizedBox(height: 6),
        const BNote(
          'Verification confirms a business identity, not every request a caller makes. '
          'Never share a PIN or one-time code.',
        ),
      ],
    );
  }
}
