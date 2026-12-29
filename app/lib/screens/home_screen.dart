import 'dart:async';
import 'dart:math';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/gestures.dart' show Drag;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../data/chat_store.dart';
import '../navigation.dart';
import '../theme/app_theme.dart';
import '../widgets/glass.dart';
import '../widgets/panels.dart';
import '../widgets/wallpaper.dart';
import 'chat_list.dart';
import 'chat_screen.dart';
import 'discover_page.dart';
import 'search_screen.dart';
import 'settings_page.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _pages = PageController();

  /// Keeps the pages when the window changes between narrow and wide.
  final _mainKey = GlobalKey();
  var _tab = 0;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () => context.read<ChatStore>().reconnectNow(),
    );
  }

  @override
  void dispose() {
    _pages.dispose();
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final main = Scaffold(
      key: _mainKey,
      extendBody: true,
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Row(
              spacing: 10,
              children: [
                Expanded(
                  child: _TabBar(selected: _tab, pages: _pages),
                ),
                GlassButton(
                  label: 'Search messages',
                  icon: CupertinoIcons.search,
                  size: _TabBar.height,
                  onPressed: () =>
                      openPage<void>(context, const SearchScreen()),
                ),
              ],
            ),
          ),
        ),
      ),
      body: PageView(
        controller: _pages,
        onPageChanged: (tab) {
          HapticFeedback.selectionClick();
          setState(() => _tab = tab);
        },
        children: const [ChatList(), DiscoverPage(), SettingsPage()],
      ),
    );
    return CallbackShortcuts(
      bindings: {
        for (final isMac in [false, true])
          SingleActivator(
            LogicalKeyboardKey.keyK,
            control: !isMac,
            meta: isMac,
          ): () =>
              openPage<void>(context, const SearchScreen()),
      },
      child: Focus(autofocus: true, child: _layout(context, main)),
    );
  }

  Widget _layout(BuildContext context, Widget main) {
    if (!isWide(context)) return Wallpaper(child: main);
    final open = context.watch<OpenChat>().value;
    return Wallpaper(
      child: Row(
        children: [
          SizedBox(width: 390, child: main),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(0, 14, 14, 14),
              child: GlassPanel(
                radius: 32,
                tint: 0.24,
                child: open == null
                    ? const EmptyState(
                        icon: CupertinoIcons.chat_bubble_2,
                        title: 'No chat open',
                        body:
                            'Pick a conversation on the left to read it here.',
                      )
                    : ChatScreen(
                        open.id,
                        key: ValueKey(open),
                        messageId: open.messageId,
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The floating tabs. A drop of brighter glass follows the page as it is
/// swiped, and can itself be dragged to a tab.
class _TabBar extends StatefulWidget {
  const _TabBar({required this.selected, required this.pages});

  static const height = 62.0;

  final int selected;
  final PageController pages;

  @override
  State<_TabBar> createState() => _TabBarState();
}

class _TabBarState extends State<_TabBar> {
  static const _tabs = [
    (CupertinoIcons.chat_bubble_2, CupertinoIcons.chat_bubble_2_fill, 'Chats'),
    (CupertinoIcons.compass, CupertinoIcons.compass_fill, 'Discover'),
    (
      CupertinoIcons.person_crop_circle,
      CupertinoIcons.person_crop_circle_fill,
      'You',
    ),
  ];

  var _isDragging = false;
  Drag? _drag;

  /// Where the drop is, in tabs from the left.
  double get _position {
    final pages = widget.pages;
    final isReady = pages.hasClients && pages.position.hasContentDimensions;
    return (isReady ? pages.page! : widget.selected.toDouble()).clamp(0, 2);
  }

  void _goTo(int tab) => unawaited(
    widget.pages.animateToPage(
      tab,
      duration: const Duration(milliseconds: 460),
      curve: Curves.easeOutQuart,
    ),
  );

  /// Moves the pages as if they were swiped themselves, so they stay where the
  /// finger is, even when it rests between two tabs.
  void _onDrag(DragUpdateDetails details) {
    final pages = widget.pages.position;
    _drag ??= pages.drag(DragStartDetails(), () => _drag = null);
    if (!_isDragging) setState(() => _isDragging = true);
    final tab =
        (details.localPosition.dx / (context.size!.width / _tabs.length) - 0.5)
            .clamp(0.0, _tabs.length - 1.0);
    final distance = pages.pixels - tab * pages.viewportDimension;
    _drag?.update(
      DragUpdateDetails(
        globalPosition: details.globalPosition,
        delta: Offset(distance, 0),
        primaryDelta: distance,
      ),
    );
  }

  void _onDragEnd() {
    _drag?.cancel();
    setState(() => _isDragging = false);
    _goTo(_position.round());
  }

  @override
  Widget build(BuildContext context) {
    final unread = context.select<ChatStore, int>((s) => s.totalUnread);
    final p = context.palette;
    return GestureDetector(
      onHorizontalDragUpdate: _onDrag,
      onHorizontalDragEnd: (_) => _onDragEnd(),
      onHorizontalDragCancel: () {
        if (_isDragging) _onDragEnd();
      },
      child: AnimatedScale(
        scale: _isDragging ? 1.03 : 1,
        duration: const Duration(milliseconds: 260),
        curve: springy,
        child: Glass(
          child: SizedBox(
            height: _TabBar.height,
            child: TweenAnimationBuilder(
              tween: Tween(end: _isDragging ? 2.0 : 5.0),
              duration: const Duration(milliseconds: 200),
              builder: (context, inset, _) {
                _DropClipper clip({required bool isInside}) => _DropClipper(
                  pages: widget.pages,
                  position: () => _position,
                  count: _tabs.length,
                  inset: inset,
                  isInside: isInside,
                );
                // The tabs are drawn twice, in both colours, and meet at the
                // edge of the drop. So a label it half covers stays readable.
                return Stack(
                  children: [
                    ExcludeSemantics(
                      child: ClipPath(
                        clipper: clip(isInside: false),
                        child: _row(context, unread, p.ink),
                      ),
                    ),
                    ExcludeSemantics(
                      child: ClipPath(
                        clipper: clip(isInside: true),
                        child: ColoredBox(
                          color: p.drop,
                          child: _row(context, unread, p.onDrop),
                        ),
                      ),
                    ),
                    // Clips swallow touches, so these are separate.
                    Row(
                      children: [
                        for (final (i, (_, _, label)) in _tabs.indexed)
                          Expanded(
                            child: _button(i, label, i == 0 ? unread : 0),
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _button(int index, String label, int unread) => Semantics(
    button: true,
    selected: index == widget.selected,
    label: unread == 0 ? label : '$label, $unread unread',
    child: InkWell(
      customBorder: const StadiumBorder(),
      // The drop already answers. A second shape around it would be a halo.
      highlightColor: Colors.transparent,
      hoverColor: Colors.transparent,
      onTap: () => _goTo(index),
      child: const SizedBox.expand(),
    ),
  );

  Widget _row(BuildContext context, int unread, Color colour) => Row(
    children: [
      for (final (i, tab) in _tabs.indexed)
        Expanded(child: _tab(context, i, tab, i == 0 ? unread : 0, colour)),
    ],
  );

  Widget _tab(
    BuildContext context,
    int index,
    (IconData, IconData, String) tab,
    int unread,
    Color colour,
  ) {
    final p = context.palette;
    final (icon, filled, label) = tab;
    final isCurrent = index == widget.selected;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Badge(
          isLabelVisible: unread > 0,
          label: Text(unread > 99 ? '99+' : '$unread'),
          backgroundColor: p.unread,
          textColor: Colors.white,
          child: AnimatedScale(
            scale: isCurrent ? 1.1 : 1,
            duration: const Duration(milliseconds: 300),
            curve: springy,
            child: Icon(isCurrent ? filled : icon, size: 25, color: colour),
          ),
        ),
        const SizedBox(height: 1),
        Text(
          label,
          textScaler: MediaQuery.textScalerOf(context)
              .clamp(maxScaleFactor: 1.2),
          style: context.text.labelSmall?.copyWith(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: colour,
          ),
        ),
      ],
    );
  }
}

/// The shape of the drop, or everything around it.
class _DropClipper extends CustomClipper<Path> {
  _DropClipper({
    required PageController pages,
    required this.position,
    required this.count,
    required this.inset,
    required this.isInside,
  }) : super(reclip: pages);

  final ValueGetter<double> position;
  final int count;
  final double inset;
  final bool isInside;

  @override
  Path getClip(Size size) {
    final at = position();
    // Longest halfway between two tabs, like a pulled drop.
    final pull = sin((at % 1) * pi);
    final width = size.width / count;
    final drop = Rect.fromCenter(
      center: Offset((at + 0.5) * width, size.height / 2),
      width: (width - 2 * inset) * (1 + 0.2 * pull),
      height: (size.height - 2 * inset) * (1 - 0.1 * pull),
    );
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(drop, Radius.circular(drop.height)));
    if (isInside) return path;
    return path
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size);
  }

  @override
  bool shouldReclip(_DropClipper old) =>
      old.inset != inset || old.isInside != isInside;
}
