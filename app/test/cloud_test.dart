import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gmu_message/app.dart';
import 'package:gmu_message/cloud/cloud_accounts.dart';
import 'package:gmu_message/data/local_store.dart';
import 'package:gmu_message/data/secret_store.dart';
import 'package:gmu_message/data/session.dart';
import 'package:gmu_message/demo/demo_people.dart';
import 'package:gmu_protocol/gmu_protocol.dart';

class FakeAccounts implements CloudAccounts {
  FakeAccounts({this.current});

  @override
  CloudUser? current;
  String? resetFor;

  @override
  Future<void> signInWithGoogle() async =>
      current = (name: 'Asha Rao', email: 'asha@example.com');

  @override
  Future<void> register({
    required String name,
    required String email,
    required String password,
  }) async {
    if (email == 'taken@example.com') {
      throw const ApiError(ErrorCode.invalid, 'This email has an account');
    }
    current = (name: name, email: email);
  }

  @override
  Future<void> signIn({
    required String email,
    required String password,
  }) async => current = (name: 'Asha Rao', email: email);

  @override
  Future<void> sendPasswordReset(String email) async => resetFor = email;

  @override
  Future<void> signOut() async => current = null;

  @override
  Future<void> delete() async => current = null;
}

void main() {
  late FakeAccounts accounts;

  Session open() {
    final settings = MemoryStore();
    return Session(
      settings: settings,
      secrets: SettingsSecretStore(settings),
      accounts: accounts,
    );
  }

  Future<void> start(WidgetTester tester, Session session) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 900);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(GmuMessageApp(session: session));
    await tester.pumpAndSettle();
  }

  setUp(() => accounts = FakeAccounts());

  testWidgets('email forms check their fields and explain problems', (
    tester,
  ) async {
    await start(tester, open());
    expect(find.text('Continue with Google'), findsOneWidget);
    await tester.tap(find.text('Continue with email'));
    await tester.pumpAndSettle();
    final create = find.widgetWithText(FilledButton, 'Create account');

    Future<void> enter(String label, String text) =>
        tester.enterText(find.widgetWithText(TextFormField, label), text);
    await enter('Email', 'nonsense');
    await enter('Password', 'short');
    await tester.tap(create);
    await tester.pumpAndSettle();
    expect(find.text('Enter your name'), findsOneWidget);
    expect(find.text('Enter your email address'), findsOneWidget);
    expect(accounts.current, isNull);

    await enter('Your name', 'Asha Rao');
    await enter('Email', 'taken@example.com');
    await enter('Password', 'long enough');
    await tester.tap(create);
    await tester.pumpAndSettle();
    expect(find.text('This email has an account'), findsOneWidget);

    await tester.tap(find.text('I already have an account'));
    await tester.pumpAndSettle();
    expect(find.text('Your name'), findsNothing);
    await tester.tap(find.text('Forgot password?'));
    await tester.pumpAndSettle();
    expect(accounts.resetFor, 'taken@example.com');
  });

  testWidgets('without cloud accounts there are only server accounts', (
    tester,
  ) async {
    final settings = MemoryStore();
    await start(
      tester,
      Session(settings: settings, secrets: SettingsSecretStore(settings)),
    );
    expect(find.text('Continue with Google'), findsNothing);
    expect(find.text('Create account'), findsOneWidget);
  });

  testWidgets('the app opens under the name of the account', (tester) async {
    final session = open();
    await tester.runAsync(
      () => session.signInToCloud((accounts) => accounts.signInWithGoogle()),
    );
    expect(session.chats!.me.displayName, 'Asha Rao');
    expect(session.cloudUser!.email, 'asha@example.com');
    await tester.runAsync(session.signOut);
    expect(accounts.current, isNull);
    expect(session.chats, isNull);
  });

  testWidgets('an account is remembered and can be deleted', (tester) async {
    accounts.current = (name: 'neonjava', email: 'dev@example.com');
    final session = open();
    await tester.runAsync(session.restore);
    expect(session.chats!.me.displayName, 'neonjava');
    await tester.runAsync(session.deleteCloudAccount);
    expect(accounts.current, isNull);
    expect(session.notice, 'Your account was deleted');
  });

  testWidgets('says so when signing in is out of reach', (tester) async {
    final settings = MemoryStore();
    await start(
      tester,
      Session(
        settings: settings,
        secrets: SettingsSecretStore(settings),
        accounts: const UnreachableAccounts(),
      ),
    );
    expect(find.text('Try it without an account'), findsNothing);
    expect(find.text('Use your own server'), findsNothing);
    await tester.tap(find.text('Continue with Google'));
    await tester.pumpAndSettle();
    expect(find.textContaining('out of reach'), findsOneWidget);
  });

  test('every name gives a valid username', () {
    for (final name in ['neonjava', 'Asha Rao', 'ಹೇಮಂತ್', 'A', 'x' * 80]) {
      expect(Validate.username(DemoPeople.usernameFor(name)), isNull);
    }
  });

  test('sign-in problems are explained', () {
    expect(
      FirebaseAccounts.explain('wrong-password'),
      FirebaseAccounts.explain('user-not-found'),
      reason: 'does not reveal who has an account',
    );
    expect(FirebaseAccounts.explain('something-new'), contains('Try again'));
  });
}
