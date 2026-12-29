import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'data/session.dart';
import 'navigation.dart';
import 'screens/home_screen.dart';
import 'screens/welcome_screen.dart';
import 'theme/app_theme.dart';
import 'theme/palettes.dart';
import 'widgets/motion.dart';
import 'widgets/theme_reveal.dart';

class GmuMessageApp extends StatelessWidget {
  const GmuMessageApp({super.key, required this.session});

  final Session session;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider.value(
    value: session,
    child: Consumer<Session>(
      builder: (context, session, _) {
        final chats = session.chats;
        final palette =
            session.palette ??
            Palette.of(MediaQuery.platformBrightnessOf(context));
        final icons = palette.isDark ? Brightness.light : Brightness.dark;
        final app = MaterialApp(
          // A new key throws away every open page when someone signs in or out.
          key: ValueKey(chats),
          title: 'GMU Message',
          scrollBehavior: const SoftScrollBehavior(),
          debugShowCheckedModeBanner: false,
          theme: buildTheme(palette),
          // ThemeReveal does this instead.
          themeAnimationDuration: Duration.zero,
          builder: (context, child) => AnnotatedRegion(
            value: SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              statusBarIconBrightness: icons,
              statusBarBrightness: palette.brightness,
              systemNavigationBarColor: Colors.transparent,
              systemNavigationBarContrastEnforced: false,
              systemNavigationBarIconBrightness: icons,
            ),
            child: ThemeReveal(child: child!),
          ),
          home: chats == null ? const WelcomeScreen() : const HomeScreen(),
        );
        if (chats == null) return app;
        return MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: chats),
            ChangeNotifierProvider(
              key: ValueKey(chats),
              create: (_) => OpenChat(),
            ),
          ],
          child: app,
        );
      },
    ),
  );
}
