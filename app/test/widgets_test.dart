import 'package:flutter_test/flutter_test.dart';
import 'package:gmu_message/widgets/avatar.dart';
import 'package:gmu_message/widgets/message_bubble.dart';
import 'package:gmu_message/widgets/ticks.dart';
import 'package:gmu_message/widgets/time_text.dart';
import 'package:gmu_protocol/gmu_protocol.dart';

void main() {
  test('days are named the way people say them', () {
    final now = DateTime(2026, 12, 29, 0, 30); // A Tuesday, just past midnight.
    expect(dayName(DateTime(2026, 12, 29, 0, 5), now: now), 'Today');
    expect(dayName(DateTime(2026, 12, 28, 23, 59), now: now), 'Yesterday');
    expect(dayName(DateTime(2026, 12, 25), now: now), 'Friday');
    expect(dayName(DateTime(2026, 12, 22), now: now), '22 Dec');
    expect(dayName(DateTime(2025, 12, 29), now: now), '29 Dec 2025');
    // A sender whose clock runs ahead is not "in the future".
    expect(dayName(DateTime(2026, 12, 30), now: now), 'Today');
  });

  test('initials', () {
    expect(initials('Ananya'), 'A');
    expect(initials('  asha  k  rao '), 'AR');
    expect(initials('👩‍🎓 Meera'), '👩‍🎓M');
  });

  test('ticks follow the slowest member', () {
    final message = Message(
      id: 'm',
      conversationId: 'c',
      seq: 5,
      rev: 1,
      senderId: 'me',
      kind: MessageKind.text,
      text: 'hi',
      createdAt: DateTime(2026),
    );
    Tick tick(List<(int read, int delivered)> others) => tickFor(
      message,
      Conversation(
        id: 'c',
        kind: ConversationKind.group,
        createdAt: DateTime(2026),
        members: [
          const Member(userId: 'me', role: MemberRole.owner),
          for (final (i, (read, delivered)) in others.indexed)
            Member(
              userId: '$i',
              role: MemberRole.member,
              readSeq: read,
              deliveredSeq: delivered,
            ),
        ],
      ),
      'me',
    );
    expect(tick([(5, 5), (0, 0)]), Tick.sent);
    expect(tick([(5, 5), (2, 5)]), Tick.delivered);
    expect(tick([(5, 5), (7, 7)]), Tick.read);
    expect(tick([]), Tick.sent, reason: 'nobody else is there to read it');
  });

  test('messages of up to three emoji are shown large', () {
    for (final text in ['😂', '❤️', '👍🏽', '🇮🇳', '👨‍👩‍👧', '🎉🎉🎉']) {
      expect(MessageBubble.isJustEmoji(text), isTrue, reason: text);
    }
    for (final text in ['', 'ok', '7', '→', 'ok 👍', '🎉🎉🎉🎉']) {
      expect(MessageBubble.isJustEmoji(text), isFalse, reason: text);
    }
  });
}
