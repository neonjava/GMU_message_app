import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gmu_protocol/gmu_protocol.dart';

import '../data/chat_store.dart';
import '../data/outgoing_message.dart';
import '../screens/chat_list.dart';
import '../theme/app_theme.dart';
import 'attachment_image.dart';
import 'avatar.dart';
import 'bubble_painter.dart';
import 'swipe_to_reply.dart';
import 'ticks.dart';
import 'time_text.dart';

/// One message in a conversation, sent or still on its way.
class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.store,
    required this.chat,
    required Message this.message,
    this.startsRun = true,
    this.endsRun = true,
    this.isHighlighted = false,
    this.onActions,
    this.onReply,
    this.onLove,
    this.onQuoteTap,
    this.isPreview = false,
  }) : outgoing = null;

  const MessageBubble.outgoing({
    super.key,
    required this.store,
    required this.chat,
    required OutgoingMessage this.outgoing,
    required this.startsRun,
    required this.endsRun,
    required this.onActions,
    required this.onQuoteTap,
  }) : message = null,
       isHighlighted = false,
       isPreview = false,
       onReply = null,
       onLove = null;

  final ChatStore store;
  final Conversation chat;
  final Message? message;
  final OutgoingMessage? outgoing;

  /// Whether this is the first and last of several messages in a row from the
  /// same person. Names, avatars and the tail depend on it.
  final bool startsRun;
  final bool endsRun;

  /// Briefly true after jumping here from a quote or a search result.
  final bool isHighlighted;

  /// Called with where the bubble is on screen.
  final ValueChanged<Rect>? onActions;
  final VoidCallback? onReply;

  /// Called with where the message was tapped twice.
  final ValueChanged<Offset>? onLove;
  final ValueChanged<String>? onQuoteTap;

  /// The bubble alone, as lifted out by the long-press menu.
  final bool isPreview;

  bool get _isMine => message == null || message!.senderId == store.meId;
  String get _text => message?.text ?? outgoing!.text;
  bool get _isDeleted => message?.isDeleted ?? false;
  Attachment? get _attachment => message?.attachment;
  bool get _isPlainEmoji =>
      !_isDeleted &&
      _attachment == null &&
      outgoing?.image == null &&
      isJustEmoji(_text);

  /// Text colour that fits the bubble's own background.
  Color _ink(BuildContext context) =>
      _isMine && !_isPlainEmoji ? Colors.white : context.palette.ink;

  static double maxWidth(BuildContext context) =>
      min(MediaQuery.sizeOf(context).width * 0.76, 460);

  @override
  Widget build(BuildContext context) {
    final bubble = _bubble(context);
    if (isPreview) return bubble;
    final reactions = message?.reactions ?? const {};
    final showAvatar = !_isMine && !chat.isDirect;

    return Padding(
      padding: EdgeInsets.only(top: startsRun ? 10 : 2.5),
      child: SwipeToReply(
        onReply: _isDeleted ? null : onReply,
        child: Row(
          mainAxisAlignment: _isMine
              ? MainAxisAlignment.end
              : MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (showAvatar)
              SizedBox(
                width: 40,
                child: endsRun
                    ? Align(
                        alignment: Alignment.centerLeft,
                        child: PersonAvatar(
                          store.user(message!.senderId),
                          size: 32,
                        ),
                      )
                    : null,
              ),
            Flexible(
              child: Column(
                crossAxisAlignment: _isMine
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,
                children: [
                  _Pressable(
                    onLongPress: _isDeleted ? null : onActions,
                    onTap: outgoing?.problem == null ? null : onActions,
                    // Photos open on the first tap, so they cannot wait for
                    // a second one.
                    onDoubleTap: _isDeleted || _attachment != null
                        ? null
                        : onLove,
                    child: bubble,
                  ),
                  if (reactions.isNotEmpty) _Reactions(reactions),
                  if (outgoing?.problem case final problem?)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        '$problem. Tap for options',
                        style: context.text.labelSmall?.copyWith(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bubble(BuildContext context) {
    final p = context.palette;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth(context)),
      child: AnimatedScale(
        scale: isHighlighted ? 1.04 : 1,
        duration: const Duration(milliseconds: 300),
        curve: springy,
        child: _isPlainEmoji
            ? _content(context)
            : CustomPaint(
                painter: BubblePainter(
                  isMine: _isMine,
                  hasTail: endsRun,
                  top: isHighlighted ? p.mine.$2 : p.mine.$1,
                  bottom: isHighlighted ? p.mine.$1 : p.mine.$2,
                  glass: p.glass.withValues(alpha: isHighlighted ? 0.95 : 0.68),
                  screen: MediaQuery.sizeOf(context).height,
                  context: context,
                  // Moving the list moves the colours along with it.
                  scroll: Scrollable.maybeOf(context)?.position,
                ),
                child: _content(context),
              ),
      ),
    );
  }

  Widget _content(BuildContext context) {
    final sender = message == null ? null : store.user(message!.senderId);
    final quoteId = message?.replyToId ?? outgoing?.replyToId;
    final image = _imageWidget(context);
    final ink = _ink(context);
    final style = context.text.bodyLarge!.copyWith(height: 1.32, color: ink);
    final meta = _meta(context);

    return IntrinsicWidth(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!_isMine && !chat.isDirect && startsRun)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
              child: Text(
                sender!.displayName,
                style: context.text.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: context.palette.nameOf(sender.colour),
                ),
              ),
            ),
          if (quoteId != null && !_isDeleted)
            _Quote(
              store: store,
              quoted: store.message(chat.id, quoteId),
              isOnColour: _isMine,
              onTap: () => onQuoteTap?.call(quoteId),
            ),
          if (image != null)
            Padding(padding: const EdgeInsets.all(4), child: image),
          Padding(
            padding: EdgeInsets.fromLTRB(14, image == null ? 8 : 3, 12, 8),
            child: _isPlainEmoji
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(_text, style: const TextStyle(fontSize: 46)),
                      meta,
                    ],
                  )
                : Wrap(
                    alignment: WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.end,
                    children: [
                      if (_isDeleted)
                        Text(
                          'Message deleted',
                          style: style.copyWith(fontStyle: FontStyle.italic),
                        )
                      else if (_text.isNotEmpty)
                        Text(_text, style: style),
                      // Padding and not `spacing`: Wrap leaves spacing out
                      // when it reports its width, and the time would never
                      // fit beside the text.
                      Padding(
                        padding: const EdgeInsets.only(left: 10),
                        child: meta,
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _meta(BuildContext context) {
    final time = message?.createdAt ?? outgoing!.createdAt;
    final Tick? tick;
    if (outgoing case final waiting?) {
      tick = waiting.problem == null ? Tick.waiting : Tick.failed;
    } else {
      tick = _isMine && !_isDeleted
          ? tickFor(message!, chat, store.meId)
          : null;
    }
    final isOnColour = _isMine && !_isPlainEmoji;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          message?.editedAt != null && !_isDeleted
              ? 'Edited ${clockTime(context, time)}'
              : clockTime(context, time),
          style: context.text.labelSmall?.copyWith(
            fontSize: 11.5,
            color: isOnColour ? Colors.white : null,
          ),
        ),
        if (tick != null) ...[
          const SizedBox(width: 4),
          Ticks(tick, isOnColour: isOnColour),
        ],
      ],
    );
  }

  Widget? _imageWidget(BuildContext context) {
    final attachment = _attachment;
    final Uint8List? local = outgoing?.image;
    if (attachment == null && local == null) return null;
    final ImageProvider provider = attachment == null
        ? MemoryImage(local!)
        : AttachmentImage(store.api, attachment.id);
    final width = attachment?.width ?? 4;
    final height = attachment?.height ?? 3;
    final well = ColoredBox(color: context.palette.base);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 320, maxHeight: 340),
      child: AspectRatio(
        // The size is known before the picture is, so nothing jumps. Extreme
        // shapes are cropped here and shown whole when opened.
        aspectRatio: (width / height).clamp(0.6, 2.2),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(Corners.bubble - 4),
          child: GestureDetector(
            onTap: isPreview
                ? null
                : () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ImageViewer(
                        image: provider,
                        title: _isMine
                            ? 'You'
                            : store.user(message!.senderId).displayName,
                      ),
                    ),
                  ),
            child: HeroMode(
              enabled: !isPreview,
              child: Hero(
                tag: provider,
                child: Image(
                  image: provider,
                  fit: BoxFit.cover,
                  semanticLabel: _text.isEmpty ? 'Photo' : 'Photo: $_text',
                  frameBuilder: (context, child, frame, _) =>
                      frame == null ? well : child,
                  errorBuilder: (context, _, _) => Stack(
                    fit: StackFit.expand,
                    children: [
                      well,
                      Center(
                        child: Text(
                          'Photo could not load',
                          style: context.text.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Pictures, skin tones, flags and the characters that join them. Written
  /// out, because not every platform's RegExp knows the emoji properties.
  static final _emoji = RegExp(
    '^['
    r'\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{2300}-\u{23FF}\u{2B00}-\u{2BFF}'
    r'\u{203C}\u{2049}\u{2122}\u{2139}\u{3030}\u{303D}\u{3297}\u{3299}'
    r'\u{200D}\u{FE0F}'
    r']+$',
    unicode: true,
  );

  static bool isJustEmoji(String text) =>
      text.isNotEmpty && text.characters.length <= 3 && _emoji.hasMatch(text);
}

/// Sinks a little while held, then hands over to the menu.
class _Pressable extends StatefulWidget {
  const _Pressable({
    required this.child,
    required this.onLongPress,
    required this.onTap,
    required this.onDoubleTap,
  });

  final Widget child;
  final ValueChanged<Rect>? onLongPress;
  final ValueChanged<Rect>? onTap;
  final ValueChanged<Offset>? onDoubleTap;

  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  var _isDown = false;

  Rect get _place {
    final box = context.findRenderObject()! as RenderBox;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  void _setDown(bool value) {
    if (mounted && _isDown != value) setState(() => _isDown = value);
  }

  @override
  Widget build(BuildContext context) {
    final onLongPress = widget.onLongPress;
    final onTap = widget.onTap;
    final onDoubleTap = widget.onDoubleTap;
    return GestureDetector(
      onLongPressDown: onLongPress == null ? null : (_) => _setDown(true),
      onLongPressCancel: () => _setDown(false),
      onLongPressEnd: (_) => _setDown(false),
      onLongPress: onLongPress == null
          ? null
          : () {
              HapticFeedback.mediumImpact();
              _setDown(false);
              onLongPress(_place);
            },
      onSecondaryTap: onLongPress == null ? null : () => onLongPress(_place),
      onTap: onTap == null ? null : () => onTap(_place),
      onDoubleTapDown: onDoubleTap == null
          ? null
          : (details) {
              HapticFeedback.lightImpact();
              onDoubleTap(details.globalPosition);
            },
      onDoubleTap: onDoubleTap == null ? null : () {},
      child: AnimatedScale(
        scale: _isDown ? 0.96 : 1,
        duration: Duration(milliseconds: _isDown ? 380 : 160),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

class _Quote extends StatelessWidget {
  const _Quote({
    required this.store,
    required this.quoted,
    required this.isOnColour,
    required this.onTap,
  });

  final ChatStore store;

  /// Null when it is further back than what is loaded.
  final Message? quoted;
  final bool isOnColour;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final quoted = this.quoted;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.fromLTRB(6, 6, 6, 0),
        padding: const EdgeInsets.fromLTRB(12, 7, 12, 7),
        decoration: BoxDecoration(
          color: isOnColour
              ? Colors.black.withValues(alpha: 0.16)
              : p.accent.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(15),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (quoted != null)
              Text(
                quoted.senderId == store.meId
                    ? 'You'
                    : store.user(quoted.senderId).displayName,
                style: context.text.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: isOnColour ? Colors.white : p.accent,
                ),
              ),
            Text(
              quoted == null ? 'Show earlier message' : summaryOf(quoted),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: context.text.bodySmall?.copyWith(
                color: isOnColour ? Colors.white : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Reactions extends StatelessWidget {
  const _Reactions(this.reactions);

  final Map<String, String> reactions;

  @override
  Widget build(BuildContext context) {
    final counts = <String, int>{};
    for (final emoji in reactions.values) {
      counts[emoji] = (counts[emoji] ?? 0) + 1;
    }
    // Overlaps the bubble's lower edge so it reads as attached to it.
    return Transform.translate(
      offset: const Offset(0, -6),
      child: TweenAnimationBuilder<double>(
        // A changed set of reactions gets its own little bounce.
        key: ValueKey(counts.toString()),
        tween: Tween(begin: 0.4, end: 1),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 380),
        curve: springy,
        builder: (context, scale, child) =>
            Transform.scale(scale: scale, child: child),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 10),
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
          decoration: ShapeDecoration(
            color: context.palette.solid,
            shape: StadiumBorder(
              side: BorderSide(color: context.palette.light(1), width: 1.2),
            ),
          ),
          child: Text(
            [
              for (final MapEntry(:key, :value) in counts.entries)
                value == 1 ? key : '$key $value',
            ].join('  '),
            style: context.text.labelMedium,
          ),
        ),
      ),
    );
  }
}
