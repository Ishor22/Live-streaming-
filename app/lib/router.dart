import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'core/session.dart';
import 'screens/account.dart';
import 'screens/auth.dart';
import 'screens/broadcast.dart';
import 'screens/discover.dart';
import 'screens/following.dart';
import 'screens/home.dart';
import 'screens/profile.dart';
import 'screens/shell.dart';
import 'screens/watch.dart';

/// Pages that only make sense signed in.
const _protected = ['/broadcast', '/edit-profile', '/settings', '/blocked'];

/// Shared links (`livestream://live/<id>`) and login redirects.
String? redirectFor(Uri uri, {required bool signedIn}) {
  if (uri.scheme == 'livestream') {
    return uri.host == 'live' && uri.pathSegments.length == 1 ? '/live/${uri.pathSegments.first}' : '/';
  }
  if (!signedIn && _protected.contains(uri.path)) {
    return Uri(path: '/login', queryParameters: {'from': uri.toString()}).toString();
  }
  return null;
}

/// Fires only when the user is signed out. Refreshing on sign-in would race with
/// closing the login page and bring it back.
class SignOutNotifier extends ChangeNotifier {
  SignOutNotifier(this.session) : _signedIn = session.signedIn {
    session.addListener(_check);
  }

  final Session session;
  bool _signedIn;

  void _check() {
    final lost = _signedIn && !session.signedIn;
    _signedIn = session.signedIn;
    if (lost) notifyListeners();
  }

  @override
  void dispose() {
    session.removeListener(_check);
    super.dispose();
  }
}

GoRouter buildRouter(Session session, {String initialLocation = '/'}) {
  StatefulShellBranch tab(String path, Widget Function(GoRouterState) build) => StatefulShellBranch(
    routes: [GoRoute(path: path, builder: (_, state) => build(state))],
  );

  return GoRouter(
    initialLocation: initialLocation,
    refreshListenable: SignOutNotifier(session),
    redirect: (_, state) => redirectFor(state.uri, signedIn: session.signedIn),
    errorBuilder: (context, _) => const HomeFallback(),
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => Shell(shell: shell),
        branches: [
          tab('/', (_) => const HomeScreen()),
          tab(
            '/discover',
            (s) => DiscoverScreen(initialTab: int.tryParse(s.uri.queryParameters['tab'] ?? '')?.clamp(0, 2) ?? 0),
          ),
          tab('/following', (_) => const FollowingScreen()),
          tab('/profile', (_) => const ProfileScreen()),
        ],
      ),
      GoRoute(
        path: '/login',
        builder: (_, s) => LoginScreen(from: s.uri.queryParameters['from']),
      ),
      GoRoute(
        path: '/register',
        builder: (_, s) => RegisterScreen(from: s.uri.queryParameters['from']),
      ),
      GoRoute(path: '/forgot', builder: (_, _) => const ForgotPasswordScreen()),
      GoRoute(path: '/broadcast', builder: (_, _) => const BroadcastScreen()),
      GoRoute(
        path: '/live/:id',
        builder: (_, s) => WatchScreen(key: ValueKey(s.pathParameters['id']), streamId: s.pathParameters['id']!),
      ),
      GoRoute(
        path: '/user/:id',
        builder: (_, s) => ProfileScreen(userId: s.pathParameters['id']),
      ),
      GoRoute(
        path: '/users/:id/followers',
        builder: (_, s) => ConnectionsScreen(path: '/users/${s.pathParameters['id']}/followers', title: 'Followers'),
      ),
      GoRoute(
        path: '/users/:id/following',
        builder: (_, s) => ConnectionsScreen(path: '/users/${s.pathParameters['id']}/following', title: 'Following'),
      ),
      GoRoute(path: '/edit-profile', builder: (_, _) => const EditProfileScreen()),
      GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen()),
      GoRoute(path: '/blocked', builder: (_, _) => const BlockedScreen()),
      GoRoute(path: '/notifications', builder: (_, _) => const NotificationsScreen()),
    ],
  );
}

class HomeFallback extends StatelessWidget {
  const HomeFallback({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: FilledButton(onPressed: () => context.go('/'), child: const Text('Go to Home')),
    ),
  );
}
