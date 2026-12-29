import 'dart:typed_data';

/// Where uploaded images are kept.
abstract interface class BlobStore {
  Future<void> write(String id, Uint8List bytes);
  Future<Uint8List?> read(String id);
  Future<void> delete(String id);
}

class MemoryBlobStore implements BlobStore {
  final _blobs = <String, Uint8List>{};

  @override
  Future<void> write(String id, Uint8List bytes) async => _blobs[id] = bytes;

  @override
  Future<Uint8List?> read(String id) async => _blobs[id];

  @override
  Future<void> delete(String id) async => _blobs.remove(id);
}
