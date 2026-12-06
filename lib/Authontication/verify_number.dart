import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../core/app_strings.dart';
import '../domain/bcall_models.dart';
import '../widgets/bcall_widgets.dart';

class VerifyNumberScreen extends StatefulWidget {
  const VerifyNumberScreen({
    super.key,
    this.phoneNumber = '+250 7XX XXX XXX',
    this.requestId = '',
    this.resendAfterSec = 60,
    this.demoCode,
    this.onBack,
    this.onChangeNumber,
    this.onVerify,
    this.onResend,
  });

  final String phoneNumber;
  final VoidCallback? onBack;
  final VoidCallback? onChangeNumber;
  final Future<void> Function(String requestId, String code)? onVerify;
  final Future<OtpChallenge?> Function()? onResend;
  final String requestId;
  final int resendAfterSec;
  final String? demoCode;

  @override
  State<VerifyNumberScreen> createState() => _VerifyNumberScreenState();
}

class _VerifyNumberScreenState extends State<VerifyNumberScreen> {
  static const Color _black = Color(0xFF000000);
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _grey = Color(0xFF6B6B6B);
  static const Color _border = Color(0xFFE6E6E6);
  static const Color _card = Color(0xFFF5F5F5);
  static const int _codeLength = 6;
  final TextEditingController _codeController = TextEditingController();
  final FocusNode _codeFocus = FocusNode();
  Timer? _timer;
  late int _secondsLeft = widget.resendAfterSec;
  late String _requestId = widget.requestId;
  String? _demoCode;
  String? _error;
  bool _verifying = false;

  @override
  void initState() {
    super.initState();
    _demoCode = widget.demoCode;
    _codeFocus.addListener(() => setState(() {}));
    _startTimer(widget.resendAfterSec);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _codeController.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  void _startTimer([int seconds = 60]) {
    _timer?.cancel();
    setState(() => _secondsLeft = seconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_secondsLeft <= 1) {
        timer.cancel();
        setState(() => _secondsLeft = 0);
      } else {
        setState(() => _secondsLeft--);
      }
    });
  }

  Future<void> _resend() async {
    if (_secondsLeft > 0 || widget.onResend == null) return;
    setState(() => _error = null);
    try {
      final challenge = await widget.onResend!();
      if (challenge != null && mounted) {
        setState(() {
          _requestId = challenge.requestId;
          _demoCode = challenge.demoCode;
          _codeController.clear();
        });
        _startTimer(challenge.resendAfterSec);
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _verify() async {
    final code = _codeController.text;
    final callback = widget.onVerify;
    if (callback == null || code.length != _codeLength || _verifying) return;
    setState(() {
      _verifying = true;
      _error = null;
    });
    try {
      await callback(_requestId, code);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  TextStyle _style(
    double size,
    FontWeight weight, {
    Color color = _black,
    double height = 1.5,
    double? letterSpacing,
    TextDecoration? decoration,
  }) {
    return GoogleFonts.montserrat(
      fontSize: size,
      fontWeight: weight,
      height: height,
      color: color,
      letterSpacing: letterSpacing,
      decoration: decoration,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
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
                    GestureDetector(
                      onTap:
                          widget.onChangeNumber ??
                          () => Navigator.maybePop(context),
                      behavior: HitTestBehavior.opaque,
                      child: Text(
                        appText(context, 'Change phone number'),
                        style: _style(
                          12,
                          FontWeight.w600,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    _buildCodeInput(),
                    const SizedBox(height: 24),
                    if (_demoCode != null)
                      Text(
                        '${appText(context, 'DEMO CODE')} · $_demoCode',
                        style: _style(
                          10,
                          FontWeight.w600,
                          color: _grey,
                          letterSpacing: 1.6,
                        ),
                      ),
                    const SizedBox(height: 24),
                    _buildHelpCard(),
                    const SizedBox(height: 24),
                    if (_error != null) ...[
                      Text(
                        _error!,
                        style: _style(
                          12,
                          FontWeight.w500,
                          color: const Color(0xFFB3261E),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    Text(
                      appText(
                        context,
                        'Never share your verification code. BCall will never call to ask for it.',
                      ),
                      style: _style(13, FontWeight.w500, color: _grey),
                    ),
                  ],
                ),
              ),
            ),
            _buildBottomControls(),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    return Row(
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
            appText(context, '02 / 04 · VERIFICATION'),
            textAlign: TextAlign.right,
            style: _style(10, FontWeight.w600, color: _grey),
          ),
        ),
      ],
    );
  }

  Widget _buildIntro() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          appText(context, 'Check your messages'),
          style: _style(30, FontWeight.w700, height: 1.2),
        ),
        const SizedBox(height: 12),
        Text(
          '${appText(context, 'Enter the 6-digit code sent to')}\n${widget.phoneNumber}.',
          style: _style(14, FontWeight.w500, color: _grey),
        ),
      ],
    );
  }

  Widget _buildCodeInput() {
    final String code = _codeController.text;
    return SizedBox(
      height: 64,
      child: Stack(
        children: [
          IgnorePointer(
            child: Row(
              children: List.generate(_codeLength * 2 - 1, (i) {
                if (i.isOdd) return const SizedBox(width: 8);
                final int index = i ~/ 2;
                final bool active =
                    _codeFocus.hasFocus &&
                    index ==
                        (code.length < _codeLength
                            ? code.length
                            : _codeLength - 1);
                return Expanded(
                  child: Container(
                    height: 64,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _white,
                      border: Border.all(color: active ? _black : _border),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      index < code.length ? code[index] : '',
                      style: _style(24, FontWeight.w600),
                    ),
                  ),
                );
              }),
            ),
          ),
          Positioned.fill(
            child: TextField(
              controller: _codeController,
              focusNode: _codeFocus,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(_codeLength),
              ],
              showCursor: false,
              enableInteractiveSelection: false,
              style: const TextStyle(color: Colors.transparent),
              decoration: const InputDecoration(
                border: InputBorder.none,
                counterText: '',
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHelpCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: _card,
        border: Border.all(color: _border),
        borderRadius: BorderRadius.circular(28),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 24,
            height: 24,
            child: Image.asset('assets/icons/shield.png', fit: BoxFit.contain),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  appText(context, 'A safer community starts here'),
                  style: _style(14, FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Text(
                  appText(
                    context,
                    'Only verified numbers can create a profile or report a caller.',
                  ),
                  style: _style(12, FontWeight.w500, color: _grey),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomControls() {
    final String seconds = _secondsLeft.toString().padLeft(2, '0');
    return Container(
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
              onPressed:
                  _codeController.text.length == _codeLength &&
                      !_verifying &&
                      widget.onVerify != null
                  ? _verify
                  : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: _black,
                foregroundColor: _white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(19),
                ),
              ),
              child: _verifying
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: BCallLoadingIndicator(radius: 10, color: _white),
                    )
                  : Text(
                      appText(context, 'Verify & continue'),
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
            onTap: _resend,
            behavior: HitTestBehavior.opaque,
            child: Text(
              _secondsLeft > 0
                  ? '${appText(context, 'Didn’t receive it? Resend in')} 00:$seconds'
                  : appText(context, 'Didn’t receive it? Resend'),
              textAlign: TextAlign.center,
              style: _style(
                11,
                FontWeight.w500,
                color: _grey,
                height: 1.45,
                decoration: _secondsLeft == 0 ? TextDecoration.underline : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
