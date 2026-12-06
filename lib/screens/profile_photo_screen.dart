import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';

import '../domain/bcall_models.dart';
import '../services/bcall_services.dart';
import '../widgets/bcall_widgets.dart';
import 'app_shell.dart';

class ProfilePhotoScreen extends StatefulWidget {
  const ProfilePhotoScreen({super.key, required this.profile});

  final UserProfile profile;

  @override
  State<ProfilePhotoScreen> createState() => _ProfilePhotoScreenState();
}

class _ProfilePhotoScreenState extends State<ProfilePhotoScreen> {
  final ImagePicker _picker = ImagePicker();
  File? _selectedImage;
  bool _busy = false;
  double? _progress;
  String? _error;

  Future<void> _pick(ImageSource source) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (source == ImageSource.camera) {
        final status = await Permission.camera.request();
        if (!status.isGranted) {
          if (status.isPermanentlyDenied) {
            await openAppSettings();
          }
          throw const FormatException(
            'Camera access is needed only to take a profile photo.',
          );
        }
      }

      final picked = await _picker.pickImage(source: source);
      if (picked == null) return;
      if (await picked.length() > 5 * 1024 * 1024) {
        throw const FormatException('Choose an image smaller than 5 MB.');
      }

      final cropped = await ImageCropper().cropImage(
        sourcePath: picked.path,
        maxWidth: 512,
        maxHeight: 512,
        aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
        compressFormat: ImageCompressFormat.jpg,
        compressQuality: 80,
      );
      if (cropped == null) return;
      final file = File(cropped.path);
      if (await file.length() > 500 * 1024) {
        throw const FormatException(
          'This photo is still too large. Choose a smaller image and try again.',
        );
      }
      if (mounted) setState(() => _selectedImage = file);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _upload() async {
    final image = _selectedImage;
    if (image == null || _busy) return;
    setState(() {
      _busy = true;
      _progress = 0;
      _error = null;
    });
    try {
      await BCallServicesScope.of(context).backend.uploadPhoto(
        image,
        onSendProgress: (sent, total) {
          if (mounted && total > 0) setState(() => _progress = sent / total);
        },
      );
      if (mounted) _openApp();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _openApp() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => AppShell(
          userName: widget.profile.prename.isEmpty
              ? 'BCall user'
              : widget.profile.prename,
        ),
      ),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
          children: [
            const Text(
              'One more thing',
              style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            Text(
              'Add your photo so BCall users can recognize you. You can skip this and add one later from your profile.',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 28),
            Center(
              child: CircleAvatar(
                radius: 64,
                backgroundImage: _selectedImage == null
                    ? null
                    : FileImage(_selectedImage!),
                child: _selectedImage == null
                    ? const Icon(Icons.person_outline, size: 54)
                    : null,
              ),
            ),
            const SizedBox(height: 24),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _pick(ImageSource.camera),
              icon: const Icon(Icons.camera_alt_outlined),
              label: const Text('Take photo'),
            ),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _pick(ImageSource.gallery),
              icon: const Icon(Icons.photo_library_outlined),
              label: const Text('Choose from gallery'),
            ),
            if (_busy && _progress != null) ...[
              const SizedBox(height: 16),
              LinearProgressIndicator(value: _progress),
            ],
            if (_error != null) ...[
              const SizedBox(height: 16),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _busy
                  ? null
                  : _selectedImage == null
                  ? _openApp
                  : _upload,
              child: _busy
                  ? const SizedBox(
                      height: 22,
                      width: 22,
                      child: BCallLoadingIndicator(radius: 10),
                    )
                  : Text(
                      _selectedImage == null
                          ? 'Skip for now'
                          : 'Use this photo',
                    ),
            ),
            if (_selectedImage != null)
              TextButton(
                onPressed: _busy ? null : () => _pick(ImageSource.gallery),
                child: const Text('Choose another photo'),
              ),
            const SizedBox(height: 16),
            const Text(
              'Photos are reviewed before they are shown to other users. BCall will never ask for your PIN or one-time code.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
