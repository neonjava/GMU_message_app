import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:gmu_protocol/gmu_protocol.dart';

import '../data/api_client.dart';
import 'demo_backend.dart';

/// The scripted contacts of demo mode. Each has an ordinary account and uses
/// the ordinary API, so they exercise the app the way real people would.
class DemoPeople {
  DemoPeople._(this._backend, this.guest);

  static const _cast = [
    ('ruthwin', 'Ruthwin', 'Product designer', 5, 'Pixels, then coffee.'),
    ('neonjava', 'neonjava', 'Software developer', 2, 'I built this app.'),
    ('ananya', 'Ananya Rao', 'Engineering lead', 7, 'Ask me about releases.'),
    ('farhan', 'Farhan Ali', 'Backend engineer', 3, 'Makes slow things fast.'),
    ('meera', 'Meera Iyer', 'Marketing', 0, 'Always looking for the story.'),
    ('news', 'Company news', 'Announcements', 4, 'What is new, once a week.'),
  ];

  final DemoBackend _backend;
  final AuthSession guest;
  final _bots = <String, _Bot>{};

  static Future<DemoPeople> arrive(
    DemoBackend backend, {
    String? guestName,
    required Uint8List picture,
    required void Function(Duration age) setAge,
  }) async {
    final anonymous = ApiClient(backend);
    setAge(const Duration(days: 2));
    final guest = await anonymous.register(
      username: guestName == null ? 'hemanth' : usernameFor(guestName),
      password: 'demo-password',
      displayName: guestName == null
          ? 'Hemanth'
          : guestName.characters.take(Limits.displayNameMax).string,
      headline: guestName == null ? 'Software developer' : '',
      colour: 6,
    );
    final people = DemoPeople._(backend, guest);
    for (final (username, name, headline, colour, about) in _cast) {
      final session = await anonymous.register(
        username: username,
        password: 'demo-password',
        displayName: name,
        headline: headline,
        colour: colour,
      );
      final api = backend.signedInAs(session);
      await api.updateProfile(
        displayName: name,
        headline: headline,
        about: '$about (Scripted demo contact)',
        colour: colour,
      );
      people._bots[username] = _Bot(api, session.user, guest.user.id);
    }
    await people._seed(picture, setAge);
    setAge(Duration.zero);
    for (final bot in people._bots.values) {
      await bot.connect();
    }
    return people;
  }

  /// Never the name of somebody in the cast, or registering would fail.
  @visibleForTesting
  static String usernameFor(String name) {
    final letters = name.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
    return '${letters.substring(0, min(letters.length, 16))}.you';
  }

  Future<void> leave() async {
    for (final bot in _bots.values) {
      await bot.disconnect();
    }
  }

