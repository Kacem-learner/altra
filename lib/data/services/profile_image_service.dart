import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Copies a gallery photo into app storage so it survives the picker's
/// temporary file being cleaned up. Photos never leave the device.
class ProfileImageService {
  final _picker = ImagePicker();

  /// Returns the stored file path, or null if the user cancelled.
  Future<String?> pickFromGallery() async {
    final picked = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 800,
      maxHeight: 800,
      imageQuality: 88,
    );
    if (picked == null) return null;
    final dir = Directory(p.join((await getApplicationDocumentsDirectory()).path, 'profile'));
    await dir.create(recursive: true);
    final ext = p.extension(picked.path).isEmpty ? '.jpg' : p.extension(picked.path);
    final dest = p.join(dir.path, 'profile_${DateTime.now().millisecondsSinceEpoch}$ext');
    await File(picked.path).copy(dest);
    return dest;
  }

  /// Deletes stored profile photos except [keep].
  Future<void> cleanup({String? keep}) async {
    try {
      final dir = Directory(p.join((await getApplicationDocumentsDirectory()).path, 'profile'));
      if (!await dir.exists()) return;
      await for (final f in dir.list()) {
        if (f is File && f.path != keep) await f.delete();
      }
    } catch (_) {
      // Best effort only.
    }
  }
}
