import 'package:material_ui/material_ui.dart';

import '../core/bcall_theme.dart';
import '../services/call_launcher.dart';
import '../domain/bcall_models.dart';
import '../widgets/bcall_widgets.dart';

/// Figma 14 — Business details.
class BusinessDetailsScreen extends StatelessWidget {
  const BusinessDetailsScreen({
    super.key,
    this.listing,
    this.onCallBusiness,
  });

  final DirectoryListing? listing;
  final VoidCallback? onCallBusiness;

  @override
  Widget build(BuildContext context) {
    final bc = context.bc;
    final business = listing;

    Future<void> callBusiness() async {
      if (onCallBusiness != null) {
        onCallBusiness!();
        return;
      }
      if (business == null) return;
      try {
        final launched = await CallLauncher.placeCall(business.phone);
        if (!launched && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not start the call')),
          );
        }
      } on FormatException catch (error) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(error.message)),
          );
        }
      } catch (error) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not start the call: $error')),
          );
        }
      }
    }

    return BCallScaffold(
      bottom: BBottomBar(
        label: 'Call business',
        caption: 'Your phone will ask how to place the call.',
        enabled: business != null,
        onPressed: callBusiness,
      ),
      children: [
        BCallBackHeader(
          label: business == null ? 'Business directory' : 'Business details',
        ),
        const SizedBox(height: 24),
        const BHeading('Business details'),
        const SizedBox(height: 22),
        if (business == null)
          const BNote('Business details are unavailable.')
        else
          BCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(BIcons.building, size: 44, color: bc.text),
                const SizedBox(height: 14),
                if (business.verified)
                  const BVerifiedBadge(label: 'Verified business', size: 11),
                const SizedBox(height: 14),
                Text(
                  business.name,
                  style: context.bcText(
                    28,
                    weight: FontWeight.w700,
                    spacing: -0.4,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  '${business.category} · ${business.location}',
                  style: context.bcText(13, color: bc.muted),
                ),
              ],
            ),
          ),
        const SizedBox(height: 22),
        if (business != null)
          BCard(
            padding: const EdgeInsets.symmetric(horizontal: 21, vertical: 14),
            child: Column(
              children: [
                BListRow(
                  icon: BIcons.pin,
                  title: business.location,
                  subtitle: 'Location',
                ),
                if (business.hours.isNotEmpty)
                  BListRow(
                    icon: BIcons.clock,
                    title: business.hours,
                    subtitle: 'Opening hours',
                  ),
                BListRow(
                  icon: BIcons.call,
                  title: business.phone,
                  subtitle: 'Business contact',
                ),
              ],
            ),
          ),
        const SizedBox(height: 22),
        const BSectionLabel('About'),
        const SizedBox(height: 8),
        Text(
          business?.about ?? 'Business information is unavailable.',
          style: context.bcText(12.5, color: bc.muted, height: 1.5),
        ),
        const SizedBox(height: 22),
        BCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Identity checked. You stay in control.',
                style: context.bcText(14, weight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              Text(
                'BCall verifies the business identity, not the quality of its services.',
                style: context.bcText(12, color: bc.muted, height: 1.5),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
