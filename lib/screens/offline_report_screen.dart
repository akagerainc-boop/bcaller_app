import 'package:material_ui/material_ui.dart';

import '../core/bcall_theme.dart';
import '../services/bcall_services.dart';
import '../widgets/bcall_widgets.dart';
import 'report_number_screen.dart';

/// Figma 24 — Offline report.
class OfflineReportScreen extends StatefulWidget {
  const OfflineReportScreen({
    super.key,
    required this.number,
    required this.category,
    required this.note,
    this.imagePath,
    this.audioPath,
    this.draftId,
    this.errorMessage,
    this.onEdit,
    this.onDiscard,
  });

  final String number;
  final String category;
  final String note;
  final String? imagePath;
  final String? audioPath;
  final int? draftId;
  final String? errorMessage;
  final VoidCallback? onEdit;
  final VoidCallback? onDiscard;

  @override
  State<OfflineReportScreen> createState() => _OfflineReportScreenState();
}

class _OfflineReportScreenState extends State<OfflineReportScreen> {
  bool _busy = false;
  bool _sent = false;
  String? _error;

  Future<void> _retry() async {
    final id = widget.draftId;
    final services = BCallServicesScope.maybeOf(context);
    if (id == null || services == null || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await services.retryReport(id);
      if (!mounted) return;
      if (result.submitted) {
        setState(() => _sent = true);
      } else {
        setState(
          () => _error = result.error ?? 'The report is still waiting to send.',
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _discard() async {
    final services = BCallServicesScope.maybeOf(context);
    final id = widget.draftId;
    if (id != null && services != null) {
      try {
        await services.identityDatabase.deleteReportDraft(id);
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not discard this report: $error')),
          );
        }
        return;
      }
    }
    widget.onDiscard?.call();
    if (mounted) Navigator.maybePop(context);
  }

  void _edit() {
    if (widget.onEdit != null) {
      widget.onEdit!();
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ReportNumberScreen(
          number: widget.number,
          initialCategory: widget.category,
          initialNote: widget.note,
          initialImagePath: widget.imagePath,
          initialAudioPath: widget.audioPath,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bc = context.bc;
    return BCallScaffold(
      bottom: BBottomBar(
        label: _sent
            ? 'Back to home'
            : _busy
            ? 'Sending…'
            : 'Try again',
        caption: 'Back to report',
        enabled: !_busy,
        onPressed: _sent
            ? () => Navigator.of(context).popUntil((route) => route.isFirst)
            : _retry,
        onCaptionTap: () => Navigator.maybePop(context),
      ),
      children: [
        const BCallBackHeader(label: 'Report status'),
        const SizedBox(height: 20),
        BHeading(
          _sent ? 'Report received.' : 'Your report is saved.',
          subtitle: _sent
              ? 'Thank you for helping keep the community informed.'
              : 'It has not been sent yet. Try again when you have a connection.',
        ),
        const SizedBox(height: 20),
        BCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                _sent ? BIcons.check : BIcons.offline,
                size: 44,
                color: bc.text,
              ),
              const SizedBox(height: 14),
              Text(
                _sent ? 'Submitted for review.' : 'Saved on this device.',
                style: context.bcText(
                  24,
                  weight: FontWeight.w700,
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                _sent
                    ? 'Reports are reviewed before they affect a caller’s label.'
                    : 'Nothing has been shared with BCall yet.',
                style: context.bcText(12.5, color: bc.muted, height: 1.5),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        BCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              BSectionLabel(_sent ? 'Submitted report' : 'Local draft'),
              const SizedBox(height: 14),
              Text(
                widget.number,
                style: context.bcText(18, weight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              Text(
                'Category: ${widget.category}',
                style: context.bcText(13, weight: FontWeight.w500),
              ),
              if (widget.note.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  '“${widget.note}”',
                  style: context.bcText(12.5, color: bc.muted, height: 1.4),
                ),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: _sent || _busy ? null : _edit,
                      child: Text(
                        'Edit draft',
                        style: context.bcText(12, weight: FontWeight.w600),
                      ),
                    ),
                  ),
                  Expanded(
                    child: GestureDetector(
                      onTap: _busy ? null : _discard,
                      child: Text(
                        'Discard draft',
                        style: context.bcText(12, weight: FontWeight.w600),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (_error != null || widget.errorMessage != null) ...[
          const SizedBox(height: 12),
          BNote(_error ?? widget.errorMessage!),
        ],
        if (_busy) ...[
          const SizedBox(height: 16),
          const Center(child: BCallLoadingIndicator(radius: 16)),
        ],
        const SizedBox(height: 18),
        const BNote(
          'Community reports are not proof of wrongdoing. Never include a PIN or one-time code.',
        ),
      ],
    );
  }
}
