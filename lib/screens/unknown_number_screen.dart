import 'package:material_ui/material_ui.dart';

import '../core/app_strings.dart';
import '../core/bcall_theme.dart';
import '../widgets/bcall_widgets.dart';
import 'report_number_screen.dart';

/// Figma 09 — Unknown number.
class UnknownNumberScreen extends StatelessWidget {
  const UnknownNumberScreen({
    super.key,
    required this.number,
    this.onCall,
    this.onSave,
    this.onBlock,
    this.blockLabel = 'Block',
  });

  final String number;
  final VoidCallback? onCall;
  final VoidCallback? onSave;
  final VoidCallback? onBlock;
  final String blockLabel;

  @override
  Widget build(BuildContext context) {
    final bc = context.bc;
    return BCallScaffold(
      bottom: BBottomBar(
        label: 'Report this number',
        caption: 'No match doesn’t mean a number is safe.',
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => ReportNumberScreen(number: number)),
        ),
      ),
      children: [
        const BCallBackHeader(label: 'Number lookup'),
        const SizedBox(height: 24),
        const BHeading('Number lookup'),
        const SizedBox(height: 22),
        BCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(BIcons.question, size: 48, color: bc.text),
              const SizedBox(height: 14),
              const BSectionLabel('No match found'),
              const SizedBox(height: 14),
              Text(
                appText(context, 'A name isn’t available yet.'),
                style: context.bcText(
                  26,
                  weight: FontWeight.w700,
                  height: 1.25,
                  spacing: -0.4,
                ),
              ),
              const SizedBox(height: 14),
              Text(number, style: context.bcText(16, weight: FontWeight.w500)),
              const SizedBox(height: 14),
              Text(
                appText(
                  context,
                  'No matching public profile or business listing was found.',
                ),
                style: context.bcText(12.5, color: bc.muted, height: 1.5),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        BActionRow(
          onCall: onCall,
          onSave: onSave,
          onBlock: onBlock,
          blockLabel: blockLabel,
        ),
        const SizedBox(height: 22),
        BCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                appText(context, 'Unknown doesn’t mean unsafe.'),
                style: context.bcText(16, weight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              Text(
                appText(
                  context,
                  'Let it go to voicemail if you’re unsure. If the call was suspicious, share a report to help others.',
                ),
                style: context.bcText(12.5, color: bc.muted, height: 1.5),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const BNote('Hidden or private numbers cannot be identified by BCall.'),
      ],
    );
  }
}
