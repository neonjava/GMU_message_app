import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:gmu_protocol/gmu_protocol.dart';

import '../cloud/cloud_accounts.dart';
import '../demo/demo_backend.dart';
import '../theme/palettes.dart';
import 'api_client.dart';
import 'backend.dart';
import 'chat_store.dart';
import 'local_store.dart';
import 'secret_store.dart';

/// Who is signed in, to which server, and the settings that outlive a sign-in.
class Session extends ChangeNotifier {
  Session({
    required this._settings,
    required this._secrets,
    this.accounts,
    Future<LocalStore> Function(String userId)? openCache,
    Backend Function(Uri address)? createBackend,
  }) : _openCache = openCache ?? ((id) => HiveStore.open('chats_$id')),
       _createBackend = createBackend ?? NetworkBackend.new;

  /// Null where signing in with Google or an email address is not offered.
  final CloudAccounts? accounts;

  final LocalStore _settings;
  final SecretStore _secrets;
  final Future<LocalStore> Function(String userId) _openCache;
  final Backend Function(Uri address) _createBackend;

  static const _builtInAddress = String.fromEnvironment('SERVER_URL');

  ChatStore? _chats;
  LocalStore? _cache;
  var _isDemo = false;
  String? _notice;

  /// Null while signed out.
  ChatStore? get chats => _chats;
  bool get isDemo => _isDemo;

  /// Set while someone uses the app with a Google or email account.
  CloudUser? get cloudUser => _isDemo ? accounts?.current : null;

  /// Why the person ended up at the sign-in screen, if it was not their choice.
  String? get notice => _notice;

  /// The chosen theme. Until there is one, the device decides.
  Palette? get palette =>
      Palette.byName(_settings.get('palette')?['name'] as String?);

  set palette(Palette? value) {
    if (value == null) return;
    unawaited(_settings.put('palette', {'name': value.name}));
    notifyListeners();
  }

  /// Empty when the person has to fill it in.
  String get serverAddress {
    final saved = _settings.get('server')?['address'] as String?;
    if (saved != null) return saved;
    if (_builtInAddress.isNotEmpty) return _builtInAddress;
    // Without cloud accounts, the chat server itself serves the web app.
    return kIsWeb && accounts == null ? Uri.base.origin : '';
  }

  /// Picks up the sign-in from last time.
  Future<void> restore() async {
    final saved = await _secrets.read();
    if (saved == null) {
      if (accounts?.current != null) await startDemo();
      return;
    }
    try {
      final json = jsonDecode(saved) as Json;
      final session = AuthSession.fromJson(json.read('session'));
      await _start(_createBackend(Uri.parse(json.read('server'))), session);
    } on FormatException {
      await _secrets.delete();
    }
  }

  Future<void> signIn(Uri server, String username, String password) =>
      _authenticate(server, (api) => api.login(username, password));

  Future<void> signUp(
    Uri server, {
    required String username,
    required String password,
    required String displayName,
    required String headline,
    required int colour,
  }) => _authenticate(
    server,
    (api) => api.register(
      username: username,
      password: password,
      displayName: displayName,
      headline: headline,
      colour: colour,
    ),
  );

  Future<void> _authenticate(
    Uri server,
    Future<AuthSession> Function(ApiClient) request,
  ) async {
    final backend = _createBackend(server);
    final AuthSession session;
    try {
      session = await request(ApiClient(backend));
    } on Object {
      await backend.close();
      rethrow;
    }
    await _settings.put('server', {'address': '$server'});
    await _secrets.write(
      jsonEncode({'server': '$server', 'session': session.toJson()}),
    );
    await _start(backend, session);
  }

  /// Signs in with [method] and opens the app under that person's name.
  Future<void> signInToCloud(
    Future<void> Function(CloudAccounts accounts) method,
  ) async {
    await method(accounts!);
    await startDemo();
  }

  /// Starts a private server inside the app, with scripted people to talk to.
  Future<void> startDemo() async {
    final demo = await DemoBackend.start(guestName: accounts?.current?.name);
    _isDemo = true;
    await _start(demo, demo.guest);
  }

  Future<void> _start(Backend backend, AuthSession session) async {
    final cache = _cache = _isDemo
        ? MemoryStore()
        : await _openCache(session.user.id);
    _notice = null;
    _chats = ChatStore(
      api: ApiClient(backend, token: session.token),
      meId: session.user.id,
      me: session.user,
      local: cache,
      onSignedOut: () => unawaited(
        _end(notice: 'You were signed out. Sign in again to continue'),
      ),
    );
    notifyListeners();
  }

  Future<void> signOut() async {
    try {
      await _chats?.api.logout();
    } on Exception {
      // Signing out must work without a connection too. The token expires on
      // its own.
    }
    await _end();
  }

  /// Deletes the Google or email account, not one on a chat server.
  Future<void> deleteCloudAccount() async {
    await accounts!.delete();
    await _end(notice: 'Your account was deleted');
  }

  /// Throws when the password is wrong or the server is unreachable.
  Future<void> deleteAccount(String password) async {
    await _chats!.api.deleteAccount(password);
    await _end(notice: 'Your account was deleted');
  }

  Future<void> _end({String? notice}) async {
    final chats = _chats;
    if (chats == null) return;
    _chats = null;
    _notice = notice;
    if (!_isDemo) await _secrets.delete();
    if (cloudUser != null) await accounts!.signOut();
    _isDemo = false;
    notifyListeners();
    // The screens let go of the store during the next frame.
    await Future<void>.delayed(Duration.zero);
    chats.dispose();
    await chats.wipe();
    await _cache?.close();
    await chats.api.backend.close();
  }
}
