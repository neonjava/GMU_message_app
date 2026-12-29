import 'dart:convert';
import 'dart:typed_data';

import 'package:gmu_protocol/gmu_protocol.dart';
import 'package:gmu_server/src/image_info.dart';
import 'package:test/test.dart';

import 'support.dart';

/// The smallest PNG: one transparent pixel.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
  '60e6kgAAAABJRU5ErkJggg==',
);

/// A JPEG skeleton of 40 by 30 with Exif data that holds a rotation and a
/// marker standing in for the GPS position.
Uint8List _jpeg({required int orientation}) {
  final exif = [
    ...ascii.encode('Exif'), 0, 0, //
    0x49, 0x49, 0x2A, 0, 8, 0, 0, 0, // Little-endian TIFF header.
    1, 0, //
    0x12, 0x01, 3, 0, 1, 0, 0, 0, orientation, 0, 0, 0,
    0, 0, 0, 0,
    ...ascii.encode('GPS 14.46N 75.92E'),
  ];
  return Uint8List.fromList([
    0xFF, 0xD8, //
    0xFF, 0xE1, 0, exif.length + 2, ...exif,
    0xFF, 0xFE, 0, 6, ...ascii.encode('note'),
    0xFF, 0xC0, 0, 11, 8, 0, 30, 0, 40, 1, 1, 0x11, 0,
    0xFF, 0xDA, 0, 2, 1, 2, 3, 0xFF, 0xD9,
  ]);
}

void main() {
  group('reading images', () {
    test('finds the size of a PNG', () {
      final image = cleanImage(_png)!;
      expect((image.mimeType, image.width, image.height), ('image/png', 1, 1));
    });

    test('strips the location from a JPEG and keeps its rotation', () {
      final image = cleanImage(_jpeg(orientation: 6))!;
      final text = latin1.decode(image.bytes);
      expect(text, isNot(contains('GPS')));
      expect(text, isNot(contains('note')));
      expect((image.width, image.height), (30, 40), reason: 'turned sideways');
      // Cleaning again must find the same rotation in the rewritten header.
      final again = cleanImage(image.bytes)!;
      expect((again.width, again.height), (30, 40));
      expect(again.bytes, image.bytes);
    });

    test('an upright JPEG carries no Exif block at all', () {
      final image = cleanImage(_jpeg(orientation: 1))!;
      expect(latin1.decode(image.bytes), isNot(contains('Exif')));
      expect((image.width, image.height), (40, 30));
    });

    test('refuses other files, however they are cut', () {
      expect(cleanImage(utf8.encode('<svg onload="alert(1)"/>')), isNull);
      expect(cleanImage(Uint8List(0)), isNull);
      final jpeg = _jpeg(orientation: 6);
      for (var length = 0; length < jpeg.length - 7; length++) {
        cleanImage(Uint8List.sublistView(jpeg, 0, length)); // Must not throw.
      }
    });
  });

  group('sharing images', () {
    late TestServer server;
    late TestUser asha;
    late TestUser ravi;
    late TestUser meera;

    setUp(() async {
      server = await TestServer.start();
      asha = await server.user('asha');
      ravi = await server.user('ravi');
      meera = await server.user('meera');
    });

    test('only people in the conversation can open them', () async {
      final chat = await asha.direct(ravi);
      final image = Attachment.fromJson(
        await asha.post('/v1/attachments', _png),
      );
      final path = '/v1/attachments/${image.id}';
      expect((await ravi.raw('GET', path)).statusCode, 404, reason: 'unsent');

      final message = await asha.send(chat, '', attachmentId: image.id);
      expect(message.kind, MessageKind.image);
      expect(message.attachment!.width, 1);
      final opened = await ravi.raw('GET', path);
      expect(opened.bodyBytes, _png);
      expect(opened.headers['content-type'], 'image/png');
      expect((await meera.raw('GET', path)).statusCode, 404);

      await asha.delete('/v1/messages/${message.id}');
      expect((await ravi.raw('GET', path)).statusCode, 404);
      expect(server.images.listSync(), isEmpty);
    });

    test('nobody can send an image uploaded by someone else', () async {
      final chat = await ravi.direct(asha);
      final image = await asha.post('/v1/attachments', _png);
      await expectLater(
        ravi.send(chat, '', attachmentId: image.read('id')),
        failsWith(ErrorCode.notFound),
      );
    });

    test('other files and huge files are refused', () async {
      await expectLater(
        asha.post('/v1/attachments', utf8.encode('#!/bin/sh')),
        failsWith(ErrorCode.invalid),
      );
      await expectLater(
        asha.post('/v1/attachments', Uint8List(Limits.attachmentBytesMax + 1)),
        failsWith(ErrorCode.tooLarge),
      );
    });
  });
}
