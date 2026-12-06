import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../services/bcall_services.dart';
import '../widgets/bcall_widgets.dart';
import 'setupprofile.dart';

class AndroidProtectionScreen extends StatefulWidget {
  const AndroidProtectionScreen({
    super.key,
    this.onBack,
    this.onEnableCallerId,
    this.onNotNow,
    this.returnToPreviousScreen = false,
  });

  final VoidCallback? onBack;
  final VoidCallback? onEnableCallerId;
  final VoidCallback? onNotNow;
  final bool returnToPreviousScreen;

  @override
  State<AndroidProtectionScreen> createState() =>
      _AndroidProtectionScreenState();
}

class _AndroidProtectionScreenState extends State<AndroidProtectionScreen> {
  static const Color _black = Color(0xFF000000);
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _grey = Color(0xFF6B6B6B);
  static const Color _border = Color(0xFFE6E6E6);
  static const Color _card = Color(0xFFF5F5F5);

  bool _enabled = false;
  bool _overlayEnabled = false;
  bool _uploadUnknownNumbers = false;
  bool _busy = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refreshPermissions());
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

  Future<void> _refreshPermissions() async {
    try {
      final protection = BCallServicesScope.of(context).protection;
      final enabled = await protection.getCallerIdEnabled();
      final overlay = await protection.getOverlayEnabled();
      if (mounted) {
        setState(() {
          _enabled = enabled;
          _overlayEnabled = overlay;
        });
      }
    } on PlatformException catch (error) {
      if (mounted) setState(() => _message = error.message);
    }
  }

  Future<void> _continueToProfile({bool alreadyBusy = false}) async {
    if (_busy && !alreadyBusy) return;
    if (!alreadyBusy) {
      setState(() {
        _busy = true;
        _message = null;
      });
    }
    try {
      final services = BCallServicesScope.of(context);
      final consentValue = _uploadUnknownNumbers ? 'true' : 'false';
      await services.identityDatabase.setLocalSetting(
        'upload_unknown_numbers',
        consentValue,
      );
      await services.backend.saveSettings({
        'uploadUnknownNumbers': _uploadUnknownNumbers,
      });
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const SetupProfileScreen()),
      );
    } catch (error) {
      if (mounted) setState(() => _message = error.toString());
    } finally {
      if (mounted && !alreadyBusy) setState(() => _busy = false);
    }
  }

  Future<void> _enableCallerId() async {
    if (widget.onEnableCallerId != null) {
      widget.onEnableCallerId!();
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final services = BCallServicesScope.of(context);
      final enabled = await services.protection.requestCallerIdRole();
      if (!mounted) return;
      if (!enabled) {
        setState(
          () => _message = 'Caller identification is still off. You can try again or continue without it.',
        );
        return;
      }
      setState(() => _enabled = true);
      final notificationsAllowed = await services.protection
          .requestNotificationPermission();
      if (!mounted) return;
      if (!notificationsAllowed && mounted) {
        setState(
          () => _message = 'Caller identification is enabled, but notifications are off. Enable them in Settings to see caller alerts.',
        );
      }
      if (mounted && widget.returnToPreviousScreen) {
        Navigator.of(context).pop();
      } else if (mounted) {
        await _continueToProfile(alreadyBusy: true);
      }
    } on PlatformException catch (error) {
      if (mounted) {
        setState(
          () => _message =
              error.message ?? 'Could not enable caller identification.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleOverlay() async {
    if (_overlayEnabled) return;
    final shouldEnable = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Show caller card'),
        content: const Text(
          'Android will ask you to allow BCall to display an optional caller card over other apps. This access is not needed for notifications or number lookup.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Not now'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (shouldEnable != true || !mounted) return;
    try {
      final enabled = await BCallServicesScope.of(context).protection
          .requestOverlayPermission();
      if (mounted) {
        setState(() {
          _overlayEnabled = enabled;
          if (!enabled) _message = 'Caller card overlay was not enabled.';
        });
      }
    } on PlatformException catch (error) {
      if (mounted) {
        setState(
          () => _message = error.message ?? 'Could not open overlay settings.',
        );
      }
    }
  }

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
                    _buildCallerIdCard(),
                    const SizedBox(height: 16),
                    _buildUnknownLookupConsentCard(),
                    const SizedBox(height: 24),
                    _buildOptionalCard(),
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
                      'Contacts are never uploaded. Unknown caller numbers are shared only when you turn on the optional setting above. BCall only blocks calls for numbers you choose to block.',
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
          '03 / 04 · ANDROID',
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
        'A little setup.\nA safer next call.',
        style: _style(30, FontWeight.w700, height: 1.2),
      ),
      const SizedBox(height: 12),
      Text(
        'Start with caller identification. We’ll explain each permission before Android asks.',
        style: _style(14, FontWeight.w500, color: _grey),
      ),
    ],
  );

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

  Widget _infoRow(String icon, String title, String description) => Row(
    children: [
      SizedBox(
        width: 24,
        height: 24,
        child: Image.asset(icon, fit: BoxFit.contain),
      ),
      const SizedBox(width: 16),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: _style(14, FontWeight.w600)),
            const SizedBox(height: 4),
            Text(description, style: _style(12, FontWeight.w500, color: _grey)),
          ],
        ),
      ),
    ],
  );

  Widget _buildCallerIdCard() => _cardShell(
    children: [
      Text(
        'STEP 1 OF 3',
        style: _style(10, FontWeight.w600, color: _grey, letterSpacing: 1.6),
      ),
      const SizedBox(height: 14),
      _infoRow(
        'assets/icons/shield.png',
        'Set BCall as caller ID app',
        'Identify incoming numbers and see community warnings.',
      ),
      const SizedBox(height: 14),
      Row(
        children: [
          Expanded(
            child: Text(
              _enabled ? 'Enabled on this device' : 'Not enabled yet',
              style: _style(11, FontWeight.w600, color: _grey),
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 24,
            height: 24,
            child: Image.asset('assets/icons/chev.png', fit: BoxFit.contain),
          ),
        ],
      ),
    ],
  );

  Widget _buildOptionalCard() => _cardShell(
    children: [
      _infoRow(
        'assets/icons/eye.png',
        'Show caller card · optional',
        'A small card appears over incoming calls.',
      ),
      const SizedBox(height: 12),
      Align(
        alignment: Alignment.centerRight,
        child: Switch(
          value: _overlayEnabled,
          onChanged: _busy ? null : (_) => _toggleOverlay(),
        ),
      ),
      const SizedBox(height: 10),
      _infoRow(
        'assets/icons/phone.png',
        'Call history',
        'See calls screened by BCall. No call-log access is requested.',
      ),
    ],
  );

  Widget _buildUnknownLookupConsentCard() => _cardShell(
    children: [
      Text(
        'UNKNOWN CALL LOOKUP · OPTIONAL',
        style: _style(10, FontWeight.w600, color: _grey, letterSpacing: 1.6),
      ),
      const SizedBox(height: 10),
      Text(
        'Let BCall identify unknown callers',
        style: _style(14, FontWeight.w600),
      ),
      const SizedBox(height: 8),
      Text(
        'When enabled, BCall may send an unknown caller’s number to its service for identification. Your contacts and call history are never uploaded.',
        style: _style(12, FontWeight.w500, color: _grey),
      ),
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerRight,
        child: Switch(
          value: _uploadUnknownNumbers,
          onChanged: _busy
              ? null
              : (value) => setState(() => _uploadUnknownNumbers = value),
        ),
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
            onPressed: _busy ? null : _enableCallerId,
            style: ElevatedButton.styleFrom(
              backgroundColor: _black,
              foregroundColor: _white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(19),
              ),
            ),
            child: _busy
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: BCallLoadingIndicator(radius: 10, color: _white),
                  )
                : Text(
                    _enabled ? 'Continue' : 'Enable caller ID',
                    style: _style(
                      15,
                      FontWeight.w600,
                      color: _white,
                      height: 1.45,
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 12),
        GestureDetector(
          onTap: _busy ? null : widget.onNotNow ?? _continueToProfile,
          behavior: HitTestBehavior.opaque,
          child: Text(
            'Not now',
            textAlign: TextAlign.center,
            style: _style(11, FontWeight.w500, color: _grey, height: 1.45),
          ),
        ),
      ],
    ),
  );
}
