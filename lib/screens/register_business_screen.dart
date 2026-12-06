import 'package:material_ui/material_ui.dart';

import '../core/phone_normalizer.dart';
import '../domain/bcall_models.dart';
import '../services/bcall_services.dart';
import '../core/bcall_theme.dart';
import '../widgets/bcall_widgets.dart';
import 'business_plans_screen.dart';
import '../Authontication/verify_number.dart';

/// Figma 19 — Register a business.
class RegisterBusinessScreen extends StatefulWidget {
  const RegisterBusinessScreen({super.key, this.services, this.onGoHome});

  final BCallServices? services;
  final VoidCallback? onGoHome;

  @override
  State<RegisterBusinessScreen> createState() => _RegisterBusinessScreenState();
}

class _RegisterBusinessScreenState extends State<RegisterBusinessScreen> {
  static const _categories = [
    'Healthcare',
    'Food & drink',
    'Delivery',
    'Retail',
    'Finance',
    'Other',
  ];
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _location = TextEditingController();
  String? _category;
  BCallServices? _services;
  BusinessAccount? _business;
  bool _busy = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _services ??= widget.services ?? BCallServicesScope.maybeOf(context);
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _location.dispose();
    super.dispose();
  }

  Future<void> _pickCategory() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: context.bc.bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const BSectionLabel('Choose a category'),
              const SizedBox(height: 8),
              for (final c in _categories)
                BOptionRow(
                  title: c,
                  selected: _category == c,
                  onTap: () => Navigator.pop(ctx, c),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked != null) setState(() => _category = picked);
  }

  Future<void> _submit() async {
    final services = _services;
    if (services == null || _busy) return;
    final name = _name.text.trim();
    final location = _location.text.trim();
    if (name.length < 2 || location.length < 2 || _category == null) {
      setState(() {
        _error = 'Enter a business name and location, then choose a category.';
      });
      return;
    }

    late final String phone;
    try {
      phone = const PhoneNumberNormalizer().normalize(_phone.text);
    } on FormatException catch (error) {
      setState(() => _error = error.message);
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final business =
          _business ??
          await services.backend.createBusiness(
            name: name,
            phone: phone,
            category: _category!,
            location: location,
          );
      _business = business;
      await services.saveBusinessAccount(business);
      final challenge = await services.backend.requestBusinessOtp(business.id);
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => VerifyNumberScreen(
            phoneNumber: business.phone,
            requestId: challenge.requestId,
            resendAfterSec: challenge.resendAfterSec,
            demoCode: challenge.demoCode,
            onResend: () => services.backend.requestBusinessOtp(business.id),
            onVerify: (requestId, code) async {
              final verified = await services.backend.verifyBusinessOtp(
                businessId: business.id,
                requestId: requestId,
                code: code,
              );
              await services.saveBusinessAccount(verified);
              if (!mounted) return;
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(
                  builder: (_) => BusinessPlansScreen(
                    business: verified,
                    services: services,
                    onGoHome: widget.onGoHome,
                  ),
                ),
              );
            },
          ),
        ),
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
        label: 'Continue to verification',
        caption: 'Verify this business number by OTP.',
        enabled: !_busy,
        onPressed: _submit,
      ),
      children: [
        const BCallBackHeader(label: 'For business'),
        const SizedBox(height: 20),
        const BHeading(
          'Be a familiar name.',
          subtitle: 'Help customers recognize your business when you call.',
        ),
        const SizedBox(height: 18),
        BTextField(
          label: 'Business name',
          hint: 'Your registered business name',
          controller: _name,
        ),
        const SizedBox(height: 16),
        BTextField(
          label: 'Business phone number',
          hint: '+250 7XX XXX XXX',
          controller: _phone,
          keyboardType: TextInputType.phone,
        ),
        const SizedBox(height: 16),
        BTextField(
          label: 'Category',
          hint: _category ?? 'Choose a category',
          readOnly: true,
          onTap: _pickCategory,
          trailing: Icon(BIcons.chevron, size: 18, color: bc.muted),
        ),
        const SizedBox(height: 16),
        BTextField(
          label: 'Location',
          hint: 'District, city',
          controller: _location,
        ),
        const SizedBox(height: 18),
        if (_error != null) ...[
          Text(_error!, style: context.bcText(12, color: bc.danger)),
          const SizedBox(height: 12),
        ],
        if (_busy)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Center(child: BCallLoadingIndicator(radius: 16)),
          ),
        BCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(BIcons.shield, size: 24, color: bc.text),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Trust is earned, not purchased.',
                      style: context.bcText(14, weight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                'First verify your business number by OTP. Then submit authorized business documents for review.',
                style: context.bcText(12, color: bc.muted, height: 1.5),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const BNote(
          'Creating a profile does not automatically grant a verified badge.',
        ),
      ],
    );
  }
}
