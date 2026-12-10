import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/altra_palette.dart';
import '../../core/constants/avatars.dart';
import '../../core/widgets/common.dart';
import '../../data/providers.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  late final TextEditingController _name =
      TextEditingController(text: ref.read(settingsProvider).displayName);
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _setAvatar(String? value) async {
    await ref.read(settingsProvider.notifier).update((s) => s.copyWith(avatar: value));
    final keep = value != null && value.startsWith('file:') ? value.substring(5) : null;
    await ref.read(profileImageServiceProvider).cleanup(keep: keep);
  }

  Future<void> _pickPhoto() async {
    setState(() => _busy = true);
    try {
      final path = await ref.read(profileImageServiceProvider).pickFromGallery();
      if (path != null) {
        await _setAvatar('file:$path');
        if (mounted) showMessage(context, 'Profile picture updated');
      }
    } catch (e) {
      if (mounted) showMessage(context, 'Could not use that photo. Try another one.', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove() async {
    final ok = await confirmAction(context,
        title: 'Remove picture?',
        message: 'Your profile will show your initial instead.',
        confirmLabel: 'Remove',
        destructive: true);
    if (!ok) return;
    await _setAvatar(null);
    if (mounted) showMessage(context, 'Profile picture removed');
  }

  Future<void> _saveName() async {
    final name = _name.text.trim();
    await ref.read(settingsProvider.notifier).update((s) => s.copyWith(displayName: name));
    if (mounted) {
      FocusScope.of(context).unfocus();
      showMessage(context, 'Name saved');
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsProvider);
    final p = context.palette;
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Center(
            child: Stack(
              children: [
                ProfileAvatar(avatar: s.avatar, name: s.displayName, size: 112),
                if (_busy)
                  const Positioned.fill(
                      child: Center(child: CircularProgressIndicator())),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Center(
            child: Text(s.displayName.isEmpty ? 'No name set' : s.displayName,
                style: Theme.of(context).textTheme.titleLarge),
          ),
          Center(
            child: Text(s.isStudent ? 'Student Mode' : 'Personal Mode',
                style: TextStyle(color: p.muted)),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : _pickPhoto,
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('Choose photo'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: s.avatar == null || _busy ? null : _remove,
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: const Text('Remove'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          const SectionHeader('Display name'),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _name,
                  maxLength: 30,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(hintText: 'Your name', counterText: ''),
                  onSubmitted: (_) => _saveName(),
                ),
              ),
              const SizedBox(width: 12),
              FilledButton(
                onPressed: _saveName,
                style: FilledButton.styleFrom(minimumSize: const Size(80, 54)),
                child: const Text('Save'),
              ),
            ],
          ),
          const SizedBox(height: 24),
          const SectionHeader('Built-in avatars'),
          GridView.count(
            crossAxisCount: 4,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 14,
            crossAxisSpacing: 14,
            children: [
              for (var i = 0; i < builtInAvatars.length; i++)
                Semantics(
                  button: true,
                  selected: s.avatar == 'avatar:$i',
                  label: 'Avatar ${i + 1}',
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => _setAvatar('avatar:$i'),
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: s.avatar == 'avatar:$i' ? p.gold : Colors.transparent,
                          width: 2.5,
                        ),
                      ),
                      child: LayoutBuilder(
                        builder: (_, c) =>
                            BuiltInAvatarView(avatar: builtInAvatars[i], size: c.maxWidth),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 20),
          Text('Your photo stays on this device and is never uploaded.',
              textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 13)),
        ],
      ),
    );
  }
}
