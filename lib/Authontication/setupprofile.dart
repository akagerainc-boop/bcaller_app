import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_strings.dart';
import '../screens/profile_photo_screen.dart';
import '../services/bcall_services.dart';
import '../widgets/bcall_widgets.dart';

enum ProfileVisibility { nobody, contacts, everyone }

class SetupProfileScreen extends StatefulWidget {
  const SetupProfileScreen({super.key, this.onBack, this.onFinish});

  final VoidCallback? onBack;
  final void Function(String occupation, ProfileVisibility visibility)?
  onFinish;

  @override
  State<SetupProfileScreen> createState() => _SetupProfileScreenState();
}

class _SetupProfileScreenState extends State<SetupProfileScreen> {
  static const Color _black = Color(0xFF000000);
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _grey = Color(0xFF6B6B6B);
  static const Color _border = Color(0xFFE6E6E6);
  static const Color _card = Color(0xFFF5F5F5);

  final _prename = TextEditingController();
  ProfileVisibility _visibility = ProfileVisibility.nobody;
  bool _processingConsent = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _prename.dispose();
    super.dispose();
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

  bool _validOccupation(String value) {
    final trimmed = value.trim();
    return trimmed.length >= 2 &&
        trimmed.length <= 40 &&
        RegExp(r"^[A-Za-zÀ-ÖØ-öø-ÿĀ-ž][A-Za-zÀ-ÖØ-öø-ÿĀ-ž .'-]*$")
            .hasMatch(trimmed);
  }

  Future<void> _submit() async {
    final job = _prename.text.trim();
    if (!_validOccupation(job)) {
      setState(() {
        _error = 'Enter a valid occupation (2–40 characters).';
      });
      return;
    }
    if (!_processingConsent) {
      setState(() {
        _error = 'Please confirm sending your occupation for processing.';
      });
      return;
    }

    final onFinish = widget.onFinish;
    if (onFinish != null) {
      onFinish(job, _visibility);
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final services = BCallServicesScope.of(context);
      final profile = await services.submitOccupationForProcessing(
        prename: job,
      );
      await services.identityDatabase.setLocalSetting(
        'profile_visibility',
        _visibility.name,
      );
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => ProfilePhotoScreen(profile: profile)),
      );
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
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
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildTopBar(),
                      const SizedBox(height: 24),
                      _buildIntro(),
                      const SizedBox(height: 24),
                      _buildField(
                        'Occupation',
                        'e.g. Nurse, Teacher, Driver',
                        _prename,
                        'profile-prename',
                      ),
                      const SizedBox(height: 24),
                      Text(
                        'PROFILE VISIBILITY',
                        style: _style(
                          10,
                          FontWeight.w600,
                          color: _grey,
                          letterSpacing: 1.6,
                        ),
                      ),
                      const SizedBox(height: 16),
                      _buildVisibilityCard(),
                      const SizedBox(height: 18),
                      _buildConsent(),
                      if (_error != null) ...[
                        const SizedBox(height: 14),
                        Text(
                          appText(context, _error!),
                          style: _style(
                            12,
                            FontWeight.w500,
                            color: const Color(0xFFB3261E),
                          ),
                        ),
                      ],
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
  }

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
          appText(context, '04 / 04 · MAKE IT YOURS'),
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
        appText(context, 'You’re in control.'),
        style: _style(30, FontWeight.w700, height: 1.2),
      ),
      const SizedBox(height: 12),
      Text(
        appText(
          context,
          'Choose who can find your profile. You can change this later in settings.',
        ),
        style: _style(14, FontWeight.w500, color: _grey),
      ),
    ],
  );

  Widget _buildField(
    String label,
    String hint,
    TextEditingController controller,
    String keyName,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(appText(context, label), style: _style(12, FontWeight.w600)),
      const SizedBox(height: 8),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        decoration: BoxDecoration(
          color: _white,
          border: Border.all(color: _border),
          borderRadius: BorderRadius.circular(16),
        ),
        child: TextField(
          key: ValueKey(keyName),
          controller: controller,
          textCapitalization: TextCapitalization.words,
          cursorColor: _black,
          style: _style(16, FontWeight.w500),
          decoration: InputDecoration(
            isDense: true,
            border: InputBorder.none,
            contentPadding: EdgeInsets.zero,
            hintText: appText(context, hint),
            hintStyle: _style(14, FontWeight.w500, color: _grey),
          ),
          onChanged: (_) {
            if (_error != null) setState(() => _error = null);
          },
        ),
      ),
    ],
  );

  Widget _buildVisibilityCard() => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: _card,
      border: Border.all(color: _border),
      borderRadius: BorderRadius.circular(28),
    ),
    child: Column(
      children: [
        _option(ProfileVisibility.nobody, 'Nobody', 'Keep my profile private'),
        const SizedBox(height: 14),
        _option(
          ProfileVisibility.contacts,
          'My contacts',
          'Only people I have chosen',
        ),
        const SizedBox(height: 14),
        _option(
          ProfileVisibility.everyone,
          'Everyone',
          'Appear in BCall lookups',
        ),
      ],
    ),
  );

  Widget _option(ProfileVisibility value, String title, String description) {
    final selected = _visibility == value;
    return GestureDetector(
      onTap: () => setState(() => _visibility = value),
      behavior: HitTestBehavior.opaque,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  appText(context, title),
                  style: _style(14, FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(
                  appText(context, description),
                  style: _style(11, FontWeight.w500, color: _grey),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 22,
            height: 22,
            child: Image.asset(
              selected ? 'assets/icons/check.png' : 'assets/icons/radio.png',
              fit: BoxFit.contain,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConsent() => GestureDetector(
    onTap: () => setState(() => _processingConsent = !_processingConsent),
    behavior: HitTestBehavior.opaque,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Checkbox(
          value: _processingConsent,
          onChanged: (value) =>
              setState(() => _processingConsent = value ?? false),
          activeColor: _black,
          visualDensity: VisualDensity.compact,
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              appText(
                context,
                'I agree that my verified phone number and occupation may be sent to BCall’s processing list for review. No first or last name is sent.',
              ),
              style: _style(11, FontWeight.w500, color: _grey),
            ),
          ),
        ),
      ],
    ),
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
            onPressed: _saving ? null : _submit,
            style: ElevatedButton.styleFrom(
              backgroundColor: _black,
              foregroundColor: _white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(19),
              ),
            ),
            child: _saving
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: BCallLoadingIndicator(radius: 10, color: _white),
                  )
                : Text(
                    appText(context, 'Finish setup'),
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
          appText(context, 'You can change this anytime.'),
          textAlign: TextAlign.center,
          style: _style(11, FontWeight.w500, color: _grey, height: 1.45),
        ),
      ],
    ),
  );
}
