import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

// The server addresses devices by FCM registration token, which these calls
// provide. Moving to Firebase Installation IDs needs a matching server change.
// ignore_for_file: deprecated_member_use

import '../config.dart';
import 'session.dart';

/// Firebase Cloud Messaging. Does nothing in builds without Firebase settings.
Future<void> setUpPush(Session session, GoRouter router, GlobalKey<ScaffoldMessengerState> messenger) async {
  if (!AppConfig.pushConfigured) return;
  try {
    await Firebase.initializeApp(
      options: const FirebaseOptions(
        apiKey: AppConfig.firebaseApiKey,
        appId: AppConfig.firebaseAppId,
        messagingSenderId: AppConfig.firebaseSenderId,
        projectId: AppConfig.firebaseProjectId,
      ),
    );
    final messaging = FirebaseMessaging.instance;

    Future<void> register(String token) async {
      if (session.signedIn) await session.api.post('/me/devices', {'token': token});
    }

    session.deviceToken = messaging.getToken;
    session.onSignedIn = () async {
      try {
        await messaging.requestPermission();
        final token = await messaging.getToken();
        if (token != null) await register(token);
      } catch (e) {
        debugPrint('push registration failed: $e');
      }
    };
    messaging.onTokenRefresh.listen((t) => register(t).ignore());

    void open(RemoteMessage m) {
      if (m.data['type'] == 'live' && m.data['streamId'] != null) router.push('/live/${m.data['streamId']}');
      if (m.data['type'] == 'follow' && m.data['userId'] != null) router.push('/user/${m.data['userId']}');
    }

    FirebaseMessaging.onMessageOpenedApp.listen(open);
    FirebaseMessaging.onMessage.listen((m) {
      final n = m.notification;
      if (n == null) return;
      messenger.currentState?.showSnackBar(
        SnackBar(
          content: Text('${n.title}: ${n.body}'),
          action: SnackBarAction(label: 'View', onPressed: () => open(m)),
        ),
      );
    });
    final initial = await messaging.getInitialMessage();
    if (initial != null) open(initial);
    if (session.signedIn) await session.onSignedIn!();
  } catch (e) {
    debugPrint('push setup failed: $e');
  }
}
