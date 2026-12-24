import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'inbox_screen.dart';

import '../data/emin_personal_content.dart';
import '../data/emin_system.dart';
import '../models/personal_system.dart';
import '../providers/auth_provider.dart';
import '../providers/personal_system_provider.dart';
import '../services/device_focus.dart';
import '../theme/app_theme.dart';
import '../widgets/ono_charts.dart';
import '../widgets/ono_ui.dart';
import 'goals_screen.dart' show GoalTile;
import '../time.dart';

/// TODAY — changes with the time of day: ritual first in the morning,
/// tools for pressure moments at work, closing the day in the evening,
/// the report on Sunday. Yesterday stays editable.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

enum _Mode { morning, work, dayOff, evening, sunday }

class _HomeScreenState extends State<HomeScreen> {
  Timer? _clock;
  DateTime _now = timeNow();
  bool _yesterday = false;
  int? _listTab;
  int _lastScore = -1;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() => _now = timeNow());
      _readFocus();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    focusBridge.listen((f) {
      if (mounted) setState(() => _focus = f);
    });
  }

  /// The part of the day the iPhone's Focus says it is, if one is set up
  /// with ONO's filter (null otherwise).
  DeviceFocus? _focus;

  Future<void> _readFocus() async {
    final f = await focusBridge.current();
    if (mounted && f != _focus) setState(() => _focus = f);
  }

  Future<void> _load() async {
    final system = context.read<PersonalSystemProvider>();
    await system.load(context.read<AuthProvider>().userId);
    if (mounted && !system.isCommissioned) context.go('/start');
    // Opt-in usage counts: today counts as opened; last week goes once.
    system.noteOpened();
    unawaited(system.maybeSendUsage());
    await system.syncHealth();
    await system.syncCalendar();
    await system.refreshWidget();
    await _readFocus();
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  _Mode get _mode {
    final m = _now.hour * 60 + _now.minute;
    // Sunday afternoon is for the report; once it's sent, the evening
    // (shutdown, ticking the three) is back.
    final system = context.read<PersonalSystemProvider>();
    if (_now.weekday == DateTime.sunday &&
        m >= 16 * 60 &&
        system.weekWorthReviewing(_now) &&
        system.reportForWeek(_now) == null) {
      return _Mode.sunday;
    }
    // After midnight it is still the evening before, not morning.
    if (_now.hour < PersonalSystemProvider.dayEndsAt) return _Mode.evening;
    // A Focus set up with ONO's filter says which part of the day it is.
    switch (_focus) {
      case DeviceFocus.work:
        return _Mode.work;
      case DeviceFocus.personal:
        return m < 18 * 60 ? _Mode.dayOff : _Mode.evening;
      case DeviceFocus.winddown:
        return _Mode.evening;
      case null:
        break;
    }
    if (m < 10 * 60 + 30) return _Mode.morning;
    if (m < 18 * 60) return system.isWorkDay(_now) ? _Mode.work : _Mode.dayOff;
    return _Mode.evening;
  }

  String get _greeting => switch (_mode) {
        _Mode.morning => 'Good morning, ${activeProfile.firstName}.',
        _Mode.work => 'Stay deliberate, ${activeProfile.firstName}.',
        _Mode.dayOff => 'A day off, ${activeProfile.firstName}.',
        _Mode.evening => 'Good evening, ${activeProfile.firstName}.',
        _Mode.sunday => 'Sunday, ${activeProfile.firstName}. Review the week.',
      };

  void _celebrate(PersonalSystemProvider system, DateTime date) {
    final score = system.scoreFor(date);
    final total = system.itemIdsOn(date).length;
    final target = system.targetFor(date);
    if (_lastScore >= 0 && score > _lastScore) {
      if (score == total) {
        HapticFeedback.heavyImpact();
        _showHeld(context, score: score, total: total, target: target);
      } else if (score == target) {
        HapticFeedback.heavyImpact();
        _showHeld(context, score: score, total: total, target: target);
      }
    }
    _lastScore = score;
  }

  @override
  Widget build(BuildContext context) {
    final system = context.watch<PersonalSystemProvider>();
    if (!system.isLoaded || !system.isCommissioned) {
      return Scaffold(
        backgroundColor: AppColors.background,
        body: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }

    // Before 04:00 it is still the night before: the dial, the list and
    // the prompts judge the day being lived, not the one just begun.
    final today = _now.hour < PersonalSystemProvider.dayEndsAt
        ? dayOnly(_now).minusDays(1)
        : dayOnly(_now);
    final date = _yesterday ? today.minusDays(1) : today;
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _celebrate(system, date));

    final bottom = MediaQuery.of(context).padding.bottom;
    final brief = system.briefForWeek(today);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: TopScrim(
        builder: (heroKey) => RefreshIndicator(
          color: AppColors.accent,
          backgroundColor: AppColors.card,
          onRefresh: () async {
            setState(() => _now = timeNow());
            final system = context.read<PersonalSystemProvider>();
            await system.syncHealth();
            await system.syncCalendar();
          },
          child: ListView(
            padding: EdgeInsets.only(bottom: bottom + 110),
            children: [
              // Look A: the forest block — the day, the ring and the chips.
              KeyedSubtree(
               key: heroKey,
               child: ForestBlock(
                key: const Key('today-forest'),
                children: [
                  _Header(
                    now: _now,
                    system: system,
                    greeting: _greeting,
                    onDark: true,
                  ),
                  const SizedBox(height: 12),
                  _DateSwitch(
                    yesterday: _yesterday,
                    onDark: true,
                    onChanged: (v) => setState(() {
                      _yesterday = v;
                      _listTab = null;
                      _lastScore = -1;
                    }),
                  ),
                  const SizedBox(height: 16),
                  _TodayRing(date: date, yesterday: _yesterday, onDark: true),
                  const SizedBox(height: 16),
                  _TodayList(
                    key: ValueKey('chips-${dateKey(date)}'),
                    date: date,
                    review: _now.hour >= 18 || _yesterday,
                    chosen: _listTab,
                    onTab: (i) => setState(() => _listTab = i),
                    chips: true,
                  ),
                ],
              )),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                    AppSpace.gutter, 16, AppSpace.gutter, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
              if (!system.hasStarted) ...[
                _CountdownCard(days: system.daysUntilStart),
                const SizedBox(height: 12),
              ],
              // "Welcome back" explains a minimum day; once the day holds
              // it would only contradict the numbers above it.
              if (system.hasStarted &&
                  (system.hardDayOn(date) != null ||
                      (system.isReentryDay(date) &&
                          system.scoreFor(date) < system.targetFor(date)))) ...[
                _HardDayCard(date: date),
                const SizedBox(height: 10),
              ],
              _TodayList(
                key: ValueKey('list-${dateKey(date)}'),
                date: date,
                review: _now.hour >= 18 || _yesterday,
                chosen: _listTab,
                onTab: (i) => setState(() => _listTab = i),
                chips: false,
              ),
              if (!_yesterday && system.hasStarted) ...[
                const SizedBox(height: 12),
                _NowCard(day: today, now: _now),
              ],
              if (system.hasStarted) ...[
                const SizedBox(height: 16),
                if (!_yesterday) ...[
                  if (system.freshStartFor(today) case final fs?
                      when !system.isDone(fs.key)) ...[
                    _FreshStartCard(fs: fs),
                    const SizedBox(height: 12),
                  ],
                  // Coming back after a miss is the win worth marking.
                  if (system.isComebackDay(today) &&
                      !system.isDone('comeback:${dateKey(today)}')) ...[
                    _ComebackCard(day: today),
                    const SizedBox(height: 12),
                  ],
                  _ModeCard(mode: _mode, now: _now),
                  _CheckinCard(now: _now),
                ],
              ],
              if (!_yesterday && system.hasStarted && system.isRecoveryDay) ...[
                const SizedBox(height: 12),
                _RecoveryCard(
                    yesterdayScore: system.scoreFor(today.minusDays(1)),
                    streak: system.streak,
                    onFillYesterday: () => setState(() {
                          _yesterday = true;
                          _lastScore = -1;
                        })),
              ],
              if (!_yesterday && system.isRestDay(today)) ...[
                const SizedBox(height: 12),
                _RestCard(day: today),
              ],
              if (!_yesterday && system.hasStarted) _Prompts(now: _now),
              if (system.hasStarted) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _Pill(
                        key: const Key('today-ask'),
                        label: 'Ask ONO',
                        onTap: () => context.push('/ask'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _Pill(
                        key: const Key('today-hard-day'),
                        label: 'Hard day',
                        onTap: () => showHardDaySheet(context, date),
                      ),
                    ),
                  ],
                ),
              ],
              if (!_yesterday && system.hasStarted)
                Center(
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    children: [
                      TextButton.icon(
                        onPressed: () => context.push('/need'),
                        icon: const Icon(Icons.support_rounded, size: 18),
                        label: const Text('What do you need right now?'),
                      ),
                      TextButton.icon(
                        key: const Key('today-plan-day'),
                        onPressed: () => context.push('/plan-day'),
                        icon: const Icon(Icons.view_timeline_outlined, size: 18),
                        label: Text(switch (system.nextBlock(timeNow())) {
                          final b? => 'Next: ${DayBlock.clock(b.start)} ${b.title.length > 24 ? '${b.title.substring(0, 23)}…' : b.title}',
                          null => 'Plan the day',
                        }),
                      ),
                    ],
                  ),
                ),
              // 5A: every section below the actions is a tile with its
              // name and one number; a tap opens the section in full.
              if (system.hasStarted) ...[
                // A new brief stays in view until it has been opened once.
                if (!_yesterday &&
                    brief != null &&
                    !_planOpen(system) &&
                    !system.isDone('brief:seen:${brief.id}')) ...[
                  const SizedBox(height: 12),
                  _BriefCard(brief: brief),
                ],
                // "Your plan", as it was: folded to one line, or open in full.
                if (!_yesterday) ...[
                  _PlanToggle(now: _now),
                  if (_planOpen(system)) ...[
                    const _GoalsCard(),
                    _GrowthCard(now: _now),
                    _WeekCard(now: _now),
                    _MeetingsCard(now: _now),
                    if (brief != null) ...[
                      const SizedBox(height: 12),
                      _BriefCard(brief: brief),
                    ],
                    const SectionHeader('Today\'s inputs'),
                    if (system.isBuiltInPerson)
                      _InputsStrip(date: today, month: system.programMonth)
                    else
                      _GeneralInputs(date: today),
                    if (system.isBuiltInPerson) ...[
                      const SectionHeader('Body'),
                      _BodyCard(date: today),
                    ],
                    const SectionHeader('Carry this'),
                    if (system.isBuiltInPerson)
                      _CoachNote(day: system.programDay)
                    else
                      const _QuestionCard(),
                  ],
                ],
                _LaterToday(
                  // The folded plan line already names the next step.
                  next: _yesterday || !_planOpen(system)
                      ? null
                      : _planNext(system, _now),
                  tiles: _sectionTiles(system, date, today, brief),
                ),
              ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

void _showHeld(BuildContext context,
    {required int score, required int total, required int target}) {
  final perfect = score >= total;
  showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'held',
    barrierColor: Colors.black.withValues(alpha: 0.7),
    transitionDuration: const Duration(milliseconds: 260),
    pageBuilder: (ctx, _, __) {
      Future.delayed(const Duration(milliseconds: 1500), () {
        if (ctx.mounted && Navigator.of(ctx).canPop()) Navigator.of(ctx).pop();
      });
      return Center(
        child: Material(
          color: Colors.transparent,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ScoreRing(
                progress:
                    total == 0 ? 1 : (score / total).clamp(0, 1).toDouble(),
                size: 140,
                stroke: 12,
                center: Text('$score',
                    style: AppText.serif(size: 54, color: AppColors.accent)),
              ),
              const SizedBox(height: 20),
              Text(perfect ? 'All $total.' : 'Day held.',
                  style: AppText.display()),
              const SizedBox(height: 6),
              Text(
                  perfect
                      ? 'Not performing. Building.'
                      : '$target of $total — the streak is safe.',
                  style: AppText.body()),
            ],
          ),
        ),
      );
    },
    transitionBuilder: (_, a, __, child) => FadeTransition(
      opacity: a,
      child: ScaleTransition(
          scale: Tween(begin: 0.92, end: 1.0)
              .animate(CurvedAnimation(parent: a, curve: Curves.easeOutBack)),
          child: child),
    ),
  );
}

class _Header extends StatelessWidget {
  final DateTime now;
  final PersonalSystemProvider system;
  final String greeting;
  /// Drawn on the forest block: white text, lime accents.
  final bool onDark;

  const _Header(
      {required this.now,
      required this.system,
      required this.greeting,
      this.onDark = false});

  @override
  Widget build(BuildContext context) {
    final day = system.hasStarted
        ? system.programComplete
            ? 'Program complete'
            : 'Day ${system.programDay} · ${system.phase.name}'
        : 'Starts in ${system.daysUntilStart}d';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                  '${weekdayName(now.weekday).substring(0, 3)} ${shortDate(now)} · $day',
                  style: AppText.small(
                      color: onDark ? AppColors.onForestMuted : AppColors.grey)),
            ),
            InboxBell(color: onDark ? AppColors.onForest : null),
            const SizedBox(width: 6),
            // The streak badge shows while there is a streak; a lost one
            // isn't kept on screen as a grey zero.
            if (system.streak > 0)
              GestureDetector(
                onTap: () => context.go('/profile'),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: onDark
                        ? Colors.white.withValues(alpha: 0.12)
                        : AppColors.card,
                    borderRadius: BorderRadius.circular(20),
                    border: onDark ? null : Border.all(color: AppColors.divider),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.local_fire_department_rounded,
                          size: 15,
                          color: onDark ? AppColors.lime : AppColors.accent),
                      const SizedBox(width: 4),
                      Text('${system.streak}',
                          style: AppText.small(
                                  color: onDark
                                      ? AppColors.onForest
                                      : AppColors.white)
                              .copyWith(fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(greeting,
            style: AppText.title(color: onDark ? AppColors.onForest : null)),
      ],
    );
  }
}

