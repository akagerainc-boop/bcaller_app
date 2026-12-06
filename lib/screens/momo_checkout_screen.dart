import 'package:material_ui/material_ui.dart';
import '../core/bcall_theme.dart';
import '../widgets/bcall_widgets.dart';

/// Figma 21 — MoMo checkout (preview only, payments disabled).
class MomoCheckoutScreen extends StatelessWidget {
  const MomoCheckoutScreen({super.key});

  Widget _row(BuildContext context, String left, String right) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          children: [
            Expanded(child: Text(left, style: context.bcText(13, color: context.bc.muted))),
            Text(right, style: context.bcText(13, weight: FontWeight.w600)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final bc = context.bc;
    return BCallScaffold(
      bottom: const BBottomBar(
        label: 'Payments coming soon',
        caption: 'Preview only · no charge will be made',
        enabled: false,
      ),
      children: [
        const BCallBackHeader(label: 'For business'),
        const SizedBox(height: 20),
        const BHeading('Pay your way. When you’re ready.',
            subtitle: 'Mobile money checkout · future feature preview'),
        const SizedBox(height: 20),
        BCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(BIcons.wallet, size: 38, color: bc.text),
              const SizedBox(height: 14),
              const BSectionLabel('Mobile money'),
              const SizedBox(height: 12),
              Text('MoMo', style: context.bcText(30, weight: FontWeight.w700, spacing: -0.6)),
              const SizedBox(height: 12),
              Text('Pay securely from your own phone. BCall will never ask for your PIN.',
                  style: context.bcText(12.5, color: bc.muted, height: 1.5)),
            ],
          ),
        ),
        const SizedBox(height: 18),
        BCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const BSectionLabel('Checkout preview'),
              const SizedBox(height: 14),
              _row(context, 'Business plan', 'Verified'),
              _row(context, 'Amount', 'Not announced'),
              const SizedBox(height: 2),
              Text('No subscription has been activated.', style: context.bcText(11.5, color: bc.muted)),
            ],
          ),
        ),
        const SizedBox(height: 18),
        BCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(BIcons.lock, size: 24, color: bc.text),
              const SizedBox(height: 14),
              Text('No charge. No hidden approval.', style: context.bcText(17, weight: FontWeight.w700)),
              const SizedBox(height: 12),
              Text('Payments stay disabled until plans and the MoMo integration are available. '
                  'Never approve an unexpected request.',
                  style: context.bcText(12, color: bc.muted, height: 1.5)),
            ],
          ),
        ),
      ],
    );
  }
}
