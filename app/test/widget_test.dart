import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:livestream/core/session.dart';
import 'package:livestream/main.dart';
import 'package:livestream/screens/auth.dart';

import 'fake.dart';

void main() {
  setUpAll(() => loadFont('Inter', 'assets/fonts/Inter.ttf'));

  // Native plugins are absent in widget tests; answer their calls with nothing
  // so that LiveKit's teardown can complete as it does on a device.
  setUp(() {
    final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
    for (final name in ['livekit_client', 'FlutterWebRTC.Method', 'dev.fluttercommunity.plus/wakelock']) {
      messenger.setMockMethodCallHandler(MethodChannel(name), (_) async => null);
    }
  });

  Future<Session> open(WidgetTester tester, {String at = '/', MemoryTokens? tokens, List<String>? calls}) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final session = Session(fakeApi(tokens: tokens, calls: calls));
    await session.restore();
    await tester.pumpWidget(LiveStreamApp(session: session, initialLocation: at));
    await tester.pump(const Duration(milliseconds: 500));
    return session;
  }

  /// Screens poll in the background; unmount and let their timers finish.
  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    // Room disposal is a long async chain: alternate real and fake time until done.
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump(const Duration(seconds: 1));
    }
  }

  testWidgets('guests browse live streams', (tester) async {
    await open(tester);
    expect(find.text('Live Now'), findsOneWidget);
    expect(find.text('Good Vibes 💜'), findsOneWidget);
    await close(tester);
  });

  testWidgets('following a creator as a guest asks for login and returns', (tester) async {
    final calls = <String>[];
    await open(tester, at: '/discover', calls: calls);
    await tester.tap(find.text('Follow').first);
    await tester.pumpAndSettle();
    expect(find.text('Welcome Back'), findsOneWidget);
    expect(calls.any((c) => c.startsWith('PUT /users')), isFalse);

    await tester.enterText(find.byType(TextFormField).at(0), 'me@example.com');
    await tester.enterText(find.byType(TextFormField).at(1), 'password123');
    await tester.tap(find.text('Login'));
    await tester.pumpAndSettle();
    expect(find.text('Welcome Back'), findsNothing);
    expect(find.text('Priya Sharma'), findsOneWidget, reason: 'back on the page that asked');
    await close(tester);
  });

  testWidgets('Go Live requires login and remembers the destination', (tester) async {
    await open(tester);
    await tester.tap(find.bySemanticsLabel('Go Live'));
    await tester.pumpAndSettle();
    expect(tester.widget<LoginScreen>(find.byType(LoginScreen)).from, '/broadcast');
    await close(tester);
  });

  testWidgets('registration validates its fields', (tester) async {
    final calls = <String>[];
    await open(tester, at: '/register', calls: calls);
    await tester.ensureVisible(find.text('Register'));
    await tester.tap(find.text('Register'));
    await tester.pump();
    for (final message in ['Enter your name', 'Enter a valid email', 'Use at least 8 characters']) {
      expect(find.text(message), findsOneWidget);
    }
    expect(calls, isEmpty);
    await close(tester);
  });

  testWidgets('a failed join offers a Reconnect button that really can be tapped', (tester) async {
    final calls = <String>[];
    await open(tester, at: '/live/2', calls: calls);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Video is down'), findsOneWidget);
    await tester.tap(find.text('Reconnect'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(calls.where((c) => c == 'POST /streams/2/token'), hasLength(2));
    await close(tester);
  });

  for (final size in const [Size(320, 568), Size(360, 780), Size(800, 1280)]) {
    testWidgets('main screens lay out without overflow at ${size.width}x${size.height}', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      for (final at in [
        '/',
        '/discover',
        '/following',
        '/profile',
        '/login',
        '/register',
        '/forgot',
        '/live/1',
        '/settings',
        '/edit-profile',
      ]) {
        final session = Session(fakeApi(tokens: MemoryTokens((access: 'a', refresh: 'r'))));
        await session.restore();
        await tester.pumpWidget(LiveStreamApp(key: UniqueKey(), session: session, initialLocation: at));
        await tester.pump(const Duration(milliseconds: 500));
        expect(tester.takeException(), isNull, reason: at);
        await close(tester);
      }
    });
  }
}