/// The one thing to do now: the first open one of today's three, else
/// an open item for this time of day, else what Ask ONO's "now" says. One
/// tap marks it done; Focus starts a deep-work block on it.
class _NowCard extends StatelessWidget {
  final DateTime day;
  final DateTime now;
  const _NowCard({required this.day, required this.now});

  @override
  Widget build(BuildContext context) {
    final system = context.watch<PersonalSystemProvider>();
    final pr = system.prioritiesFor(day);
    final i = [
      for (var k = 0; k < 3; k++)
        if (pr[k].trim().isNotEmpty && !system.priorityDone(day, k)) k
    ].firstOrNull;
    final String title;
    final String why;
    VoidCallback? done;
    String? route;
    if (i != null) {
      title = pr[i].trim();
      why = 'First of today\'s three';
      done = () {
        HapticFeedback.mediumImpact();
        system.togglePriority(day, i);
      };
    } else {
      final a = system.ask('now', now);
      title = a.lines.isEmpty ? a.title : a.lines.first;
      why = a.lines.length > 1 ? a.lines[1] : a.title;
      final when = now.hour < 11 ? 'morning' : now.hour < 17 ? 'day' : 'evening';
      final open = [
        for (final n in system.itemsOn(day))
          if (!system.isChecked(day, n.id)) n
      ];
      final item = open.where((n) => n.when == when).firstOrNull ?? open.firstOrNull;
      if (item != null && item.title == title) {
        done = () {
          HapticFeedback.mediumImpact();
          system.toggleCheck(day, item.id);
        };
        route = item.route;
      } else if (a.actions.isNotEmpty && a.actions.first.$2 != '/home') {
        route = a.actions.first.$2;
      }
    }
    // Today B: a soft card under the list, the next thing and one tap.
    final eyebrow = i != null ? 'NEXT OF TODAY\'S THREE' : 'NOW';
    // Look A: solid forest, the whole sentence (up to two lines), then
    // the actions on their own row so they never squeeze the text.
    return Container(
      key: const ValueKey('today-now'),
      padding: const EdgeInsets.fromLTRB(18, 14, 10, 10),
      decoration: BoxDecoration(
        color: AppColors.forest,
        borderRadius: BorderRadius.circular(AppSpace.radius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(eyebrow, style: AppText.eyebrow(color: AppColors.lime)),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Text(title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppText.heading(color: AppColors.onForest)),
          ),
          if (i == null && why.isNotEmpty && why != title)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(why,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.small(color: AppColors.onForestMuted)),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              FilledButton(
                key: const Key('today-now-focus'),
                onPressed: () => context.push('/focus'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.onForest,
                  foregroundColor: AppColors.onLime,
                  minimumSize: const Size(64, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  shape: const StadiumBorder(),
                ),
                child: Text('Start',
                    style: AppText.small(color: AppColors.onLime)
                        .copyWith(fontWeight: FontWeight.w800, fontSize: 14)),
              ),
              if (route != null)
                TextButton(
                  key: const Key('today-now-open'),
                  onPressed: () => context.push(route!),
                  style: TextButton.styleFrom(
                      foregroundColor: AppColors.onForest,
                      minimumSize: const Size(44, 44)),
                  child: const Text('Open'),
                ),
              const Spacer(),
              if (done != null)
                IconButton(
                  key: const Key('today-now-done'),
                  tooltip: 'Done',
                  onPressed: done,
                  icon: Icon(Icons.check_circle_outline_rounded,
                      color: AppColors.lime),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DateSwitch extends StatelessWidget {
  final bool yesterday;
  final ValueChanged<bool> onChanged;
  final bool onDark;

  const _DateSwitch(
      {required this.yesterday, required this.onChanged, this.onDark = false});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final y in [true, false])
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: onDark
                ? ForestChip(
                    label: y ? 'Yesterday' : 'Today',
                    selected: yesterday == y,
                    onTap: () => onChanged(y))
                : ChoiceChip(
                    label: Text(y ? 'Yesterday' : 'Today'),
                    selected: yesterday == y,
                    showCheckmark: false,
                    selectedColor: AppColors.cardLight,
                    side: BorderSide(
                        color: yesterday == y
                            ? AppColors.greyLight
                            : AppColors.divider),
                    labelStyle: AppText.small(
                            color: yesterday == y
                                ? AppColors.white
                                : AppColors.grey)
                        .copyWith(fontWeight: FontWeight.w700),
                    onSelected: (_) => onChanged(y),
                  ),
          ),
        if (yesterday)
          Expanded(
            child: Text(
                context.read<PersonalSystemProvider>().isBuiltInPerson
                    ? 'Fill in what you missed — bed, protein, Feynman.'
                    : 'Fill in what you missed yesterday.',
                style: AppText.small(
                        color: onDark ? AppColors.onForestMuted : null)
                    .copyWith(fontSize: 11.5)),
          ),
      ],
    );
  }
}

/// The next unticked item for this part of the day, for a plan without a
/// built-in schedule.
({String eyebrow, String title}) _nextUp(
    PersonalSystemProvider system, DateTime date) {
  final h = timeNow().hour;
  final part = h < 12 ? 'morning' : (h < 18 ? 'day' : 'evening');
  final open = [
    for (final n in system.itemsOn(date))
      if (!system.isChecked(date, n.id)) n
  ];
  final now = open.where((n) => n.when == part).firstOrNull;
  final next = now ?? open.firstOrNull;
  final block = system.personalBlockAt(timeNow());
  // The label follows the item: one meant for later in the day is "next",
  // not "this morning".
  final when = now != null ? part : next?.when;
  return (
    eyebrow: block != null && now != null
        ? '${block.title.toUpperCase()} · NOW'
        : now == null
            ? 'NEXT'
            : switch (when) {
                'morning' => 'THIS MORNING',
                'day' => 'TODAY',
                _ => 'THIS EVENING'
              },
    title: next?.title ?? 'All done for today',
  );
}

class _DialCenter extends StatelessWidget {
  final DateTime now;
  final int score;
  final int total;
  final int target;

  /// Without a built-in schedule: what's next on their own list.
  final ({String eyebrow, String title})? label;
  const _DialCenter(
      {required this.now,
      required this.score,
      required this.total,
      required this.target,
      this.label});

  @override
  Widget build(BuildContext context) {
    final block = PersonalSystemProvider.blockAt(
            context.watch<PersonalSystemProvider>().scheduleFor(now), now) ??
        currentBlock(now);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // The top line is the widest point near the arc: keep it narrow.
        LayoutBuilder(
          builder: (_, c) => ConstrainedBox(
            constraints: BoxConstraints(maxWidth: c.maxWidth * 0.7),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label?.eyebrow ?? 'NOW · SINCE ${block.timeLabel}',
                  maxLines: 1,
                  style: AppText.eyebrow(color: AppColors.accent)),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(label?.title ?? block.title,
            textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.heading()),
        const SizedBox(height: 6),
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text('$score',
                style: AppText.serif(
                    size: 52,
                    color:
                        score >= target ? AppColors.accent : AppColors.white)),
            Text('/$total', style: AppText.small()),
          ],
        ),
        Text(
            score >= target
                ? 'Today counts'
                : '${target - score} more and today counts',
            style: AppText.small().copyWith(fontSize: 11.5)),
      ],
    );
  }
}

class _CountdownCard extends StatelessWidget {
  final int days;
  const _CountdownCard({required this.days});

  @override
  Widget build(BuildContext context) {
    final builtIn = context.read<PersonalSystemProvider>().isBuiltInPerson;
    return OnoCard(
      color: AppColors.navy,
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('DAY 1 IN $days ${days == 1 ? 'DAY' : 'DAYS'}',
              style: AppText.eyebrow(color: AppColors.accent)),
          const SizedBox(height: 10),
          Text('Use the runway.', style: AppText.title()),
          const SizedBox(height: 8),
          Text(
              builtIn
                  ? 'Book the bloodwork, order the navy merino, fill the Evidence Archive, and read the manifesto each morning so Day 1 isn\'t the first time.'
                  : 'Try your daily items once before they count, set your first goal, and write down what you\'ve already built, so Day 1 isn\'t the first time.',
              style: AppText.body()),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: builtIn
                    ? GhostButton('Bloodwork',
                        icon: Icons.bloodtype_outlined,
                        onPressed: () => context.go('/program?tab=2'))
                    : GhostButton('Goals',
                        icon: Icons.flag_circle_outlined,
                        onPressed: () => context.push('/goals')),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: GhostButton('Evidence',
                    icon: Icons.inventory_2_outlined,
                    onPressed: () => context.push('/evidence')),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// What this moment asks for.
class _ModeCard extends StatelessWidget {
  final _Mode mode;
  final DateTime now;
  const _ModeCard({required this.mode, required this.now});

  @override
  Widget build(BuildContext context) {
    final system = context.watch<PersonalSystemProvider>();
    // After midnight the evening card belongs to the day just ended.
    final today = mode == _Mode.evening && now.hour < PersonalSystemProvider.dayEndsAt
        ? system.logicalToday
        : dayOnly(now);
    if (!system.isBuiltInPerson) return _general(context, system, today);
    switch (mode) {
      case _Mode.morning:
        final ritualDone = system.logsOn(today, 'ritual').isNotEmpty;
        if (now.weekday == DateTime.monday && !ritualDone) {
          return _action(
            context,
            eyebrow: 'Monday',
            title: 'Ritual, then your evidence',
            body:
                'Five minutes of ritual, then read the ${system.evidenceCount} items of proof before the first meeting.',
            cta: 'Start the ritual',
            route: '/ritual-flow/ritual_morning_default',
          );
        }
        if (ritualDone && !system.isWorkDay(today)) return _dayOff(context);
        return ritualDone
            ? _action(
                context,
                eyebrow: 'Morning',
                title: 'Desk at 07:45 — domain scan',
                body:
                    '${domainScanFor(now).title}: ${domainScanFor(now).detail}. 15 minutes, one insight saved.',
                cta: 'Start the scan',
                route: '/tool/scan',
              )
            : _action(
                context,
                eyebrow: 'Morning ritual · 5 min',
                title: 'Water. Manifesto. Three priorities. Sigh. Statement.',
                body: activeProfile.identityStatement,
                cta: 'Start the ritual',
                route: '/ritual-flow/ritual_morning_default',
              );
      case _Mode.work:
        return OnoCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('BEFORE THE NEXT HARD MOMENT', style: AppText.eyebrow()),
              const SizedBox(height: 12),
              Row(
                children: [
                  _tool(context, Icons.air_rounded, 'Sigh', '/tool/sigh',
                      AppColors.mind),
                  _tool(context, Icons.layers_rounded, '6Q prep', '/tool/sixq',
                      AppColors.skill),
                  _tool(context, Icons.vertical_align_top_rounded, 'BLUF',
                      '/tool/bluf', AppColors.skill),
                  _tool(context, Icons.pause_circle_outline_rounded, 'Pause',
                      '/tool/pause', AppColors.social),
                ],
              ),
            ],
          ),
        );
      case _Mode.dayOff:
        return _dayOff(context);
      case _Mode.evening:
        final gym = system.gymDayOn(today);
        if (gym != null &&
            !system.gymDone(today) &&
            now.hour >= PersonalSystemProvider.dayEndsAt &&
            now.hour < 21) {
          return _action(
            context,
            eyebrow: '19:00 · Day ${gym.letter}',
            title: '${gym.name} — ${gym.exercises.length} exercises',
            body: 'Face pulls 3×15 never skipped. Zone 2 cooldown 15 min.',
            cta: 'Start session',
            route: '/gym',
          );
        }
        if (system.shutdownFor(today) == null) {
          final open = system.carryOverFrom(today).length;
          return _action(
            context,
            eyebrow: '21:30 · Shutdown',
            title: 'Close the day in three minutes',
            body: open == 0
                ? 'Write tomorrow\'s three and empty your head. Tomorrow on paper means faster sleep tonight.'
                : '$open of today\'s three still open — they carry over. Write tomorrow\'s three, then let the day go.',
            cta: 'Start shutdown',
            route: '/shutdown',
          );
        }
        final tomorrow = today.plusDays(1);
        return _action(
          context,
          eyebrow: '22:00 · Close the day',
          title: 'Tomorrow: ${outfitFor(tomorrow).occasion}',
          body:
              '${outfitFor(tomorrow).formula}. Lay it out, phone outside the bedroom, nasal strip, lights out 22:30.',
          cta: 'Log a win from today',
          route: '/log?add=win',
        );
      case _Mode.sunday:
        final done = system.reportForWeek(now) != null;
        return _action(
          context,
          eyebrow: 'Sunday report',
          title: done ? 'Report sent — read your brief' : 'Five answers',
          body: done
              ? 'Next week\'s plan is pinned to Today from Monday.'
              : system.isBuiltInPerson
                  ? 'Daily 10 average and gym count fill themselves. Your brief for next week comes back immediately.'
                  : 'Your daily average fills itself. A short plan for next week comes back straight away.',
          cta: done ? 'Open the brief' : 'Write the report',
          route: '/weekly-coaching',
        );
    }
  }

