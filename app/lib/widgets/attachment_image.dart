import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../data/api_client.dart';
import 'pages.dart';

/// Loads a shared image through the signed-in client, because image addresses
/// do not work without a token. Flutter's image cache keeps the result.
@immutable
class AttachmentImage extends ImageProvider<AttachmentImage> {
  const AttachmentImage(this.api, this.id);

  final ApiClient api;
  final String id;

  @override
  Future<AttachmentImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    AttachmentImage key,
    ImageDecoderCallback decode,
  ) => MultiFrameImageStreamCompleter(codec: _load(decode), scale: 1);

  Future<ui.Codec> _load(ImageDecoderCallback decode) async {
    try {
      final bytes = await api.download(id);
      return await decode(await ui.ImmutableBuffer.fromUint8List(bytes));
    } on Object {
      // Otherwise the failure would be cached and a later try would not run.
      PaintingBinding.instance.imageCache.evict(this);
      rethrow;
    }
  }

  @override
  bool operator ==(Object other) => other is AttachmentImage && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// A shared picture on its own. Pinch to zoom, swipe up or down to close.
class ImageViewer extends StatefulWidget {
  const ImageViewer({super.key, required this.image, required this.title});

  final ImageProvider image;
  final String title;

  @override
  State<ImageViewer> createState() => _ImageViewerState();
}

class _ImageViewerState extends State<ImageViewer> {
  final _view = TransformationController();

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GlassPage(
    title: widget.title,
    fades: false,
    body: ValueListenableBuilder(
      valueListenable: _view,
      builder: (context, view, child) => Dismissible(
        key: const ValueKey('photo'),
        // Zoomed in, the same movement looks around instead.
        direction: view.getMaxScaleOnAxis() > 1.01
            ? DismissDirection.none
            : DismissDirection.vertical,
        onDismissed: (_) => Navigator.of(context).pop(),
        child: child!,
      ),
      child: InteractiveViewer(
        transformationController: _view,
        maxScale: 5,
        child: Center(
          child: Hero(
            tag: widget.image,
            child: Image(image: widget.image),
          ),
        ),
      ),
    ),
  );
}
