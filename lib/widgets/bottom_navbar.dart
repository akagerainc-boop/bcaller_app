import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

import '../core/app_strings.dart';

class HomeBottomNavBar extends StatelessWidget {
  const HomeBottomNavBar({
    super.key,
    required this.currentIndex,
    required this.onSelected,
    this.isIos = false,
  });

  final int currentIndex;
  final ValueChanged<int> onSelected;
  final bool isIos;

  static const List<(String, String)> _tabs = [
    ('assets/icons/home.png', 'Home'),
    ('assets/icons/calls.png', 'Calls'),
    ('assets/icons/directory.png', 'Directory'),
    ('assets/icons/profile.png', 'Profile'),
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
      child: Container(
        height: 64,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: isDark
              ? const Color(0xFF292929)
              : const Color(0xF0F5F5F5),
          border: Border.all(
            color: isDark ? const Color(0xFF3B3B3B) : const Color(0xFFE8E8E8),
          ),
          borderRadius: BorderRadius.circular(24),
        ),
        child: Row(
          children: [
            for (int i = 0; i < _tabs.length; i++)
              Expanded(child: _navItem(context, i, isDark)),
          ],
        ),
      ),
    );
  }

  Widget _navItem(BuildContext context, int index, bool isDark) {
    final selected = currentIndex == index;
    final (icon, defaultLabel) = _tabs[index];
    final label = isIos && index == 1 ? 'Contacts' : defaultLabel;

    return GestureDetector(
      onTap: () => onSelected(index),
      behavior: HitTestBehavior.opaque,
      child: Container(
        height: 52,
        decoration: BoxDecoration(
          color: selected
              ? isDark
                    ? const Color(0xFFE7E7E7)
                    : const Color(0xFF000000)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(19),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 21,
              height: 21,
              child: Image.asset(
                icon,
                color: selected
                    ? isDark
                          ? const Color(0xFF202020)
                          : const Color(0xFFFFFFFF)
                    : isDark
                          ? const Color(0xFFB7B7B7)
                          : const Color(0xFF6B6B6B),
                fit: BoxFit.contain,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              appText(context, label),
              style: GoogleFonts.montserrat(
                fontSize: 9,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                height: 1.45,
                color: selected
                    ? isDark
                          ? const Color(0xFF202020)
                          : const Color(0xFFFFFFFF)
                    : isDark
                          ? const Color(0xFFB7B7B7)
                          : const Color(0xFF6B6B6B),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
