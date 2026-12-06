import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

import '../widgets/bottom_navbar.dart';
import '../domain/bcall_models.dart';
import 'business_directory_screen.dart';
import 'my_profile_screen.dart';
import 'recent_calls_screen.dart';

class RecentLookup {
  const RecentLookup({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final String icon;
  final String title;
  final String subtitle;
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.name = 'Alex',
    this.lookups = const [
      RecentLookup(
        icon: 'assets/icons/building.png',
        title: 'Kivu Clinic',
        subtitle: 'Verified business · Kigali',
      ),
      RecentLookup(
        icon: 'assets/icons/question.png',
        title: '+250 7XX XXX 412',
        subtitle: 'No name available',
      ),
    ],
    this.onSearch,
    this.onCompleteSetup,
    this.onSeeAll,
    this.onLookupTap,
    this.onTabChanged,
    this.alerts = const [],
    this.showSetupReminder = false,
  });

  final String name;
  final List<RecentLookup> lookups;
  final ValueChanged<String>? onSearch;
  final VoidCallback? onCompleteSetup;
  final VoidCallback? onSeeAll;
  final ValueChanged<int>? onLookupTap;
  final ValueChanged<int>? onTabChanged;
  final List<HomeAlert> alerts;
  final bool showSetupReminder;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const Color _black = Color(0xFF000000);
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _grey = Color(0xFF6B6B6B);
  static const Color _lightGrey = Color(0xFFA3A3A3);
  static const Color _border = Color(0xFFE6E6E6);
  static const Color _card = Color(0xFFF5F5F5);
  static const Color _red = Color(0xFFD92D24);

  final TextEditingController _searchController = TextEditingController();
  int _tabIndex = 0;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  TextStyle _style(
    double size,
    FontWeight weight, {
    Color color = _black,
    double height = 1.45,
    double? letterSpacing,
  }) {
    return GoogleFonts.montserrat(
      fontSize: size,
      fontWeight: weight,
      height: height,
      color: color,
      letterSpacing: letterSpacing,
    );
  }

  @override
  Widget build(BuildContext context) {
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
      child: Scaffold(
        backgroundColor: _white,
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: IndexedStack(
                  index: _tabIndex,
                  children: [
                    _buildHomeContent(),
                    const RecentCallsScreen(),
                    const BusinessDirectoryScreen(),
                    const MyProfileScreen(),
                  ],
                ),
              ),
              HomeBottomNavBar(
                currentIndex: _tabIndex,
                onSelected: (index) {
                  setState(() => _tabIndex = index);
                  widget.onTabChanged?.call(index);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHomeContent() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(),
          const SizedBox(height: 16),
          _buildGreeting(),
          const SizedBox(height: 16),
          _buildSearch(),
          const SizedBox(height: 16),
          if (widget.showSetupReminder) ...[
            _buildProtectionCard(),
            const SizedBox(height: 16),
          ],
          _buildRecentLookups(),
          const SizedBox(height: 16),
          _buildAlertCards(),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        Expanded(
          child: Text('BCall', style: _style(20, FontWeight.w700, height: 1.2)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            'IHIMBAZWE Yves',
            textAlign: TextAlign.right,
            style: _style(9, FontWeight.w600, color: _grey),
          ),
        ),
      ],
    );
  }

  Widget _buildGreeting() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Hello, ${widget.name}.',
          style: _style(27, FontWeight.w700, height: 1.2),
        ),
        const SizedBox(height: 3),
        Text(
          'A little clarity before you pick up.',
          style: _style(12, FontWeight.w500, color: _grey),
        ),
      ],
    );
  }

  Widget _buildSearch() {
    return Container(
      height: 54,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: _card,
        border: Border.all(color: _border),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 21,
            height: 21,
            child: Image.asset('assets/icons/search.png', fit: BoxFit.contain),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: _searchController,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.search,
              cursorColor: _black,
              style: _style(13, FontWeight.w500),
              onSubmitted: (value) => widget.onSearch?.call(value.trim()),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                contentPadding: EdgeInsets.zero,
                hintText: 'Search a number',
                hintStyle: _style(13, FontWeight.w500, color: _grey),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProtectionCard() {
    return GestureDetector(
      onTap: widget.onCompleteSetup,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _black,
          border: Border.all(color: const Color(0xFF303030)),
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                SizedBox(
                  width: 21,
                  height: 21,
                  child: Image.asset(
                    'assets/icons/shield.png',
                    color: _white,
                    fit: BoxFit.contain,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'One step to safer calls',
                    style: _style(14, FontWeight.w600, color: _white),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Enable caller ID to recognize incoming calls.',
              style: _style(11, FontWeight.w500, color: _lightGrey),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Complete setup',
                    style: _style(11, FontWeight.w600, color: _white),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 16,
                  height: 16,
                  child: Image.asset(
                    'assets/icons/chev.png',
                    color: _white,
                    fit: BoxFit.contain,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRecentLookups() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'RECENT LOOKUPS',
                style: _style(
                  9,
                  FontWeight.w600,
                  color: _grey,
                  letterSpacing: 1.2,
                ),
              ),
            ),
            const SizedBox(width: 10),
            GestureDetector(
              onTap: widget.onSeeAll,
              behavior: HitTestBehavior.opaque,
              child: Text('See all', style: _style(10, FontWeight.w600)),
            ),
          ],
        ),
        for (int i = 0; i < widget.lookups.length; i++) ...[
          const SizedBox(height: 14),
          _lookupRow(i, widget.lookups[i]),
        ],
      ],
    );
  }

  Widget _lookupRow(int index, RecentLookup item) {
    return GestureDetector(
      onTap: () => widget.onLookupTap?.call(index),
      behavior: HitTestBehavior.opaque,
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: _card,
              border: Border.all(color: _border),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Image.asset(item.icon, fit: BoxFit.contain),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.title, style: _style(12, FontWeight.w600)),
                const SizedBox(height: 2),
                Text(
                  item.subtitle,
                  style: _style(10, FontWeight.w500, color: _grey),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 16,
            height: 16,
            child: Image.asset(
              'assets/icons/chev.png',
              color: _grey,
              fit: BoxFit.contain,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAlertCards() => Column(
        children: [
          for (final alert in widget.alerts) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF4F3),
                border: Border.all(color: _border),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      SizedBox(
                        width: 18,
                        height: 18,
                        child: Image.asset(
                          alert.severity == HomeAlertSeverity.info
                              ? 'assets/icons/shield.png'
                              : 'assets/icons/warn.png',
                          color: _red,
                          fit: BoxFit.contain,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          alert.title,
                          style: _style(12, FontWeight.w600, color: _red),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    alert.body,
                    style: _style(11, FontWeight.w500, color: _grey),
                  ),
                ],
              ),
            ),
          ],
        ],
      );

}