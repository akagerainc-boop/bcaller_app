import 'package:material_ui/material_ui.dart';

import '../core/bcall_theme.dart';
import '../core/app_strings.dart';
import '../data/local_database.dart';
import '../domain/bcall_models.dart';
import '../widgets/bcall_widgets.dart';
import '../widgets/connection_status_indicator.dart';

import 'package:internet_connection_checker_plus/internet_connection_checker_plus.dart';

/// Figma 07 Home (light) and 23 Home · dark — the palette follows the theme.
class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    this.userName = 'BCall user',
    this.connectionStatus,
    this.connectionStatusError = false,
    this.onSeeAll,
    this.onCompleteSetup,
    this.onSetupItemTap,
    this.showIosUnknownCallGuide = false,
    this.onOpenIosIdentificationGuide,
    this.onSearch,
    this.onLookupTap,
    this.recentLookups = const [],
    this.homeAlerts = const [],
    this.showSetupReminder = false,
    this.missingSetupItems = const [],
    this.languageCode = 'en',
  });

  final String userName;
  final InternetStatus? connectionStatus;
  final bool connectionStatusError;
  final VoidCallback? onSeeAll;
  final VoidCallback? onCompleteSetup;
  final ValueChanged<String>? onSetupItemTap;
  final bool showIosUnknownCallGuide;
  final VoidCallback? onOpenIosIdentificationGuide;
  final ValueChanged<String>? onSearch;
  final ValueChanged<String>? onLookupTap;
  final List<RecentLookupEntry> recentLookups;
  final List<HomeAlert> homeAlerts;
  final bool showSetupReminder;
  final List<String> missingSetupItems;
  final String languageCode;

  @override
  Widget build(BuildContext context) {
    final bc = context.bc;
    final locale = languageCode;
    final visibleAlerts = homeAlerts
        .where((alert) => alert.isActiveAt(DateTime.now()))
        .toList(growable: false);
    return BCallScaffold(
      children: [
        Row(
          children: [
            Text(
              appText(context, 'BCall'),
              style: context.bcText(26, weight: FontWeight.w700, spacing: -0.4),
            ),
            const Spacer(),
            ConnectionStatusIndicator(
              status: connectionStatus,
              hasError: connectionStatusError,
            ),
          ],
        ),
        const SizedBox(height: 20),
        BHeading(
          appText(context, _timeBasedGreeting(DateTime.now())),
          subtitle: appText(context, 'A little clarity before you pick up.'),
        ),
        const SizedBox(height: 20),
        BSearchField(
          hint: appText(context, 'Search a number'),
          onSubmitted: onSearch,
        ),
        const SizedBox(height: 20),
        if (showIosUnknownCallGuide) ...[
          BCard(
            color: bc.card,
            borderColor: bc.border,
            onTap: onOpenIosIdentificationGuide,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  appText(context, 'Identify this number'),
                  style: context.bcText(15, weight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Text(
                  appText(
                    context,
                    'Learn how to copy an unknown number from Recents and submit it in BCall.',
                  ),
                  style: context.bcText(12, color: bc.muted, height: 1.5),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Spacer(),
                    Text(
                      appText(context, 'Open guide'),
                      style: context.bcText(12, weight: FontWeight.w600),
                    ),
                    const SizedBox(width: 8),
                    Icon(BIcons.chevron, size: 18, color: bc.text),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
        ],
        for (final item in missingSetupItems) ...[
          BCard(
            color: bc.inverse,
            borderColor: bc.inverse,
            onTap: () => onSetupItemTap?.call(item),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(BIcons.shieldCheck, size: 24, color: bc.onInverse),
                    const SizedBox(width: 12),
                    Text(
                      appText(context, _setupTitle(item)),
                      style: context.bcText(
                        15,
                        weight: FontWeight.w600,
                        color: bc.onInverse,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  appText(context, _setupDescription(item)),
                  style: context.bcText(12, color: bc.inverseMuted),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        appText(context, 'Complete setup'),
                        style: context.bcText(
                          12,
                          weight: FontWeight.w600,
                          color: bc.onInverse,
                        ),
                      ),
                    ),
                    Icon(BIcons.chevron, size: 20, color: bc.onInverse),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
        ],
        if (showSetupReminder && missingSetupItems.isEmpty) ...[
          BCard(
            color: bc.inverse,
            borderColor: bc.inverse,
            onTap: onCompleteSetup,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(BIcons.shieldCheck, size: 24, color: bc.onInverse),
                    const SizedBox(width: 12),
                    Text(
                      appText(context, 'One step to safer calls'),
                      style: context.bcText(
                        15,
                        weight: FontWeight.w600,
                        color: bc.onInverse,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  appText(
                    context,
                    'Enable caller ID to recognize incoming calls.',
                  ),
                  style: context.bcText(12, color: bc.inverseMuted),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        appText(context, 'Complete setup'),
                        style: context.bcText(
                          12,
                          weight: FontWeight.w600,
                          color: bc.onInverse,
                        ),
                      ),
                    ),
                    Icon(BIcons.chevron, size: 20, color: bc.onInverse),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
        ],
        Row(
          children: [
            BSectionLabel(appText(context, 'Recent lookups')),
            const Spacer(),
            GestureDetector(
              onTap: onSeeAll,
              child: Text(
                appText(context, 'See all'),
                style: context.bcText(12, weight: FontWeight.w600),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (recentLookups.isEmpty)
          BNote(appText(context, 'Numbers you check will appear here.'))
        else
          for (final lookup in recentLookups)
            BLookupRow(
              icon: switch (lookup.status) {
                'identified' => BIcons.shieldCheck,
                'pending' => BIcons.clock,
                _ => BIcons.question,
              },
              title: lookup.label,
              subtitle: lookup.phone,
              onTap: () => onLookupTap?.call(lookup.phone),
            ),
        const SizedBox(height: 14),
        for (final alert in visibleAlerts) ...[
          const SizedBox(height: 14),
          BCard(
            color: bc.dangerBg,
            borderColor: bc.dangerBorder,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      alert.severity == HomeAlertSeverity.info
                          ? BIcons.shieldCheck
                          : BIcons.warn,
                      size: 20,
                      color: alert.severity == HomeAlertSeverity.info
                          ? bc.muted
                          : bc.danger,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        alert.localizedTitle(locale),
                        style: context.bcText(
                          13,
                          weight: FontWeight.w600,
                          color: bc.danger,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  alert.localizedBody(locale),
                  style: context.bcText(12, color: bc.muted, height: 1.5),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  String _setupTitle(String item) => switch (item) {
    'callerIdentification' => 'Enable caller identification',
    'callDirectory' => 'Enable Call Directory',
    'notifications' => 'Enable notifications',
    'overlay' => 'Allow caller card overlay',
    'backgroundSync' => 'Enable background sync',
    _ => 'Complete setup',
  };

  String _setupDescription(String item) => switch (item) {
    'callerIdentification' ||
    'callDirectory' => 'Let BCall identify callers from its verified list.',
    'notifications' => 'Allow BCall to show caller alerts.',
    'overlay' => 'Show caller information over other screens when enabled.',
    'backgroundSync' =>
      'Allow pending numbers to upload when the internet returns.',
    _ => 'Complete this step to enable caller protection.',
  };
}

String _timeBasedGreeting(DateTime now) {
  if (now.hour < 12) return 'Good morning';
  if (now.hour < 17) return 'Good afternoon';
  return 'Good evening';
}
