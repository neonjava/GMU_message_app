import 'dart:async';
import 'dart:math';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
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

  void _onDrag(Offset at) {
    setState(() => _isDragging = true);
    final tab = (at.dx / (context.size!.width / _tabs.length) - 0.5).clamp(
      0.0,
      _tabs.length - 1.0,
    );
    widget.pages.jumpTo(tab * widget.pages.position.viewportDimension);
  }

  void _onDragEnd() {
    setState(() => _isDragging = false);
    _goTo(_position.round());
  }

  @override
  Widget build(BuildContext context) {
    final unread = context.select<ChatStore, int>((s) => s.totalUnread);
    return GestureDetector(
      onHorizontalDragUpdate: (details) => _onDrag(details.localPosition),
      onHorizontalDragEnd: (_) => _onDragEnd(),
      onHorizontalDragCancel: () => setState(() => _isDragging = false),
      child: AnimatedScale(
        scale: _isDragging ? 1.03 : 1,
        duration: const Duration(milliseconds: 260),
        curve: springy,
        child: Glass(
          child: SizedBox(
            height: _TabBar.height,
            child: Stack(
              children: [
                AnimatedBuilder(
                  animation: widget.pages,
                  builder: (context, child) {
                    final position = _position;
                    // Longest halfway between two tabs, like a pulled drop.
                    final pull = sin((position % 1) * pi);
                    return Align(
                      alignment: Alignment(position - 1, 0),
                      child: FractionallySizedBox(
                        widthFactor: 1 / _tabs.length,
                        child: Transform.scale(
                          scaleX: 1 + 0.2 * pull,
                          scaleY: 1 - 0.1 * pull,
                          child: child,
                        ),
                      ),
                    );
                  },
                  child: AnimatedPadding(
                    duration: const Duration(milliseconds: 200),
                    padding: EdgeInsets.all(_isDragging ? 2 : 5),
                    child: DecoratedBox(
                      decoration: ShapeDecoration(
                        color: context.palette.drop,
                        shape: StadiumBorder(
                          side: BorderSide(color: context.palette.light(0.7)),
                        ),
                      ),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (final (i, tab) in _tabs.indexed)
                      Expanded(
                        child: AnimatedBuilder(
                          animation: widget.pages,
                          builder: (context, _) =>
                              _tab(context, i, tab, i == 0 ? unread : 0),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _tab(
    BuildContext context,
    int index,
    (IconData, IconData, String) tab,
    int unread,
  ) {
    final p = context.palette;
    final (icon, filled, label) = tab;
    final isCurrent = index == widget.selected;
    // Follows the drop, so that it stays readable while the drop slides by.
    final cover = (1 - (_position - index).abs()).clamp(0.0, 1.0);
    final colour = Color.lerp(p.ink, p.onDrop, cover)!;
    return Semantics(
      button: true,
      selected: index == widget.selected,
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: () => _goTo(index),
        child: Column(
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
        ),
      ),
    );
  }
}
