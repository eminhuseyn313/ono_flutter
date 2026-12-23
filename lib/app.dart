import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'gateways/auth_gateway.dart';
import 'gateways/personal_system_gateway.dart';
import 'gateways/circle_gateway.dart';
import 'providers/circle_provider.dart';
import 'providers/auth_provider.dart';
import 'providers/personal_system_provider.dart';
import 'router.dart';
import 'services/app_shortcuts.dart';
import 'services/brief_generator.dart';
import 'services/calendar_service.dart';
import 'services/health_service.dart';
import 'services/reminder_service.dart';
import 'services/widget_sync.dart';
import 'theme/app_theme.dart';
import 'widgets/desktop_shell.dart';

/// The app, independent of where data lives. `main.dart` wires it to
/// on-device storage; `main_production.dart` to Supabase.
class OnoApp extends StatefulWidget {
  final AuthGateway authGateway;
  final PersonalSystemGateway personalGateway;
  final ReminderService reminders;
  final BriefGenerator? briefGenerator;
  final HealthService? health;
  final WidgetSync? widgets;
  final AppShortcuts shortcuts;
  final CalendarService? calendar;

  /// Partner and circles; offline (nothing shared) when not given.
  final CircleGateway? circles;

  const OnoApp({
    super.key,
    required this.authGateway,
    required this.personalGateway,
    required this.reminders,
    this.briefGenerator,
    this.health,
    this.widgets,
    this.shortcuts = const NoopAppShortcuts(),
    this.calendar,
    this.circles,
  });

  @override
  State<OnoApp> createState() => _OnoAppState();
}

class _OnoAppState extends State<OnoApp> with WidgetsBindingObserver {
  late final AuthProvider _auth;
  late final PersonalSystemProvider _system;
  late final CircleProvider _circles;
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    // Light or dark follows the iPhone's appearance, live.
    WidgetsBinding.instance.addObserver(this);
    _auth = AuthProvider(gateway: widget.authGateway);
    _system = PersonalSystemProvider(
      gateway: widget.personalGateway,
      reminders: widget.reminders,
      briefGenerator: widget.briefGenerator,
      health: widget.health,
      widgets: widget.widgets,
      calendar: widget.calendar,
    );
    _circles = CircleProvider(gateway: widget.circles ?? const OfflineCircleGateway());
    _router = createRouter(_auth);
    HardwareKeyboard.instance.addHandler(_onKey);
    _auth.addListener(_onAuth);
    // Recovery links, expired sessions and sign-outs elsewhere arrive as
    // events; without this they would never reach the app.
    _auth.listenToAuthChanges();
    _auth.init();
    widget.reminders.init(onOpen: _open);
    widget.shortcuts.init(onOpen: _open);
    // Back on the phone or the browser tab: take in what the other
    // device changed meanwhile.
    _lifecycle = AppLifecycleListener(
      onResume: () {
        if (_auth.status == AuthStatus.authenticated) {
          _system.syncNow();
          // Ticks made on the widget or the watch while ONO was away.
          _system.refreshWidget();
        }
      },
      // Leaving the app: tomorrow's wake-up should say what was just
      // planned (priorities, the week's three), not what stood this morning.
      onPause: () {
        if (_auth.status == AuthStatus.authenticated && _system.isCommissioned) {
          _system.resyncReminders();
        }
      },
    );
  }

  late final AppLifecycleListener _lifecycle;

  /// A route from a notification or Home Screen shortcut. On a cold start
  /// sign-in isn't restored yet, so it waits for it.
  String? _pendingRoute;

  void _open(String route) {
    if (_auth.status == AuthStatus.authenticated) {
      _router.push(route);
    } else {
      _pendingRoute = route;
    }
  }

  Future<void> _onAuth() async {
    if (_auth.status == AuthStatus.unauthenticated) {
      _system.signedOut();
      _circles.clear();
      _pendingRoute = null;
    }
    if (_auth.status != AuthStatus.authenticated) return;
    await _system.load(_auth.userId);
    final route = _pendingRoute;
    _pendingRoute = null;
    if (route == null || !_system.isCommissioned) return;
    // Today underneath, so Back from the shortcut's screen lands there.
    _router.go('/home');
    _router.push(route);
  }

  /// Keyboard shortcuts for the Mac app and the web, on any screen: ⌘K
  /// (or Ctrl+K) finds a tool, ⌘1–⌘4 open Today, Program, Log and Me.
  bool _onKey(KeyEvent e) {
    if (e is! KeyDownEvent || !_auth.isAuthenticated) return false;
    final k = HardwareKeyboard.instance;
    if (!k.isMetaPressed && !k.isControlPressed) return false;
    if (e.logicalKey == LogicalKeyboardKey.keyK) {
      _router.push('/tools?focus=1');
      return true;
    }
    // Write a note, or ask ONO, from anywhere (once there's a program).
    if (_system.isCommissioned) {
      if (e.logicalKey == LogicalKeyboardKey.keyN) {
        _router.go('/log?add=note');
        return true;
      }
      if (e.logicalKey == LogicalKeyboardKey.keyJ) {
        _router.push('/ask');
        return true;
      }
    }
    final tabs = {
      LogicalKeyboardKey.digit1: '/home',
      LogicalKeyboardKey.digit2: '/program',
      LogicalKeyboardKey.digit3: '/log',
      LogicalKeyboardKey.digit4: '/profile',
    };
    final tab = tabs[e.logicalKey];
    if (tab == null) return false;
    _router.go(tab);
    return true;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _lifecycle.dispose();
    _auth.removeListener(_onAuth);
    _auth.dispose();
    _system.dispose();
    _circles.dispose();
    HardwareKeyboard.instance.removeHandler(_onKey);
    _router.dispose();
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final dark =
        WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark;
    AppColors.dark = dark;
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: _auth),
        ChangeNotifierProvider<PersonalSystemProvider>.value(value: _system),
        ChangeNotifierProvider<CircleProvider>.value(value: _circles),
      ],
      child: MaterialApp.router(
        title: 'ONO',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: dark ? ThemeMode.dark : ThemeMode.light,
        routerConfig: _router,
        // The iPhone number pad has no Return key: tapping outside a field
        // is the only way to close it.
        builder: (context, child) => GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
          // Screens read AppColors as they build: a new appearance builds
          // them afresh. Status bar icons follow it too.
          child: AnnotatedRegion<SystemUiOverlayStyle>(
            value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
            child: KeyedSubtree(
              key: ValueKey(dark),
              child: DesktopShell(router: _router, child: child ?? const SizedBox()),
            ),
          ),
        ),
      ),
    );
  }
}

/// ONO is laid out for a phone. On a wider window (the web app on a
/// laptop) it keeps a phone-width column in the middle, so cards and
/// sheets don't stretch across the screen.
class PhoneFrame extends StatelessWidget {
  static const maxWidth = 480.0;
  final Widget child;
  const PhoneFrame({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    if (media.size.width <= maxWidth + 40) return child;
    return ColoredBox(
      color: AppColors.background,
      child: Center(
        child: SizedBox(
          width: maxWidth,
          child: MediaQuery(
            data: media.copyWith(size: Size(maxWidth, media.size.height)),
            child: ClipRect(child: child),
          ),
        ),
      ),
    );
  }
}