  Future<void> _seed(Uint8List picture, void Function(Duration) setAge) async {
    final me = _backend.signedInAs(guest);
    ApiClient api(String name) => _bots[name]!.api;
    String id(String name) => _bots[name]!.user.id;
    var count = 0;

    Future<Message> say(
      ApiClient who,
      Conversation chat,
      Duration age,
      String text, {
      Message? replyTo,
      Uint8List? image,
    }) async {
      setAge(age);
      return who.send(
        chat.id,
        id: 'demo-message-${(count++).toString().padLeft(4, '0')}',
        text: text,
        replyToId: replyTo?.id,
        attachmentId: image == null ? null : (await who.upload(image)).id,
      );
    }

    Duration ago({int days = 0, int hours = 0, int minutes = 0}) =>
        Duration(days: days, hours: hours, minutes: minutes);

    setAge(ago(days: 2));
    final critique = await api('ruthwin').createGroup(
      title: 'Design critique',
      topic: 'Show work early. Kind words, honest notes',
      isOpen: true,
      userIds: [id('meera')],
    );
    await api('meera').createGroup(
      title: 'Weekend rides',
      topic: 'Cycling out of the city every second Sunday',
      isOpen: true,
      userIds: [id('ananya')],
    );
    await api('farhan').createGroup(
      title: 'Performance club',
      topic: 'Profiles, benchmarks and small wins worth sharing',
      isOpen: true,
      userIds: [id('ananya')],
    );
    await say(
      api('ruthwin'),
      critique,
      ago(days: 1, hours: 3),
      'New onboarding is ready for a look. Be honest.',
    );
    await say(
      api('meera'),
      critique,
      ago(days: 1, hours: 2),
      'The first screen finally says what we do. Love it.',
    );

    final news = await api('news').openDirect(guest.user.id);
    await say(
      api('news'),
      news,
      ago(days: 1, hours: 1),
      'The office is closed on Friday. Enjoy the long weekend!',
    );
    await say(me, news, ago(days: 1), 'Thanks for the reminder.');

    final meera = await api('meera').openDirect(guest.user.id);
    final question = await say(
      me,
      meera,
      ago(hours: 5),
      'Did the launch post go out?',
    );
    await say(
      api('meera'),
      meera,
      ago(hours: 4, minutes: 50),
      'It did! 12 thousand reads already 🎉',
      replyTo: question,
    );

    setAge(ago(days: 1));
    final launch = await api('ananya').createGroup(
      title: 'Launch team',
      topic: 'Version 2.0 goes live on Thursday',
      isOpen: false,
      userIds: [guest.user.id, id('ruthwin'), id('farhan')],
    );
    await say(
      api('ananya'),
      launch,
      ago(hours: 3),
      'Morning! Release candidate is up. Can everyone give it 20 minutes?',
    );
    final photo = await say(
      api('ruthwin'),
      launch,
      ago(hours: 2, minutes: 48),
      'Testing it with this view',
      image: picture,
    );
    await api('ananya').react(photo.id, '😮');
    await me.react(photo.id, '❤️');
    await say(
      me,
      launch,
      ago(hours: 2, minutes: 40),
      'Unfair. I am testing it from a parking lot.',
      replyTo: photo,
    );
    await say(
      api('farhan'),
      launch,
      ago(hours: 2, minutes: 31),
      'Sync is down to 40 ms on my side.',
    );
    await me.markRead(launch.id, 1000);
    await say(
      api('ananya'),
      launch,
      ago(minutes: 24),
      'Great work. Go or no-go call at 4?',
    );

    final neonjava = await api('neonjava').openDirect(guest.user.id);
    await say(
      api('neonjava'),
      neonjava,
      ago(minutes: 58),
      'New build is up. Dark mode is properly black now.',
    );
    await say(me, neonjava, ago(minutes: 55), 'Finally! And the tab bar?');
    await say(
      api('neonjava'),
      neonjava,
      ago(minutes: 54),
      'Swipe between the pages and watch it stretch.',
    );
    final smooth = await say(
      me,
      neonjava,
      ago(minutes: 51),
      'So smooth. Shipping it.',
    );
    await api('neonjava').react(smooth.id, '❤️');
    await api('neonjava').markRead(neonjava.id, 1000);
    await me.markRead(neonjava.id, 1000);

    final ruthwin = await api('ruthwin').openDirect(guest.user.id);
    await say(
      api('ruthwin'),
      ruthwin,
      ago(minutes: 42),
      '${guest.user.displayName.split(' ').first}, did you see the new glass '
      'header?',
    );
    await say(
      me,
      ruthwin,
      ago(minutes: 38),
      'Just built it. The way it bends the text behind it is so good.',
    );
    await say(
      api('ruthwin'),
      ruthwin,
      ago(minutes: 37),
      'I spent two days on that edge. Try scrolling slowly.',
    );
    await say(me, ruthwin, ago(minutes: 21), 'Okay, wow.');
    final colours = await say(
      me,
      ruthwin,
      ago(minutes: 20),
      'And the message colours shift as you scroll. Did you plan that?',
    );
    await api('ruthwin').react(colours.id, '❤️');
    await say(api('ruthwin'), ruthwin, ago(minutes: 19), 'Every pixel 😄');
    await api('ruthwin').markRead(ruthwin.id, 1000);
    await me.markRead(ruthwin.id, 1000);
    await say(
      api('ruthwin'),
      ruthwin,
      ago(minutes: 6),
      'Hold down on this message and tell me what you think.',
    );
  }
}

