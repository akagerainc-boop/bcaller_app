import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

import '../core/app_strings.dart';
import '../core/phone_normalizer.dart';
import '../screens/app_shell.dart';
import '../services/bcall_services.dart';
import 'androidprotection.dart';
import 'iphone_protection.dart';
import 'verify_number.dart';
import 'yournumber.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key, this.onGetStarted, this.onSignIn});

  final VoidCallback? onGetStarted;
  final VoidCallback? onSignIn;

  static const Color _black = Color(0xFF000000);
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _grey = Color(0xFFA3A3A3);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _black,
      body: SafeArea(
        child: Column(
          children: [
            // Screen body
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 18, 24, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildBrand(context),
                    const SizedBox(height: 24),
                    _buildLogo(),
                    const SizedBox(height: 24),
                    _buildHeadline(context),
                    const SizedBox(height: 24),
                    _buildSubtitle(context),
                    const SizedBox(height: 24),
                    _buildPrivacyPromise(context),
                  ],
                ),
              ),
            ),
            // Bottom controls
            _buildBottomControls(context),
          ],
        ),
      ),
    );
  }

  Widget _buildBrand(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Text(
            appText(context, 'BCall'),
            style: GoogleFonts.montserrat(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              height: 1.5,
              color: _white,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            appText(context, 'MADE FOR RWANDA'),
            textAlign: TextAlign.right,
            style: GoogleFonts.montserrat(
              fontSize: 9,
              fontWeight: FontWeight.w600,
              height: 1.5,
              color: _grey,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLogo() {
    return Center(
      child: SizedBox(
        width: 210,
        height: 210,
        child: Image.asset('assets/images/bcall_logo.png', fit: BoxFit.contain),
      ),
    );
  }

  Widget _buildHeadline(BuildContext context) {
    return Text(
      appText(context, 'Know who’s\non the line.'),
      style: GoogleFonts.montserrat(
        fontSize: 34,
        fontWeight: FontWeight.w700,
        height: 1.2,
        color: _white,
      ),
    );
  }

  Widget _buildSubtitle(BuildContext context) {
    return Text(
      appText(
        context,
        'Recognize callers. Avoid scams.\nConnect with businesses you can trust.',
      ),
      style: GoogleFonts.montserrat(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        height: 1.5,
        color: _grey,
      ),
    );
  }

  Widget _buildPrivacyPromise(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: 18,
          height: 18,
          child: Image.asset('assets/icons/lock.png', fit: BoxFit.contain),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            appText(context, 'Your privacy comes first. Always.'),
            style: GoogleFonts.montserrat(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              height: 1.5,
              color: _white,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBottomControls(BuildContext context) {
    return Container(
      height: 152,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: double.infinity,
            height: 56,
            child: ElevatedButton(
              onPressed: () {
                if (onGetStarted != null) {
                  onGetStarted!();
                } else {
                  final services = BCallServicesScope.of(context);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => YourNumberScreen(
                        onSendCode: (phone) async {
                          final normalized = const PhoneNumberNormalizer()
                              .normalize(phone);
                          var challenge = await services.requestOtp(normalized);
                          if (!context.mounted) return;
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => VerifyNumberScreen(
                                phoneNumber: normalized,
                                requestId: challenge.requestId,
                                resendAfterSec: challenge.resendAfterSec,
                                demoCode: challenge.demoCode,
                                onResend: () async {
                                  challenge = await services.requestOtp(
                                    normalized,
                                  );
                                  return challenge;
                                },
                                onVerify: (requestId, code) async {
                                  final session = await services.verifyOtp(
                                    requestId,
                                    code,
                                  );
                                  if (!context.mounted) return;
                                  if (session.profileComplete) {
                                    final profile = await services.backend
                                        .getProfile();
                                    if (!context.mounted) return;
                                    Navigator.of(context).pushAndRemoveUntil(
                                      MaterialPageRoute(
                                        builder: (_) => AppShell(
                                          userName: profile.prename,
                                        ),
                                      ),
                                      (_) => false,
                                    );
                                    return;
                                  }
                                  final Widget next =
                                      Theme.of(context).platform ==
                                          TargetPlatform.iOS
                                      ? const IphoneProtectionScreen()
                                      : const AndroidProtectionScreen();
                                  Navigator.of(context).pushReplacement(
                                    MaterialPageRoute(builder: (_) => next),
                                  );
                                },
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  );
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: _white,
                foregroundColor: _black,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(19),
                ),
              ),
              child: Text(
                appText(context, 'Get started'),
                style: GoogleFonts.montserrat(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  height: 1.45,
                  color: _black,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          GestureDetector(
            onTap: onSignIn,
            behavior: HitTestBehavior.opaque,
            child: Text(
              appText(context, 'BCall from akagerainc. Need help?'),
              textAlign: TextAlign.center,
              style: GoogleFonts.montserrat(
                fontSize: 10,
                fontWeight: FontWeight.w500,
                height: 1.45,
                color: _grey,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
