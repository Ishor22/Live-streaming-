import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/models.dart';
import '../core/session.dart';
import '../core/theme.dart';

void showMessage(BuildContext context, Object error) {
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text('$error')));
}

/// Returns true when signed in, sending guests to login first. After login the
/// user lands back on the page they were on.
Future<bool> requireLogin(BuildContext context) async {
  if (context.read<Session>().signedIn) return true;
  return await context.push<bool>('/login') ?? false;
}

class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.url, required this.name, this.radius = 24, this.ring});

  final String? url;
  final String name;
  final double radius;
  final Color? ring;

  @override
  Widget build(BuildContext context) {
    final full = context.read<Session>().api.media(url);
    final initial = name.isEmpty ? '?' : name.characters.first.toUpperCase();
    final fallback = Container(
      color: AppColors.surfaceHigh,
      alignment: Alignment.center,
      child: Text(
        initial,
        style: TextStyle(fontSize: radius * .8, fontWeight: FontWeight.w700, color: AppColors.violet),
      ),
    );
    return Container(
      width: radius * 2,
      height: radius * 2,
      padding: EdgeInsets.all(ring == null ? 0 : 2),
      decoration: BoxDecoration(shape: BoxShape.circle, color: ring),
      child: ClipOval(
        child: full == null
            ? fallback
            : CachedNetworkImage(
                imageUrl: full,
                fit: BoxFit.cover,
                memCacheWidth: (radius * 2 * MediaQuery.devicePixelRatioOf(context)).round(),
                placeholder: (_, _) => fallback,
                errorWidget: (_, _, _) => fallback,
              ),
      ),
    );
  }
}

class PrimaryButton extends StatelessWidget {
  const PrimaryButton({super.key, required this.label, required this.onPressed, this.icon, this.busy = false});

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !busy;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: enabled || busy ? 1 : .5,
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(gradient: AppColors.gradient, borderRadius: BorderRadius.circular(28)),
          child: InkWell(
            borderRadius: BorderRadius.circular(28),
            onTap: enabled ? onPressed : null,
            child: SizedBox(
              height: 52,
              width: double.infinity,
              child: Center(
                child: busy
                    ? const SizedBox.square(
                        dimension: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (icon != null) ...[Icon(icon, size: 20), const SizedBox(width: 8)],
                          Text(label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class PillButton extends StatelessWidget {
  const PillButton({super.key, required this.label, required this.onPressed, this.filled = true});

  final String label;
  final VoidCallback? onPressed;
  final bool filled;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: onPressed,
    style: FilledButton.styleFrom(
      backgroundColor: filled ? AppColors.primary : AppColors.surfaceHigh,
      foregroundColor: Colors.white,
      minimumSize: const Size(72, 34),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      textStyle: const TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w700, fontSize: 12.5),
    ),
    child: Text(label),
  );
}

/// Follow/unfollow with optimistic state. Guests are asked to sign in.
class FollowButton extends StatefulWidget {
  const FollowButton({super.key, required this.userId, required this.following, this.onChanged});

  final String userId;
  final bool following;
  final ValueChanged<User>? onChanged;

  @override
  State<FollowButton> createState() => _FollowButtonState();
}

class _FollowButtonState extends State<FollowButton> {
  late bool _following = widget.following;
  bool _busy = false;

  @override
  void didUpdateWidget(FollowButton old) {
    super.didUpdateWidget(old);
    if (old.following != widget.following || old.userId != widget.userId) _following = widget.following;
  }

  Future<void> _toggle() async {
    if (!await requireLogin(context) || !mounted) return;
    final session = context.read<Session>();
    if (session.user?.id == widget.userId) return;
    final next = !_following;
    setState(() {
      _busy = true;
      _following = next;
    });
    try {
      final path = '/users/${widget.userId}/follow';
      final user = User.fromJson(next ? await session.api.put(path) : await session.api.delete(path));
      widget.onChanged?.call(user);
      session.reload().ignore();
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _following = !next);
        showMessage(context, e);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (context.watch<Session>().user?.id == widget.userId) return const SizedBox.shrink();
    return PillButton(
      label: _following ? 'Following' : 'Follow',
      filled: !_following,
      onPressed: _busy ? null : _toggle,
    );
  }
}

class LiveBadge extends StatelessWidget {
  const LiveBadge({super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(color: AppColors.live, borderRadius: BorderRadius.circular(12)),
    child: const Text('LIVE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
  );
}

class ViewerBadge extends StatelessWidget {
  const ViewerBadge(this.count, {super.key});
  final int count;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(12)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.visibility, size: 13),
        const SizedBox(width: 4),
        Text(compactCount(count), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
      ],
    ),
  );
}

class StreamCard extends StatelessWidget {
  const StreamCard(this.stream, {super.key, this.subtitle});

  final LiveStream stream;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final url = context.read<Session>().api.media(stream.thumbnailUrl ?? stream.host.avatarUrl);
    const placeholder = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF35206B), Color(0xFF15101F)],
        ),
      ),
      child: Center(child: Icon(Icons.videocam_rounded, size: 40, color: Colors.white24)),
    );
    return Semantics(
      button: stream.isLive,
      label: '${stream.title} by ${stream.host.displayName}',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (url == null)
              placeholder
            else
              CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.cover,
                memCacheWidth: 480,
                placeholder: (_, _) => placeholder,
                errorWidget: (_, _, _) => placeholder,
              ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.center,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Color(0xE6000000)],
                ),
              ),
            ),
            if (stream.isLive) const Positioned(left: 8, top: 8, child: LiveBadge()),
            Positioned(right: 8, top: 8, child: ViewerBadge(stream.isLive ? stream.viewerCount : stream.totalViews)),
            Positioned(
              left: 10,
              right: 10,
              bottom: 10,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    stream.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle ?? stream.host.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: Colors.white70),
                  ),
                ],
              ),
            ),
            Material(
              color: Colors.transparent,
              child: InkWell(onTap: stream.isLive ? () => context.push('/live/${stream.id}') : null),
            ),
          ],
        ),
      ),
    );
  }
}