/// Reads, types and answers with believable pauses.
class _Bot {
  _Bot(this.api, this.user, this._guestId);

  final ApiClient api;
  final User user;
  final String _guestId;
  StreamSubscription<Object?>? _subscription;
  StreamSink<Object?>? _sink;
  final _pending = <Timer>{};
  final _groups = <String, bool>{};
  var _count = 0;

  Future<void> connect() async {
    final channel = await api.backend.connect();
    _sink = channel.sink;
    _subscription = channel.stream.listen(_receive);
    _send(ClientFrame.auth(api.token!));
  }

  Future<void> disconnect() async {
    for (final timer in _pending) {
      timer.cancel();
    }
    await _subscription?.cancel();
    await _sink?.close();
  }

  void _send(Json frame) => _sink?.add(jsonEncode(frame));

  void _receive(Object? raw) {
    final event = ServerEvent.fromJson(jsonDecode(raw! as String) as Json);
    switch (event) {
      case ConversationEvent(:final conversation):
        _groups[conversation.id] = !conversation.isDirect;
      case MessageEvent(:final message)
          when message.senderId == _guestId &&
              message.editedAt == null &&
              !message.isDeleted &&
              message.reactions.isEmpty &&
              message.kind != MessageKind.system:
        unawaited(_notice(message));
      default:
    }
  }

  Future<void> _notice(Message message) async {
    final chatId = message.conversationId;
    _send(ClientFrame.delivered(chatId, message.seq));
    final isGroup = _groups[chatId] ??= await _isGroup(chatId);
    _after(900, () => api.markRead(chatId, message.seq));
    // In a group, people answer when they are spoken to.
    final name = user.displayName.split(' ').first.toLowerCase();
    if (isGroup && !message.text.toLowerCase().contains(name)) return;
    if (message.kind == MessageKind.image) {
      _after(1500, () => api.react(message.id, '😮'));
    }
    _after(1300, () async => _send(ClientFrame.typing(chatId)));
    _after(
      3000,
      () => api.send(
        chatId,
        id: 'demo-reply-${user.username}-${message.id}',
        text: replyTo(message, turn: _count++),
        replyToId: isGroup ? message.id : null,
      ),
    );
  }

  Future<bool> _isGroup(String chatId) async =>
      !(await api.sync(0)).conversations
          .singleWhere((chat) => chat.id == chatId)
          .isDirect;

  void _after(int millis, Future<void> Function() action) {
    late final Timer timer;
    timer = Timer(Duration(milliseconds: millis), () async {
      _pending.remove(timer);
      try {
        await action();
      } on Exception {
        // The visitor deleted the message, blocked this person or left.
      }
    });
    _pending.add(timer);
  }

  static String replyTo(Message message, {required int turn}) {
    final text = message.text.toLowerCase();
    bool says(String words) => RegExp('\\b($words)\\b').hasMatch(text);
    if (message.kind == MessageKind.image) return 'Oh nice, saving this one.';
    if (says('hi|hello|hey')) return 'Hey! What are you up to?';
    if (says('thanks|thank you')) return 'Any time 🙂';
    if (says('bye|good night')) return 'See you tomorrow!';
    if (says('real|bot|human')) {
      return 'I am a scripted contact in the demo. Create an account on a '
          'server to talk to real people.';
    }
    if (says('when|time')) return 'After 4 works for me.';
    if (says('where')) return 'The cafe on the second floor.';
    if (text.endsWith('?')) {
      return 'Good question. Let me check and tell you.';
    }
    const others = [
      'Makes sense to me.',
      'Okay, noted.',
      'Haha, true.',
      'Let us do that then.',
    ];
    return others[turn % others.length];
  }
}
