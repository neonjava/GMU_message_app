import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/api_client.dart';
import '../data/session.dart';
import '../navigation.dart';
import '../theme/app_theme.dart';
import '../widgets/busy_button.dart';
import '../widgets/glass.dart';
import '../widgets/google_mark.dart';
import '../widgets/motion.dart';
import '../widgets/wallpaper.dart';
import 'email_screen.dart';
import 'sign_in_screen.dart';
import 'sign_up_screen.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  static final _androidApp = Uri.parse(
    'https://github.com/neonjava/GMU_message_app/releases/download/'
    'android-preview/gmu-message.apk',
  );

  Future<void> _startDemo(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      // On success the whole app switches over to the chats.
      await context.read<Session>().startDemo();
    } on Object catch (error) {
      debugPrint('Demo failed to start: $error');
      messenger.showSnackBar(
        const SnackBar(content: Text('The demo could not start. Try again')),
      );
    }
  }

  Future<void> _signInWithGoogle(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await context.read<Session>().signInToCloud(
        (accounts) => accounts.signInWithGoogle(),
      );
    } on Exception catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(describeError(error))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasCloud = context.read<Session>().accounts != null;
    final notice = context.select<Session, String?>((s) => s.notice);
    final words = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Talk clearly', style: context.text.displaySmall),
        const SizedBox(height: 8),
        Text(
          'Fast, private messaging for you and your team, on a server that '
          'is yours.',
          style: context.text.bodyLarge?.copyWith(
            color: context.palette.inkSoft,
          ),
        ),
        if (notice != null) ...[
          const SizedBox(height: 14),
          Text(notice, style: context.text.titleSmall),
        ],
        const SizedBox(height: 24),
        if (hasCloud) ...[
          BusyButton(
            label: 'Continue with Google',
            icon: const GoogleMark(),
            onPressed: () => _signInWithGoogle(context),
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: () => openPage<void>(context, const EmailScreen()),
            child: const Text('Continue with email'),
          ),
        ] else ...[
          FilledButton(
            onPressed: () => openPage<void>(context, const SignUpScreen()),
            child: const Text('Create account'),
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: () => openPage<void>(context, const SignInScreen()),
            child: const Text('Sign in'),
          ),
        ],
        const SizedBox(height: 4),
        BusyButton(
          label: 'Try it without an account',
          look: ButtonLook.plain,
          onPressed: () => _startDemo(context),
        ),
        if (hasCloud)
          TextButton(
            onPressed: () => openPage<void>(context, const SignInScreen()),
            child: const Text('Use your own server'),
          ),
        if (kIsWeb)
          TextButton.icon(
            onPressed: () => launchUrl(_androidApp),
            icon: const Icon(CupertinoIcons.arrow_down_circle, size: 20),
            label: const Text('Download for Android'),
          ),
      ],
    );
    return Wallpaper(
      child: Scaffold(
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) {
              if (box.maxWidth >= wideLayout) {
                return Center(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(width: 380, child: words),
                      const SizedBox(width: 80),
                      const SizedBox(width: 420, height: 440, child: _Hero()),
                    ],
                  ),
                );
              }
              return SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: box.maxHeight),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const SizedBox(height: 400, child: _Hero()),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 16, 24, 12),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 420),
                          child: words,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// A short conversation under a glass lens that can be dragged around.
class _Hero extends StatefulWidget {
  const _Hero();

  @override
  State<_Hero> createState() => _HeroState();
}

class _HeroState extends State<_Hero> {
  static const _lens = 128.0;

  /// Where the lens is, from (0, 0) at the top left to (1, 1).
  var _at = const Offset(0.94, 0.66);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth.clamp(0.0, 440.0);
        final room = Size(width - _lens, box.maxHeight - _lens);
        return Center(
          child: SizedBox(
            width: width,
            height: box.maxHeight,
            child: Stack(
              children: [
                ExcludeSemantics(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 22),
                    child: MediaQuery.withNoTextScaling(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        spacing: 10,
                        children: [
                          _line(
                            0,
                            'Hemanth, the new build is out',
                            Alignment.centerLeft,
                          ),
                          _line(
                            1,
                            'Already on it. The glass looks unreal',
                            Alignment.centerRight,
                            [p.mine.$1, Color.lerp(p.mine.$1, p.mine.$2, 0.4)!],
                          ),
                          _line(2, 'Ship it tonight?', Alignment.centerLeft),
                          _line(3, 'Shipping 🚀', Alignment.centerRight, [
                            Color.lerp(p.mine.$1, p.mine.$2, 0.6)!,
                            p.mine.$2,
                          ]),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: _at.dx * room.width,
                  top: _at.dy * room.height,
                  child: GestureDetector(
                    onPanUpdate: (details) => setState(() {
                      _at = Offset(
                        (_at.dx + details.delta.dx / room.width).clamp(0, 1),
                        (_at.dy + details.delta.dy / room.height).clamp(0, 1),
                      );
                    }),
                    child: TweenAnimationBuilder(
                      // Drops in after the last message.
                      tween: Tween(begin: 0.0, end: 1.0),
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 1900),
                      curve: const Interval(0.65, 1, curve: springy),
                      builder: (_, scale, child) =>
                          Transform.scale(scale: scale, child: child),
                      child: Glass(
                        // Moving the lens has to redraw the glass.
                        key: ValueKey(_at),
                        tint: 0.06,
                        blur: 0.6,
                        child: const SizedBox.square(dimension: _lens),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _line(
    int order,
    String text,
    Alignment side, [
    List<Color>? colours,
  ]) => Align(
    alignment: side,
    child: Entrance(
      order: order,
      step: const Duration(milliseconds: 260),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          // Not together with a gradient, which would take on its transparency.
          color: colours == null
              ? context.palette.glass.withValues(alpha: 0.66)
              : null,
          gradient: colours == null
              ? null
              : LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: colours,
                ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 12),
          child: Text(
            text,
            style: context.text.bodyLarge?.copyWith(
              color: colours == null ? null : Colors.white,
            ),
          ),
        ),
      ),
    ),
  );
}
