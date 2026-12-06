import 'package:cupertino_ui/cupertino_ui.dart' as cupertino;
import 'package:material_ui/material_ui.dart';

import '../core/app_strings.dart';
import '../core/bcall_theme.dart';

/// Central icon map. Swap these for your own PNG/SVG icons if you prefer.
class BIcons {
  BIcons._();
  static const back = Icons.arrow_back;
  static const building = Icons.apartment_outlined;
  static const check = Icons.check;
  static const chevron = Icons.chevron_right;
  static const call = Icons.call_outlined;
  static const save = Icons.bookmark_border;
  static const block = Icons.block;
  static const shield = Icons.shield_outlined;
  static const shieldCheck = Icons.verified_user_outlined;
  static const warn = Icons.warning_amber_outlined;
  static const question = Icons.help_outline;
  static const search = Icons.search;
  static const lock = Icons.lock_outline;
  static const eye = Icons.visibility_outlined;
  static const clock = Icons.schedule;
  static const pin = Icons.location_on_outlined;
  static const globe = Icons.language;
  static const sun = Icons.wb_sunny_outlined;
  static const trash = Icons.delete_outline;
  static const heart = Icons.favorite_border;
  static const coffee = Icons.local_cafe_outlined;
  static const truck = Icons.local_shipping_outlined;
  static const wallet = Icons.account_balance_wallet_outlined;
  static const offline = Icons.cloud_off_outlined;
  static const close = Icons.close;
  static const plan = Icons.workspace_premium_outlined;
  static const support = Icons.support_agent_outlined;
}

class BCallLoadingIndicator extends StatelessWidget {
  const BCallLoadingIndicator({super.key, this.radius = 12, this.color});

  final double radius;
  final Color? color;

  @override
  Widget build(BuildContext context) =>
      cupertino.CupertinoActivityIndicator(radius: radius, color: color);
}

/// Screen frame: scrolling body (24px side padding) + optional fixed bottom area.
class BCallScaffold extends StatelessWidget {
  const BCallScaffold({
    super.key,
    required this.children,
    this.bottom,
    this.topPadding = 18,
  });

  final List<Widget> children;
  final Widget? bottom;
  final double topPadding;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.bc.bg,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(24, topPadding, 24, 24),
                children: children,
              ),
            ),
            ?bottom,
          ],
        ),
      ),
    );
  }
}

/// Back arrow (left) + small caps context label (right).
class BCallBackHeader extends StatelessWidget {
  const BCallBackHeader({super.key, required this.label, this.onBack});
  final String label;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final bc = context.bc;
    return SizedBox(
      height: 24,
      child: Row(
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onBack ?? () => Navigator.maybePop(context),
            child: Icon(BIcons.back, size: 24, color: bc.text),
          ),
          const Spacer(),
          Text(
            appText(context, label).toUpperCase(),
            style: context.bcText(
              10,
              weight: FontWeight.w500,
              color: bc.muted,
              spacing: 0.6,
            ),
          ),
        ],
      ),
    );
  }
}

class BHeading extends StatelessWidget {
  const BHeading(this.title, {super.key, this.subtitle, this.size = 30});
  final String title;
  final String? subtitle;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          appText(context, title),
          style: context.bcText(
            size,
            weight: FontWeight.w700,
            height: 1.2,
            spacing: -0.6,
          ),
        ),
        if (subtitle != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              appText(context, subtitle!),
              style: context.bcText(13, color: context.bc.muted, height: 1.45),
            ),
          ),
      ],
    );
  }
}

class BSectionLabel extends StatelessWidget {
  const BSectionLabel(this.text, {super.key, this.color});
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(
    appText(context, text).toUpperCase(),
    style: context.bcText(
      10,
      weight: FontWeight.w500,
      color: color ?? context.bc.muted,
      spacing: 1.4,
    ),
  );
}

class BNote extends StatelessWidget {
  const BNote(this.text, {super.key, this.align = TextAlign.start});
  final String text;
  final TextAlign align;

  @override
  Widget build(BuildContext context) => Text(
    appText(context, text),
    textAlign: align,
    style: context.bcText(12, color: context.bc.muted, height: 1.5),
  );
}

class BOfflineRetryButton extends StatelessWidget {
  const BOfflineRetryButton({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: onRetry,
    icon: const Icon(BIcons.offline),
    label: Text(appText(context, 'You are offline')),
  );
}

class BCard extends StatelessWidget {
  const BCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(21),
    this.color,
    this.borderColor,
    this.radius = 28,
    this.onTap,
  });

  final Widget child;
  final EdgeInsets padding;
  final Color? color;
  final Color? borderColor;
  final double radius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bc = context.bc;
    final box = Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? bc.card,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor ?? bc.border),
      ),
      child: child,
    );
    if (onTap == null) return box;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: box,
    );
  }
}

