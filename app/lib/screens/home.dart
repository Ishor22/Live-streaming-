import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/models.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import 'shell.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    return SafeArea(
      bottom: false,
      child: AsyncView<List<LiveStream>>(
        key: ValueKey(session.user?.id),
        refreshEvery: const Duration(seconds: 15),
        load: () async => listOf((await session.api.get('/streams'))['streams'], LiveStream.fromJson),
        builder: (context, streams, reload) => RefreshIndicator(
          onRefresh: reload,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                sliver: SliverList.list(
                  children: [
                    Row(
                      children: [
                        const Logo(size: 34),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text('LiveStream', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                        ),
                        IconButton(
                          tooltip: 'Notifications',
                          icon: const Icon(Icons.notifications_none_rounded, size: 28),
                          onPressed: () => context.push('/notifications'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      readOnly: true,
                      onTap: () => context.go('/discover'),
                      decoration: InputDecoration(
                        hintText: 'Search creators...',
                        prefixIcon: const Icon(Icons.search),
                        isDense: true,
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(28),
                          borderSide: const BorderSide(color: AppColors.border),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(28),
                          borderSide: const BorderSide(color: AppColors.primary),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const GoLiveBanner(),
                    Padding(
                      padding: const EdgeInsets.only(top: 14, bottom: 8),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Text('Live Now', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
                          ),
                          TextButton(
                            onPressed: () => context.go('/discover?tab=1'),
                            style: TextButton.styleFrom(foregroundColor: Colors.white),
                            child: const Row(children: [Text('See All'), Icon(Icons.chevron_right_rounded, size: 20)]),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (streams.isEmpty)
                const SliverToBoxAdapter(
                  child: StateMessage(
                    icon: Icons.sensors_off_rounded,
                    title: 'Nobody is live right now',
                    detail: 'Pull down to refresh, or start the first broadcast.',
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  sliver: SliverGrid.builder(
                    gridDelegate: streamGrid,
                    itemCount: streams.length,
                    itemBuilder: (_, i) => StreamCard(streams[i]),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class GoLiveBanner extends StatelessWidget {
  const GoLiveBanner({super.key});

  @override
  Widget build(BuildContext context) => Container(
    height: 140,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(18),
      gradient: const LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [Color(0xFF2E1470), Color(0xFF7B3FF2)],
      ),
    ),
    child: Stack(
      children: [
        const Positioned(right: -14, top: -10, child: Icon(Icons.circle, size: 170, color: Color(0x22FFFFFF))),
        const Positioned(right: 30, top: 30, child: Icon(Icons.headphones_rounded, size: 80, color: Colors.white70)),
        const Positioned(right: 104, bottom: 22, child: Icon(Icons.mic_rounded, size: 46, color: Color(0xFF160B33))),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Go Live', style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800)),
              const Text('Share Your Talent', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              const Spacer(),
              FilledButton(
                onPressed: () => context.push('/broadcast'),
                style: FilledButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Start Now', style: TextStyle(fontWeight: FontWeight.w700)),
                    SizedBox(width: 8),
                    Icon(Icons.arrow_forward_rounded, size: 18),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
