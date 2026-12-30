import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'config.dart';
import 'core/api.dart';
import 'core/push.dart';
import 'core/session.dart';
import 'core/theme.dart';
import 'router.dart';
import 'widgets/common.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(
    SystemUiOverlayStyle.light.copyWith(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: AppColors.background,
    ),
  );
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['Inter'], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });

  if (AppConfig.apiBaseUrl.isEmpty) {
    runApp(
      MaterialApp(
        theme: buildTheme(),
        home: const Scaffold(
          body: StateMessage(
            icon: Icons.settings_ethernet_rounded,
            title: 'This build has no server address',
            detail: 'Rebuild with --dart-define=API_BASE_URL=https://your-backend',
          ),
        ),
      ),
    );
    return;
  }

  final session = Session(ApiClient(AppConfig.apiBaseUrl, SecureTokenStore()));
  await session.restore();
  runApp(LiveStreamApp(session: session));
}

class LiveStreamApp extends StatefulWidget {
  const LiveStreamApp({super.key, required this.session, this.initialLocation = '/'});
  final Session session;
  final String initialLocation;

  @override
  State<LiveStreamApp> createState() => _LiveStreamAppState();
}

class _LiveStreamAppState extends State<LiveStreamApp> {
  late final GoRouter _router = buildRouter(widget.session, initialLocation: widget.initialLocation);
  final _messenger = GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    setUpPush(widget.session, _router, _messenger);
  }

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider.value(
    value: widget.session,
    child: MaterialApp.router(
      title: 'LiveStream',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      routerConfig: _router,
      scaffoldMessengerKey: _messenger,
    ),
  );
}