class BVerifiedBadge extends StatelessWidget {
  const BVerifiedBadge({
    super.key,
    this.label = 'Verified business',
    this.size = 12,
  });
  final String label;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.bc.success;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(BIcons.check, size: size + 4, color: c),
        const SizedBox(width: 6),
        Text(
          appText(context, label),
          style: context.bcText(size, weight: FontWeight.w600, color: c),
        ),
      ],
    );
  }
}

class BIconTile extends StatelessWidget {
  const BIconTile(this.icon, {super.key, this.size = 44, this.color});
  final IconData icon;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final bc = context.bc;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bc.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: bc.border),
      ),
      child: Icon(icon, size: 22, color: color ?? bc.text),
    );
  }
}

/// Tile + two text lines + chevron (Recent lookups, Recent calls).
class BLookupRow extends StatelessWidget {
  const BLookupRow({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.leading,
    this.onTap,
    this.danger = false,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? leading;
  final VoidCallback? onTap;
  final bool danger;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final bc = context.bc;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            leading ?? BIconTile(icon, color: danger ? bc.danger : null),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    appText(context, title),
                    style: context.bcText(14, weight: FontWeight.w600),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    appText(context, subtitle),
                    style: context.bcText(11.5, color: bc.muted),
                  ),
                ],
              ),
            ),
            trailing ?? Icon(BIcons.chevron, size: 20, color: bc.muted),
          ],
        ),
      ),
    );
  }
}

/// Icon + title + subtitle + chevron/trailing (Settings, Profile).
class BListRow extends StatelessWidget {
  const BListRow({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final bc = context.bc;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          children: [
            Icon(icon, size: 20, color: bc.text),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    appText(context, title),
                    style: context.bcText(14, weight: FontWeight.w600),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    appText(context, subtitle),
                    style: context.bcText(11.5, color: bc.muted),
                  ),
                ],
              ),
            ),
            trailing ?? Icon(BIcons.chevron, size: 18, color: bc.muted),
          ],
        ),
      ),
    );
  }
}

/// Fixed bottom area: black pill button + small caption underneath.
class BBottomBar extends StatelessWidget {
  const BBottomBar({
    super.key,
    required this.label,
    required this.caption,
    this.onPressed,
    this.onCaptionTap,
    this.enabled = true,
  });

  final String label;
  final String caption;
  final VoidCallback? onPressed;
  final VoidCallback? onCaptionTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final bc = context.bc;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: enabled ? onPressed : null,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              height: 56,
              width: double.infinity,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: enabled ? bc.inverse : bc.track,
                borderRadius: BorderRadius.circular(28),
              ),
              child: Text(
                appText(context, label),
                style: context.bcText(
                  15,
                  weight: FontWeight.w600,
                  color: enabled ? bc.onInverse : bc.muted,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onCaptionTap,
            child: Text(
              appText(context, caption),
              textAlign: TextAlign.center,
              style: context.bcText(11, color: bc.muted),
            ),
          ),
        ],
      ),
    );
  }
}

/// Call / Save / Block tile.
class BActionTile extends StatelessWidget {
  const BActionTile({
    super.key,
    required this.icon,
    required this.label,
    this.onTap,
  });
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bc = context.bc;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 79,
        decoration: BoxDecoration(
          color: bc.card,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: bc.border),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 24, color: bc.text),
            const SizedBox(height: 8),
            Text(
              appText(context, label),
              style: context.bcText(12, weight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

class BActionRow extends StatelessWidget {
  const BActionRow({
    super.key,
    this.onCall,
    this.onSave,
    this.onBlock,
    this.blockLabel = 'Block',
  });
  final VoidCallback? onCall;
  final VoidCallback? onSave;
  final VoidCallback? onBlock;
  final String blockLabel;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: BActionTile(icon: BIcons.call, label: 'Call', onTap: onCall),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: BActionTile(icon: BIcons.save, label: 'Save', onTap: onSave),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: BActionTile(
          icon: BIcons.block,
          label: blockLabel,
          onTap: onBlock,
        ),
      ),
    ],
  );
}

