import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../core/app_strings.dart';
import '../core/phone_normalizer.dart';
import '../widgets/bcall_widgets.dart';

class YourNumberScreen extends StatefulWidget {
  const YourNumberScreen({
    super.key,
    this.onBack,
    this.onCountryTap,
    this.onSendCode,
  });

  final VoidCallback? onBack;
  final VoidCallback? onCountryTap;
  final Future<void> Function(String phone)? onSendCode;

  @override
  State<YourNumberScreen> createState() => _YourNumberScreenState();
}

class _YourNumberScreenState extends State<YourNumberScreen> {
  static const Color _black = Color(0xFF000000);
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _grey = Color(0xFF6B6B6B);
  static const Color _border = Color(0xFFE6E6E6);
  static const Color _card = Color(0xFFF5F5F5);

  final TextEditingController _phoneController = TextEditingController();
  bool _sending = false;
  String? _error;

  String? get _normalizedPhone {
    try {
      return const PhoneNumberNormalizer().normalize(_phoneController.text);
    } on FormatException {
      return null;
    }
  }

  Future<void> _sendCode() async {
    final normalized = _normalizedPhone;
    if (normalized == null || _sending) return;
    final callback = widget.onSendCode;
    if (callback == null) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await callback(normalized);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  TextStyle _style(
    double size,
    FontWeight weight, {
    Color color = _black,
    double height = 1.5,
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
    return Scaffold(
      backgroundColor: _white,
      resizeToAvoidBottomInset: true,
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
                    _buildCountryField(),
                    const SizedBox(height: 24),
                    _buildPhoneField(),
                    if (_error != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _error!,
                        style: _style(
                          12,
                          FontWeight.w500,
                          color: const Color(0xFFB3261E),
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    _buildPrivacyCard(),
                    const SizedBox(height: 24),
                    Text(
                      appText(
                        context,
                        'By continuing, you agree to our Terms of Service and Privacy Policy.',
                      ),
                      style: _style(12, FontWeight.w500, color: _grey),
                    ),
                    const SizedBox(height: 24),
                    _buildNextSteps(),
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
            appText(context, '01 / 04 · GET CONNECTED'),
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
          appText(context, 'Your number.\nYour peace of mind.'),
          style: _style(30, FontWeight.w700, height: 1.2),
        ),
        const SizedBox(height: 12),
        Text(
          appText(
            context,
            'We’ll send a one-time code to make sure this number belongs to you.',
          ),
          style: _style(14, FontWeight.w500, color: _grey),
        ),
      ],
    );
  }

  Widget _fieldContainer({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: _white,
        border: Border.all(color: _border),
        borderRadius: BorderRadius.circular(16),
      ),
      child: child,
    );
  }

  Widget _buildCountryField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(appText(context, 'Country'), style: _style(12, FontWeight.w600)),
        const SizedBox(height: 8),
        GestureDetector(
          onTap: widget.onCountryTap,
          behavior: HitTestBehavior.opaque,
          child: _fieldContainer(
            child: Text(
              appText(context, 'Rwanda (+250)'),
              style: _style(16, FontWeight.w500),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPhoneField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          appText(context, 'Phone number'),
          style: _style(12, FontWeight.w600),
        ),
        const SizedBox(height: 8),
        _fieldContainer(
          child: TextField(
            controller: _phoneController,
            keyboardType: TextInputType.phone,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9+\s()-]')),
            ],
            onChanged: (_) => setState(() => _error = null),
            cursorColor: _black,
            style: _style(16, FontWeight.w500),
            decoration: InputDecoration(
              isDense: true,
              border: InputBorder.none,
              contentPadding: EdgeInsets.zero,
              hintText: '7XX XXX XXX',
              hintStyle: _style(16, FontWeight.w500),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPrivacyCard() {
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
            child: Image.asset('assets/icons/lock.png', fit: BoxFit.contain),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  appText(context, 'Private by default'),
                  style: _style(14, FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Text(
                  appText(
                    context,
                    'Your number is not publicly listed unless you choose to share it.',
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

  Widget _buildNextSteps() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          appText(context, 'WHAT HAPPENS NEXT'),
          style: _style(10, FontWeight.w600, color: _grey, letterSpacing: 1.6),
        ),
        const SizedBox(height: 16),
        Text(
          appText(
            context,
            '1  Verify your number\n2  Choose your protection settings\n3  Make BCall yours',
          ),
          style: _style(14, FontWeight.w500),
        ),
      ],
    );
  }

  Widget _buildBottomControls() {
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
                  _normalizedPhone != null &&
                      !_sending &&
                      widget.onSendCode != null
                  ? _sendCode
                  : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: _black,
                foregroundColor: _white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(19),
                ),
              ),
              child: _sending
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: BCallLoadingIndicator(radius: 10, color: _white),
                    )
                  : Text(
                      appText(context, 'Send verification code'),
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
          Text(
            appText(context, 'Your number stays private by default.'),
            textAlign: TextAlign.center,
            style: _style(11, FontWeight.w500, color: _grey, height: 1.45),
          ),
        ],
      ),
    );
  }
}
