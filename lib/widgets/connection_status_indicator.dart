import 'package:internet_connection_checker_plus/internet_connection_checker_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_strings.dart';
import '../core/bcall_theme.dart';

class ConnectionStatusIndicator extends StatelessWidget {
  const ConnectionStatusIndicator({
    super.key,
    required this.status,
    this.hasError = false,
  });

  final InternetStatus? status;
  final bool hasError;

  @override
  Widget build(BuildContext context) {
    final bc = context.bc;
    final (label, icon, color) = switch ((status, hasError)) {
      (_, true) => ('Unavailable', Icons.cloud_off_outlined, bc.muted),
      (InternetStatus.connected, false) => (
        'Online',
        Icons.cloud_done_outlined,
        const Color(0xFF1B8A3A),
      ),
      (InternetStatus.disconnected, false) => (
        'Offline',
        Icons.cloud_off_outlined,
        const Color(0xFFD92D20),
      ),
      (null, false) => ('Checking', Icons.sync, bc.muted),
    };

    final translatedLabel = appText(context, label);
    return Semantics(
      container: true,
      liveRegion: true,
      label: '${appText(context, 'Internet connection:')} $translatedLabel',
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 4),
            Text(
              translatedLabel,
              style: context.bcText(9, weight: FontWeight.w600, color: color),
            ),
          ],
        ),
      ),
    );
  }
}
