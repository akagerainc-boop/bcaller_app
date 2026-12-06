import 'dart:async';
import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../core/bcall_theme.dart';
import '../services/bcall_services.dart';
import '../widgets/bcall_widgets.dart';
import 'offline_report_screen.dart';

/// Figma 11 — Report a number.
class ReportNumberScreen extends StatefulWidget {
  const ReportNumberScreen({
    super.key,
    required this.number,
    this.initialCategory = 'Scam',
    this.initialNote = '',
    this.initialImagePath,
    this.initialAudioPath,
  });

  final String number;
  final String initialCategory;
  final String initialNote;
  final String? initialImagePath;
  final String? initialAudioPath;

  @override
  State<ReportNumberScreen> createState() => _ReportNumberScreenState();
}

class _ReportNumberScreenState extends State<ReportNumberScreen> {
  static const _categories = [
    'Scam',
    'Spam',
    'Telemarketing',
    'Harassment',
    'Other',
  ];
  late String _selected = widget.initialCategory;
  late final TextEditingController _note = TextEditingController(
    text: widget.initialNote,
  );
  final _picker = ImagePicker();
  final _recorder = AudioRecorder();
  File? _image;
  File? _audio;
  bool _recording = false;
  Timer? _recordingTimer;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _image = widget.initialImagePath == null
        ? null
        : File(widget.initialImagePath!);
    _audio = widget.initialAudioPath == null
        ? null
        : File(widget.initialAudioPath!);
  }

  @override
  void dispose() {
    _recordingTimer?.cancel();
    _note.dispose();
    unawaited(_recorder.dispose());
    super.dispose();
  }

  Future<String> _saveEvidenceFile(String sourcePath, String prefix) async {
    final directory = await getApplicationDocumentsDirectory();
    final extension = p.extension(sourcePath);
    final destination = File(
      p.join(
        directory.path,
        '$prefix-${DateTime.now().microsecondsSinceEpoch}$extension',
      ),
    );
    await File(sourcePath).copy(destination.path);
    return destination.path;
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final selected = await _picker.pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 2000,
      );
      if (selected == null) return;
      final savedPath = await _saveEvidenceFile(selected.path, 'report-photo');
      if (mounted) setState(() => _image = File(savedPath));
    } catch (error) {
      if (mounted) setState(() => _error = 'Could not add the photo: $error');
    }
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      try {
        _recordingTimer?.cancel();
        final path = await _recorder.stop();
        if (mounted) {
          setState(() {
            _recording = false;
            _audio = path == null ? null : File(path);
          });
        }
      } catch (error) {
        if (mounted) {
          setState(() {
            _recording = false;
            _error = 'Could not finish the voice recording: $error';
          });
        }
      }
      return;
    }

    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) {
          setState(
            () => _error = 'Microphone permission is required to record.',
          );
        }
        return;
      }
      final directory = await getApplicationDocumentsDirectory();
      final path = p.join(
        directory.path,
        'report-voice-${DateTime.now().microsecondsSinceEpoch}.m4a',
      );
      await _recorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc),
        path: path,
      );
      if (mounted) {
        setState(() => _recording = true);
        _recordingTimer = Timer(const Duration(minutes: 2), () {
          if (mounted && _recording) unawaited(_toggleRecording());
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() => _error = 'Could not start the voice recording: $error');
      }
    }
  }

  Future<void> _submit() async {
    if (_busy) return;
    final note = _note.text.trim();
    if (_recording) {
      setState(() => _error = 'Stop the voice recording before submitting.');
      return;
    }
    if (note.isEmpty && _image == null && _audio == null) {
      setState(
        () => _error = 'Add a written, photo, or voice testimony first.',
      );
      return;
    }
    if (RegExp(r'\b\d{4,8}\b').hasMatch(note)) {
      setState(
        () => _error = 'Remove any PIN or verification code before submitting this report.',
      );
      return;
    }
    final services = BCallServicesScope.maybeOf(context);
    if (services == null) {
      setState(() => _error = 'Report submission is unavailable.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await services.submitReport(
        phone: widget.number,
        category: _selected,
        note: note,
        imagePath: _image?.path,
        audioPath: _audio?.path,
      );
      if (!mounted) return;
      if (result.submitted) {
        await showDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Report received'),
            content: const Text(
              'Thank you. Reports are reviewed before they affect a caller’s label.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Done'),
              ),
            ],
          ),
        );
        if (mounted) Navigator.maybePop(context);
        return;
      }
      if (result.queued && result.draftId != null) {
        await Navigator.push<void>(
          context,
          MaterialPageRoute(
            builder: (_) => OfflineReportScreen(
              number: widget.number,
              category: _selected,
              note: note,
              imagePath: _image?.path,
              audioPath: _audio?.path,
              draftId: result.draftId,
              errorMessage: result.error,
            ),
          ),
        );
        return;
      }
      setState(() => _error = result.error ?? 'The report could not be sent.');
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bc = context.bc;
    return BCallScaffold(
      bottom: BBottomBar(
        label: _busy ? 'Sending report…' : 'Submit report',
        caption: 'Reports are reviewed before affecting caller labels.',
        enabled: !_busy,
        onPressed: _submit,
      ),
      children: [
        const BCallBackHeader(label: 'Report a number'),
        const SizedBox(height: 20),
        const BHeading(
          'Report a number',
          subtitle: 'Tell us what happened. Your name stays private.',
        ),
        const SizedBox(height: 18),
        BCard(
          padding: const EdgeInsets.fromLTRB(21, 16, 21, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const BSectionLabel('Phone number'),
              const SizedBox(height: 12),
              Text(
                widget.number,
                style: context.bcText(16, weight: FontWeight.w500),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const BSectionLabel('What kind of call was it?'),
        const SizedBox(height: 12),
        BCard(
          padding: const EdgeInsets.symmetric(horizontal: 21, vertical: 10),
          child: Column(
            children: [
              for (final category in _categories)
                BOptionRow(
                  title: category,
                  selected: _selected == category,
                  onTap: () => setState(() => _selected = category),
                ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        BCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const BSectionLabel('Your testimony'),
              const SizedBox(height: 12),
              TextField(
                controller: _note,
                maxLines: 4,
                maxLength: 300,
                cursorColor: bc.text,
                style: context.bcText(13),
                decoration: InputDecoration(
                  isCollapsed: true,
                  border: InputBorder.none,
                  filled: false,
                  hintText:
                      'Write what happened, or add a photo or voice recording.',
                  hintStyle: context.bcText(13, color: bc.muted),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _pickImage(ImageSource.camera),
                    icon: const Icon(Icons.photo_camera_outlined),
                    label: const Text('Take photo'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _pickImage(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Choose photo'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _toggleRecording,
                    icon: Icon(_recording ? Icons.stop : Icons.mic_none),
                    label: Text(_recording ? 'Stop recording' : 'Record voice'),
                  ),
                ],
              ),
              if (_image != null) ...[
                const SizedBox(height: 8),
                Text('Photo attached: ${p.basename(_image!.path)}'),
              ],
              if (_recording) ...[
                const SizedBox(height: 8),
                const Text('Recording… tap Stop recording when finished.'),
              ] else if (_audio != null) ...[
                const SizedBox(height: 8),
                Text('Voice attached: ${p.basename(_audio!.path)}'),
              ],
              const SizedBox(height: 12),
              Text(
                'Never include a PIN, OTP, or account details.',
                style: context.bcText(11, color: bc.muted),
              ),
            ],
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 14),
          Text(_error!, style: context.bcText(12, color: bc.danger)),
        ],
        if (_busy) ...[
          const SizedBox(height: 14),
          const Center(child: BCallLoadingIndicator(radius: 16)),
        ],
        const SizedBox(height: 16),
        const BNote(
          'Community reports are reviewed and are not proof of wrongdoing.',
        ),
      ],
    );
  }
}
