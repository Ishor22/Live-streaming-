import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/models.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/common.dart';

/// Search users, live broadcasts and hashtags. Open to guests.
class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key, this.initialTab = 0});
  final int initialTab;

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> with SingleTickerProviderStateMixin {
  late final _tabs = TabController(length: 3, vsync: this, initialIndex: widget.initialTab);
  final _search = TextEditingController();
  Timer? _debounce;
  String _query = '';
  String? _tag;

  @override
  void didUpdateWidget(DiscoverScreen old) {
    super.didUpdateWidget(old);
    if (old.initialTab != widget.initialTab) _tabs.animateTo(widget.initialTab);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _tabs.dispose();
    _search.dispose();
    super.dispose();
  }

  void _changed(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) setState(() => _query = value.trim());
    });
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final api = session.api;
    final q = Uri.encodeQueryComponent(_query);
    final viewer = session.user?.id;
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: TextField(
              controller: _search,
              onChanged: _changed,
              textInputAction: TextInputAction.search,
              maxLength: 50,
              decoration: InputDecoration(
                counterText: '',
                hintText: 'Search users...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _search.clear();
                          setState(() => _query = '');
                        },
                      ),
              ),
            ),
          ),
          TabBar(
            controller: _tabs,
            tabs: const [
              Tab(text: 'Users'),
              Tab(text: 'Live Streams'),
              Tab(text: 'Hashtags'),
            ],
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                AsyncView<List<User>>(
                  key: ValueKey('users $q $viewer'),
                  load: () async => listOf((await api.get('/users?q=$q'))['users'], User.fromJson),
                  builder: (context, users, reload) => users.isEmpty
                      ? RefreshableMessage(
                          onRefresh: reload,
                          child: const StateMessage(icon: Icons.person_search_rounded, title: 'No users found'),
                        )
                      : RefreshIndicator(
                          onRefresh: reload,
                          child: ListView.builder(
                            itemCount: users.length,
                            itemBuilder: (_, i) => UserTile(
                              users[i],
                              trailing: FollowButton(userId: users[i].id, following: users[i].isFollowing),
                            ),
                          ),
                        ),
                ),
                Column(
                  children: [
                    if (_tag != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: InputChip(label: Text('#$_tag'), onDeleted: () => setState(() => _tag = null)),
                        ),
                      ),
                    Expanded(
                      child: AsyncView<List<LiveStream>>(
                        key: ValueKey('streams $q $_tag $viewer'),
                        refreshEvery: const Duration(seconds: 15),
                        load: () async => listOf(
                          (await api.get('/streams?q=$q&tag=${Uri.encodeQueryComponent(_tag ?? '')}'))['streams'],
                          LiveStream.fromJson,
                        ),
                        builder: (context, streams, reload) => streams.isEmpty
                            ? RefreshableMessage(
                                onRefresh: reload,
                                child: const StateMessage(
                                  icon: Icons.sensors_off_rounded,
                                  title: 'No live broadcasts found',
                                ),
                              )
                            : RefreshIndicator(
                                onRefresh: reload,
                                child: GridView.builder(
                                  padding: const EdgeInsets.all(16),
                                  gridDelegate: streamGrid,
                                  itemCount: streams.length,
                                  itemBuilder: (_, i) => StreamCard(streams[i]),
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
                AsyncView<List<Json>>(
                  key: ValueKey('tags $q'),
                  load: () async => listOf((await api.get('/hashtags?q=$q'))['hashtags'], (j) => j),
                  builder: (context, tags, reload) => tags.isEmpty
                      ? RefreshableMessage(
                          onRefresh: reload,
                          child: const StateMessage(
                            icon: Icons.tag_rounded,
                            title: 'No live hashtags',
                            detail: 'Add #tags to a live title to appear here.',
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: reload,
                          child: ListView(
                            children: [
                              for (final t in tags)
                                ListTile(
                                  leading: const CircleAvatar(
                                    backgroundColor: AppColors.surfaceHigh,
                                    child: Icon(Icons.tag_rounded, color: AppColors.violet),
                                  ),
                                  title: Text('#${t['tag']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                                  subtitle: Text('${t['streams']} live'),
                                  onTap: () {
                                    setState(() => _tag = t['tag'] as String);
                                    context.go('/discover?tab=1');
                                    _tabs.animateTo(1);
                                  },
                                ),
                            ],
                          ),
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