  /// The same moments for someone with their own plan: no built-in
  /// schedule, ritual or training plan.
  Widget _general(
      BuildContext context, PersonalSystemProvider system, DateTime today) {
    switch (mode) {
      case _Mode.morning:
        if (system.checkinFor(today) == null) {
          return _action(context,
              eyebrow: 'Morning',
              title: 'How are you this morning?',
              body:
                  'Thirty seconds: energy, mood, sleep. It shapes what today should ask of you.',
              cta: 'Check in',
              route: '/checkin');
        }
        final next = system.dailyItems
            .where((n) => n.when == 'morning' && !system.isChecked(today, n.id))
            .firstOrNull;
        if (next == null) {
          // What last night's shutdown decided comes back in the morning.
          final first = system.prioritiesFor(today)
              .where((p) => p.trim().isNotEmpty)
              .firstOrNull;
          final open = (system.shutdownFor(today.minusDays(1))?.str('open') ?? '').trim();
          if (first != null) {
            return _action(context,
                eyebrow: 'Last night you decided',
                title: first,
                body: open.isEmpty
                    ? 'Do it before the day decides for you.'
                    : 'Also on your mind last night: ${open.length > 90 ? '${open.substring(0, 89)}…' : open}',
                cta: 'Start a focus block',
                route: '/focus');
          }
          if (system.weekOutcomeScore(today).$2 > 0) {
            return _action(context,
                eyebrow: 'Morning',
                title: 'What must be true by tonight?',
                body: 'Write today\'s three below — each one moving the week\'s three.',
                cta: 'See the week',
                route: '/week');
          }
        }
        return _action(context,
            eyebrow: 'Morning',
            title: next == null ? 'Set the week\'s three' : next.title,
            body: next == null
                ? 'Three outcomes that would make this week a win; today\'s priorities below serve them.'
                : system.cueFor(next.id).isEmpty
                    ? 'The first thing on your list this morning.'
                    : system.cueFor(next.id),
            cta: next == null
                ? 'Plan the week'
                : next.route == null
                    ? 'See your daily items'
                    : 'Start it',
            route: next == null ? '/week' : next.route ?? '/daily');
      case _Mode.work:
        return OnoCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('WHEN IT GETS HARD', style: AppText.eyebrow()),
              const SizedBox(height: 12),
              Row(
                children: [
                  _tool(context, Icons.air_rounded, 'Breathe', '/tool/sigh',
                      AppColors.mind),
                  _tool(context, Icons.center_focus_strong_rounded, 'Focus',
                      '/focus', AppColors.skill),
                  _tool(context, Icons.pause_circle_outline_rounded, 'Pause',
                      '/tool/pause', AppColors.social),
                  _tool(context, Icons.zoom_out_map_rounded, 'Step back',
                      '/stepback', AppColors.warning),
                ],
              ),
            ],
          ),
        );
      case _Mode.dayOff:
        return _dayOff(context);
      case _Mode.evening:
        if (system.shutdownFor(today) == null) {
          return _action(context,
              eyebrow: 'Evening',
              title: 'Close the day in three minutes',
              body:
                  'Tick what happened, write tomorrow\'s three, empty your head. Then stop.',
              cta: 'Start shutdown',
              route: '/shutdown');
        }
        return _action(context,
            eyebrow: 'Evening',
            title: 'One good thing from today',
            body:
                'Name it before you sleep. Small wins are what keep people going.',
            cta: 'Log a win',
            route: '/log?add=win');
      case _Mode.sunday:
        final done = system.reportForWeek(now) != null;
        return _action(context,
            eyebrow: 'Sunday',
            title: done
                ? 'Report sent — read your brief'
                : 'Five answers about your week',
            body: done
                ? 'Next week\'s plan comes from it.'
                : 'Your daily average fills itself. Your brief for next week comes back straight away.',
            cta: done ? 'Open the brief' : 'Write the report',
            route: '/weekly-coaching');
    }
  }

  /// A day off: rest is part of the plan, so the card offers what restores
  /// rather than the working day's tools.
  Widget _dayOff(BuildContext context) => OnoCard(
        key: const Key('mode-day-off'),
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('A DAY OFF', style: AppText.eyebrow()),
            const SizedBox(height: 6),
            Text('People, movement, something just for you. Your list still counts — the smallest versions are fine.',
                style: AppText.small()),
            const SizedBox(height: 12),
            Row(
              children: [
                _tool(context, Icons.people_outline_rounded, 'Someone', '/people',
                    AppColors.social),
                _tool(context, Icons.directions_walk_rounded, 'Move', '/move',
                    AppColors.body),
                _tool(context, Icons.menu_book_rounded, 'Read', '/learning',
                    AppColors.skill),
                _tool(context, Icons.air_rounded, 'Breathe', '/tool/sigh',
                    AppColors.mind),
              ],
            ),
          ],
        ),
      );

  Widget _tool(BuildContext context, IconData icon, String label, String route,
          Color color) =>
      Expanded(
        child: GestureDetector(
          onTap: () => context.push(route),
          child: Column(
            children: [
              IconTile(icon, color: color, size: 48),
              const SizedBox(height: 6),
              Text(label,
                  style: AppText.small(color: AppColors.white)
                      .copyWith(fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      );

  Widget _action(BuildContext context,
      {required String eyebrow,
      required String title,
      required String body,
      required String cta,
      required String route}) {
    return OnoCard(
      highlight: true,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(eyebrow.toUpperCase(),
              style: AppText.eyebrow(color: AppColors.accent)),
          const SizedBox(height: 8),
          Text(title, style: AppText.serif(size: 24)),
          const SizedBox(height: 6),
          Text(body, style: AppText.body()),
          const SizedBox(height: 16),
          PrimaryButton(cta,
              icon: Icons.arrow_forward_rounded,
              onPressed: () => context.push(route)),
        ],
      ),
    );
  }
}

/// Monday, a new month, a new phase: a moment to restart on purpose.
class _FreshStartCard extends StatelessWidget {
  final FreshStart fs;
  const _FreshStartCard({required this.fs});

  @override
  Widget build(BuildContext context) {
    final system = context.read<PersonalSystemProvider>();
    return OnoCard(
      color: AppColors.navy,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(fs.eyebrow.toUpperCase(),
                    style: AppText.eyebrow(color: AppColors.accent)),
              ),
              IconButton(
                tooltip: 'Dismiss',
                // 44 pt, Apple's minimum for a tap target.
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                onPressed: () => system.setDone(fs.key, true),
                icon: Icon(Icons.close_rounded,
                    size: 18, color: AppColors.grey),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(fs.title, style: AppText.serif(size: 24)),
          const SizedBox(height: 6),
          Text(fs.body, style: AppText.body()),
          const SizedBox(height: 16),
          PrimaryButton(fs.cta,
              icon: fs.route == null
                  ? Icons.check_rounded
                  : Icons.arrow_forward_rounded, onPressed: () {
            HapticFeedback.mediumImpact();
            system.setDone(fs.key, true);
            if (fs.route != null) context.push(fs.route!);
          }),
        ],
      ),
    );
  }
}

/// Today was held after a missed day: the comeback, marked (a small
/// reward for returning after a miss lifted visits most in Milkman et al.'s
/// 2021 megastudy), with this week's skips shown as a budget.
class _ComebackCard extends StatelessWidget {
  final DateTime day;
  const _ComebackCard({required this.day});

  @override
  Widget build(BuildContext context) {
    final system = context.watch<PersonalSystemProvider>();
    final n = system.comebacksInMonth(day);
    final per = system.passesPerWeek;
    final left = system.passesLeft;
    return OnoCard(
      key: const ValueKey('comeback'),
      color: AppColors.accent,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('COMEBACK', style: AppText.eyebrow(color: AppColors.ink)),
          const SizedBox(height: 6),
          Text('You came back. That counts more than the miss.',
              style: AppText.heading().copyWith(color: AppColors.ink)),
          const SizedBox(height: 4),
          Text(
              n == 1
                  ? 'Your first comeback this month.'
                  : '$n comebacks this month.',
              style: AppText.small().copyWith(color: AppColors.ink)),
          if (per > 0) ...[
            const SizedBox(height: 10),
            Semantics(
              label: '$left of $per skips left this week',
              excludeSemantics: true,
              child: Row(children: [
                for (var i = 0; i < per; i++)
                  Container(
                    margin: const EdgeInsets.only(right: 6),
                    width: 28,
                    height: 8,
                    decoration: BoxDecoration(
                      color: i < left
                          ? AppColors.ink
                          : AppColors.ink.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text('$left of $per skips left this week',
                      overflow: TextOverflow.ellipsis,
                      style: AppText.small().copyWith(color: AppColors.ink)),
                ),
              ]),
            ),
          ],
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () =>
                  system.setDone('comeback:${dateKey(day)}', true),
              style: TextButton.styleFrom(foregroundColor: AppColors.ink),
              child: const Text('Got it'),
            ),
          ),
        ],
      ),
    );
  }
}

/// A planned rest day: permission, and one question about switching off.
class _RestCard extends StatelessWidget {
  final DateTime day;
  const _RestCard({required this.day});

  @override
  Widget build(BuildContext context) {
    final system = context.watch<PersonalSystemProvider>();
    final r = system.restOn(day)!;
    final level = system.detachmentOn(day);
    return OnoCard(
      accent: AppColors.body,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
              (PersonalSystemProvider.restKinds[r.str('kind')] ?? 'Rest')
                  .toUpperCase(),
              style: AppText.eyebrow(color: AppColors.body)),
          const SizedBox(height: 4),
          Text('Rest is part of the plan. Your streak is safe today.',
              style: AppText.heading()),
          if (r.text.isNotEmpty) Text(r.text, style: AppText.small()),
          const SizedBox(height: 10),
          Text('Did you switch off from work?', style: AppText.small()),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            children: [
              for (final (i, label)
                  in const ['Not really', 'Partly', 'Fully'].indexed)
                ChoiceChip(
                  label: Text(label),
                  selected: level == i + 1,
                  showCheckmark: false,
                  onSelected: (_) => system.logDetachment(day, i + 1),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

const _planOpenKey = 'today:plan_open';
const _planFoldedKey = 'today:plan_folded';

/// Open when chosen — and in the first week, until folded once, so the
/// goal they just wrote isn't hidden.
bool _planOpen(PersonalSystemProvider system) =>
    system.isDone(_planOpenKey) ||
    (system.programDay <= 7 && !system.isDone(_planFoldedKey));

void _togglePlan(PersonalSystemProvider system) {
  final open = _planOpen(system);
  system.setDone(_planOpenKey, !open);
  if (open) system.setDone(_planFoldedKey, true);
}

/// "Your plan": goals, growth, the week, meetings and inputs, collapsed to
/// one summary line until opened. Today remembers the choice.
class _PlanToggle extends StatelessWidget {
  final DateTime now;
  const _PlanToggle({required this.now});

  @override
  Widget build(BuildContext context) {
    final system = context.watch<PersonalSystemProvider>();
    final open = _planOpen(system);
    final (done, set) = system.weekOutcomeScore(now);
    final meetings = system
        .meetingsFor(now)
        .where(PersonalSystemProvider.isRealMeeting)
        .length;
    final summary = [
      if (system.activeGoals.isNotEmpty)
        '${system.activeGoals.length} goal${system.activeGoals.length == 1 ? '' : 's'}',
      if (system.focusArea() != null) system.focusArea()!.name,
      if (system.quarterFocus case final q?) 'quarter: $q',
      if (set > 0) 'week $done/$set',
      if (meetings > 0) '$meetings meeting${meetings == 1 ? '' : 's'}',
    ].join(' · ');
    // While folded, the one thing the plan asks next stays in view.
    String? next;
    if (!open) {
      final outcomes = system.weekOutcomes(now);
      for (final (i, o) in outcomes.indexed) {
        if (o.trim().isNotEmpty && !system.weekOutcomeDone(now, i)) {
          next = 'Next: $o';
          break;
        }
      }
      final area = system.focusArea();
      if (next == null && area != null) {
        final drill = system.drillFor(area, now);
        final reps = system.drillRepsThisWeek(area, drill, now);
        if (reps < PersonalSystemProvider.repsPerDrill) {
          next = 'Practise ${PersonalSystemProvider.repsPerDrill == 2 ? 'twice' : '${PersonalSystemProvider.repsPerDrill} times'} this week: ${drill.title}${reps == 0 ? '' : ' · $reps done'}';
        }
      }
    }
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: OnoCard(
        key: const Key('plan-toggle'),
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        onTap: () => _togglePlan(system),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('YOUR PLAN', style: AppText.eyebrow()),
                  const SizedBox(height: 2),
                  Text(
                      summary.isEmpty
                          ? 'Goals, growth, the week, inputs'
                          : summary,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.body(color: AppColors.white)),
                  if (next != null) ...[
                    const SizedBox(height: 2),
                    Text(next,
                        key: const Key('plan-next'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.small(color: AppColors.accent)),
                  ],
                ],
              ),
            ),
            Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                color: AppColors.grey),
          ],
        ),
      ),
    );
  }
}

