import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/theme.dart';

/// Bottom navigation: Home, Discover, Go Live, Following, Profile.
class Shell extends StatelessWidget {
  const Shell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: shell,
    bottomNavigationBar: AppNavBar(
      index: shell.currentIndex,
      onSelect: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
      onGoLive: () => context.push('/broadcast'),
    ),
  );
}

class AppNavBar extends StatelessWidget {
  const AppNavBar({super.key, required this.index, required this.onSelect, required this.onGoLive});

  final int index;
  final ValueChanged<int> onSelect;
  final VoidCallback onGoLive;

  Widget _item(int i, String label, IconData icon, IconData active) {
    final selected = index == i;
    final color = selected ? AppColors.accentText : const Color(0xFFB7B3C6);
    return Expanded(
      child: InkResponse(
        onTap: () => onSelect(i),
        child: Semantics(
          selected: selected,
          button: true,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: Icon(selected ? active : icon, key: ValueKey(selected), color: color, size: 24),
              ),
              const SizedBox(height: 3),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10.5,
                  color: color,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Container(
    decoration: const BoxDecoration(
      color: AppColors.background,
      border: Border(top: BorderSide(color: AppColors.border)),
    ),
    child: SafeArea(
      top: false,
      child: SizedBox(
        height: 66,
        child: Row(
          children: [
            _item(0, 'Home', Icons.home_outlined, Icons.home_rounded),
            _item(1, 'Discover', Icons.search, Icons.search_rounded),
            Expanded(
              child: Center(
                child: Semantics(
                  button: true,
                  label: 'Go Live',
                  child: Material(
                    color: Colors.transparent,
                    child: Ink(
                      width: 52,
                      height: 52,
                      decoration: const BoxDecoration(gradient: AppColors.gradient, shape: BoxShape.circle),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: onGoLive,
                        child: const Icon(Icons.play_arrow_rounded, size: 32),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            _item(2, 'Following', Icons.favorite_border_rounded, Icons.favorite_rounded),
            _item(3, 'Profile', Icons.person_outline_rounded, Icons.person_rounded),
          ],
        ),
      ),
    ),
  );
}

/// The purple play mark used as the app logo.
class Logo extends StatelessWidget {
  const Logo({super.key, this.size = 36});
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _LogoPainter());
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final path = Path()
      ..moveTo(s.width * .2, s.height * .14)
      ..lineTo(s.width * .86, s.height * .5)
      ..lineTo(s.width * .2, s.height * .86)
      ..close();
    final paint = Paint()
      ..shader = const LinearGradient(colors: [Color(0xFFC04BF7), Color(0xFF6A35F5)]).createShader(Offset.zero & s)
      ..style = PaintingStyle.stroke
      ..strokeWidth = s.width * .17
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_LogoPainter old) => false;
}
