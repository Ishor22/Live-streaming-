import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/models.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/report.dart';
import 'following.dart';

/// The signed-in user's profile tab, or another creator's public profile.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, this.userId});
  final String? userId;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  int _version = 0;

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final mine = widget.userId == null || widget.userId == session.user?.id;

    if (mine && !session.signedIn) {
      return Scaffold(
        appBar: AppBar(title: const Text('My Profile'), automaticallyImplyLeading: false),
        body: const SignInPrompt(title: 'Your profile', detail: 'Sign in to manage your profile and broadcasts.'),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(mine ? 'My Profile' : 'Profile'),
        automaticallyImplyLeading: widget.userId != null,
        actions: [
          if (mine)
            IconButton(
              tooltip: 'Settings',
              icon: const Icon(Icons.settings_outlined),
              onPressed: () => context.push('/settings'),
            )
          else
            UserMenu(userId: widget.userId!, onChanged: () => setState(() => _version++)),
        ],
      ),
      body: AsyncView<User>(
        // Rebuilds after follow changes or profile edits elsewhere.
        key: ValueKey('${widget.userId} ${session.user?.id} ${mine ? session.user.hashCode : 0} $_version'),
        load: () async => User.fromJson(await session.api.get(mine ? '/me' : '/users/${widget.userId}')),
        builder: (context, user, reload) => DefaultTabController(
          length: mine ? 2 : 1,
          child: NestedScrollView(
            headerSliverBuilder: (context, _) => [
              SliverToBoxAdapter(
                child: _Header(user: user, mine: mine, reload: reload),
              ),
              SliverToBoxAdapter(
                child: TabBar(
                  tabs: [
                    const Tab(text: 'Live Videos'),
                    if (mine) const Tab(text: 'Liked Videos'),
                  ],
                ),
              ),
            ],
            body: TabBarView(
              children: [
                _History(
                  path: mine ? '/me/streams' : '/users/${user.id}/streams',
                  empty: 'No broadcasts yet',
                  showHost: false,
                ),
                if (mine) const _History(path: '/me/liked', empty: 'No liked streams yet', showHost: true),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.user, required this.mine, required this.reload});
  final User user;
  final bool mine;
  final Future<void> Function() reload;

  Widget _stat(BuildContext context, int value, String label, String? route) => Expanded(
    child: InkWell(
      onTap: route == null ? null : () => context.push(route),
      child: Column(
        children: [
          Text(compactCount(value), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
          Text(label, style: const TextStyle(fontSize: 12.5, color: Color(0xFFCFCBDB))),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
    child: Column(
      children: [
        Stack(
          children: [
            Avatar(url: user.avatarUrl, name: user.displayName, radius: 56, ring: Colors.white),
            if (mine)
              Positioned(
                right: 0,
                bottom: 0,
                child: IconButton.filled(
                  tooltip: 'Change photo',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => context.push('/edit-profile'),
                  icon: const Icon(Icons.edit, size: 16),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          user.displayName,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
        ),
        Text('@${user.username}', style: const TextStyle(color: AppColors.muted)),
        const SizedBox(height: 16),
        Row(
          children: [
            _stat(context, user.followers, 'Followers', '/users/${user.id}/followers'),
            _stat(context, user.following, 'Following', '/users/${user.id}/following'),
            _stat(context, user.likes, 'Likes', null),
          ],
        ),
        const SizedBox(height: 16),
        if (mine)
          PrimaryButton(label: 'Edit Profile', onPressed: () => context.push('/edit-profile'))
        else
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FollowButton(userId: user.id, following: user.isFollowing, onChanged: (_) => reload()),
              if (user.isLive) ...[
                const SizedBox(width: 10),
                PillButton(label: 'Watch live', onPressed: () => context.push('/live/${user.liveStreamId}')),
              ],
            ],
          ),
      ],
    ),
  );
}

class _History extends StatelessWidget {
  const _History({required this.path, required this.empty, required this.showHost});
  final String path, empty;
  final bool showHost;

  String _date(DateTime? d) => d == null ? '' : d.toLocal().toString().substring(0, 10);

  @override
  Widget build(BuildContext context) {
    final api = context.read<Session>().api;
    return AsyncView<List<LiveStream>>(
      load: () async => listOf((await api.get(path))['streams'], LiveStream.fromJson),
      builder: (context, streams, reload) => streams.isEmpty
          ? RefreshableMessage(
              onRefresh: reload,
              child: StateMessage(icon: Icons.video_library_outlined, title: empty),
            )
          : GridView.builder(
              padding: const EdgeInsets.all(16),
              gridDelegate: streamGrid,
              itemCount: streams.length,
              itemBuilder: (_, i) {
                final s = streams[i];
                return StreamCard(
                  s,
                  subtitle: showHost
                      ? s.host.displayName
                      : '${compactCount(s.totalViews)} views · ${_date(s.startedAt)}',
                );
              },
            ),
    );
  }
}

/// Followers or following list.
class ConnectionsScreen extends StatelessWidget {
  const ConnectionsScreen({super.key, required this.path, required this.title});
  final String path, title;

  @override
  Widget build(BuildContext context) {
    final api = context.read<Session>().api;
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: AsyncView<List<User>>(
        load: () async => listOf((await api.get(path))['users'], User.fromJson),
        builder: (context, users, reload) => users.isEmpty
            ? const StateMessage(icon: Icons.group_outlined, title: 'No one here yet')
            : ListView(
                children: [
                  for (final u in users)
                    UserTile(
                      u,
                      trailing: FollowButton(userId: u.id, following: u.isFollowing),
                    ),
                ],
              ),
      ),
    );
  }
}

class BlockedScreen extends StatefulWidget {
  const BlockedScreen({super.key});

  @override
  State<BlockedScreen> createState() => _BlockedScreenState();
}

class _BlockedScreenState extends State<BlockedScreen> {
  int _version = 0;

  @override
  Widget build(BuildContext context) {
    final api = context.read<Session>().api;
    return Scaffold(
      appBar: AppBar(title: const Text('Blocked users')),
      body: AsyncView<List<User>>(
        key: ValueKey(_version),
        load: () async => listOf((await api.get('/me/blocks'))['users'], User.fromJson),
        builder: (context, users, reload) => users.isEmpty
            ? const StateMessage(icon: Icons.block, title: 'You have not blocked anyone')
            : ListView(
                children: [
                  for (final u in users)
                    UserTile(
                      u,
                      trailing: PillButton(
                        label: 'Unblock',
                        onPressed: () async {
                          try {
                            await api.delete('/users/${u.id}/block');
                            setState(() => _version++);
                          } on ApiException catch (e) {
                            if (context.mounted) showMessage(context, e);
                          }
                        },
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}
