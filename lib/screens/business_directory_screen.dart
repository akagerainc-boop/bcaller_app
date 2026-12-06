import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/network_retry.dart';
import '../domain/bcall_models.dart';
import '../services/bcall_services.dart';
import '../core/bcall_theme.dart';
import '../core/app_strings.dart';
import '../widgets/bcall_widgets.dart';
import 'business_details_screen.dart';
import 'register_business_screen.dart';

/// Figma 13 — Business directory (tab screen).
class BusinessDirectoryScreen extends StatefulWidget {
  const BusinessDirectoryScreen({super.key, this.services, this.onGoHome});

  final BCallServices? services;
  final VoidCallback? onGoHome;

  @override
  State<BusinessDirectoryScreen> createState() =>
      _BusinessDirectoryScreenState();
}

class _BusinessDirectoryScreenState extends State<BusinessDirectoryScreen> {
  static const _cats = <(String, IconData)>[
    ('All', BIcons.building),
    ('Health', BIcons.heart),
    ('Food', BIcons.coffee),
    ('Delivery', BIcons.truck),
  ];
  String _cat = 'All';
  String _query = '';
  List<DirectoryListing> _listings = const [];
  bool _loading = true;
  bool _offline = false;
  Object? _error;
  BCallServices? _services;
  Timer? _searchTimer;
  bool _started = false;
  int _requestSequence = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _services = widget.services ?? BCallServicesScope.maybeOf(context);
    unawaited(_loadListings());
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    super.dispose();
  }

  void _search(String value) {
    _query = value;
    _searchTimer?.cancel();
    _searchTimer = Timer(
      const Duration(milliseconds: 300),
      () => unawaited(_loadListings()),
    );
  }

  Future<void> _loadListings() async {
    final requestSequence = ++_requestSequence;
    final services = _services;
    if (services == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    setState(() {
      _loading = true;
      _offline = false;
      _error = null;
    });
    final category = switch (_cat) {
      'Health' => 'Healthcare',
      'Food' => 'Food',
      'Delivery' => 'Delivery',
      _ => '',
    };
    try {
      final listings = await retryNetworkRequest(
        () =>
            services.backend.searchDirectory(query: _query, category: category),
      );
      if (mounted && requestSequence == _requestSequence) {
        setState(() => _listings = listings);
      }
    } catch (error) {
      if (mounted && requestSequence == _requestSequence) {
        final offline = isNetworkRequestFailure(error);
        setState(() {
          _offline = offline;
          _error = offline ? null : error;
        });
      }
    } finally {
      if (mounted && requestSequence == _requestSequence) {
        setState(() => _loading = false);
      }
    }
  }

  IconData _iconFor(String category) {
    final value = category.toLowerCase();
    if (value.contains('health')) return BIcons.heart;
    if (value.contains('food')) return BIcons.coffee;
    if (value.contains('deliver')) return BIcons.truck;
    return BIcons.building;
  }

  @override
  Widget build(BuildContext context) {
    final bc = context.bc;
    return BCallScaffold(
      children: [
        BSectionLabel(
          _services?.isMock == true ? 'Discover · Demo listings' : 'Discover',
        ),
        const SizedBox(height: 8),
        const BHeading('Good businesses. No guesswork.'),
        const SizedBox(height: 20),
        BSearchField(
          hint: 'Search a business or category',
          onChanged: _search,
          onSubmitted: (value) {
            _searchTimer?.cancel();
            _query = value;
            _loadListings();
          },
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            for (int i = 0; i < _cats.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(child: _categoryTile(context, _cats[i].$1, _cats[i].$2)),
            ],
          ],
        ),
        const SizedBox(height: 22),
        Row(
          children: [
            const BSectionLabel('Verified businesses'),
            const Spacer(),
            Text('Kigali', style: context.bcText(12, weight: FontWeight.w600)),
          ],
        ),
        const SizedBox(height: 14),
        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Center(child: BCallLoadingIndicator(radius: 16)),
          )
        else ...[
          if (_offline) BOfflineRetryButton(onRetry: _loadListings),
          if (_error != null)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BNote('Could not load businesses: $_error'),
                TextButton.icon(
                  onPressed: _loadListings,
                  icon: const Icon(Icons.refresh),
                  label: Text(appText(context, 'Try again')),
                ),
              ],
            )
          else if (_listings.isEmpty && !_offline)
            const BNote('No businesses match this search.')
          else
            for (final b in _listings)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => BusinessDetailsScreen(listing: b),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  _iconFor(b.category),
                                  size: 22,
                                  color: bc.text,
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  b.name,
                                  style: context.bcText(
                                    16,
                                    weight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '${appText(context, b.category)} · ${b.location}',
                              style: context.bcText(12, color: bc.muted),
                            ),
                            const SizedBox(height: 6),
                            if (b.verified)
                              const BVerifiedBadge(
                                label: 'Verified business',
                                size: 11,
                              ),
                          ],
                        ),
                      ),
                      Icon(BIcons.chevron, size: 20, color: bc.muted),
                    ],
                  ),
                ),
              ),
        ],
        const SizedBox(height: 6),
        BCard(
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => RegisterBusinessScreen(
                services: _services,
                onGoHome: widget.onGoHome,
              ),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                appText(context, 'Own a business?'),
                style: context.bcText(17, weight: FontWeight.w700),
              ),
              const SizedBox(height: 14),
              Text(
                appText(
                  context,
                  'Get recognized. Create your business profile →',
                ),
                style: context.bcText(12.5, weight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _categoryTile(BuildContext context, String label, IconData icon) {
    final bc = context.bc;
    final active = _cat == label;
    return GestureDetector(
      onTap: () {
        setState(() => _cat = label);
        unawaited(_loadListings());
      },
      child: Container(
        height: 69,
        decoration: BoxDecoration(
          color: active ? bc.inverse : bc.card,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: active ? bc.inverse : bc.border),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 22, color: active ? bc.onInverse : bc.text),
            const SizedBox(height: 6),
            Text(
              appText(context, label),
              style: context.bcText(
                11,
                weight: FontWeight.w600,
                color: active ? bc.onInverse : bc.text,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
