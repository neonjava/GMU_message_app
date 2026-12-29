import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

/// Paints the "photo" one of the demo contacts shares: hills at sunrise.
/// Drawing it keeps a stock photo out of the app.
Future<Uint8List> drawDemoPicture() async {
  const size = Size(1200, 860);
  final (w, h) = (size.width, size.height);
  final recorder = PictureRecorder();
  final canvas = Canvas(recorder);

  canvas.drawRect(
    Offset.zero & size,
    Paint()
      ..shader = Gradient.linear(
        Offset.zero,
        Offset(0, h * 0.72),
        const [Color(0xFF6F8FD6), Color(0xFFF1B7C4), Color(0xFFFFE0B0)],
        const [0, 0.62, 1],
      ),
  );
  final sun = Offset(w * 0.64, h * 0.42);
  canvas
    ..drawCircle(
      sun,
      360,
      Paint()
        ..shader = Gradient.radial(sun, 360, const [
          Color(0xCCFFF1CF),
          Color(0x00FFE3B0),
        ]),
    )
    ..drawCircle(sun, 58, Paint()..color = const Color(0xFFFFF6E0));

  // Far hills are pale, near ones are deep, like in morning haze.
  const layers = [
    (0.52, 46.0, 0.0, Color(0xFFC39CC4), Color(0xFFE7B9C4)),
    (0.60, 58.0, 1.7, Color(0xFF9479B4), Color(0xFFC495BA)),
    (0.70, 52.0, 3.1, Color(0xFF5F5C9A), Color(0xFF8C77AE)),
    (0.81, 44.0, 4.6, Color(0xFF39467F), Color(0xFF585B95)),
    (0.92, 30.0, 0.9, Color(0xFF202E5C), Color(0xFF354078)),
  ];
  for (final (level, height, shift, top, bottom) in layers) {
    final ridge = Path()..moveTo(0, h);
    for (var x = 0.0; x <= w; x += 6) {
      final t = x / w * 2 * pi;
      final wave =
          sin(t * 1.1 + shift) +
          0.45 * sin(t * 2.7 + shift * 2) +
          0.13 * sin(t * 7.3 + shift * 3);
      ridge.lineTo(x, h * level - wave * height);
    }
    ridge
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(
      ridge,
      Paint()
        ..shader = Gradient.linear(
          Offset(0, h * level - height),
          Offset(0, h * level + 190),
          [top, bottom],
        ),
    );
  }

  final image = await recorder.endRecording().toImage(w.toInt(), h.toInt());
  final bytes = await image.toByteData(format: ImageByteFormat.png);
  image.dispose();
  return bytes!.buffer.asUint8List();
}
