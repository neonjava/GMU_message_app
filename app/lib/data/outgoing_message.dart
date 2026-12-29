import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:gmu_protocol/gmu_protocol.dart';

/// A message this device has not finished sending.
class OutgoingMessage {
  OutgoingMessage({
    required this.conversationId,
    required this.text,
    required this.createdAt,
    this.replyToId,
    this.image,
    String? id,
    this.problem,
  }) : id = id ?? _newId();

  factory OutgoingMessage.fromJson(Json json) => OutgoingMessage(
    id: json.read('id'),
    conversationId: json.read('conversationId'),
    text: json.read('text'),
    createdAt: json.readTime('createdAt'),
    replyToId: json.read('replyToId'),
    image: json['image'] == null ? null : base64Decode(json.read('image')),
    problem: json.read('problem'),
  );

  /// Made here, before the first attempt, and kept for every retry. That is
  /// how the server recognises a message it has already stored.
  final String id;
  final String conversationId;
  final String text;
  final DateTime createdAt;
  final String? replyToId;
  final Uint8List? image;

  /// Filled in once the image is uploaded, so a retry skips that step.
  String? attachmentId;

  /// Why the server refused it. Null while it is still on its way.
  String? problem;

  Json toJson() => {
    'id': id,
    'conversationId': conversationId,
    'text': text,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'replyToId': replyToId,
    'image': image == null ? null : base64Encode(image!),
    'problem': problem,
  };

  static final _random = Random.secure();

  static String _newId() => base64Url
      .encode(List.generate(18, (_) => _random.nextInt(256)))
      .replaceAll('=', '');
}