/// The active goals, compact: everything else on Today serves these.
class _GoalsCard extends StatelessWidget {
  const _GoalsCard();

  @override
  Widget build(BuildContext context) {
    final system = context.watch<PersonalSystemProvider>();
    final goals = system.activeGoals;
    if (goals.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader('Goals',
            action: 'All', onAction: () => context.push('/goals')),
        for (final g in goals)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: GoalTile(goal: g, compact: true),
          ),
      ],
    );
  }
}

/// What he is growing this month and this week's drill. Development is
/// the main thread; the job is where it's practised.
class _GrowthCard extends StatelessWidget {
  final DateTime now;
  const _GrowthCard({required this.now});

  @override
  Widget build(BuildContext context) {
    final system = context.watch<PersonalSystemProvider>();
    final area = system.focusArea();
    if (area == null) return const SizedBox.shrink();
    final drill = system.drillFor(area, now);
    final reps = system.repsIn(area.id, system.programMonth).length;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: OnoCard(
        accent: AppColors.accent,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        onTap: () => context.push('/growth'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('GROWING · ${area.name.toUpperCase()}',
                style: AppText.eyebrow(color: AppColors.accent)),
            const SizedBox(height: 6),
            Text(drill.title, style: AppText.heading()),
            const SizedBox(height: 2),
            Text(drill.how,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppText.small()),
            const SizedBox(height: 8),
            Text(
                reps == 0
                    ? 'Not practised yet this month — try it once, then note what happened.'
                    : '$reps rep${reps == 1 ? '' : 's'} this month',
                style: AppText.small(color: AppColors.body)),
          ],
        ),
      ),
    );
  }
}

/// This week's Big 3, tickable from Today; a prompt to set them if empty.
class _WeekCard extends StatelessWidget {
  final DateTime now;
  const _WeekCard({required this.now});

