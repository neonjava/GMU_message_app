import 'json.dart';

enum MessageKind { text, image, system }

class Attachment {
  const Attachment({
    required this.id,
    required this.mimeType,
    required this.size,
    this.width,
    this.height,
  });

  factory Attachment.fromJson(Json json) => Attachment(
    id: json.read('id'),
    mimeType: json.read('mimeType'),
    size: json.read('size'),
    width: json.read('width'),
    height: json.read('height'),
  );

  final String id;
  final String mimeType;
  final int size;

  /// Known sizes let the app reserve space, so the list does not jump when an
  /// image finishes loading.
  final int? width;
  final int? height;

  Json toJson() => {
    'id': id,
    'mimeType': mimeType,
    'size': size,
    'width': width,
    'height': height,
  };
}

class Message {
  const Message({
    required this.id,
    required this.conversationId,
    required this.seq,
    required this.rev,
    required this.senderId,
    required this.kind,
    required this.text,
    required this.createdAt,
    this.attachment,
    this.replyToId,
    this.editedAt,
    this.deletedAt,
    this.reactions = const {},
  });

  factory Message.fromJson(Json json) => Message(
    id: json.read('id'),
    conversationId: json.read('conversationId'),
    seq: json.read('seq'),
    rev: json.read('rev'),
    senderId: json.read('senderId'),
    kind: MessageKind.values.byName(json.read('kind')),
    text: json.read('text'),
    createdAt: json.readTime('createdAt'),
    attachment: json['attachment'] == null
        ? null
        : Attachment.fromJson(json.read('attachment')),
    replyToId: json.read('replyToId'),
    editedAt: json.readTimeOrNull('editedAt'),
    deletedAt: json.readTimeOrNull('deletedAt'),
    reactions: json
        .read<Json>('reactions')
        .map((userId, emoji) => MapEntry(userId, emoji! as String)),
  );

  /// Chosen by the sender's device. Sending the same id twice stores one
  /// message, which makes retrying after a lost connection safe.
  final String id;
  final String conversationId;

  /// Position in the conversation: 1, 2, 3 and so on, with no gaps. Read
  /// receipts and paging use it.
  final int seq;

  /// Server-wide change counter. It moves on every edit, reaction or delete,
  /// so "everything after rev N" is all a returning device has to ask for.
  final int rev;
  final String senderId;
  final MessageKind kind;
  final String text;
  final DateTime createdAt;
  final Attachment? attachment;
  final String? replyToId;
  final DateTime? editedAt;
  final DateTime? deletedAt;

  /// User id to emoji. One reaction per person.
  final Map<String, String> reactions;

  bool get isDeleted => deletedAt != null;

  Json toJson() => {
    'id': id,
    'conversationId': conversationId,
    'seq': seq,
    'rev': rev,
    'senderId': senderId,
    'kind': kind.name,
    'text': text,
    'createdAt': encodeTime(createdAt),
    'attachment': attachment?.toJson(),
    'replyToId': replyToId,
    'editedAt': encodeTime(editedAt),
    'deletedAt': encodeTime(deletedAt),
    'reactions': reactions,
  };
}
