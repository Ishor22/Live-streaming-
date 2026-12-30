import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/models.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/common.dart';

class SignInPrompt extends StatelessWidget {
  const SignInPrompt({super.key, required this.title, required this.detail});
  final String title, detail;

  @override
  Widget build(BuildContext context) => StateMessage(
    icon: Icons.lock_outline_rounded,
    title: title,
    detail: detail,
    action: 'Sign in',
    onAction: () => context.push('/login'),
  );
}

class FollowingScreen extends StatelessWidget {
  const FollowingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Following'),
          automaticallyImplyLeading: false,
          bottom: session.signedIn
              ? const TabBar(
                  tabs: [
                    Tab(text: 'Creators'),
                    Tab(text: 'Live Streams'),
                  ],
                )
              : null,
        ),
        body: !session.signedIn
            ? const SignInPrompt(
                title: 'Follow your favourites',
                detail: 'Sign in to see creators you follow and when they are live.',
              )
            : AsyncView<List<User>>(
                key: ValueKey(session.user?.id),
                refreshEvery: const Duration(seconds: 15),
                load: () async => listOf((await session.api.get('/me/following'))['users'], User.fromJson),
                builder: (context, users, reload) => TabBarView(
                  children: [
                    users.isEmpty
                        ? RefreshableMessage(
                            onRefresh: reload,
                            child: const StateMessage(
                              icon: Icons.favorite_border_rounded,
                              title: 'You are not following anyone yet',
                            ),
                          )
                        : RefreshIndicator(
                            onRefresh: reload,
                            child: ListView(
                              children: [
                                for (final u in users)
                                  UserTile(
                                    u,
                                    ring: u.isLive ? AppColors.live : null,
                                    subtitle: u.isLive ? '${compactCount(u.liveViewers)} viewers' : 'Offline',
                                    trailing: u.isLive
                                        ? GestureDetector(
                                            onTap: () => context.push('/live/${u.liveStreamId}'),
                                            child: const LiveBadge(),
                                          )
                                        : const Icon(Icons.circle, size: 14, color: Color(0xFF6E6A82)),
                                  ),
                              ],
                            ),
                          ),
                    _FollowedLive(
                      ids: {
                        for (final u in users)
                          if (u.isLive) u.id,
                      },
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

class _FollowedLive extends StatelessWidget {
  const _FollowedLive({required this.ids});
  final Set<String> ids;

  @override
  Widget build(BuildContext context) {
    if (ids.isEmpty) {
      return const StateMessage(icon: Icons.sensors_off_rounded, title: 'No one you follow is live');
    }
    final api = context.read<Session>().api;
    return AsyncView<List<LiveStream>>(
      key: ValueKey((ids.toList()..sort()).join()),
      load: () async => listOf(
        (await api.get('/streams'))['streams'],
        LiveStream.fromJson,
      ).where((s) => ids.contains(s.host.id)).toList(),
      builder: (context, streams, reload) => RefreshIndicator(
        onRefresh: reload,
        child: GridView.builder(
          padding: const EdgeInsets.all(16),
          gridDelegate: streamGrid,
          itemCount: streams.length,
          itemBuilder: (_, i) => StreamCard(streams[i]),
        ),
      ),
    );
  }
}
