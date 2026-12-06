import 'package:material_ui/material_ui.dart';

import '../core/app_strings.dart';
import '../widgets/bcall_widgets.dart';

/// Figma 18 — Language & appearance.
class LanguageAppearanceScreen extends StatefulWidget {
  const LanguageAppearanceScreen({
    super.key,
    this.initialThemeMode = ThemeMode.system,
    this.onThemeChanged,
    this.onLanguageChanged,
    this.initialLanguage = 'en',
  });

  final ThemeMode initialThemeMode;
  final ValueChanged<ThemeMode>? onThemeChanged;
  final Future<bool> Function(String)? onLanguageChanged;
  final String initialLanguage;

  @override
  State<LanguageAppearanceScreen> createState() =>
      _LanguageAppearanceScreenState();
}

class _LanguageAppearanceScreenState extends State<LanguageAppearanceScreen> {
  static const _languages = <(String, String)>[
    ('rw', 'Kinyarwanda'),
    ('en', 'English'),
    ('fr', 'French'),
  ];
  static const _themes = <(String, ThemeMode)>[
    ('Use device setting', ThemeMode.system),
    ('Light', ThemeMode.light),
    ('Dark', ThemeMode.dark),
  ];

  late String _language = widget.initialLanguage;
  late ThemeMode _theme = widget.initialThemeMode;
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onLanguageChanged?.call(_language);
      widget.onThemeChanged?.call(_theme);
      if (mounted) Navigator.maybePop(context);
    } catch (error) {
      if (mounted) {
        setState(() => _error = 'Could not save preferences: $error');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return BCallScaffold(
      bottom: BBottomBar(
        label: appText(context, 'Save preferences'),
        caption: appText(context, 'Applies across BCall'),
        onPressed: _saving ? null : _save,
      ),
      children: [
        const BCallBackHeader(label: 'BCall'),
        const SizedBox(height: 20),
        BHeading(
          appText(context, 'Make it feel like you.'),
          subtitle: appText(
            context,
            'Choose your language and display preference.',
          ),
        ),
        const SizedBox(height: 20),
        BSectionLabel(appText(context, 'App language')),
        const SizedBox(height: 12),
        BCard(
          padding: const EdgeInsets.symmetric(horizontal: 21, vertical: 12),
          child: Column(
            children: [
              for (final l in _languages)
                BOptionRow(
                  title: appText(context, l.$2),
                  selected: _language == l.$1,
                  onTap: () => setState(() => _language = l.$1),
                ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        BSectionLabel(appText(context, 'Appearance')),
        const SizedBox(height: 12),
        BCard(
          padding: const EdgeInsets.symmetric(horizontal: 21, vertical: 12),
          child: Column(
            children: [
              for (final t in _themes)
                BOptionRow(
                  title: appText(context, t.$1),
                  selected: _theme == t.$2,
                  onTap: () => setState(() => _theme = t.$2),
                ),
            ],
          ),
        ),
        if (_error != null) ...[const SizedBox(height: 16), BNote(_error!)],
      ],
    );
  }
}