  @override
  Widget build(BuildContext context) {
    final system = context.watch<PersonalSystemProvider>();
    final outcomes = system.weekOutcomes(now);
    final (done, set) = system.weekOutcomeScore(now);
    if (set == 0) {
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: OnoCard(
          padding: EdgeInsets.zero,
          child: LinkRow(
            icon: Icons.flag_rounded,
            color: AppColors.accent,
            title: 'Set this week\'s three outcomes',
            subtitle: 'Three outcomes that would make the week a win',
            onTap: () => context.push('/week'),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader('This week · $done/$set',
            action: 'Edit', onAction: () => context.push('/week')),
        OnoCard(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 6),
          child: Column(
            children: [
              for (var i = 0; i < 3; i++)
                if (outcomes[i].trim().isNotEmpty)
                  CheckRow(
                    checked: system.weekOutcomeDone(now, i),
                    title: outcomes[i],
                    onChanged: (_) => system.toggleWeekOutcome(now, i),
                  ),
            ],
          ),
        ),
        if (system.lookForward(now) case final f?)
          Padding(
            key: const Key('today-forward'),
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Row(
              children: [
                Icon(
                    f.happened == true
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    size: 16,
                    color: AppColors.accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                      f.happened == true
                          ? 'It happened: ${f.text}'
                          : 'To look forward to: ${f.text}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.small(color: AppColors.white)),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Today's real meetings from the iPhone calendar, with the prep each needs.
class _MeetingsCard extends StatelessWidget {
  final DateTime now;
  const _MeetingsCard({required this.now});

  static String _hm(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final system = context.watch<PersonalSystemProvider>();
    final all = system
        .meetingsFor(now)
        .where(PersonalSystemProvider.isRealMeeting)
        .toList();
    final ahead = all.where((m) => m.end.isAfter(now)).toList();
    final debriefs = system.debriefsDue(now);
    final free = system.freeBlocks(now, minMinutes: 60);
    if (ahead.isEmpty && debriefs.isEmpty && free.isEmpty) {
      return const SizedBox.shrink();
    }
    final hours = system.meetingHours(now);
    final notes = [
      all.isEmpty
          ? 'No meetings today'
          : '${all.length} meeting${all.length == 1 ? '' : 's'} · ${hours.toStringAsFixed(hours % 1 == 0 ? 0 : 1)} h',
      if (system.lunchReadAtRisk(now))
        'one covers the 12:00 read — move the read, don\'t drop it',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader('Meetings'),
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(notes.join(' · '),
              style: AppText.small(
                  color:
                      notes.length > 1 ? AppColors.warning : AppColors.grey)),
        ),
        OnoCard(
          padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
          child: Column(
            children: [
              for (final m in debriefs.take(1))
                _MeetingRow(
                    time: 'Debrief',
                    title: m.title,
                    keyMeeting: true,
                    now: true,
                    action: 'Log',
                    route: '/cockpit'),
              for (final b in free.take(1))
                _MeetingRow(
                    time: '${_hm(b.start)}–${_hm(b.end)}',
                    title: 'Free — deep work block',
                    keyMeeting: false,
                    now: false,
                    action: 'Focus',
                    route: '/focus'),
              for (final m in ahead.take(4))
                _MeetingRow(
                    time: '${_hm(m.start)}–${_hm(m.end)}',
                    title: m.title,
                    keyMeeting: PersonalSystemProvider.isKeyMeeting(m),
                    now: !m.start.isAfter(now)),
            ],
          ),
        ),
      ],
    );
  }
}

class _MeetingRow extends StatelessWidget {
  final String time;
  final String title;
  final bool keyMeeting;
  final bool now;
  final String? action;
  final String? route;
  const _MeetingRow(
      {required this.time,
      required this.title,
      required this.keyMeeting,
      required this.now,
      this.action,
      this.route});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 92,
          child: Text(now ? 'Now' : time,
              style: AppText.small(
                  color: now ? AppColors.accent : AppColors.grey)),
        ),
        Expanded(
          child: Text(title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.body(
                  color: keyMeeting ? AppColors.white : AppColors.greyLight)),
        ),
        TextButton(
          onPressed: () =>
              context.push(route ?? (keyMeeting ? '/tool/sixq' : '/tool/sigh')),
          child: Text(action ?? (keyMeeting ? '6 Qs' : 'Breathe')),
        ),
      ],
    );
  }
}

/// What's waiting on you: decisions to review, 1:1 follow-ups, and the
/// monthly habit and readiness checks.
class _Prompts extends StatefulWidget {
  final DateTime now;
  const _Prompts({required this.now});

  @override
  State<_Prompts> createState() => _PromptsState();
}

class _PromptsState extends State<_Prompts> {
  bool _all = false;

  /// At most this many prompts show before "more": one or two clear next
  /// steps beat a wall of cards (choice overload drives people away).
  static const _visible = 2;

  @override
  Widget build(BuildContext context) {
    final now = widget.now;
    final system = context.watch<PersonalSystemProvider>();
    final reviews = system.dueDecisionReviews(now);
    final followUps = system.openFollowUps;
    final first = system.firstWeekStep;
    // Ranked: direction first, then what is due, then the rest.
    final setup = <Widget>[
      if (system.remindersSupported &&
          !system.isBuiltInPerson &&
          system.hasStarted &&
          !system.isDone('notify:asked') &&
          !_snoozed(system, 'notify'))
        _setupRow(
            context,
            system,
            'notify',
            Icons.notifications_none_rounded,
            AppColors.accent,
            'Let ONO nudge you',
            'Your plan for the day when you wake, your items at midday, the shutdown at night. Tap to allow.',
            '',
            onTap: () async {
              system.setDone('notify:asked', true);
              final ok = await system.requestReminderPermission();
              if (!ok && context.mounted) {
                toast(context, 'Notifications are off for ONO. Switch them on in Settings → ONO → Notifications.');
              }
            }),
      if (system.planBuildSuggested &&
          !_snoozed(system, 'plan'))
        _setupRow(
            context,
            system,
            'plan',
            Icons.auto_awesome_outlined,
            AppColors.accent,
            'Build your plan in 5 minutes',
            'Who you are becoming, one goal, a few daily actions',
            '/start'),
      if (system.activeGoals.isEmpty && !system.planBuildSuggested &&
          !_snoozed(system, 'goal'))
        _setupRow(
            context,
            system,
            'goal',
            Icons.flag_circle_outlined,
            AppColors.accent,
            'Set your first goal',
            'The outcome everything else here serves',
            '/goals'),
      if (system.focusArea() == null &&
          !_snoozed(system, 'area'))
        _setupRow(
            context,
            system,
            'area',
            Icons.trending_up_rounded,
            AppColors.accent,
            'What are you growing this month?',
            'Suggested: ${system.suggestedArea.name}',
            '/growth'),
      if (!system.isBuiltInPerson &&
          system.dayShape == null &&
          system.programDay >= 2 &&
          !_snoozed(system, 'day'))
        _setupRow(context, system, 'day', Icons.schedule_rounded, AppColors.mind, 'Shape your day',
            system.remindersSupported
                ? 'Wake, work, bed — your dial and reminders follow it'
                : 'Wake, work, bed — your day dial follows it',
            '/day'),
      if (system.nextTransitionStep != null && !_snoozed(system, 'change'))
        _setupRow(context, system, 'change', Icons.swap_horiz_rounded, AppColors.mind,
            'Settling into the change', system.nextTransitionStep!.$2, '/change'),
      if (system.values.isEmpty &&
          system.programDay >= 7 &&
          system.programDay <= 30 &&
          !_snoozed(system, 'values'))
        _setupRow(
            context,
            system,
            'values',
            Icons.diamond_outlined,
            AppColors.mind,
            'What do you stand for?',
            'Name three to five values — decisions and your brief use them',
            '/values'),
    ];
    final cards = <Widget>[
      // The first week: one small step a day, ahead of everything else.
      // Not when the card above already asks for the same thing.
      if (first != null &&
          // The mode card (before 10:30) and the check-in card (until
          // 14:00) already ask for today's check-in.
          !(first.id == 'checkin' &&
              system.checkinFor(dayOnly(now)) == null &&
              now.hour < 14) &&
          !(first.id == 'shutdown' && now.hour >= 18) &&
          // Sunday afternoon's card already asks for the review.
          !(first.id == 'review' &&
              now.weekday == DateTime.sunday &&
              now.hour >= 16))
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            _row(
                context,
                Icons.wb_sunny_outlined,
                AppColors.accent,
                'First week · ${first.title}',
                '${first.why} (${system.firstWeekProgress} of ${PersonalSystemProvider.firstWeekSteps.length} done)',
                first.route),
            TextButton(
              key: const Key('first-week-skip'),
              onPressed: () => system.skipFirstWeekStep(first.id),
              style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 44),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap),
              child: Text('Not now', style: AppText.small()),
            ),
          ],
        ),
      if (system.programComplete)
        _row(
            context,
            Icons.flag_circle_rounded,
            AppColors.accent,
            'Program ${system.cycle} is complete',
            'Look back, then start the next — everything stays',
            '/next-program'),
      // Dated things first: they only matter today.
      for (final b in system.birthdaysSoon(now).take(1))
        _row(
            context,
            Icons.cake_outlined,
            AppColors.social,
            system.birthdayOf(b) == (now.month, now.day)
                ? 'It\'s ${b.text}\'s birthday today'
                : '${b.text}\'s birthday is tomorrow',
            system.askAboutOf(b).isEmpty
                ? 'A message in your own words beats a reminder app\'s'
                : 'Ask about ${system.askAboutOf(b)}',
            '/people?id=${b.id}'),
      for (final r in system.remembranceDays(system.logicalToday).take(1))
        _row(
            context,
            Icons.local_florist_outlined,
            AppColors.mind,
            system.birthdayOf(r) == (system.logicalToday.month, system.logicalToday.day)
                ? '${r.text}\'s birthday'
                : 'Remembering ${r.text} today',
            'A moment for them, if you want one',
            '/remember?id=${r.id}'),
      if (system.handoffsDue(system.logicalToday).firstOrNull case final h?)
        _row(context, Icons.call_made_rounded, AppColors.skill, 'Check in: ${h.text}',
            'You handed it to ${h.str('to')}. How is it going?', '/cockpit'),
      if (system.conversationsDue(now).firstOrNull case final c?)
        _row(
            context,
            Icons.forum_outlined,
            AppColors.social,
            'The conversation with ${c.str('with')}',
            'Have it today, or debrief it if it happened',
            '/conversations'),
      if (system.promisesDue(now).firstOrNull case final p?)
        _row(
            context,
            Icons.handshake_outlined,
            AppColors.social,
            '${system.promiseOverdue(p) ? 'A promise is past its date' : 'A promise is due today'}${(p.str('to') ?? '').isEmpty ? '' : ' · ${p.str('to')}'}',
            system.promiseOverdue(p)
                ? '${p.text} — kept late, or missed? Say it, then make it right'
                : '${p.text} — keep it, or say a new date now',
            '/promises'),
      if (system.worryTimeDue(now))
        _row(
            context,
            Icons.local_parking_rounded,
            AppColors.mind,
            'Worry time',
            '${system.worriesDue(now).length} parked — a next step or let go',
            '/worry'),
      // Then at most one set-up step a day; each can wait a week.
      ...setup.take(1),
      if (reviews.isNotEmpty)
        _row(
            context,
            Icons.balance_rounded,
            AppColors.accent,
            'Decision review due',
            '"${reviews.first.text}" — was the call right?',
            '/cockpit?tab=1'),
      if (system.monthReviewDue)
        _row(
            context,
            Icons.fact_check_outlined,
            AppColors.accent,
            'Close month ${system.monthToReview}',
            'Ten minutes: what held, one lesson, what comes with you',
            system.isBuiltInPerson
                ? '/month/${system.monthToReview}'
                : '/month-review'),
      // A booked appointment, the day before and on the day.
      if (system.upkeepBookedSoon(now).firstOrNull case final u?)
        _row(
            context,
            Icons.event_available_outlined,
            AppColors.body,
            '${u.text} ${dayOnly(system.upkeepBooked(u)!) == dayOnly(now) ? 'today' : 'tomorrow'}',
            'Booked. Tap Done… afterwards and the next one is remembered.',
            '/upkeep')
      else if (system.upkeepDue
              .where((u) => system.upkeepNextDue(u) != null)
              .firstOrNull
          case final u?)
        _row(
            context,
            Icons.spa_outlined,
            AppColors.body,
            '${u.text} is due',
            'Book it — then note the day so it reminds you',
            '/upkeep'),
      if (system.caregiverCheckDue)
        _row(context, Icons.volunteer_activism_outlined, AppColors.social,
            'And how are you?', 'Once a month: how heavy caring has felt', '/carer'),
      if (system.wellbeingDue)
        _row(context, Icons.sentiment_satisfied_alt_outlined, AppColors.body, 'How has life been?',
            'Five questions, under a minute: your wellbeing this month', '/wellbeing'),
      if (system.moneyCheckDue)
        _row(context, Icons.savings_outlined, AppColors.body, 'Money check-in',
            'Ten minutes: in, out, set aside, one decision', '/money'),
      if (system.goalsToReflect.firstOrNull case final g?)
        _row(
            context,
            Icons.emoji_events_outlined,
            AppColors.accent,
            g.str('status') == 'achieved'
                ? 'You reached "${g.text}"'
                : 'Look back at "${g.text}"',
            'Two minutes: what made the difference',
            '/goals/view?id=${g.id}'),
      if (system.lastWeekReportDue)
        _row(context, Icons.assignment_outlined, AppColors.accent,
            'Close last week',
            'Five answers — then this week gets its brief', '/weekly-coaching'),
      if (system.yearReviewDue)
        _row(
            context,
            Icons.celebration_outlined,
            AppColors.accent,
            'Close ${system.yearToReview}',
            'Twenty minutes: what the year added up to, and one word for the next',
            '/year'),
      if (system.asksToClose.firstOrNull case final a?)
        _row(
            context,
            Icons.pan_tool_alt_outlined,
            AppColors.social,
            'Did ${(a.str('of') ?? '').isEmpty ? 'they' : a.str('of')} say yes?',
            '${a.text} — note the answer',
            '/asks'),
      if (system.adviceToReport.firstOrNull case final a?)
        _row(
            context,
            Icons.tips_and_updates_outlined,
            AppColors.social,
            'Tell ${a.str('from')!.split(' ').first} how their advice went',
            a.text,
            '/advice'),
      if (system.kindnessDue(now))
        _row(
            context,
            Icons.volunteer_activism_outlined,
            AppColors.social,
            'Kindness day',
            '${system.kindnessOn(now).length} of ${PersonalSystemProvider.kindnessPerDay} kind acts today',
            '/kindness'),
      if (system.partnerCheckinDue)
        _row(
            context,
            Icons.handshake_outlined,
            AppColors.social,
            'Check in with ${system.partner!.text.split(' ').first}',
            'Send your update, record how you both did',
            '/partner'),
      if (system.roundDue && !_snoozed(system, 'round'))
        _setupRow(
            context,
            system,
            'round',
            Icons.groups_2_outlined,
            AppColors.social,
            'Ask three people one question',
            'Your quarterly feedback round — 5 minutes to send',
            '/360'),
      // At the program's end, its own look-back replaces the quarter's.
      if (system.quarterReviewDue && !system.programComplete)
        _row(
            context,
            Icons.donut_large_rounded,
            AppColors.accent,
            'Quarterly review',
            'Quarter ${system.quarterToReview} ends — 15 minutes to look at your whole life',
            '/quarter'),
      if (system.noteDue(now) && !_snoozed(system, 'note'))
        _setupRow(
            context,
            system,
            'note',
            Icons.send_rounded,
            AppColors.social,
            'Send your progress note',
            'Five lines to ${activeProfile.manager.isEmpty ? 'one person' : activeProfile.manager} — written for you from this week',
            '/note'),
      for (final e in system.experimentsToClose.take(1))
        _row(context, Icons.science_outlined, AppColors.mind,
            'Experiment finished: keep or drop?', e.text, '/experiments'),
      for (final l in system.experimentsToReview.take(1))
        _row(
            context,
            Icons.science_outlined,
            AppColors.skill,
            'How did the experiment go?',
            l.str('experiment') ?? '',
            '/learning'),
      for (final g in system.goalsAtDecision.take(1))
        _row(
            context,
            Icons.flag_circle_outlined,
            AppColors.accent,
            system.goalPace(g) == 'reached'
                ? 'Target reached: ${g.text}'
                : '${g.text} has reached its date',
            system.goalPace(g) == 'reached'
                ? 'Close it as achieved, and write down what made it happen'
                : 'Achieved, a new date, or drop it on purpose',
            '/goals/view?id=${g.id}'),
      for (final g in system.goalsToMeasure.take(1))
        _row(
            context,
            Icons.straighten_rounded,
            AppColors.accent,
            'Measure: ${g.text}',
            '${system.daysSinceGoalUpdate(g)} days since the last number',
            '/goals/view?id=${g.id}'),
      for (final c in system.commitmentsDue(now).take(1))
        _row(
            context,
            Icons.handshake_outlined,
            AppColors.accent,
            'You committed: ${c.str('will')}',
            'Kept it, or drop it on purpose?',
            '/coach'),
      if (now.weekday == DateTime.sunday &&
          system.values.isNotEmpty &&
          !system.valuesCheckDone(now))
        _row(
            context,
            Icons.diamond_outlined,
            AppColors.mind,
            'Did this week reflect your values?',
            '${system.values.map((v) => v.name).join(' · ')} · 1 minute',
            '/values'),
      if (system.lettersToOpen.isNotEmpty)
        _row(
            context,
            Icons.mark_email_unread_outlined,
            AppColors.accent,
            'A letter is ready to open',
            'Written to you in month ${system.lettersToOpen.first.number('month') ?? '–'}. Read it today.',
            '/letters'),
      if (system.peopleDue.firstOrNull case final p?)
        _row(
            context,
            Icons.group_outlined,
            AppColors.social,
            'Reach out: ${p.text}${system.ritualOf(p).isEmpty ? '' : ' — ${system.ritualOf(p)}'}',
            system.askAboutOf(p).isNotEmpty
                ? 'Ask about ${system.askAboutOf(p)}'
                : system.nextStoryQuestion(p) != null
                    ? 'Ask them: ${system.nextStoryQuestion(p)}'
                // Nothing specific to raise: something you don't know yet.
                : system.nextQuestionFor(p) != null
                    ? 'Ask ${system.nextQuestionFor(p)!.$3 ? 'again: ' : ''}${system.nextQuestionFor(p)!.$2}'
                    : '${system.lastContact(p) == null ? 'No contact logged yet' : '${system.daysSinceContact(p)} days since you were in touch'} · every ${system.cadenceOf(p)} days',
            '/people?id=${p.id}'),
      if (system.automaticityDue)
        _row(context, Icons.autorenew_rounded, AppColors.body,
            'Is it a habit yet?', 'Monthly check · 1 minute', '/habits'),
      if (system.isBuiltInPerson &&
          system.dayOfMonth >= 25 &&
          system.readinessDueThisMonth)
        _row(
            context,
            Icons.trending_up_rounded,
            AppColors.skill,
            '${activeProfile.targetRole} readiness',
            'Rate this month against the bar',
            '/cockpit?tab=2'),
      // Someone you've lost touch with, at most once a week.
      if (system.reconnectSuggestion(now) case final p?)
        Column(
          key: const Key('reconnect'),
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            _row(
                context,
                Icons.waving_hand_outlined,
                AppColors.social,
                'Reconnect with ${p.text}?',
                'It\'s been ${system.daysSinceContact(p) ~/ 30} months. A two-line message is enough — people enjoy hearing from old friends more than we expect.',
                '/people?id=${p.id}'),
            TextButton(
              onPressed: () => system.setDone(system.reconnectSeenKey(now), true),
              style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 44),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap),
              child: Text('Not this week', style: AppText.small()),
            ),
          ],
        ),
      // A daily item that keeps slipping: shrink it before it becomes a
      // reason to quit the whole list.
      if (system.slippingItem case final n? when !_snoozed(system, 'slip'))
        _setupRow(
            context,
            system,
            'slip',
            Icons.compress_rounded,
            AppColors.mind,
            '"${n.title}" keeps slipping',
            'Make it smaller or give it a new cue. A small version you do beats a big one you skip.',
            '/plans'),
      // Something for you: one idea a day, from their plan and what they do.
      if (system.suggestionNudge(now) case final nudge?)
        Column(
          key: const Key('for-you-nudge'),
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            _row(
                context,
                Icons.auto_awesome_outlined,
                AppColors.accent,
                nudge.suggestion.title,
                '${nudge.why}${nudge.suggestion.by.isEmpty ? '' : ' · ${nudge.suggestion.by}'}',
                '/for-you'),
            Wrap(
              alignment: WrapAlignment.end,
              children: [
                TextButton(
                  key: const Key('for-you-nudge-take'),
                  onPressed: () {
                    final s = nudge.suggestion;
                    if (s.kind == 'tool') {
                      system.setDone(PersonalSystemProvider.nudgeSeenKey(system.logicalToday), true);
                      context.push(s.route);
                      return;
                    }
                    final r = system.takeSuggestion(s);
                    if (r.ok) system.setDone(PersonalSystemProvider.nudgeSeenKey(system.logicalToday), true);
                    if (r.message.isNotEmpty) toast(context, r.message);
                  },
                  style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 44),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                  child: Text(switch (nudge.suggestion.kind) {
                    'daily' => 'Add as a daily item',
                    'step' => 'Add to this week',
                    'tool' => 'Open',
                    _ => 'Add to my list',
                  }),
                ),
                TextButton(
                  key: const Key('for-you-nudge-skip'),
                  onPressed: () =>
                      system.setDone(PersonalSystemProvider.nudgeSeenKey(system.logicalToday), true),
                  style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 44),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                  child: Text('Not now', style: AppText.small()),
                ),
              ],
            ),
          ],
        ),
      // Last: a look back, at most once a week.
      if (system.onThisDay(now) case final o?)
        Column(
          key: const Key('on-this-day'),
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            _row(context, Icons.history_rounded, AppColors.mind, o.when, o.text, ''),
            TextButton(
              onPressed: () => system.setDone(system.onThisDaySeenKey(now), true),
              style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 44),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap),
              child: Text('Seen', style: AppText.small()),
            ),
          ],
        ),
    ];
    return Column(
      children: [
        for (final c in _all ? cards : cards.take(_visible)) ...[
          const SizedBox(height: 12),
          c
        ],
        if (cards.length > _visible || followUps.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const Key('prompts-more'),
              onPressed: () => setState(() => _all = !_all),
              child: Text(_all
                  ? 'Show less'
                  : '${(cards.length - _visible).clamp(0, 99) + (followUps.isEmpty ? 0 : 1)} more for today'),
            ),
          ),
        if (followUps.isNotEmpty && _all) ...[
          const SizedBox(height: 12),
          OnoCard(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text('YOUR 1:1 FOLLOW-UPS · ${followUps.length}',
                          style: AppText.eyebrow()),
                    ),
                    GestureDetector(
                      onTap: () => context.push('/cockpit'),
                      child: Text('All',
                          style: AppText.small(color: AppColors.accent)
                              .copyWith(fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
                for (final f in followUps.take(3))
                  CheckRow(
                    checked: false,
                    title: f.text,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    onChanged: (_) {
                      system.setDone(f.key, true);
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(SnackBar(
                          content: const Text('Done.'),
                          action: SnackBarAction(
                              label: 'Undo',
                              onPressed: () => system.setDone(f.key, false)),
                        ));
                    },
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  static String _snoozeKey(String id, DateTime day) =>
      'snooze:$id:${dateKey(dayOnly(day))}';

  /// "Not now" lasts seven days from the tap — a Sunday's doesn't come
  /// back on Monday.
  bool _snoozed(PersonalSystemProvider system, String id) {
    final today = dayOnly(widget.now);
    for (var d = 0; d < 7; d++) {
      if (system.isDone(_snoozeKey(id, today.minusDays(d)))) return true;
    }
    return false;
  }

  /// A set-up step with "Not now": it comes back in a week.
  Widget _setupRow(BuildContext context, PersonalSystemProvider system,
          String id, IconData icon, Color color, String title, String body,
          String route, {VoidCallback? onTap}) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          _row(context, icon, color, title, body, route, onTap: onTap),
          TextButton(
            key: Key('snooze-$id'),
            onPressed: () => system.setDone(_snoozeKey(id, widget.now), true),
            style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 44),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap),
            child: Text('Not now', style: AppText.small()),
          ),
        ],
      );

  Widget _row(BuildContext context, IconData icon, Color color, String title,
          String body, String route, {VoidCallback? onTap}) =>
      OnoCard(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        onTap: onTap ?? (route.isEmpty ? null : () => context.push(route)),
        child: Row(
          children: [
            IconTile(icon, color: color, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.heading()),
                  if (body.isNotEmpty)
                    Text(body,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.small()),
                ],
              ),
            ),
            if (route.isNotEmpty)
              Icon(Icons.chevron_right_rounded, color: AppColors.grey),
          ],
        ),
      );
}

