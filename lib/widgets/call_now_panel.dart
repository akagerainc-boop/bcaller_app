import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../core/bcall_theme.dart';
import '../core/app_strings.dart';
import '../services/call_launcher.dart';

class CallNowPanel extends StatefulWidget {
  const CallNowPanel({
    super.key,
    required this.expanded,
    required this.onExpandedChanged,
  });

  final bool expanded;
  final ValueChanged<bool> onExpandedChanged;

  @override
  State<CallNowPanel> createState() => _CallNowPanelState();
}

class _CallNowPanelState extends State<CallNowPanel> {
  static const _keys = <(String, String)>[
    ('1', ''),
    ('2', 'ABC'),
    ('3', 'DEF'),
    ('4', 'GHI'),
    ('5', 'JKL'),
    ('6', 'MNO'),
    ('7', 'PQRS'),
    ('8', 'TUV'),
    ('9', 'WXYZ'),
    ('*', ''),
    ('0', '+'),
    ('#', ''),
  ];

  String _number = '';

  void _add(String character) {
    HapticFeedback.selectionClick();
    setState(() => _number += character);
  }

  void _backspace() {
    if (_number.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() => _number = _number.substring(0, _number.length - 1));
  }

  Future<void> _call() async {
    if (_number.isEmpty) return;

    final messenger = ScaffoldMessenger.of(context);
    try {
      final launched = await CallLauncher.placeCall(_number);
      if (!launched && mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text(appText(context, 'Could not start the call'))),
        );
      }
    } on PlatformException {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text(appText(context, 'Could not start the call'))),
        );
      }
    } on FormatException catch (error) {
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bc = context.bc;
    final expanded = widget.expanded;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      child: Align(
        alignment: Alignment.center,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Container(
            decoration: BoxDecoration(
              color: bc.card,
              border: Border.all(color: bc.border),
              borderRadius: BorderRadius.circular(24),
            ),
            child: AnimatedSize(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildHandle(context, expanded),
                  if (expanded) _buildDialer(context),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHandle(BuildContext context, bool expanded) {
    final bc = context.bc;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => widget.onExpandedChanged(!expanded),
      onVerticalDragEnd: (details) {
        final velocity = details.primaryVelocity ?? 0;
        if (velocity > 150) widget.onExpandedChanged(false);
        if (velocity < -150) widget.onExpandedChanged(true);
      },
      child: SizedBox(
        height: 44,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedRotation(
              turns: expanded ? 0 : 0.5,
              duration: const Duration(milliseconds: 260),
              child: Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 24,
                color: bc.text,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              appText(context, 'Call Now'),
              style: context.bcText(13, weight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDialer(BuildContext context) {
    final bc = context.bc;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 48,
            child: Row(
              children: [
                const SizedBox(width: 48),
                Expanded(
                  child: Text(
                    _number,
                    key: const ValueKey('call-now-number'),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.montserrat(
                      fontSize: 26,
                      fontWeight: FontWeight.w500,
                      color: bc.text,
                    ),
                  ),
                ),
                SizedBox(
                  width: 48,
                  child: _number.isEmpty
                      ? null
                      : GestureDetector(
                          key: const ValueKey('call-now-backspace'),
                          onTap: _backspace,
                          onLongPress: () => setState(() => _number = ''),
                          child: Icon(
                            Icons.backspace_outlined,
                            color: bc.muted,
                          ),
                        ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            childAspectRatio: 1.7,
            children: [
              for (final (digit, letters) in _keys)
                _buildKey(digit, letters, bc),
            ],
          ),
          const SizedBox(height: 12),
          GestureDetector(
            key: const ValueKey('call-now-call'),
            onTap: _call,
            child: Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _number.isEmpty
                    ? bc.success.withValues(alpha: 0.55)
                    : bc.success,
              ),
              child: const Icon(Icons.call, color: Colors.white, size: 30),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKey(String digit, String letters, BCallPalette palette) {
    return InkResponse(
      radius: 36,
      onTap: () => _add(digit),
      onLongPress: digit == '0' ? () => _add('+') : null,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            digit,
            style: GoogleFonts.montserrat(
              fontSize: 26,
              fontWeight: FontWeight.w500,
              color: palette.text,
            ),
          ),
          if (letters.isNotEmpty)
            Text(
              letters,
              style: GoogleFonts.montserrat(
                fontSize: 9,
                letterSpacing: 1.5,
                color: palette.muted,
              ),
            ),
        ],
      ),
    );
  }
}
