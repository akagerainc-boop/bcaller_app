import 'package:material_ui/material_ui.dart';

import '../core/bcall_theme.dart';
import '../widgets/bcall_widgets.dart';
import 'business_dashboard_screen.dart';
import 'momo_checkout_screen.dart';
import '../domain/bcall_models.dart';
import '../services/bcall_services.dart';

/// Figma 20 — Business plans.
class BusinessPlansScreen extends StatelessWidget {
  const BusinessPlansScreen({
    super.key,
    this.business,
    this.services,
    this.onGoHome,
  });

  final BusinessAccount? business;
  final BCallServices? services;
  final VoidCallback? onGoHome;

  @override
  Widget build(BuildContext context) {
    final bc = context.bc;
    return BCallScaffold(
      bottom: BBottomBar(
        label: 'Continue with Free',
        caption: 'No paid plan is required to continue.',
        enabled: business != null,
        onPressed: business == null
            ? null
            : () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => BusinessDashboardScreen(
                    business: business,
                    services: services,
                    onGoHome: onGoHome,
                  ),
                ),
              ),
      ),
      children: [
        const BCallBackHeader(label: 'For business'),
        const SizedBox(height: 20),
        const BHeading(
          'Start simple. Grow when you’re ready.',
          subtitle: 'Business plans · future offering preview',
        ),
        const SizedBox(height: 20),
        BCard(
          borderColor: bc.text,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const BSectionLabel('Free'),
                  const Spacer(),
                  Icon(BIcons.check, size: 22, color: bc.text),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                '0 RWF',
                style: context.bcText(
                  30,
                  weight: FontWeight.w700,
                  spacing: -0.6,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'A basic business profile',
                style: context.bcText(14, weight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              const BBulletLine('Business name & category'),
              const BBulletLine('Public contact details'),
              const BBulletLine('Number verification by OTP'),
            ],
          ),
        ),
        const SizedBox(height: 18),
        BCard(
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const MomoCheckoutScreen()),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const BSectionLabel('Verified · Coming soon'),
              const SizedBox(height: 14),
              Text(
                'Stand out with trust.',
                style: context.bcText(19, weight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              Text(
                'An admin reviews your documents and must approve your business before it receives a verified badge. Pricing to be announced.',
                style: context.bcText(12, color: bc.muted, height: 1.5),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        BCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const BSectionLabel('Featured · Coming soon'),
              const SizedBox(height: 14),
              Text(
                'Get discovered more often.',
                style: context.bcText(19, weight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              Text(
                'Featured placement and business insights. Availability and pricing to be announced.',
                style: context.bcText(12, color: bc.muted, height: 1.5),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
