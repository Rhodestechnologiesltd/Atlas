import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/session.dart';
import 'screens/home_shell.dart';
import 'screens/sign_in_screen.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarBrightness: Brightness.dark,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: AtColors.bg,
  ));
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await Session.instance.init();
  runApp(const AtlastApp());
}

class AtlastApp extends StatelessWidget {
  const AtlastApp({super.key, this.home});

  /// For tests: show this screen instead of the sign-in / home gate.
  final Widget? home;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'AtLast',
        debugShowCheckedModeBanner: false,
        theme: buildAtlastTheme(),
        home: home ??
            ListenableBuilder(
              listenable: Session.instance,
              builder: (context, _) => AnimatedSwitcher(
                duration: AtMotion.slow,
                child: Session.instance.signedIn ? const HomeShell(key: ValueKey('home')) : const SignInScreen(key: ValueKey('signin')),
              ),
            ),
      );
}