/// Never miss twice: yesterday slipped, today decides.
class _RecoveryCard extends StatelessWidget {
  final int yesterdayScore;
  final int streak;
  final VoidCallback onFillYesterday;
  const _RecoveryCard(
      {required this.yesterdayScore,
      required this.streak,
      required this.onFillYesterday});

  @override
  Widget build(BuildContext context) {
    return OnoCard(
      accent: AppColors.warning,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('RECOVERY DAY',
              style: AppText.eyebrow(color: AppColors.warning)),
          const SizedBox(height: 6),
          Builder(builder: (context) {
            final system = context.read<PersonalSystemProvider>();
            // The open day: before 04:00 that is still the night before.
            final today = system.logicalToday;
            final was = system.itemIdsOn(today.minusDays(1)).length;
            final hold = system.targetFor(today);
            return Text(
                streak > 0
                    ? 'Yesterday slipped ($yesterdayScore/$was). Hold $hold today and your $streak-day streak carries on.'
                    : system.bestStreak == 0
                        ? 'Yesterday was $yesterdayScore of $was. Do $hold today and your first streak starts.'
                        : 'Yesterday slipped ($yesterdayScore/$was). Hold $hold today to start again.',
                style: AppText.heading().copyWith(fontSize: 15.5));
          }),
          const SizedBox(height: 4),
          Text(
              'One miss is noise. Two in a row is a pattern — never miss twice.',
              style: AppText.small()),
          Wrap(
            spacing: 12,
            children: [
              TextButton(
                key: const Key('fill-yesterday'),
                onPressed: onFillYesterday,
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                child: const Text('Did it but forgot to tick?'),
              ),
              TextButton(
                onPressed: () => context.push('/setback'),
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                child: const Text('Reset in 3 minutes'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Fifteen-second morning check-in; afterwards, today's adjustment.
class _CheckinCard extends StatelessWidget {
  final DateTime now;
  const _CheckinCard({required this.now});

  @override
  Widget build(BuildContext context) {
    final system = context.watch<PersonalSystemProvider>();
    final today = dayOnly(now);
    final c = system.checkinFor(today);
    if (c == null) {
      // After midnight it's still the night before: no morning check-in.
      if (now.hour >= 14 || now.hour < PersonalSystemProvider.dayEndsAt) {
        return const SizedBox.shrink();
      }
      // Before 10:30 the morning card above already asks anyone but the
      // built-in person to check in; don't ask twice.
      if (!system.isBuiltInPerson &&
          now.hour * 60 + now.minute < 10 * 60 + 30) {
        return const SizedBox.shrink();
      }
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: OnoCard(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          onTap: () => context.push('/checkin'),
          child: Row(
            children: [
              IconTile(Icons.wb_twilight_rounded,
                  color: AppColors.body, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Morning check-in', style: AppText.heading()),
                    Text(
                        system.isBuiltInPerson
                            ? 'Energy, mood, sleep, shoulders · 30 s'
                            : 'Energy, mood, sleep · 30 s',
                        style: AppText.small()),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: AppColors.grey),
            ],
          ),
        ),
      );
    }
    // Readiness: how hard today should push, from the check-in, sleep and
    // (with Apple Health) HRV and resting heart rate. An easy morning
    // offers a minimum day: scaling down keeps the habit through bad days.
    final r = system.readinessFor(today);
    final lowKey = 'lowday:${dateKey(today)}';
    final seenKey = 'ready:${dateKey(today)}';
    final easy = r?.level == 'easy';
    final offerMinimum = easy &&
        system.hardDayOn(today) == null &&
        !system.isExcused(today) &&
        // A re-entry day is already a minimum day.
        !system.isMinimumDay(today) &&
        !system.isDone(lowKey);
    if (r != null && (offerMinimum || (!easy && !system.isDone(seenKey)))) {
      final n = system.itemIdsOn(system.logicalToday).length;
      final color = switch (r.level) {
        'push' => AppColors.accent,
        'easy' => AppColors.mind,
        _ => AppColors.skill,
      };
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: OnoCard(
          key: Key(easy ? 'low-morning' : 'readiness'),
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                      switch (r.level) {
                        'push' => Icons.bolt_rounded,
                        'easy' => Icons.spa_outlined,
                        _ => Icons.horizontal_rule_rounded,
                      },
                      color: color,
                      size: 20),
                  const SizedBox(width: 8),
                  Expanded(child: Text(r.title, style: AppText.heading())),
                ],
              ),
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Text(
                    easy
                        ? '${r.advice} ${PersonalSystemProvider.minTargetOf(n)} of $n counts today.'
                        : r.advice,
                    style: AppText.small()),
              ),
              if (r.reasons.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [for (final why in r.reasons) Tag(why, color: color)],
                ),
              ],
              Wrap(
                spacing: 12,
                children: [
                  if (easy) ...[
                    TextButton(
                      onPressed: () => system.setHardDay(today, 'minimum'),
                      child: const Text('Make it a minimum day'),
                    ),
                    TextButton(
                      onPressed: () => system.setDone(lowKey, true),
                      child: const Text('Full plan today'),
                    ),
                  ] else
                    TextButton(
                      key: const Key('readiness-ok'),
                      onPressed: () => system.setDone(seenKey, true),
                      child: const Text('Got it'),
                    ),
                ],
              ),
            ],
          ),
        ),
      );
    }
    if (!system.shoulderFlag(today)) return const SizedBox.shrink();
    final gym = system.gymDayOn(today);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: OnoCard(
        accent: AppColors.warning,
        padding: const EdgeInsets.all(14),
        onTap: gym == null ? null : () => context.push('/gym'),
        child: Text(
            gym == null
                ? 'Shoulders flagged this morning. Keep pressing and overhead work off the menu today.'
                : 'Shoulder-sparing day: Day ${gym.letter} swaps presses, flyes and pulldowns for legs and trunk work.',
            style: AppText.small(color: AppColors.greyLight)),
      ),
    );
  }
}

class _BriefCard extends StatelessWidget {
  final WeeklyBrief brief;
  const _BriefCard({required this.brief});

