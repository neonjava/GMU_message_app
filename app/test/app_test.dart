import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gmu_message/app.dart';
import 'package:gmu_message/data/local_store.dart';
import 'package:gmu_message/data/secret_store.dart';
import 'package:gmu_message/data/session.dart';
import 'package:gmu_message/theme/palettes.dart';
import 'package:gmu_message/widgets/profile_header.dart';
import 'package:gmu_message/widgets/theme_reveal.dart';
import 'package:gmu_protocol/gmu_protocol.dart';

import 'support.dart';

/// Drives the real screens against the real server code.
void main() {
  late FakeNetwork network;
  late Session session;

  setUp(() {
    network = FakeNetwork();
    final settings = MemoryStore();
    session = Session(
      settings: settings,
      secrets: SettingsSecretStore(settings),
      openCache: (_) async => MemoryStore(),
      createBackend: (_) => network,
    );
  });

  /// Lets requests finish and their results appear.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 8)),
      );
      await tester.pump(const Duration(milliseconds: 80));
    }
  }

  Future<void> start(WidgetTester tester, {Size? size}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size ?? const Size(400, 860);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(GmuMessageApp(session: session));
    await tester.pumpAndSettle();
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.runAsync(session.signOut);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 31)); // Lets timers run out.
  }

  Finder field(String label) => find.widgetWithText(TextFormField, label);

  Future<Conversation> signInWithChat(WidgetTester tester) async {
    late Conversation chat;
    await tester.runAsync(() async {
      final asha = await network.register('asha');
      await network.register('ravi');
      chat = await network
          .api(asha)
          .openDirect((await network.api(asha).searchUsers('ravi')).single.id);
      await network
          .api(asha)
          .send(chat.id, id: 'from-asha-000001', text: 'Call at 4?');
      await session.signIn(network.address, 'ravi', 'correct horse');
    });
    await settle(tester);
    return chat;
  }

  testWidgets('signing up previews the profile and opens the app', (
    tester,
  ) async {
    await start(tester);
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();

    Finder inPreview(String text) => find.descendant(
      of: find.byType(ProfileHeader),
      matching: find.text(text),
    );
    expect(inPreview('Your name'), findsOneWidget);
    await tester.enterText(field('Server address'), 'localhost:8080');
    await tester.enterText(field('Your name'), 'Meera Rao');
    await tester.enterText(field('Username'), 'Meera');
    await tester.pump();
    expect(inPreview('Meera Rao'), findsOneWidget);
    expect(inPreview('@meera'), findsOneWidget, reason: 'made lower case');

    final button = find.widgetWithText(FilledButton, 'Create account');
    await tester.scrollUntilVisible(
      button,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('Use at least 8 characters'), findsOneWidget);

    await tester.enterText(field('Password'), 'correct horse');
    await tester.tap(button);
    await settle(tester);
    expect(find.text('Say hello to someone'), findsOneWidget);
    await finish(tester);
    expect(find.text('Sign in'), findsOneWidget);
  });

  testWidgets('a wrong password is explained on the form', (tester) async {
    await tester.runAsync(() => network.register('asha'));
    await start(tester);
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    await tester.enterText(field('Server address'), 'localhost');
    await tester.enterText(field('Username'), 'asha');
    await tester.enterText(field('Password'), 'wrong password');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await settle(tester);
    expect(
      find.text('That username and password do not match'),
      findsOneWidget,
    );
  });

  testWidgets('read a message, answer it, react and delete', (tester) async {
    await start(tester);
    await signInWithChat(tester);
    expect(find.text('Call at 4?'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('1 unread')), findsWidgets);

    await tester.tap(find.text('Asha'));
    await settle(tester);
    expect(find.text('New messages'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'See you there');
    await tester.pumpAndSettle(); // The button springs in first.
    await tester.tap(find.byTooltip('Send'));
    await settle(tester);
    expect(find.text('See you there'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Sent')), findsOneWidget);

    await tester.longPress(find.text('Call at 4?'));
    await tester.pumpAndSettle();
    expect(find.text('Edit'), findsNothing, reason: 'not my message');
    await tester.tap(find.text('👍'));
    await settle(tester);
    expect(find.text('👍'), findsOneWidget);

    await tester.longPress(find.text('See you there'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete for everyone'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await settle(tester);
    expect(find.text('Message deleted'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('swiping a message starts a reply', (tester) async {
    await start(tester);
    await signInWithChat(tester);
    await tester.tap(find.text('Asha'));
    await settle(tester);
    await tester.drag(find.text('Call at 4?'), const Offset(120, 0));
    await tester.pumpAndSettle();
    expect(find.text('Reply to Asha'), findsOneWidget);
    await tester.tap(find.byTooltip('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Reply to Asha'), findsNothing);
    await finish(tester);
  });

  testWidgets('tapping a message twice loves it', (tester) async {
    await start(tester);
    await signInWithChat(tester);
    await tester.tap(find.text('Asha'));
    await settle(tester);
    await tester.tap(find.text('Call at 4?'));
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(find.text('Call at 4?'));
    await settle(tester);
    expect(find.text('❤️'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('the theme spreads from the tap and is remembered', (
    tester,
  ) async {
    await start(tester);
    await signInWithChat(tester);
    Brightness brightness() =>
        Theme.of(tester.element(find.byType(ThemeReveal))).brightness;
    expect(brightness(), Brightness.light, reason: 'follows the device');
    // Dragging the marker works like tapping a tab.
    await tester.timedDragFrom(
      tester.getCenter(find.text('Chats').last),
      const Offset(300, 0),
      const Duration(milliseconds: 300),
    );
    await settle(tester);
    expect(find.text('Appearance'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Dark theme'));
    await settle(tester);
    expect(brightness(), Brightness.dark);
    expect(session.palette, Palette.night);
    await tester.pump(const Duration(seconds: 1));
    await finish(tester);
  });

  testWidgets('pages can be swiped, tapped and dragged to', (tester) async {
    await start(tester);
    await signInWithChat(tester);
    double page() =>
        tester.widget<PageView>(find.byType(PageView)).controller!.page!;

    await tester.fling(find.byType(PageView), const Offset(-250, 0), 1200);
    await tester.pumpAndSettle();
    expect(page(), 1);

    await tester.tap(find.text('You').last);
    await tester.pumpAndSettle();
    expect(page(), 2);

    // Dragging along the bar takes the page with it.
    final from = tester.getCenter(find.text('You').last);
    final to = tester.getCenter(find.text('Chats').last);
    final finger = await tester.startGesture(from);
    await finger.moveTo(Offset.lerp(from, to, 0.1)!);
    await finger.moveTo(Offset.lerp(from, to, 0.25)!);
    await tester.pumpAndSettle();
    expect(page(), moreOrLessEquals(1.5, epsilon: 0.05), reason: 'waits');
    await finger.moveTo(to);
    await finger.up();
    await tester.pumpAndSettle();
    expect(page(), 0);
    await finish(tester);
  });

  testWidgets('a wide window shows the list and the chat together', (
    tester,
  ) async {
    await start(tester, size: const Size(1200, 800));
    await signInWithChat(tester);
    expect(find.text('No chat open'), findsOneWidget);
    await tester.tap(find.text('Asha'));
    await settle(tester);
    expect(find.text('Chats'), findsWidgets);
    expect(find.byTooltip('Add a photo'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('large text does not break the layout', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await start(tester, size: const Size(360, 740));
    await signInWithChat(tester);
    await tester.tap(find.text('Asha'));
    await settle(tester);
    // An overflow would have failed the test by now.
    expect(find.text('Call at 4?'), findsOneWidget);
    await finish(tester);
  });
}