/// Two columns on phones, more on wide screens.
const streamGrid = SliverGridDelegateWithMaxCrossAxisExtent(
  maxCrossAxisExtent: 240,
  childAspectRatio: .68,
  crossAxisSpacing: 10,
  mainAxisSpacing: 10,
);

class StateMessage extends StatelessWidget {
  const StateMessage({super.key, required this.icon, required this.title, this.detail, this.action, this.onAction});

  final IconData icon;
  final String title;
  final String? detail, action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: const BoxDecoration(color: AppColors.surface, shape: BoxShape.circle),
            child: Icon(icon, size: 36, color: AppColors.violet),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          if (detail != null) ...[
            const SizedBox(height: 6),
            Text(
              detail!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.muted, height: 1.4),
            ),
          ],
          if (action != null) ...[const SizedBox(height: 18), PillButton(label: action!, onPressed: onAction)],
        ],
      ),
    ),
  );
}

/// Loads data with loading, error and pull-to-refresh behaviour. Give it a new
/// key to reload for different input.
class AsyncView<T> extends StatefulWidget {
  const AsyncView({super.key, required this.load, required this.builder, this.refreshEvery});

  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data, Future<void> Function() reload) builder;

  /// Silent refresh while this view is on screen.
  final Duration? refreshEvery;

  @override
  State<AsyncView<T>> createState() => _AsyncViewState<T>();
}

class _AsyncViewState<T> extends State<AsyncView<T>> {
  T? _data;
  Object? _error;
  bool _loading = true;
  int _generation = 0;
  DateTime _last = DateTime.now();

  @override
  void initState() {
    super.initState();
    _load();
    if (widget.refreshEvery != null) _tick();
  }

  Future<void> _tick() async {
    while (mounted) {
      await Future<void>.delayed(widget.refreshEvery!);
      if (!mounted) return;
      // Skip hidden tabs and backgrounded app to save battery and data.
      final visible = TickerMode.valuesOf(context).enabled && (ModalRoute.of(context)?.isCurrent ?? true);
      final state = WidgetsBinding.instance.lifecycleState;
      if (visible &&
          (state == null || state == AppLifecycleState.resumed) &&
          DateTime.now().difference(_last) >= widget.refreshEvery!) {
        await _load();
      }
    }
  }

  Future<void> _load() async {
    final generation = ++_generation;
    _last = DateTime.now();
    try {
      final data = await widget.load();
      if (!mounted || generation != _generation) return;
      setState(() {
        _data = data;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_data != null) return widget.builder(context, _data as T, _load);
    if (_loading) {
      return const Center(
        child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()),
      );
    }
    return StateMessage(
      icon: Icons.wifi_off_rounded,
      title: 'Could not load',
      detail: '$_error',
      action: 'Try again',
      onAction: () {
        setState(() => _loading = true);
        _load();
      },
    );
  }
}

/// Keeps empty states pull-to-refreshable.
class RefreshableMessage extends StatelessWidget {
  const RefreshableMessage({super.key, required this.onRefresh, required this.child});
  final Future<void> Function() onRefresh;
  final Widget child;

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: onRefresh,
    child: LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: child,
        ),
      ),
    ),
  );
}

class UserTile extends StatelessWidget {
  const UserTile(this.user, {super.key, this.trailing, this.subtitle, this.ring});

  final User user;
  final Widget? trailing;
  final String? subtitle;
  final Color? ring;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () => context.push('/user/${user.id}'),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      child: Row(
        children: [
          Avatar(url: user.avatarUrl, name: user.displayName, radius: 26, ring: ring),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                ),
                const SizedBox(height: 2),
                Text(subtitle ?? '@${user.username}', style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    ),
  );
}
