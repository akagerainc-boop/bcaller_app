import 'package:material_ui/material_ui.dart';

import '../services/bcall_services.dart';
import '../widgets/bcall_widgets.dart';
import '../Authontication/welcome.dart';
import 'app_shell.dart';

class BCallEntryScreen extends StatefulWidget {
  const BCallEntryScreen({super.key, required this.services});

  final BCallServices services;

  @override
  State<BCallEntryScreen> createState() => _BCallEntryScreenState();
}

class _BCallEntryScreenState extends State<BCallEntryScreen> {
  late Future<Widget> _initialPage;

  @override
  void initState() {
    super.initState();
    _initialPage = _resolveInitialPage();
  }

  Future<Widget> _resolveInitialPage() async {
    await widget.services.initialize();
    if (!await widget.services.hasSession()) return const WelcomeScreen();
    return AppShell(services: widget.services);
  }

  void _retry() => setState(() => _initialPage = _resolveInitialPage());

  @override
  Widget build(BuildContext context) => FutureBuilder<Widget>(
    future: _initialPage,
    builder: (context, snapshot) {
      if (snapshot.hasData) return snapshot.data!;
      if (snapshot.hasError) {
        return Scaffold(
          body: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'BCall could not restore your session.',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      snapshot.error.toString(),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 20),
                    BBottomBar(
                      label: 'Try again',
                      caption: 'Sign out',
                      onPressed: _retry,
                      onCaptionTap: () async {
                        await widget.services.deleteLocalData();
                        if (mounted) _retry();
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }
      return const Scaffold(
        body: Center(child: BCallLoadingIndicator(radius: 16)),
      );
    },
  );
}
