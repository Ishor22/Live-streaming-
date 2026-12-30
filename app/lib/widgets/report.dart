import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/models.dart';
import '../core/session.dart';
import 'common.dart';

const _reasons = {
  'spam': 'Spam or scam',
  'harassment': 'Harassment or bullying',
  'nudity': 'Nudity or sexual content',
  'violence': 'Violence or danger',
  'hate': 'Hate speech',
  'underage': 'Child safety',
  'other': 'Something else',
};

/// Sends a report about a user, stream or comment.
Future<void> showReportSheet(BuildContext context, Json target) async {
  if (!await requireLogin(context) || !context.mounted) return;
  final reason = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          const ListTile(
            title: Text('Why are you reporting this?', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
          for (final r in _reasons.entries) ListTile(title: Text(r.value), onTap: () => Navigator.pop(context, r.key)),
        ],
      ),
    ),
  );
  if (reason == null || !context.mounted) return;
  try {
    await context.read<Session>().api.post('/reports', {...target, 'reason': reason});
    if (context.mounted) showMessage(context, 'Thank you. Our team will review this report.');
  } on ApiException catch (e) {
    if (context.mounted) showMessage(context, e);
  }
}

Future<bool> blockUser(BuildContext context, String userId) async {
  if (!await requireLogin(context) || !context.mounted) return false;
  final yes = await confirm(
    context,
    title: 'Block this user?',
    detail: 'They will not be able to follow you or comment on your streams.',
    action: 'Block',
  );
  if (!yes || !context.mounted) return false;
  try {
    await context.read<Session>().api.put('/users/$userId/block');
    if (context.mounted) showMessage(context, 'User blocked. Manage this in Settings.');
    return true;
  } on ApiException catch (e) {
    if (context.mounted) showMessage(context, e);
    return false;
  }
}

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String detail,
  required String action,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(detail),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(action)),
        ],
      ),
    ) ??
    false;

class UserMenu extends StatelessWidget {
  const UserMenu({super.key, required this.userId, required this.onChanged});
  final String userId;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
    onSelected: (v) async {
      if (v == 'report') {
        await showReportSheet(context, {'userId': userId});
      } else if (await blockUser(context, userId)) {
        onChanged();
      }
    },
    itemBuilder: (_) => const [
      PopupMenuItem(value: 'report', child: Text('Report user')),
      PopupMenuItem(value: 'block', child: Text('Block user')),
    ],
  );
}
