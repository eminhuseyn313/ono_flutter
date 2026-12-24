import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../theme/app_theme.dart';
import '../widgets/desktop_shell.dart';

/// Shell widget with a floating tab bar (the iOS 26 style): a frosted pill
/// above the content that shrinks to the current tab while you scroll
/// down, and comes back when you scroll up or tap it.
///
/// Tabs: Today · Program · Log · Me.
class MainScreen extends StatefulWidget {
  final Widget child;

  const MainScreen({super.key, required this.child});

  static const tabs = ['/home', '/program', '/log', '/profile'];

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  bool _mini = false;

  int _currentIndex(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;
    final index = MainScreen.tabs.indexWhere((t) => location.startsWith(t));
    return index < 0 ? 0 : index;
  }

  bool _onScroll(UserScrollNotification n) {
    // Only the page's own vertical scrolling counts, not a row of chips.
    if (n.metrics.axis != Axis.vertical || n.depth > 1) return false;
    final mini = switch (n.direction) {
      ScrollDirection.reverse => n.metrics.pixels > 40,
      ScrollDirection.forward => false,
      ScrollDirection.idle => n.metrics.pixels > 40 && _mini,
    };
    if (mini != _mini) setState(() => _mini = mini);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final index = _currentIndex(context);

    // Beside the desktop sidebar the tabs are already on screen.
    if (DesktopScope.of(context)) {
      return Scaffold(
          backgroundColor: AppColors.background, body: widget.child);
    }
    return Scaffold(
      backgroundColor: AppColors.background,
      extendBody: true,
      body: NotificationListener<UserScrollNotification>(
        onNotification: _onScroll,
        child: widget.child,
      ),
      bottomNavigationBar: _FloatingBar(
        currentIndex: index,
        mini: _mini,
        onExpand: () => setState(() => _mini = false),
        onTap: (i) {
          HapticFeedback.selectionClick();
          setState(() => _mini = false);
          context.go(MainScreen.tabs[i]);
        },
      ),
    );
  }
}

class _FloatingBar extends StatelessWidget {
  final int currentIndex;
  final bool mini;
  final VoidCallback onExpand;
  final ValueChanged<int> onTap;

  const _FloatingBar(
      {required this.currentIndex,
      required this.mini,
      required this.onExpand,
      required this.onTap});

  static const _items = [
    (Icons.wb_sunny_outlined, Icons.wb_sunny_rounded, 'Today'),
    (Icons.route_outlined, Icons.route_rounded, 'Program'),
    (Icons.edit_note_outlined, Icons.edit_note_rounded, 'Log'),
    (Icons.person_outline_rounded, Icons.person_rounded, 'Me'),
  ];

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final dark = AppColors.dark;
    // Look A: a solid forest pill (a touch see-through, still frosted).
    final glass = AppColors.forest.withValues(alpha: 0.96);
    final shadow = BoxShadow(
        color: Colors.black.withValues(alpha: dark ? 0.4 : 0.12),
        blurRadius: 30,
        offset: const Offset(0, 8));
    Widget frosted(Widget child, double radius) => DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            boxShadow: [shadow],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: Container(
                decoration: BoxDecoration(
                  color: glass,
                  borderRadius: BorderRadius.circular(radius),
                  border: Border.all(
                      color:
                          Colors.white.withValues(alpha: dark ? 0.10 : 0.06)),
                ),
                child: child,
              ),
            ),
          ),
        );
    final current = _items[currentIndex];
    // A band in the page colour under the bar, so list rows fade out above
    // it instead of running under the pill.
    final page = AppColors.background;
    // It takes no taps: the page beside the mini pill stays usable.
    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              key: const Key('tabs-band'),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    page.withValues(alpha: 0),
                    page.withValues(alpha: 0.92),
                    page
                  ],
                  stops: const [0, 0.45, 1],
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(16, 18, 16, bottom > 0 ? bottom : 12),
          child: AnimatedSwitcher(
            duration: Duration(milliseconds: still ? 0 : 220),
            switchInCurve: Curves.easeOut,
            switchOutCurve: Curves.easeIn,
            // Only the incoming bar is laid out: the full bar and the mini
            // pill never show at once, half-faded over the page.
            layoutBuilder: (cur, prev) => Stack(
              alignment: Alignment.bottomLeft,
              children: [if (cur != null) cur],
            ),
            child: mini
                ? Align(
                    key: const ValueKey('mini'),
                    alignment: Alignment.bottomLeft,
                    heightFactor: 1,
                    child: Semantics(
                      button: true,
                      label: '${current.$3}. Show the tabs',
                      excludeSemantics: true,
                      child: frosted(
                        InkWell(
                          key: const Key('tabs-mini'),
                          borderRadius: BorderRadius.circular(24),
                          onTap: onExpand,
                          child: SizedBox(
                            height: 48,
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 18),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(current.$2,
                                      size: 20, color: AppColors.lime),
                                  const SizedBox(width: 8),
                                  Text(current.$3,
                                      style:
                                          AppText.small(color: AppColors.lime)
                                              .copyWith(
                                                  fontWeight: FontWeight.w700)),
                                ],
                              ),
                            ),
                          ),
                        ),
                        24,
                      ),
                    ),
                  )
                : frosted(
                    SizedBox(
                      key: const ValueKey('full'),
                      height: 62,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Row(
                          children: [
                            for (var i = 0; i < _items.length; i++)
                              Expanded(
                                child: _NavItem(
                                  icon: _items[i].$1,
                                  activeIcon: _items[i].$2,
                                  label: _items[i].$3,
                                  isActive: currentIndex == i,
                                  onTap: () => onTap(i),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    31,
                  ),
          ),
        ),
      ],
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool isActive;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = isActive ? AppColors.onLime : AppColors.onForestMuted;
    return Semantics(
      button: true,
      selected: isActive,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Center(
          child: AnimatedContainer(
            duration: Duration(
                milliseconds:
                    (MediaQuery.maybeDisableAnimationsOf(context) ?? false)
                        ? 0
                        : 200),
            height: 48,
            constraints: const BoxConstraints(minWidth: 72),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: isActive ? AppColors.lime : Colors.transparent,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(isActive ? activeIcon : icon, color: color, size: 20),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: AppText.small(color: color).copyWith(
                      fontSize: 11,
                      fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