/// Icon over label, no tile (post-call card).
class BPlainAction extends StatelessWidget {
  const BPlainAction({
    super.key,
    required this.icon,
    required this.label,
    this.onTap,
  });
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 24, color: context.bc.text),
        const SizedBox(height: 6),
        Text(
          appText(context, label),
          style: context.bcText(12, weight: FontWeight.w600),
        ),
      ],
    ),
  );
}

class BSearchField extends StatelessWidget {
  const BSearchField({
    super.key,
    required this.hint,
    this.onChanged,
    this.onSubmitted,
    this.onTap,
    this.readOnly = false,
  });
  final String hint;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onTap;
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    final bc = context.bc;
    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: 19),
      decoration: BoxDecoration(
        color: bc.card,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: bc.border),
      ),
      child: Row(
        children: [
          Icon(BIcons.search, size: 24, color: bc.text),
          const SizedBox(width: 14),
          Expanded(
            child: TextField(
              readOnly: readOnly,
              onTap: onTap,
              onChanged: onChanged,
              onSubmitted: onSubmitted,
              textInputAction: TextInputAction.search,
              cursorColor: bc.text,
              style: context.bcText(14),
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                filled: false,
                hintText: appText(context, hint),
                hintStyle: context.bcText(14, color: bc.muted),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class BTextField extends StatelessWidget {
  const BTextField({
    super.key,
    required this.label,
    required this.hint,
    this.controller,
    this.keyboardType,
    this.trailing,
    this.readOnly = false,
    this.onTap,
  });

  final String label;
  final String hint;
  final TextEditingController? controller;
  final TextInputType? keyboardType;
  final Widget? trailing;
  final bool readOnly;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bc = context.bc;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          appText(context, label),
          style: context.bcText(12, weight: FontWeight.w600, color: bc.muted),
        ),
        const SizedBox(height: 8),
        Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 21),
          decoration: BoxDecoration(
            color: bc.card,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: bc.border),
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  keyboardType: keyboardType,
                  readOnly: readOnly,
                  onTap: onTap,
                  cursorColor: bc.text,
                  style: context.bcText(14),
                  decoration: InputDecoration(
                    isCollapsed: true,
                    border: InputBorder.none,
                    filled: false,
                    hintText: appText(context, hint),
                    hintStyle: context.bcText(14, color: bc.muted),
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
        ),
      ],
    );
  }
}

class BSwitch extends StatelessWidget {
  const BSwitch({super.key, required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final bc = context.bc;
    return GestureDetector(
      onTap: () => onChanged(!value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: 44,
        height: 26,
        padding: const EdgeInsets.all(3),
        alignment: value ? Alignment.centerRight : Alignment.centerLeft,
        decoration: BoxDecoration(
          color: value ? bc.inverse : bc.track,
          borderRadius: BorderRadius.circular(13),
        ),
        child: Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(
            color: value ? bc.onInverse : bc.bg,
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }
}

/// Check mark when selected, empty ring when not (language, category, appearance).
class BSelectDot extends StatelessWidget {
  const BSelectDot({super.key, required this.selected, this.size = 22});
  final bool selected;
  final double size;

  @override
  Widget build(BuildContext context) {
    final bc = context.bc;
    if (selected) return Icon(BIcons.check, size: size, color: bc.text);
    return Container(
      width: size - 4,
      height: size - 4,
      margin: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: bc.track, width: 1.5),
      ),
    );
  }
}

/// A selectable row: title (+ optional subtitle) with BSelectDot on the right.
class BOptionRow extends StatelessWidget {
  const BOptionRow({
    super.key,
    required this.title,
    required this.selected,
    required this.onTap,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    appText(context, title),
                    style: context.bcText(14, weight: FontWeight.w600),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      appText(context, subtitle!),
                      style: context.bcText(11.5, color: context.bc.muted),
                    ),
                  ],
                ],
              ),
            ),
            BSelectDot(selected: selected),
          ],
        ),
      ),
    );
  }
}

class BNumberedLine extends StatelessWidget {
  const BNumberedLine(this.number, this.text, {super.key});
  final int number;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 22,
          child: Text(
            '$number',
            style: context.bcText(13, weight: FontWeight.w600),
          ),
        ),
        Expanded(
          child: Text(
            appText(context, text),
            style: context.bcText(13, height: 1.4),
          ),
        ),
      ],
    ),
  );
}

class BBulletLine extends StatelessWidget {
  const BBulletLine(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 16,
          child: Text('•', style: context.bcText(13, color: context.bc.muted)),
        ),
        Expanded(
          child: Text(
            appText(context, text),
            style: context.bcText(13, color: context.bc.muted, height: 1.4),
          ),
        ),
      ],
    ),
  );
}
