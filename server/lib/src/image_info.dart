import 'dart:typed_data';

/// What the server learned about an upload by reading its bytes. The file name
/// and content type sent by the client are never trusted.
class CleanImage {
  const CleanImage(this.bytes, this.mimeType, this.width, this.height);

  final Uint8List bytes;
  final String mimeType;
  final int? width;
  final int? height;
}

/// Recognises JPEG, PNG, GIF and WebP. Returns null for anything else.
///
/// JPEGs are rewritten without their metadata, because phone cameras store the
/// GPS position of the photo there. Only the rotation flag is kept.
CleanImage? cleanImage(Uint8List bytes) {
  try {
    if (_startsWith(bytes, [0xFF, 0xD8, 0xFF])) return _cleanJpeg(bytes);
    final data = ByteData.sublistView(bytes);
    if (_startsWith(bytes, [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) {
      return CleanImage(
        bytes,
        'image/png',
        data.getUint32(16),
        data.getUint32(20),
      );
    }
    if (_ascii(bytes, 0, 'GIF8')) {
      return CleanImage(
        bytes,
        'image/gif',
        data.getUint16(6, Endian.little),
        data.getUint16(8, Endian.little),
      );
    }
    if (_ascii(bytes, 0, 'RIFF') && _ascii(bytes, 8, 'WEBP')) {
      final size = _webpSize(bytes, data);
      return CleanImage(bytes, 'image/webp', size?.$1, size?.$2);
    }
  } on RangeError {
    // Cut off in the middle of a header: not a usable image.
  }
  return null;
}

bool _startsWith(Uint8List bytes, List<int> prefix) {
  if (bytes.length < prefix.length) return false;
  for (var i = 0; i < prefix.length; i++) {
    if (bytes[i] != prefix[i]) return false;
  }
  return true;
}

bool _ascii(Uint8List bytes, int offset, String text) =>
    bytes.length >= offset + text.length &&
    String.fromCharCodes(bytes, offset, offset + text.length) == text;

(int, int)? _webpSize(Uint8List bytes, ByteData data) {
  if (_ascii(bytes, 12, 'VP8X')) {
    int read24(int at) => bytes[at] | bytes[at + 1] << 8 | bytes[at + 2] << 16;
    return (read24(24) + 1, read24(27) + 1);
  }
  if (_ascii(bytes, 12, 'VP8L')) {
    final bits = data.getUint32(21, Endian.little);
    return ((bits & 0x3FFF) + 1, ((bits >> 14) & 0x3FFF) + 1);
  }
  if (_ascii(bytes, 12, 'VP8 ')) {
    return (
      data.getUint16(26, Endian.little) & 0x3FFF,
      data.getUint16(28, Endian.little) & 0x3FFF,
    );
  }
  return null;
}

/// A JPEG is a list of segments: a marker, a length and data. This walks them,
/// copying all but the metadata ones.
CleanImage? _cleanJpeg(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  final kept = BytesBuilder(copy: false);
  var orientation = 1;
  int? width;
  int? height;
  var at = 2;
  while (true) {
    if (bytes[at] != 0xFF) return null;
    final marker = bytes[at + 1];
    if (marker == 0xFF) {
      at++; // Padding between segments.
      continue;
    }
    if (marker == 0xDA) break; // Pixel data starts here.
    final end = at + 2 + data.getUint16(at + 2);
    if (end > bytes.length) return null;
    // 0xE1 holds Exif and XMP, 0xED holds IPTC, 0xFE is a free-text comment.
    if (marker == 0xE1) {
      orientation = _exifOrientation(bytes, at + 4, end) ?? orientation;
    } else if (marker != 0xED && marker != 0xFE) {
      kept.add(Uint8List.sublistView(bytes, at, end));
    }
    final isFrameHeader =
        marker >= 0xC0 &&
        marker <= 0xCF &&
        marker != 0xC4 &&
        marker != 0xC8 &&
        marker != 0xCC;
    if (isFrameHeader) {
      height = data.getUint16(at + 5);
      width = data.getUint16(at + 7);
    }
    at = end;
  }
  if (width == null || height == null) return null;

  final out = BytesBuilder(copy: false)..add(const [0xFF, 0xD8]);
  if (orientation != 1) out.add(_orientationSegment(orientation));
  out
    ..add(kept.takeBytes())
    ..add(Uint8List.sublistView(bytes, at));
  // Values 5 to 8 mean the picture is shown turned on its side.
  final sideways = orientation >= 5;
  return CleanImage(
    out.takeBytes(),
    'image/jpeg',
    sideways ? height : width,
    sideways ? width : height,
  );
}

int? _exifOrientation(Uint8List bytes, int start, int end) {
  if (!_ascii(bytes, start, 'Exif')) return null;
  final tiff = ByteData.sublistView(bytes, start + 6, end);
  try {
    final endian = tiff.getUint8(0) == 0x49 ? Endian.little : Endian.big;
    final directory = tiff.getUint32(4, endian);
    final entries = tiff.getUint16(directory, endian);
    for (var i = 0; i < entries; i++) {
      final entry = directory + 2 + i * 12;
      if (tiff.getUint16(entry, endian) == 0x0112) {
        final value = tiff.getUint16(entry + 8, endian);
        return value >= 1 && value <= 8 ? value : null;
      }
    }
  } on RangeError {
    // Damaged metadata is being thrown away anyway.
  }
  return null;
}

/// The smallest valid Exif block: one entry, the rotation.
List<int> _orientationSegment(int orientation) => [
  0xFF, 0xE1, 0x00, 0x22, // Marker and length (34).
  0x45, 0x78, 0x69, 0x66, 0x00, 0x00, // "Exif"
  0x4D, 0x4D, 0x00, 0x2A, 0x00, 0x00, 0x00, 0x08, // Big-endian TIFF header.
  0x00, 0x01, // One entry.
  0x01, 0x12, 0x00, 0x03, 0x00, 0x00, 0x00, 0x01, // Orientation, one short.
  0x00, orientation, 0x00, 0x00,
  0x00, 0x00, 0x00, 0x00, // No further directory.
];
