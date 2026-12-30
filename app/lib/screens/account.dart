import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/api.dart';
import '../core/images.dart';
import '../core/models.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/report.dart';
import 'auth.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> with SubmitState {
  late final _name = TextEditingController(text: context.read<Session>().user?.displayName);
  late final _username = TextEditingController(text: context.read<Session>().user?.username);
  bool _uploading = false;

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    super.dispose();
  }

  Future<void> _photo(ImageSource source) async {
    final session = context.read<Session>();
    try {
      final file = await ImagePicker().pickImage(source: source, maxWidth: 1024);
      if (file == null || !mounted) return;
      setState(() => _uploading = true);
      final image = await toUploadJpeg(await file.readAsBytes());
      if (image == null) throw ApiException(0, 'invalid_image', 'That image could not be read');
      session.update(User.fromJson(await session.api.put('/me/avatar', {'image': image})));
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e);
    } catch (_) {
      if (mounted) showMessage(context, 'Could not open the camera or photos');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  void _save() => submit(() async {
    final session = context.read<Session>();
    session.update(
      User.fromJson(
        await session.api.patch('/me', {'displayName': _name.text.trim(), 'username': _username.text.trim()}),
      ),
    );
    if (mounted) {
      showMessage(context, 'Profile saved');
      context.pop();
    }
  });

  @override
  Widget build(BuildContext context) {
    final user = context.watch<Session>().user;
    return Scaffold(
      appBar: AppBar(title: const Text('Edit Profile')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: formKey,
            child: Column(
              children: [
                _uploading
                    ? const SizedBox.square(dimension: 104, child: CircularProgressIndicator())
                    : Avatar(url: user?.avatarUrl, name: user?.displayName ?? '', radius: 52, ring: Colors.white),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    TextButton.icon(
                      onPressed: _uploading ? null : () => _photo(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_outlined),
                      label: const Text('Gallery'),
                    ),
                    TextButton.icon(
                      onPressed: _uploading ? null : () => _photo(ImageSource.camera),
                      icon: const Icon(Icons.camera_alt_outlined),
                      label: const Text('Camera'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _name,
                  maxLength: 50,
                  validator: (v) => (v ?? '').trim().isEmpty ? 'Enter your name' : null,
                  decoration: const InputDecoration(
                    counterText: '',
                    hintText: 'Display name',
                    prefixIcon: Icon(Icons.person_outline_rounded),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _username,
                  autocorrect: false,
                  validator: validUsername,
                  decoration: const InputDecoration(
                    hintText: 'Username',
                    prefixIcon: Icon(Icons.alternate_email_rounded),
                  ),
                ),
                const SizedBox(height: 20),
                PrimaryButton(label: 'Save', busy: busy, onPressed: _save),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<String?> _ask(BuildContext context, String title, List<String> fields, String action) {
    final controllers = [for (final _ in fields) TextEditingController()];
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < fields.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: PasswordField(controller: controllers[i], hint: fields[i]),
              ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(context, controllers.map((c) => c.text).join('\n')),
            child: Text(action),
          ),
        ],
      ),
    );
  }

  Future<void> _changePassword(BuildContext context) async {
    final answer = await _ask(context, 'Change password', ['Current password', 'New password'], 'Change');
    if (answer == null || !context.mounted) return;
    final [current, next] = answer.split('\n');
    if (validPassword(next) != null) return showMessage(context, 'New password needs at least 8 characters');
    try {
      await context.read<Session>().changePassword(current, next);
      if (context.mounted) showMessage(context, 'Password changed');
    } on ApiException catch (e) {
      if (context.mounted) showMessage(context, e);
    }
  }

  Future<void> _deleteAccount(BuildContext context) async {
    final password = await _ask(context, 'Delete account permanently?', ['Enter your password'], 'Delete');
    if (password == null || !context.mounted) return;
    final session = context.read<Session>();
    try {
      await session.api.delete('/me', {'password': password});
      await session.forget();
      if (context.mounted) context.go('/');
    } on ApiException catch (e) {
      if (context.mounted) showMessage(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    void open(String path) =>
        launchUrl(Uri.parse('${session.api.baseUrl}$path'), mode: LaunchMode.externalApplication).ignore();
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          if (session.user?.email != null)
            ListTile(leading: const Icon(Icons.mail_outline_rounded), title: Text(session.user!.email!)),
          ListTile(
            leading: const Icon(Icons.person_outline_rounded),
            title: const Text('Edit profile'),
            onTap: () => context.push('/edit-profile'),
          ),
          ListTile(
            leading: const Icon(Icons.lock_outline_rounded),
            title: const Text('Change password'),
            onTap: () => _changePassword(context),
          ),
          ListTile(
            leading: const Icon(Icons.block),
            title: const Text('Blocked users'),
            onTap: () => context.push('/blocked'),
          ),
          ListTile(
            leading: const Icon(Icons.description_outlined),
            title: const Text('Terms of Service'),
            onTap: () => open('/terms'),
          ),
          ListTile(
            leading: const Icon(Icons.privacy_tip_outlined),
            title: const Text('Privacy Policy'),
            onTap: () => open('/privacy'),
          ),
          ListTile(
            leading: const Icon(Icons.article_outlined),
            title: const Text('Open source licences'),
            onTap: () => showLicensePage(context: context, applicationName: 'LiveStream'),
          ),
          const Divider(color: AppColors.border),
          ListTile(
            leading: const Icon(Icons.logout_rounded),
            title: const Text('Log out'),
            onTap: () async {
              if (!await confirm(
                context,
                title: 'Log out?',
                detail: 'You can sign back in at any time.',
                action: 'Log out',
              )) {
                return;
              }
              await session.logout();
              if (context.mounted) context.go('/');
            },
          ),
          ListTile(
            leading: const Icon(Icons.delete_forever_outlined, color: AppColors.live),
            title: const Text('Delete account', style: TextStyle(color: AppColors.live)),
            onTap: () => _deleteAccount(context),
          ),
        ],
      ),
    );
  }
}

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: !session.signedIn
          ? StateMessage(
              icon: Icons.notifications_none_rounded,
              title: 'Sign in to see notifications',
              action: 'Sign in',
              onAction: () => context.push('/login'),
            )
          : AsyncView<List<Json>>(
              load: () async {
                final data = await session.api.get('/me/notifications');
                session.api.post('/me/notifications').ignore();
                return listOf(data['notifications'], (j) => j);
              },
              builder: (context, items, reload) => items.isEmpty
                  ? RefreshableMessage(
                      onRefresh: reload,
                      child: const StateMessage(icon: Icons.notifications_none_rounded, title: 'No notifications yet'),
                    )
                  : RefreshIndicator(
                      onRefresh: reload,
                      child: ListView(children: [for (final n in items) _Notification(n)]),
                    ),
            ),
    );
  }
}

class _Notification extends StatelessWidget {
  const _Notification(this.n);
  final Json n;

  @override
  Widget build(BuildContext context) {
    final actor = n['actor'] as Json;
    final live = n['type'] == 'live';
    final watchable = live && n['streamLive'] == true;
    return ListTile(
      tileColor: n['read'] == true ? null : AppColors.surface,
      leading: Avatar(url: actor['avatarUrl'] as String?, name: actor['displayName'] as String),
      title: Text(
        live
            ? '${actor['displayName']} ${watchable ? 'is live now' : 'was live'}'
            : '${actor['displayName']} started following you',
      ),
      subtitle: live && n['title'] != null ? Text(n['title'] as String) : null,
      trailing: watchable ? const LiveBadge() : null,
      onTap: () => context.push(watchable ? '/live/${n['streamId']}' : '/user/${actor['id']}'),
    );
  }
}
