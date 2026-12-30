import 'dart:math';

import 'package:flutter/material.dart';

import '../core/models.dart';
import 'common.dart';

/// Scrolling comment overlay, newest at the bottom, faded at the top.
class CommentList extends StatelessWidget {
  const CommentList({super.key, required this.comments, this.onLongPress});
  final List<Comment> comments;
  final ValueChanged<Comment>? onLongPress;

  static const _shadow = [Shadow(blurRadius: 4, color: Colors.black)];

  @override
  Widget build(BuildContext context) => ShaderMask(
    shaderCallback: (rect) => const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Colors.transparent, Colors.black],
      stops: [0, .25],
    ).createShader(rect),
    blendMode: BlendMode.dstIn,
    child: ListView.builder(
      reverse: true,
      padding: EdgeInsets.zero,
      itemCount: comments.length,
      itemBuilder: (_, i) {
        final c = comments[comments.length - 1 - i];
        return GestureDetector(
          onLongPress: onLongPress == null ? null : () => onLongPress!(c),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Avatar(url: c.user.avatarUrl, name: c.user.displayName, radius: 13),
                const SizedBox(width: 10),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '${c.user.displayName}  ',
                          style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w600, shadows: _shadow),
                        ),
                        TextSpan(
                          text: c.body,
                          style: const TextStyle(fontWeight: FontWeight.w600, shadows: _shadow),
                        ),
                      ],
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

/// Call [FloatingHearts.burst] to send a heart floating upwards.
class FloatingHearts extends StatefulWidget {
  const FloatingHearts({super.key});

  @override
  State<FloatingHearts> createState() => FloatingHeartsState();
}

class FloatingHeartsState extends State<FloatingHearts> {
  final _hearts = <int>[];
  final _random = Random();
  int _next = 0;

  void burst() {
    if (_hearts.length >= 12) return; // cap animation cost
    setState(() => _hearts.add(_next++));
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: SizedBox(
      width: 90,
      height: 260,
      child: Stack(
        children: [
          for (final id in _hearts)
            TweenAnimationBuilder<double>(
              key: ValueKey(id),
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 1500),
              onEnd: () => setState(() => _hearts.remove(id)),
              builder: (_, t, child) => Positioned(
                bottom: t * 220,
                left: 28 + sin(t * 6 + id) * 18 + _random.nextDouble(),
                child: Opacity(opacity: 1 - t, child: child),
              ),
              child: Icon(
                Icons.favorite,
                size: 28,
                color: id.isEven ? const Color(0xFFF2405D) : const Color(0xFFA855F7),
              ),
            ),
        ],
      ),
    ),
  );
}

class RoundAction extends StatelessWidget {
  const RoundAction({super.key, required this.icon, required this.label, required this.onTap, this.color});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: Column(
      children: [
        Material(
          color: Colors.black38,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Icon(icon, size: 28, color: color ?? Colors.white, semanticLabel: label),
            ),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, shadows: CommentList._shadow),
        ),
      ],
    ),
  );
}