  @override
  Widget build(BuildContext context) {
    final (outDone, outSet) =
        context.watch<PersonalSystemProvider>().weekOutcomeScore(timeNow());
    return OnoCard(
      color: AppColors.navy,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('THIS WEEK\'S BRIEF',
                  style: AppText.eyebrow(color: AppColors.accent)),
            ],
          ),
          const SizedBox(height: 8),
          Text(brief.headline, style: AppText.heading()),
          const SizedBox(height: 4),
          // The brief's ideas, not a second checklist: what's ticked is the
          // week's three.
          for (final t in brief.tasks.take(3))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Text('• $t', style: AppText.small(color: AppColors.white)),
            ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 4,
            children: [
              TextButton(
                onPressed: () {
                  context.read<PersonalSystemProvider>()
                      .setDone('brief:seen:${brief.id}', true);
                  context.push('/week');
                },
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                child: Text(outSet == 0
                    ? 'Plan the week\'s three →'
                    : 'The week\'s three: $outDone of $outSet →'),
              ),
              TextButton(
                onPressed: () {
                  context.read<PersonalSystemProvider>()
                      .setDone('brief:seen:${brief.id}', true);
                  context.push('/weekly-coaching');
                },
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                child: const Text('The full brief →'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Today B: three chips over one card — what is still open on the list,
/// what is done, and today's three. The chips sit on the forest block
/// ([chips] true), the card below it; Today holds the chosen tab.
class _TodayList extends StatelessWidget {
  final DateTime date;
  final bool review;
  final int? chosen;
  final ValueChanged<int> onTab;
  final bool chips;
  const _TodayList(
      {super.key,
      required this.date,
      required this.review,
      required this.chosen,
      required this.onTab,
      required this.chips});

  /// The tab shown: the chosen one, else the three in the evening when
  /// they are set, else what is open.
  static int tabFor(PersonalSystemProvider system, DateTime date, bool review,
      int? chosen) {
    if (chosen != null) return chosen;
    final pr = system.prioritiesFor(date);
    return review && pr.any((p) => p.trim().isNotEmpty) ? 2 : 0;
  }

  @override
  Widget build(BuildContext context) {
    final system = context.watch<PersonalSystemProvider>();
    final minimum = system.isMinimumDay(date);
    final automatic = system.automaticItems;
    final items = system.itemsOn(date);
    final open = [
      for (final g in nonNegotiableGroups)
        for (final n in items)
          if (n.when == g[0] && !automatic.contains(n.id) && !system.isChecked(date, n.id)) n,
      for (final n in items)
        if (!nonNegotiableGroups.any((g) => g[0] == n.when) &&
            !automatic.contains(n.id) &&
            !system.isChecked(date, n.id))
          n,
    ];
    final done = [for (final n in items) if (system.isChecked(date, n.id)) n];
    final quiet = [
      for (final n in items)
        if (automatic.contains(n.id) && !system.isChecked(date, n.id)) n
    ];
    final pr = system.prioritiesFor(date);
    final set = [for (var k = 0; k < 3; k++) if (pr[k].trim().isNotEmpty) k];
    final three = set.where((k) => system.priorityDone(date, k)).length;
    // In the evening the three come first: did they happen?
    final tab = tabFor(system, date, review, chosen);

    Widget row(NonNegotiable n, {String? sub}) => CheckRow(
          checked: system.isChecked(date, n.id),
          title: n.title,
          subtitle: sub,
          lane: n.lane,
          padding: const EdgeInsets.symmetric(vertical: 8),
          onChanged: (_) => system.toggleCheck(date, n.id),
          onOpen: n.route == null ? null : () => context.push(n.route!),
        );
    Widget chip(int i, String label, Key key) => ForestChip(
        key: key, label: label, selected: tab == i, onTap: () => onTab(i));

    final List<Widget> body;
    if (tab == 2) {
      body = [
        _Priorities(
          key: ValueKey(dateKey(date)),
          date: date,
          review: review,
        ),
      ];
    } else if (tab == 1) {
      body = [
        if (done.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text('Nothing ticked yet.', style: AppText.small()),
          ),
        for (final n in done) row(n),
      ];
    } else {
      body = [
        if (open.isEmpty && quiet.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(done.isEmpty ? 'Nothing on the list yet.' : 'All done.',
                style: AppText.heading(color: AppColors.accent)),
          ),
        for (final (i, n) in open.indexed)
          row(n,
              // One line of help, on the next one only: its smallest
              // version on a minimum day, else its if-then plan.
              sub: i > 0
                  ? null
                  : minimum && system.minimumFor(n.id).isNotEmpty
                      ? 'Minimum: ${system.minimumFor(n.id)}'
                      : system.cueFor(n.id)),
        if (quiet.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('AUTOMATIC · NO REMINDERS',
              style: AppText.eyebrow(color: AppColors.body)),
          for (final n in quiet) row(n),
        ],
      ];
    }
    if (chips) {
      return Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          chip(0, 'Open ${open.length + quiet.length}', const Key('today-chip-open')),
          chip(1, 'Done ${done.length}', const Key('daily-show-done')),
          chip(2, 'Three $three/${set.isEmpty ? 3 : set.length}',
              const Key('today-chip-three')),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (tab == 2)
          ...body
        else
          OnoCard(
            padding: const EdgeInsets.fromLTRB(16, 6, 8, 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ...body,
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    key: const Key('daily-edit'),
                    onPressed: () => context.push('/daily'),
                    style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
                    child: const Text('Edit the list'),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// How a hard day counts: the smallest version, sick, or an emergency skip.
Future<void> showHardDaySheet(BuildContext context, DateTime date) {
  final system = context.read<PersonalSystemProvider>();
  Widget option(String kind, IconData icon, String title, String body,
          {bool enabled = true}) =>
      ListTile(
        enabled: enabled,
        contentPadding: EdgeInsets.zero,
        leading:
            Icon(icon, color: enabled ? AppColors.accent : AppColors.faint),
        title: Text(title, style: AppText.heading()),
        subtitle: Text(body, style: AppText.small()),
        onTap: () {
          // The sheet sits above the tabs, on the root navigator.
          Navigator.of(context, rootNavigator: true).pop();
          if (!system.setHardDay(date, kind)) {
            toast(context, 'No emergency skips left this week.');
          }
        },
      );
  return showModalBottomSheet<void>(
      useRootNavigator: true,
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.card,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Some days the plan can\'t happen', style: AppText.title()),
            const SizedBox(height: 4),
            Text(
                'That\'s part of any plan worth keeping. Pick what fits today — what matters is coming back tomorrow.',
                style: AppText.small()),
            const SizedBox(height: 10),
            option('minimum', Icons.compress_rounded, 'Minimum day',
                'Swamped or low. Do the smallest version of each item; ${PersonalSystemProvider.minTargetOf(system.itemIdsOn(date).length)} of ${system.itemIdsOn(date).length} holds the day.'),
            option('sick', Icons.healing_outlined, 'Sick day',
                'Rest is the plan. Nothing is expected; your streak waits for you.'),
            option('pass', Icons.flash_on_outlined, 'Emergency skip',
                'Something you couldn\'t plan for. ${system.passesLeft} of ${system.passesPerWeek} left this week; your streak waits.',
                enabled: system.passesLeft > 0),
          ],
        ),
      ),
    ),
  );
}

class _HardDayCard extends StatelessWidget {
  final DateTime date;
  const _HardDayCard({required this.date});

  @override
  Widget build(BuildContext context) {
    final system = context.watch<PersonalSystemProvider>();
    final kind = system.hardDayOn(date);
    final sickRun = system.sickDaysInRow(date);
    final (title, body) = switch (kind) {
      'minimum' => (
          'Minimum day',
          'The smallest version of each item counts. ${system.targetFor(date)} of ${system.itemIdsOn(date).length} holds the day — showing up is the point.'
        ),
      'sick' => (
          'Sick day — rest is the plan',
          sickRun >= PersonalSystemProvider.pauseAfterSickDays
              ? 'Day $sickRun. The program clock is paused while you recover — your day ${system.programDay} waits for you. If it isn\'t getting better, see a doctor.'
              : sickRun >= 3
                  ? 'Day $sickRun. Nothing is expected. If it isn\'t getting better, see a doctor. Your streak waits.'
                  : 'Nothing is expected today. Sleep, water, rest. Your streak waits for you.'
        ),
      'pass' => (
          'Emergency skip',
          'Today is set aside. ${system.passesLeft} left this week. Tomorrow, start with the first item.'
        ),
      _ => (
          'Welcome back',
          'First day back counts on the minimum: ${system.targetFor(date)} of ${system.itemIdsOn(date).length}, smallest versions are fine. Full plan from tomorrow.'
        ),
    };
    return OnoCard(
      accent: kind == 'sick' ? AppColors.body : AppColors.accent,
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppText.heading()),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Text(body, style: AppText.small()),
          ),
          if (kind != null)
            TextButton(
              onPressed: () => system.setHardDay(date, null),
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              child: const Text('Undo — it\'s a normal day'),
            ),
          if (kind == null) const SizedBox(height: 8),
        ],
      ),
    );
  }
}

class _Priorities extends StatefulWidget {
  final DateTime date;
  final bool review;
  const _Priorities({super.key, required this.date, required this.review});

  @override
  State<_Priorities> createState() => _PrioritiesState();
}

class _PrioritiesState extends State<_Priorities> {
  late final List<TextEditingController> _c;
  final _focus = List.generate(3, (_) => FocusNode());

  @override
  void initState() {
    super.initState();
    final p = context.read<PersonalSystemProvider>().prioritiesFor(widget.date);
    _c = List.generate(3, (i) => TextEditingController(text: p[i]));
  }

