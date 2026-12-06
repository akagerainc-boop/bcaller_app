import 'dart:async';
import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_strings.dart';
import '../core/bcall_theme.dart';
import '../domain/bcall_models.dart';
import '../services/bcall_services.dart';
import '../widgets/bcall_widgets.dart';

/// Figma 22 — Business dashboard.
class BusinessDashboardScreen extends StatefulWidget {
  const BusinessDashboardScreen({
    super.key,
    this.business,
    this.services,
    this.onGoHome,
  });

  final BusinessAccount? business;
  final BCallServices? services;
  final VoidCallback? onGoHome;

  @override
  State<BusinessDashboardScreen> createState() =>
      _BusinessDashboardScreenState();
}

class _BusinessDashboardScreenState extends State<BusinessDashboardScreen> {
  BCallServices? _services;
  BusinessAccount? _business;
  BusinessAnalytics? _analytics;
  bool _loading = true;
  bool _uploadingEvidence = false;
  bool _refreshingBusiness = false;
  bool _started = false;
  bool _returningHome = false;
  Object? _error;
  String? _evidenceError;
  final ImagePicker _imagePicker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _business = widget.business;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _services = widget.services ?? BCallServicesScope.maybeOf(context);
    unawaited(_loadAnalytics());
  }

  Future<void> _loadAnalytics() async {
    final services = _services;
    final business = widget.business;
    if (services == null || business == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final analytics = await services.backend.getBusinessAnalytics(
        business.id,
      );
      if (mounted) setState(() => _analytics = analytics);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _refreshBusiness() async {
    final services = _services;
    final business = _business;
    if (services == null || business == null || _refreshingBusiness) return;
    setState(() {
      _refreshingBusiness = true;
      _evidenceError = null;
    });
    try {
      final updated = await services.backend.getBusiness(business.id);
      await services.saveBusinessAccount(updated);
      if (mounted) setState(() => _business = updated);
    } catch (error) {
      if (mounted) {
        setState(
          () => _evidenceError = error is FormatException
              ? error.message
              : error.toString(),
        );
      }
    } finally {
      if (mounted) setState(() => _refreshingBusiness = false);
    }
  }

  Future<void> _uploadBusinessEvidence() async {
    final services = _services;
    final business = _business;
    if (services == null || business == null || _uploadingEvidence) return;
    setState(() {
      _uploadingEvidence = true;
      _evidenceError = null;
    });
    try {
      final picked = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 2000,
        maxHeight: 2000,
      );
      if (picked == null) return;
      final evidence = File(picked.path);
      if (await evidence.length() > 10 * 1024 * 1024) {
        throw const FormatException('Choose an image smaller than 10 MB.');
      }
      final updated = await services.backend.uploadBusinessEvidence(
        business.id,
        evidence,
      );
      await services.saveBusinessAccount(updated);
      if (mounted) setState(() => _business = updated);
    } catch (error) {
      if (mounted) setState(() => _evidenceError = error.toString());
    } finally {
      if (mounted) setState(() => _uploadingEvidence = false);
    }
  }

  void _returnHome() {
    if (_returningHome) return;
    final onGoHome = widget.onGoHome;
    if (onGoHome == null) {
      Navigator.maybePop(context);
      return;
    }
    _returningHome = true;
    onGoHome();
  }

  String _statusMessage(BusinessAccount business) => switch (business.status) {
    'draft' => 'Verify the business phone to start review.',
    'submitted' => 'Business phone verified. Upload proof for admin review.',
    'under_review' =>
      'Your business documents are waiting for admin confirmation.',
    'approved' =>
      business.verified
          ? 'Your business is approved and verified.'
          : 'Your business profile is approved.',
    'rejected' => 'Your business application was rejected. Add documents to request another review.',
    _ => 'Business status: ${business.status}',
  };

  Widget _metric(BuildContext context, String value, String label) {
    final bc = context.bc;
    return Expanded(
      child: BCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: context.bcText(32, weight: FontWeight.w700, spacing: -0.6),
            ),
            const SizedBox(height: 12),
            Text(label, style: context.bcText(11.5, color: bc.muted)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bc = context.bc;
    final business = _business;
    final analytics = _analytics;
    final taps = analytics?.callTaps ?? const <int>[];
    final days = const ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    final maxTap = taps.isEmpty ? 0 : taps.reduce((a, b) => a > b ? a : b);
    final onGoHome = widget.onGoHome;

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop && onGoHome != null && !_returningHome) {
          _returningHome = true;
          onGoHome();
        }
      },
      child: BCallScaffold(
        children: [
          BCallBackHeader(label: 'For business', onBack: _returnHome),
          const SizedBox(height: 20),
          BHeading(
            'Your business, at a glance.',
            subtitle: business == null
                ? 'Business analytics'
                : appText(context, 'Business application'),
          ),
          const SizedBox(height: 20),
          if (business != null)
            BCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(BIcons.building, size: 24, color: bc.text),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          business.name,
                          style: context.bcText(19, weight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const BSectionLabel('Business verification'),
                  const SizedBox(height: 8),
                  Text(
                    appText(context, _statusMessage(business)),
                    style: context.bcText(12, color: bc.muted, height: 1.5),
                  ),
                  if (business.rejectReason != null) ...[
                    const SizedBox(height: 8),
                    BNote(business.rejectReason!),
                  ],
                  if (business.verified) ...[
                    const SizedBox(height: 12),
                    const BVerifiedBadge(),
                  ] else ...[
                    const SizedBox(height: 8),
                    const BNote(
                      'An admin must approve your business before the verified badge appears.',
                    ),
                  ],
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: _refreshingBusiness ? null : _refreshBusiness,
                    icon: _refreshingBusiness
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: BCallLoadingIndicator(radius: 9),
                          )
                        : const Icon(Icons.refresh),
                    label: Text(appText(context, 'Refresh application status')),
                  ),
                  if (_evidenceError != null)
                    Text(
                      _evidenceError!,
                      style: context.bcText(11, color: bc.danger),
                    ),
                  if ([
                    'submitted',
                    'under_review',
                    'rejected',
                  ].contains(business.status)) ...[
                    TextButton.icon(
                      onPressed: _uploadingEvidence
                          ? null
                          : _uploadBusinessEvidence,
                      icon: _uploadingEvidence
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: BCallLoadingIndicator(radius: 9),
                            )
                          : const Icon(Icons.upload_file),
                      label: Text(
                        appText(
                          context,
                          business.status == 'submitted'
                              ? 'Upload proof of business registration'
                              : 'Upload another document',
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          const SizedBox(height: 18),
          if (_loading)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: BCallLoadingIndicator(radius: 16),
              ),
            )
          else if (_error != null)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BNote('Could not load analytics: $_error'),
                TextButton.icon(
                  onPressed: _loadAnalytics,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Try again'),
                ),
              ],
            )
          else if (analytics == null)
            const BNote('Business analytics are not available.')
          else ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _metric(context, '${analytics.profileViews}', 'Profile views'),
                const SizedBox(width: 12),
                _metric(
                  context,
                  '${taps.fold<int>(0, (total, value) => total + value)}',
                  'Call taps',
                ),
              ],
            ),
            const SizedBox(height: 18),
            if (taps.isEmpty)
              const BNote(
                'Call activity will appear when customers contact you.',
              )
            else
              BCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'Call taps',
                          style: context.bcText(15, weight: FontWeight.w600),
                        ),
                        const Spacer(),
                        Text(
                          'Last 7 days',
                          style: context.bcText(10.5, color: bc.muted),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    SizedBox(
                      height: 124,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          for (var index = 0; index < taps.length; index++)
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  Text(
                                    '${taps[index]}',
                                    style: context.bcText(10, color: bc.muted),
                                  ),
                                  const SizedBox(height: 6),
                                  Container(
                                    width: 24,
                                    height: maxTap == 0
                                        ? 2
                                        : taps[index] / maxTap * 90,
                                    decoration: BoxDecoration(
                                      color: taps[index] == maxTap
                                          ? bc.inverse
                                          : bc.track,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                  ),
                                  const SizedBox(height: 7),
                                  Text(
                                    days[index % days.length],
                                    style: context.bcText(10, color: bc.muted),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}
