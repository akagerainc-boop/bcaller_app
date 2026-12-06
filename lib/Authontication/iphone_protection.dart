import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../services/bcall_services.dart';
import 'setupprofile.dart';

class IphoneProtectionScreen extends StatefulWidget {
  const IphoneProtectionScreen({
    super.key,
    this.onBack,
    this.onOpenSettings,
    this.onEnabled,
    this.returnToPreviousScreen = false,
  });

  final VoidCallback? onBack;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onEnabled;
  final bool returnToPreviousScreen;

  @override
  State<IphoneProtectionScreen> createState() => _IphoneProtectionScreenState();
}

class _IphoneProtectionScreenState extends State<IphoneProtectionScreen> {
  static const Color _black = Color(0xFF000000);
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _grey = Color(0xFF6B6B6B);
  static const Color _border = Color(0xFFE6E6E6);
  static const Color _card = Color(0xFFF5F5F5);

  bool _enabled = false;
  bool _checking = true;
  String? _message;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkStatus());
  }

  TextStyle _style(
    double size,
    FontWeight weight, {
    Color color = _black,
    double height = 1.5,
    double? letterSpacing,
  }) => GoogleFonts.montserrat(
    fontSize: size,
    fontWeight: weight,
    height: height,
    color: color,
    letterSpacing: letterSpacing,
  );

  Future<void> _checkStatus() async {
    try {
      final enabled = await BCallServicesScope.of(context).protection
          .getIosDirectoryEnabled();
      if (mounted) setState(() => _enabled = enabled);
    } on PlatformException catch (error) {
      if (mounted) {
        setState(
          () => _message =
              error.message ?? 'Could not check the Call Directory setting.',
        );
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _openSettings() async {
    if (widget.onOpenSettings != null) {
      widget.onOpenSettings!();
      return;
    }
    try {
      await BCallServicesScope.of(context).protection
          .openIosCallDirectorySettings();
      if (mounted) {
        setState(
          () => _message = 'In Settings, open Phone → Call Blocking & Identification and enable BCall.',
        );
      }
    } on PlatformException catch (error) {
      if (mounted)
        setState(() => _message = error.message ?? 'Could not open Settings.');
    }
  }

  void _continueToProfile() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const SetupProfileScreen()),
    );
  }

  Future<void> _confirmEnabled() async {
    if (widget.onEnabled != null) {
      widget.onEnabled!();
      return;
    }
    await _checkStatus();
    if (!mounted) return;
    if (_enabled) {
      if (widget.returnToPreviousScreen) {
        Navigator.of(context).pop();
      } else {
        _continueToProfile();
      }
    } else {
      setState(() {
        _message =
            'BCall is not enabled yet. You can continue later from Settings.';
      });
    }
  }

  Widget _cardShell({required List<Widget> children}) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: _card,
      border: Border.all(color: _border),
      borderRadius: BorderRadius.circular(28),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    ),
  );

  @override
  Widget build(BuildContext context) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
    child: Scaffold(
      backgroundColor: _white,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildTopBar(),
                    const SizedBox(height: 24),
                    _buildIntro(),
                    const SizedBox(height: 24),
                    _buildStepsCard(),
                    const SizedBox(height: 24),
                    _buildAvailabilityCard(),
                    if (_message != null) ...[
                      const SizedBox(height: 16),
                      Text(
                        _message!,
                        style: _style(
                          12,
                          FontWeight.w500,
                          color: const Color(0xFFB3261E),
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    Text(
                      'iPhone does not show photos or perform live lookups during a call. BCall refreshes caller labels and numbers you block when the app syncs.',
                      style: _style(12, FontWeight.w500, color: _grey),
                    ),
                  ],
                ),
              ),
            ),
            _buildBottomControls(),
          ],
        ),
      ),
    ),
  );

  Widget _buildTopBar() => Row(
    children: [
      GestureDetector(
        onTap: widget.onBack ?? () => Navigator.maybePop(context),
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: 24,
          height: 24,
          child: Image.asset('assets/icons/back.png', fit: BoxFit.contain),
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Text(
          '03 / 04 · IPHONE',
          textAlign: TextAlign.right,
          style: _style(10, FontWeight.w600, color: _grey),
        ),
      ),
    ],
  );

  Widget _buildIntro() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'Let iPhone\nrecognize the caller.',
        style: _style(30, FontWeight.w700, height: 1.2),
      ),
      const SizedBox(height: 12),
      Text(
        'Turn on BCall in iPhone settings. Caller names appear on Apple’s call screen after list sync.',
        style: _style(14, FontWeight.w500, color: _grey),
      ),
    ],
  );

  Widget _stepRow(String number, String text) => Row(
    children: [
      SizedBox(
        width: 22,
        child: Text(number, style: _style(20, FontWeight.w700)),
      ),
      const SizedBox(width: 12),
      Expanded(child: Text(text, style: _style(12, FontWeight.w600))),
    ],
  );

  Widget _buildStepsCard() => _cardShell(
    children: [
      _stepRow('1', 'Open Settings → Apps → Phone'),
      const SizedBox(height: 14),
      _stepRow('2', 'Tap Call Blocking & Identification'),
      const SizedBox(height: 14),
      _stepRow('3', 'Turn on BCall'),
      const SizedBox(height: 14),
      Text(
        _checking
            ? 'Checking status…'
            : _enabled
            ? 'Enabled on this iPhone'
            : 'Not enabled yet',
        style: _style(11, FontWeight.w600, color: _grey),
      ),
    ],
  );

  Widget _buildAvailabilityCard() => _cardShell(
    children: [
      Text(
        'YOUR IPHONE',
        style: _style(10, FontWeight.w600, color: _grey, letterSpacing: 1.6),
      ),
      const SizedBox(height: 14),
      Text('Call Directory', style: _style(16, FontWeight.w600)),
      const SizedBox(height: 14),
      Text(
        'Saved caller labels update when BCall syncs. iOS controls when background refresh runs.',
        style: _style(12, FontWeight.w500, color: _grey),
      ),
    ],
  );

  Widget _buildBottomControls() => Container(
    height: 136,
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 24),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(
          width: double.infinity,
          height: 56,
          child: ElevatedButton(
            onPressed: _checking ? null : _openSettings,
            style: ElevatedButton.styleFrom(
              backgroundColor: _black,
              foregroundColor: _white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(19),
              ),
            ),
            child: Text(
              'Open iPhone Settings',
              style: _style(15, FontWeight.w600, color: _white, height: 1.45),
            ),
          ),
        ),
        const SizedBox(height: 12),
        GestureDetector(
          onTap: _checking ? null : _confirmEnabled,
          behavior: HitTestBehavior.opaque,
          child: Text(
            _enabled ? 'Continue' : 'I’ve enabled BCall',
            textAlign: TextAlign.center,
            style: _style(11, FontWeight.w500, color: _grey, height: 1.45),
          ),
        ),
      ],
    ),
  );
}
