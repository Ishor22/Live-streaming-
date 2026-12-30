// Renders screens to docs/screenshots for design review:
//   flutter test test/screenshots_test.dart --dart-define=SCREENSHOTS=true --update-goldens
// Data is from the test fake; camera and video are not available off-device.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:livestream/core/session.dart';
import 'package:livestream/main.dart';

import 'fake.dart';

const enabled = bool.fromEnvironment('SCREENSHOTS');

void main() {
  testWidgets('screenshots', (tester) async {
    await tester.runAsync(() async {
      await loadFont('Inter', 'assets/fonts/Inter.ttf');
      final flutterRoot = Platform.environment['FLUTTER_ROOT']!;
      await loadFont('MaterialIcons', '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    });
    // Permissions granted; the camera itself is unavailable off-device.
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/permissions/methods'),
      (call) async => {1: 1, 7: 1},
    );
    for (final name in [
      'livekit_client',
      'FlutterWebRTC.Method',
      'FlutterWebRTC.Event',
      'dev.fluttercommunity.plus/wakelock',
    ]) {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(MethodChannel(name), (_) async => null);
    }
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    final pages = {
      'home': ('/', false),
      'watch': ('/live/1', false),
      'profile': ('/profile', true),
      'login': ('/login', false),
      'register': ('/register', false),
      'discover': ('/discover', false),
      'following': ('/following', true),
      'start_live': ('/broadcast', true),
    };
    for (final e in pages.entries) {
      final (path, signedIn) = e.value;
      final session = Session(fakeApi(tokens: signedIn ? MemoryTokens((access: 'a', refresh: 'r')) : null));
      await session.restore();
      await tester.pumpWidget(LiveStreamApp(key: UniqueKey(), session: session, initialLocation: path));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));
      await expectLater(find.byType(LiveStreamApp), matchesGoldenFile('../../docs/screenshots/${e.key}.png'));
      await tester.pumpWidget(const SizedBox());
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
        await tester.pump(const Duration(seconds: 1));
      }
    }
  }, skip: !enabled);
}