  @override
  void dispose() {
    for (final c in _c) {
      c.dispose();
    }
    for (final f in _focus) {
      f.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final system = context.watch<PersonalSystemProvider>();
    final p = system.prioritiesFor(widget.date);
    // A priority set elsewhere (a setback's next step, a worry acted on,
    // another device) shows here — unless they are typing in that field.
    for (var i = 0; i < 3; i++) {
      if (!_focus[i].hasFocus && _c[i].text != p[i]) _c[i].text = p[i];
    }
    final anySet = p.any((x) => x.isNotEmpty);
    if (widget.review && anySet) {
      return OnoCard(
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 6),
        child: Column(
          children: [
            for (var i = 0; i < 3; i++)
              if (p[i].isNotEmpty)
                CheckRow(
                  checked: system.priorityDone(widget.date, i),
                  title: p[i],
                  onChanged: (_) => system.togglePriority(widget.date, i),
                ),
          ],
        ),
      );
    }
    return OnoCard(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Outcomes, not tasks. What must be true by tonight?',
              style: AppText.small()),
          for (var i = 0; i < 3; i++)
            Row(
              children: [
                SizedBox(
                  width: 24,
                  child: Text('${i + 1}',
                      style: AppText.serif(size: 20, color: AppColors.accent)),
                ),
                Expanded(
                  child: TextField(
                    controller: _c[i],
                    focusNode: _focus[i],
                    style: AppText.body(color: AppColors.white),
                    textInputAction: TextInputAction.next,
                    onChanged: (v) => system.setPriority(widget.date, i, v),
                    decoration: InputDecoration(
                      hintText: i == 0 ? 'Add the one that matters most' : 'Add another (optional)',
                      filled: false,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Inputs for someone with their own plan: review, deep work, movement
/// and what they are learning.
class _GeneralInputs extends StatelessWidget {
  final DateTime date;
  const _GeneralInputs({required this.date});

  @override
  Widget build(BuildContext context) {
    final system = context.watch<PersonalSystemProvider>();
    final due = system.dueCards(date).length;
    final focusH = system.focusMinutesInWeek(date) / 60;
    final moved = system.moveMinutesInWeek(date);
    final learning = system.learningWith('active');
    final tiles = [
      (
        Icons.style_rounded,
        AppColors.mind,
        'Review',
        due == 0 ? 'All caught up' : '$due cards due',
        'Your lessons, spaced · 5 min',
        '/review'
      ),
      (
        Icons.center_focus_strong_rounded,
        AppColors.skill,
        'Deep work',
        system.focusArea()?.name ?? 'One block, one thing',
        '${focusH.toStringAsFixed(focusH % 1 == 0 ? 0 : 1)} h this week',
        '/focus'
      ),
      (
        Icons.directions_walk_rounded,
        AppColors.body,
        'Move',
        // No targets before they've logged a move: a "0 of 150" on day one
        // is a verdict on a plan they haven't chosen.
        system.logsOf('move').isEmpty ? 'Log a walk' : '$moved of 150 min',
        system.logsOf('move').isEmpty
            ? 'Any movement counts'
            : '${system.strengthDaysInWeek(date)} of 2 strength days',
        '/move'
      ),
      (
        Icons.school_outlined,
        AppColors.skill,
        'Learning',
        learning.isEmpty ? 'Nothing active' : learning.first.text,
        'Learn it, then apply it',
        '/learning'
      ),
    ];
    return Column(
      children: [
        for (var i = 0; i < tiles.length; i += 2)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                for (final t in tiles.sublist(i, i + 2)) ...[
                  Expanded(
                    child: OnoCard(
                      padding: const EdgeInsets.all(14),
                      onTap: () => context.push(t.$6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(t.$1, size: 18, color: t.$2),
                              const SizedBox(width: 6),
                              Text(t.$3.toUpperCase(),
                                  style:
                                      AppText.eyebrow().copyWith(fontSize: 10)),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(t.$4,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.heading().copyWith(fontSize: 15)),
                          const SizedBox(height: 2),
                          Text(t.$5,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.small()),
                        ],
                      ),
                    ),
                  ),
                  if (t == tiles[i]) const SizedBox(width: 10),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _InputsStrip extends StatelessWidget {
  final DateTime date;
  final int month;
  const _InputsStrip({required this.date, required this.month});

  @override
  Widget build(BuildContext context) {
    final podcast = podcastFor(date);
    final scan = domainScanFor(date);
    final outfit = outfitFor(date);
    final system = context.watch<PersonalSystemProvider>();
    final book = system.planBook;
    final due = system.dueCards(date).length;
    final focusH = system.focusMinutesInWeek(date) / 60;
    final tiles = [
      (
        Icons.style_rounded,
        AppColors.mind,
        'Review',
        due == 0 ? 'All caught up' : '$due cards due',
        'Your lessons, a few minutes a day',
        '/review' as String?
      ),
      (
        Icons.center_focus_strong_rounded,
        AppColors.skill,
        'Deep work',
        artifactFor(month),
        '${focusH.toStringAsFixed(focusH % 1 == 0 ? 0 : 1)} h this week',
        '/focus' as String?
      ),
      (
        Icons.podcasts_rounded,
        AppColors.skill,
        'Drive',
        podcast.title,
        podcast.detail,
        null as String?
      ),
      (
        Icons.travel_explore_rounded,
        AppColors.steel,
        'Scan · 07:45',
        scan.title,
        scan.detail,
        '/tool/scan'
      ),
      (
        Icons.menu_book_rounded,
        AppColors.mind,
        'Lunch read',
        book.title,
        book.chapters,
        '/tool/read'
      ),
      (
        outfit.icon,
        AppColors.social,
        'Wear',
        outfit.occasion,
        outfit.formula,
        '/style'
      ),
    ];
    return SizedBox(
      height: 150,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: tiles.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (_, i) {
          final t = tiles[i];
          return SizedBox(
            width: 170,
            child: OnoCard(
              padding: const EdgeInsets.all(14),
              onTap: t.$6 == null ? null : () => context.push(t.$6!),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(t.$1, size: 18, color: t.$2),
                      const SizedBox(width: 6),
                      Text(t.$3.toUpperCase(),
                          style: AppText.eyebrow().copyWith(fontSize: 10)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(t.$4,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.heading().copyWith(fontSize: 15)),
                  const SizedBox(height: 4),
                  Expanded(
                    child: Text(t.$5,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.small()),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _BodyCard extends StatelessWidget {
  final DateTime date;
  const _BodyCard({required this.date});

  @override
  Widget build(BuildContext context) {
    final system = context.watch<PersonalSystemProvider>();
    final protein = system.proteinFor(date);
    final weight = system.latestWeight;
    final weighedThisWeek =
        system.logsOf('weight').any((l) => !l.date.isBefore(weekStartOf(date)));
    final gym = system.gymDayOn(date);
    final sessions = system.gymSessionsInWeek(date);

    return OnoCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: StatTile('$protein', 'protein today',
                    unit: '/150 g',
                    color: protein >= 150 ? AppColors.body : AppColors.white),
              ),
              Expanded(
                child: StatTile(
                    weight == null ? '—' : weight.toStringAsFixed(1),
                    'latest weight',
                    unit: 'kg'),
              ),
              Expanded(
                child: StatTile('$sessions', 'gym this week', unit: '/${system.gymDays.isEmpty ? 3 : system.gymDays.length}'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ThinBar(
              value: protein / 150,
              color: protein >= 150 ? AppColors.body : AppColors.accent),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final g in [20, 30, 40])
                ActionChip(
                  label: Text('+$g g protein'),
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    system.addProtein(date, g);
                  },
                ),
              if (!weighedThisWeek)
                ActionChip(
                  avatar: const Icon(Icons.monitor_weight_outlined, size: 16),
                  label: const Text('Weigh-in'),
                  onPressed: () => context.push('/log?add=weight'),
                ),
              ActionChip(
                avatar: Icon(
                    system.gymDone(date)
                        ? Icons.check_rounded
                        : Icons.fitness_center_rounded,
                    size: 16),
                label: Text(gym == null
                    ? 'Extra session'
                    : system.gymDone(date)
                        ? 'Day ${gym.letter} logged'
                        : 'Day ${gym.letter} · ${gym.name}'),
                onPressed: () => context.push('/gym'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CoachNote extends StatefulWidget {
  final int day;
  const _CoachNote({required this.day});

  @override
  State<_CoachNote> createState() => _CoachNoteState();
}

/// One question a day, answered in a line, saved as a note.
class _QuestionCard extends StatefulWidget {
  const _QuestionCard();

  @override
  State<_QuestionCard> createState() => _QuestionCardState();
}

class _QuestionCardState extends State<_QuestionCard> {
  final _answer = TextEditingController();
  final _focus = FocusNode();
  String? _loadedFor;
  String? _loadedAnswer;

  /// Loads the saved answer when the question changes (past midnight with
  /// ONO open) or the answer changes elsewhere (another device) — never
  /// over what is being typed.
  void _sync(PersonalSystemProvider system) {
    final q = system.questionOfTheDay.$2;
    final a = system.questionAnswer?.text ?? '';
    if (_loadedFor == q && _loadedAnswer == a) return;
    if (_focus.hasFocus && _loadedFor != null) return;
    _loadedFor = q;
    _loadedAnswer = a;
    _answer.text = a;
  }

  @override
  void dispose() {
    _answer.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final system = context.watch<PersonalSystemProvider>();
    _sync(system);
    final q = system.questionOfTheDay;
    return OnoCard(
      accent: AppColors.mind,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('QUESTION OF THE DAY',
              style: AppText.eyebrow(color: AppColors.mind)),
          const SizedBox(height: 8),
          Text(q.$2, style: AppText.serif(size: 22)),
          const SizedBox(height: 10),
          TextField(
            controller: _answer,
            focusNode: _focus,
            minLines: 1,
            maxLines: 4,
            style: AppText.body(color: AppColors.white),
            decoration: const InputDecoration(hintText: 'A line is enough'),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () {
                if (_answer.text.trim().isEmpty) {
                  toast(context, 'Write a line first.');
                  return;
                }
                system.answerQuestion(_answer.text);
                FocusManager.instance.primaryFocus?.unfocus();
                toast(context, 'Saved to your notes.');
              },
              child: Text(system.questionAnswer == null ? 'Save' : 'Update'),
            ),
          ),
        ],
      ),
    );
  }
}

class _CoachNoteState extends State<_CoachNote> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final tip = coachTipForDay(widget.day < 1 ? 1 : widget.day);
    return OnoCard(
      accent: AppColors.lane(tip.lane),
      onTap: () => setState(() => _open = !_open),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tip.lane.toUpperCase(),
              style: AppText.eyebrow(color: AppColors.lane(tip.lane))),
          const SizedBox(height: 8),
          Text(tip.title, style: AppText.serif(size: 22)),
          const SizedBox(height: 8),
          Text(tip.content,
              maxLines: _open ? null : 2,
              overflow: _open ? null : TextOverflow.ellipsis,
              style: AppText.body()),
          if (!_open)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('Read',
                  style: AppText.small(color: AppColors.accent)
                      .copyWith(fontWeight: FontWeight.w700)),
            ),
        ],
      ),
    );
  }
}

/// The mock's two numbers under Now: the daily list as a ring, and
/// today's three. One number and two words each.
/// Today B: one big ring — what is done of the day's list — and whether
/// the day holds.
class _TodayRing extends StatelessWidget {
  final DateTime date;
  final bool yesterday;
  final bool onDark;
  const _TodayRing(
      {required this.date, required this.yesterday, this.onDark = false});

  @override
  Widget build(BuildContext context) {
    final system = context.watch<PersonalSystemProvider>();
    final score = system.scoreFor(date);
    final total = system.itemIdsOn(date).length;
    final target = system.targetFor(date);
    final held = total > 0 && score >= target;
    final size = MediaQuery.sizeOf(context).height < 700 ? 150.0 : 180.0;
    return Semantics(
      label: '$score of $total daily items done${yesterday ? ' yesterday' : ' today'}'
          '${held ? ', the day holds' : ', $target holds the day'}',
      excludeSemantics: true,
      child: Center(
        child: GestureDetector(
          key: const Key('today-tiles'),
          onTap: () => context.go('/profile'),
          child: ScoreRing(
            progress: total == 0 ? 0 : (score / total).clamp(0, 1).toDouble(),
            size: size,
            stroke: 14,
            color: onDark ? AppColors.lime : null,
            track: onDark ? Colors.white.withValues(alpha: 0.18) : null,
            center: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('$score/$total',
                      style: AppText.number(
                          size: size * 0.24,
                          color: onDark ? AppColors.onForest : null)),
                ),
                Text(held ? 'held ✓' : '$target of $total holds it',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.small(
                            color: onDark
                                ? (held ? AppColors.lime : AppColors.onForestMuted)
                                : (held ? AppColors.accent : AppColors.grey))
                        .copyWith(fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _Pill({super.key, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.cardLight,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: SizedBox(
            height: 46,
            child: Center(
              child: Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.small(color: AppColors.white)
                      .copyWith(fontWeight: FontWeight.w600)),
            ),
          ),
        ),
      );
}


/// A chip on the forest block: lime when chosen, white 12% otherwise.

/// While the sections are tiles, the one thing the plan asks next stays in
/// view: the first open outcome of the week's three, else the week's drill.
String? _planNext(PersonalSystemProvider system, DateTime now) {
  for (final (i, o) in system.weekOutcomes(now).indexed) {
    if (o.trim().isNotEmpty && !system.weekOutcomeDone(now, i)) return 'Next: $o';
  }
  final area = system.focusArea();
  if (area != null) {
    final drill = system.drillFor(area, now);
    final reps = system.drillRepsThisWeek(area, drill, now);
    if (reps < PersonalSystemProvider.repsPerDrill) {
      return 'Practise ${PersonalSystemProvider.repsPerDrill == 2 ? 'twice' : '${PersonalSystemProvider.repsPerDrill} times'} this week: ${drill.title}${reps == 0 ? '' : ' · $reps done'}';
    }
  }
  return null;
}

typedef _Tile = ({String id, String name, String value, Widget Function() full});

/// Today's sections as tiles: name, one number, and the section in full.
List<_Tile> _sectionTiles(PersonalSystemProvider system, DateTime date,
    DateTime today, WeeklyBrief? brief) {
  final score = system.scoreFor(date);
  final total = system.itemIdsOn(date).length;
  final dial = (
    id: 'day',
    name: 'Your day',
    value: '$score/$total',
    full: () => _DaySection(date: date),
  );
  if (date != today) return [dial];
  final goals = system.activeGoals;
  final behind = goals
      .where((g) => const {'behind', 'past due'}.contains(system.goalPace(g)))
      .length;
  final area = system.focusArea();
  final (done, set) = system.weekOutcomeScore(today);
  final meetings = system
      .meetingsFor(today)
      .where(PersonalSystemProvider.isRealMeeting)
      .length;
  final due = system.dueCards(today).length;
  return [
    dial,
    if (goals.isNotEmpty)
      (
        id: 'goals',
        name: 'Goals',
        value: behind > 0 ? '$behind need a step' : '${goals.length} active',
        full: () => const _GoalsCard(),
      ),
    if (area != null)
      (
        id: 'growth',
        name: 'Growth',
        value: switch (system.repsIn(area.id, system.programMonth).length) {
          1 => '1 rep',
          final n => '$n reps',
        },
        full: () => _GrowthCard(now: today),
      ),
    (
      id: 'week',
      name: 'The week',
      value: set == 0 ? 'Set three' : '$done/$set',
      full: () => _WeekCard(now: today),
    ),
    (
      id: 'meetings',
      name: 'Meetings',
      value: '$meetings',
      full: () => _MeetingsCard(now: today),
    ),
    if (brief != null)
      (
        id: 'brief',
        name: 'Weekly brief',
        value: system.isDone('brief:seen:${brief.id}') ? 'Read' : 'New',
        full: () => _BriefCard(brief: brief),
      ),
    (
      id: 'inputs',
      name: 'Today\'s inputs',
      value: due == 0 ? 'Caught up' : '$due due',
      full: () => system.isBuiltInPerson
          ? _InputsStrip(date: today, month: system.programMonth)
          : _GeneralInputs(date: today),
    ),
    if (system.isBuiltInPerson)
      (
        id: 'body',
        name: 'Body',
        value: '${system.proteinFor(today)}/150 g',
        full: () => _BodyCard(date: today),
      ),
    (
      id: 'carry',
      name: 'Carry this',
      value: system.isBuiltInPerson ? 'Note' : 'Question',
      full: () => system.isBuiltInPerson
          ? _CoachNote(day: system.programDay)
          : const _QuestionCard(),
    ),
  ];
}

/// "Later today": the plan's next step, then the sections as a 2-column
/// grid of tiles.
class _LaterToday extends StatelessWidget {
  final String? next;
  final List<_Tile> tiles;
  const _LaterToday({required this.next, required this.tiles});

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const Key('later-today'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 22),
        Text('LATER TODAY', style: AppText.eyebrow()),
        if (next != null) ...[
          const SizedBox(height: 4),
          Text(next!,
              key: const Key('later-next'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppText.small(color: AppColors.accentSoft)),
        ],
        const SizedBox(height: 10),
        LayoutBuilder(builder: (context, c) {
          const gap = 10.0;
          final w = (c.maxWidth - gap) / 2;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final t in tiles)
                SizedBox(
                  width: w,
                  child: _SectionTile(tile: t),
                ),
            ],
          );
        }),
      ],
    );
  }
}

class _SectionTile extends StatelessWidget {
  final _Tile tile;
  const _SectionTile({required this.tile});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: '${tile.name}: ${tile.value}. Open',
        excludeSemantics: true,
        child: OnoCard(
          key: Key('tile-${tile.id}'),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          onTap: () => _openSection(context, tile),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tile.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.small()),
                const SizedBox(height: 4),
                Text(tile.value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.number(size: 20)),
              ],
            ),
          ),
        ),
      );
}

/// A section of Today in full, in a sheet over the tab bar.
void _openSection(BuildContext context, _Tile tile) {
  final body = tile.full();
  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: AppColors.background,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) => ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.88),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          key: Key('section-${tile.id}'),
          padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 8, AppSpace.gutter, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: AppColors.divider,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Text(tile.name, style: AppText.title()),
              const SizedBox(height: 8),
              body,
            ],
          ),
        ),
      ),
    ),
  );
}

/// "Your day": the Day Dial, in full.
class _DaySection extends StatelessWidget {
  final DateTime date;
  const _DaySection({required this.date});

  @override
  Widget build(BuildContext context) {
    final system = context.watch<PersonalSystemProvider>();
    final now = timeNow();
    return Center(
      child: GestureDetector(
        onTap: () => context.go('/program?tab=1'),
        child: DayDial(
          now: now,
          size: 240,
          schedule: system.scheduleFor(date),
          ticks: [
            for (final n in system.itemsOn(date))
              (lane: n.lane, done: system.isChecked(date, n.id))
          ],
          center: _DialCenter(
              now: now,
              score: system.scoreFor(date),
              total: system.itemIdsOn(date).length,
              target: system.targetFor(date),
              label: system.isBuiltInPerson ? null : _nextUp(system, date)),
        ),
      ),
    );
  }
}
