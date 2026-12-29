import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gmu_protocol/gmu_protocol.dart';
import 'package:image_picker/image_picker.dart';

import '../data/chat_store.dart';
import '../screens/chat_list.dart';
import '../theme/app_theme.dart';
import '../theme/palettes.dart';
import 'dialogs.dart';
import 'glass.dart';

/// Where messages are written: text, a photo, a reply or an edit.
class Composer extends StatefulWidget {
  const Composer({
    super.key,
    required this.store,
    required this.chatId,
    required this.replyingTo,
    required this.editing,
    required this.onDone,
    required this.onSent,
  });

  final ChatStore store;
  final String chatId;
  final Message? replyingTo;
  final Message? editing;

  /// Ends replying or editing.
  final VoidCallback onDone;

  /// Called with the text that was sent.
  final ValueChanged<String> onSent;

  @override
  State<Composer> createState() => _ComposerState();
}

class _ComposerState extends State<Composer> {
  late final _text = TextEditingController(
    text: widget.store.drafts[widget.chatId],
  );
  late final _focus = FocusNode(onKeyEvent: _onKey);
  Uint8List? _image;

  /// With a real keyboard, Enter sends. On a phone it starts a new line,
  /// because the send button is right next to the thumb.
  static bool get _hasKeyboard =>
      defaultTargetPlatform != TargetPlatform.android &&
      defaultTargetPlatform != TargetPlatform.iOS;

  bool get _canSend => _text.text.trim().isNotEmpty || _image != null;

  @override
  void didUpdateWidget(Composer old) {
    super.didUpdateWidget(old);
    if (widget.editing?.id != old.editing?.id) {
      _text.text =
          widget.editing?.text ?? widget.store.drafts[widget.chatId] ?? '';
    }
    final started =
        (widget.editing != null && old.editing == null) ||
        (widget.replyingTo != null &&
            widget.replyingTo?.id != old.replyingTo?.id);
    if (started) _focus.requestFocus();
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    setState(() {});
    if (widget.editing != null) return;
    widget.store.drafts[widget.chatId] = value;
    if (value.trim().isNotEmpty) widget.store.sendTyping(widget.chatId);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (!_hasKeyboard || event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.escape &&
        (widget.editing != null || widget.replyingTo != null)) {
      widget.onDone();
      return KeyEventResult.handled;
    }
    final isEnter =
        event.logicalKey == LogicalKeyboardKey.enter &&
        !HardwareKeyboard.instance.isShiftPressed;
    // While an input method is composing a word, Enter belongs to it.
    if (!isEnter || _text.value.composing.isValid) {
      return KeyEventResult.ignored;
    }
    unawaited(_submit());
    return KeyEventResult.handled;
  }

  Future<void> _submit() async {
    if (!_canSend) return;
    final text = _text.text;
    if (widget.editing case final message?) {
      final worked = await attempt(
        context,
        () => widget.store.edit(message, text),
      );
      if (worked && mounted) widget.onDone();
      return;
    }
    widget.store.drafts.remove(widget.chatId);
    widget.store.send(
      widget.chatId,
      text,
      replyToId: widget.replyingTo?.id,
      image: _image,
    );
    setState(() {
      _text.clear();
      _image = null;
    });
    widget.onDone();
    widget.onSent(text.trim());
  }

  void _attach() {
    // The camera option only exists where there is a camera app to open.
    if (kIsWeb) {
      unawaited(_pick(ImageSource.gallery));
      return;
    }
    showGlassMenu(context, [
      MenuItem(
        CupertinoIcons.photo_on_rectangle,
        'Choose a photo',
        () => _pick(ImageSource.gallery),
      ),
      MenuItem(
        CupertinoIcons.camera,
        'Take a photo',
        () => _pick(ImageSource.camera),
      ),
    ]);
  }

  Future<void> _pick(ImageSource source) async {
    await attempt(context, () async {
      // Shrinking on the device saves data and is plenty for a phone screen.
      final file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 82,
      );
      final bytes = await file?.readAsBytes();
      if (bytes == null || !mounted) return;
      if (bytes.length > Limits.attachmentBytesMax) {
        throw const ApiError(
          ErrorCode.tooLarge,
          'That photo is too big. Choose one under 5 MB',
        );
      }
      setState(() => _image = bytes);
      _focus.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final subject = widget.editing ?? widget.replyingTo;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (widget.editing == null) ...[
            GlassButton(
              label: 'Add a photo',
              icon: CupertinoIcons.plus,
              size: 50,
              onPressed: _attach,
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Glass(
              radius: 25,
              tint: 0.62,
              child: AnimatedSize(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                alignment: Alignment.bottomCenter,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (subject != null) _context(subject),
                    if (_image case final image?) _preview(image),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _text,
                            focusNode: _focus,
                            autofocus: _hasKeyboard,
                            onChanged: _onChanged,
                            minLines: 1,
                            maxLines: 6,
                            maxLength: Limits.messageMax,
                            textCapitalization: TextCapitalization.sentences,
                            keyboardType: TextInputType.multiline,
                            decoration: InputDecoration(
                              hintText: _image == null
                                  ? 'Message'
                                  : 'Add a caption',
                              counterText: '',
                              isDense: true,
                              filled: false,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              contentPadding: const EdgeInsets.fromLTRB(
                                18,
                                14,
                                8,
                                15,
                              ),
                            ),
                          ),
                        ),
                        _sendButton(p),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Springs into the field once there is something to send.
  Widget _sendButton(Palette p) => AnimatedScale(
    scale: _canSend ? 1 : 0,
    duration: const Duration(milliseconds: 260),
    curve: _canSend ? springy : Curves.easeOut,
    child: Padding(
      padding: const EdgeInsets.all(5),
      child: Tooltip(
        message: widget.editing == null ? 'Send' : 'Save changes',
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: _canSend ? _submit : null,
          child: Ink(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [p.mine.$1, p.mine.$2],
              ),
            ),
            child: Icon(
              widget.editing == null
                  ? CupertinoIcons.arrow_up
                  : CupertinoIcons.checkmark,
              size: 21,
              color: Colors.white,
              semanticLabel: widget.editing == null ? 'Send' : 'Save changes',
            ),
          ),
        ),
      ),
    ),
  );

  Widget _context(Message message) {
    final isEdit = widget.editing != null;
    final name = message.senderId == widget.store.meId
        ? 'yourself'
        : widget.store.user(message.senderId).displayName;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 8, 4, 0),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isEdit ? 'Edit message' : 'Reply to $name',
                  style: context.text.labelMedium?.copyWith(
                    color: context.palette.accent,
                  ),
                ),
                Text(
                  summaryOf(message),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall,
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Cancel',
            onPressed: widget.onDone,
            icon: const Icon(CupertinoIcons.xmark, size: 20),
          ),
        ],
      ),
    );
  }

  Widget _preview(Uint8List image) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
    child: Align(
      alignment: Alignment.centerLeft,
      child: Stack(
        alignment: Alignment.topRight,
        children: [
          ClipRSuperellipse(
            borderRadius: BorderRadius.circular(18),
            child: Image.memory(
              image,
              height: 120,
              semanticLabel: 'Photo to send',
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(4),
            child: IconButton.filledTonal(
              tooltip: 'Remove photo',
              onPressed: () => setState(() => _image = null),
              icon: const Icon(CupertinoIcons.xmark, size: 18),
            ),
          ),
        ],
      ),
    ),
  );
}
