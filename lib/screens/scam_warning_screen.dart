import 'package:material_ui/material_ui.dart';

import '../core/app_strings.dart';
import '../core/bcall_theme.dart';
import '../widgets/bcall_widgets.dart';
import 'report_number_screen.dart';

/// Figma 10 — Scam warning.
class ScamWarningScreen extends StatelessWidget {
  const ScamWarningScreen({
    super.key,
    required this.number,
    this.reportCount = 0,
    this.category,
    this.onBlock,
    this.onSave,
    this.blockLabel = 'Block number',
  });

  final String number;
  final int reportCount;
  final String? category;
  final VoidCallback? onBlock;
  final VoidCallback? onSave;
  final String blockLabel;

  @override
  Widget build(BuildContext context) {
    final bc = context.bc;
    return BCallScaffold(
      bottom: BBottomBar(
        label: 'Report this number',
        caption: blockLabel,
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => ReportNumberScreen(number: number)),
        ),
        onCaptionTap: onBlock,
      ),
      children: [
        const BCallBackHeader(label: 'Community warning'),
        const SizedBox(height: 24),
        const BHeading('Take a moment before you answer.'),
        const SizedBox(height: 22),
        if (onSave != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: onSave,
              icon: const Icon(Icons.person_add_alt_1_outlined),
              label: const Text('Save to phone contacts'),
            ),
          ),
        BCard(
          color: bc.dangerBg,
          borderColor: bc.dangerBorder,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(BIcons.warn, size: 42, color: bc.danger),
              const SizedBox(height: 14),
              BSectionLabel('Community-reported', color: bc.danger),
              const SizedBox(height: 14),
              Text(
                appText(context, 'Community report'),
                style: context.bcText(
                  28,
                  weight: FontWeight.w700,
                  color: bc.danger,
                  spacing: -0.4,
                ),
              ),
              const SizedBox(height: 14),
              Text(number, style: context.bcText(16, weight: FontWeight.w500)),
              const SizedBox(height: 12),
              Text(
                '$reportCount ${appText(context, reportCount == 1 ? 'report' : 'reports')} · ${appText(context, category ?? 'Uncategorized')}',
                style: context.bcText(
                  12,
                  weight: FontWeight.w600,
                  color: bc.danger,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                appText(
                  context,
                  'Community members have reported this number. Reports are not proof of wrongdoing.',
                ),
                style: context.bcText(12.5, color: bc.muted, height: 1.5),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        BCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                appText(context, 'Keep your money safe.'),
                style: context.bcText(16, weight: FontWeight.w600),
              ),
              const SizedBox(height: 14),
              const BNumberedLine(1, 'Don’t share your PIN or OTP.'),
              const BNumberedLine(2, 'End the call if you feel pressured.'),
              const BNumberedLine(3, 'Contact the business independently.'),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const BNote(
          'Community reports are not proof of wrongdoing. Think this label is wrong? Request a review.',
        ),
      ],
    );
  }
}
