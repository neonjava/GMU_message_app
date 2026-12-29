import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'glass.dart';
import 'motion.dart';
import 'wallpaper.dart';

/// A page above the main one: floating back button, title and actions, with
/// the content scrolling underneath them.
class GlassPage extends StatelessWidget {
  const GlassPage({
    super.key,
    required this.body,
    this.title,
    this.actions = const [],
    this.bottom,
    this.fades = true,
  });

  final Widget body;
  final String? title;
  final List<Widget> actions;

  /// Floats above the lower edge.
  final Widget? bottom;

  /// Whether content dissolves under the header.
  final bool fades;

  @override
  Widget build(BuildContext context) => Wallpaper(
    child: Scaffold(
      extendBody: true,
      extendBodyBehindAppBar: true,
      appBar: GlassHeader(
        middle: title == null
            ? null
            : Glass(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 11,
                  ),
                  child: Text(
                    title!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.titleMedium,
                  ),
                ),
              ),
        actions: actions,
      ),
      bottomNavigationBar: bottom == null
          ? null
          : SafeArea(
              minimum: const EdgeInsets.all(16),
              child: Center(heightFactor: 1, child: bottom),
            ),
      body: fades ? EdgeFade(child: body) : body,
    ),
  );
}

class GlassHeader extends StatelessWidget implements PreferredSizeWidget {
  const GlassHeader({
    super.key,
    this.middle,
    this.actions = const [],
    this.hasBack = true,
  });

  final Widget? middle;
  final List<Widget> actions;
  final bool hasBack;

  @override
  Size get preferredSize => const Size.fromHeight(64);

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: NavigationToolbar(
        middleSpacing: 10,
        leading: hasBack && Navigator.of(context).canPop()
            ? Center(
                widthFactor: 1,
                child: GlassButton(
                  label: 'Back',
                  icon: CupertinoIcons.chevron_back,
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              )
            : null,
        middle: middle,
        trailing: actions.isEmpty
            ? null
            : Row(mainAxisSize: MainAxisSize.min, children: actions),
      ),
    ),
  );
}

/// Lets content dissolve where it passes under the floating header, so text
/// never collides with text.
class EdgeFade extends StatelessWidget {
  const EdgeFade({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    if (top == 0) return child;
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (rect) => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: const [Colors.transparent, Colors.black],
        stops: [top * 0.35 / rect.height, (top + 4) / rect.height],
      ).createShader(rect),
      child: child,
    );
  }
}

/// A scrolling page that stays clear of the floating bars and does not grow
/// too wide on a large screen.
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.children, this.maxWidth = 560});

  final List<Widget> children;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => ListView(
    padding:
        const EdgeInsets.fromLTRB(16, 10, 16, 32) +
        MediaQuery.paddingOf(context),
    children: [
      for (final child in children)
        Center(
          // Lets the list recognise rows that changed places.
          key: child.key,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: SizedBox(
              width: double.infinity,
              // The list already made room for the bars.
              child: MediaQuery.removePadding(
                context: context,
                removeTop: true,
                removeBottom: true,
                child: child,
              ),
            ),
          ),
        ),
    ],
  );
}

/// One of the three main pages. Its large title scrolls away and comes back as
/// a small pane of glass, next to buttons that stay.
class MainPage extends StatefulWidget {
  const MainPage({
    super.key,
    required this.title,
    required this.children,
    this.actions = const [],
  });

  final String title;
  final List<Widget> children;
  final List<Widget> actions;

  @override
  State<MainPage> createState() => _MainPageState();
}

class _MainPageState extends State<MainPage>
    with AutomaticKeepAliveClientMixin {
  final _openedAt = DateTime.now();
  var _isCollapsed = false;

  // Swiping to another page and back finds this one as it was.
  @override
  bool get wantKeepAlive => true;

  bool _onScroll(ScrollUpdateNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;
    final isCollapsed = notification.metrics.pixels > 44;
    if (isCollapsed != _isCollapsed) {
      setState(() => _isCollapsed = isCollapsed);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return OpenedAt(_openedAt, child: _content(context));
  }

  Widget _content(BuildContext context) => Stack(
    children: [
      NotificationListener<ScrollUpdateNotification>(
        onNotification: _onScroll,
        child: EdgeFade(
          child: PageBody(
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(
                  6,
                  2,
                  widget.actions.length * 54,
                  14,
                ),
                child: Semantics(
                  header: true,
                  child: Text(widget.title, style: context.text.headlineMedium),
                ),
              ),
              ...widget.children,
            ],
          ),
        ),
      ),
      Positioned(
        top: MediaQuery.paddingOf(context).top + 8,
        left: 16,
        right: 16,
        child: SizedBox(
          height: 46,
          child: NavigationToolbar(
            middle: ExcludeSemantics(
              child: AnimatedScale(
                scale: _isCollapsed ? 1 : 0,
                duration: const Duration(milliseconds: 280),
                curve: _isCollapsed ? springy : Curves.easeInCubic,
                child: Glass(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 10,
                    ),
                    child: Text(widget.title, style: context.text.titleMedium),
                  ),
                ),
              ),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: widget.actions,
            ),
          ),
        ),
      ),
    ],
  );
}
