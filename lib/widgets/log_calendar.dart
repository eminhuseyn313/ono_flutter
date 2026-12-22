import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/personal_system.dart';
import '../providers/personal_system_provider.dart';
import '../theme/app_theme.dart';
import 'ono_ui.dart';

/// How a day stands on the calendar. A missed day is information, never a
/// mark against them: it is drawn the quietest.
enum DayMark { held, minimum, setAside, missed, open, none }

DayMark dayMarkFor(PersonalSystemProvider system, DateTime day) {
  final d = dayOnly(day);
  final today = system.logicalToday;
  if (d.isAfter(today) || d.isBefore(dayOnly(system.journeyStart))) {
    return DayMark.none;
  }
  if (system.isPaused(d) || system.isExcused(d)) return DayMark.setAside;
  if (system.isHeld(d)) {
    return system.isMinimumDay(d) ? DayMark.minimum : DayMark.held;
  }
  if (d == today) return DayMark.open;
  // Before anything was ever ticked there is nothing to have missed.
  final first = system.firstTickDay;
  if (first == null || d.isBefore(dayOnly(first))) return DayMark.none;
  return DayMark.missed;
}

String dayMarkWords(PersonalSystemProvider system, DateTime day) {
  final d = dayOnly(day);
  final n = system.itemIdsOn(d).length;
  final score = system.scoreFor(d);
  return switch (dayMarkFor(system, d)) {
    DayMark.held => 'Held · $score of $n',
    DayMark.minimum => 'Minimum day · held on the small version',
    DayMark.setAside => switch (system.hardDayOn(d)) {
        'sick' => 'Sick day · set aside',
        'pass' => 'Emergency skip · set aside',
        _ => system.isPaused(d) ? 'Paused · set aside' : 'Rest · set aside',
      },
    DayMark.missed => 'Not held · $score of $n, just information',
    DayMark.open => 'Today · $score of ${system.targetFor(d)} so far',
    DayMark.none => '',
  };
}

/// The Log's month at a glance: a mark per day, how many entries it has,
/// and the last day of each program month. Flip months with the arrows or
/// a swipe; tap a day to see only its entries.
class LogCalendar extends StatefulWidget {
  /// Entries per day (`dateKey`), for the current filter.
  final Map<String, int> counts;
  final DateTime? selected;
  final ValueChanged<DateTime?> onSelect;

  const LogCalendar(
      {super.key, required this.counts, required this.selected, required this.onSelect});

  @override
  State<LogCalendar> createState() => _LogCalendarState();
}

class _LogCalendarState extends State<LogCalendar> {
  DateTime? _month;
  int _direction = 1;

  DateTime _firstOf(DateTime d) => DateTime(d.year, d.month);

  @override
  Widget build(BuildContext context) {
    final system = context.watch<PersonalSystemProvider>();
    final today = system.logicalToday;
    final latest = _firstOf(today);
    final earliestDay = [
      dayOnly(system.journeyStart),
      for (final k in widget.counts.keys) DateTime.parse(k),
    ].reduce((a, b) => a.isBefore(b) ? a : b);
    final earliest = _firstOf(earliestDay);
    final month = _month ?? latest;
    final canBack = month.isAfter(earliest);
    final canForward = month.isBefore(latest);
    void flip(int by) {
      final next = DateTime(month.year, month.month + by);
      if (next.isBefore(earliest) || next.isAfter(latest)) return;
      setState(() {
        _direction = by;
        _month = next;
      });
    }

    // The last day of each program month (its review is due then).
    final monthEnds = <String>{
      for (var m = 1; m <= system.programMonths; m++)
        dateKey(system.dateForProgramDay(30 * m)),
    };
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final lead = DateTime(month.year, month.month, 1).weekday - 1;
    final length = DateTime(month.year, month.month + 1, 0).day;

    Widget cell(int day) {
      final d = DateTime(month.year, month.month, day);
      final key = dateKey(d);
      final mark = dayMarkFor(system, d);
      final count = widget.counts[key] ?? 0;
      final isEnd = monthEnds.contains(key);
      final isSel = widget.selected != null && dateKey(widget.selected!) == key;
      final isToday = key == dateKey(today);
      final (bg, fg) = switch (mark) {
        DayMark.held => (AppColors.accent.withValues(alpha: 0.16), AppColors.accent),
        DayMark.minimum => (AppColors.accent.withValues(alpha: 0.07), AppColors.accent),
        _ => (Colors.transparent, AppColors.white),
      };
      final icon = switch (mark) {
        DayMark.held => Icon(Icons.circle, size: 7, color: AppColors.accent),
        DayMark.minimum =>
          Icon(Icons.circle_outlined, size: 8, color: AppColors.accent),
        DayMark.setAside =>
          Icon(Icons.pause_rounded, size: 10, color: AppColors.grey),
        DayMark.missed => Icon(Icons.circle, size: 3, color: AppColors.faint),
        _ => const SizedBox(height: 8),
      };
      final words = [
        '${d.day} ${monthName(d.month)}',
        if (isToday) 'today',
        if (dayMarkWords(system, d) case final w when w.isNotEmpty) w,
        if (count > 0) count == 1 ? '1 entry' : '$count entries',
        if (isEnd) 'end of a program month',
      ].join(', ');
      return Semantics(
        button: true,
        selected: isSel,
        label: words,
        excludeSemantics: true,
        child: InkWell(
          key: ValueKey('log-day-$key'),
          borderRadius: BorderRadius.circular(10),
          onTap: () => widget.onSelect(isSel ? null : d),
          child: Container(
            height: 48,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isSel
                    ? AppColors.white
                    : isToday
                        ? AppColors.accent
                        : Colors.transparent,
                width: isSel ? 2 : 1,
              ),
            ),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('$day',
                          style: AppText.number(size: 13, color: fg)),
                      const SizedBox(height: 3),
                      icon,
                    ],
                  ),
                ),
                if (isEnd)
                  Positioned(
                    left: 3,
                    top: 3,
                    child: Icon(Icons.flag_rounded,
                        size: 10, color: AppColors.skill),
                  ),
                if (count > 0)
                  Positioned(
                    right: 2,
                    top: 2,
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 15),
                      height: 15,
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.cardLight,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(count > 9 ? '9+' : '$count',
                          style: AppText.small(color: AppColors.greyLight)
                              .copyWith(fontSize: 9, height: 1)),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    final grid = Column(
      key: ValueKey('${month.year}-${month.month}'),
      children: [
        Row(
          children: [
            for (final w in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
              Expanded(
                child: Center(
                    child: Text(w, style: AppText.small(color: AppColors.grey))),
              ),
          ],
        ),
        const SizedBox(height: 4),
        for (var row = 0; row * 7 < lead + length; row++)
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Row(
              children: [
                for (var col = 0; col < 7; col++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 1.5),
                      child: switch (row * 7 + col - lead + 1) {
                        final day when day >= 1 && day <= length => cell(day),
                        _ => const SizedBox(height: 48),
                      },
                    ),
                  ),
              ],
            ),
          ),
      ],
    );

    return OnoCard(
      key: const Key('log-calendar'),
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                key: const Key('log-month-back'),
                tooltip: 'Previous month',
                onPressed: canBack ? () => flip(-1) : null,
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Expanded(
                child: Text('${monthName(month.month)} ${month.year}',
                    textAlign: TextAlign.center, style: AppText.heading()),
              ),
              IconButton(
                key: const Key('log-month-forward'),
                tooltip: 'Next month',
                onPressed: canForward ? () => flip(1) : null,
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
          GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragEnd: (e) {
              final v = e.primaryVelocity ?? 0;
              if (v > 200) flip(-1);
              if (v < -200) flip(1);
            },
            child: ClipRect(
              child: AnimatedSwitcher(
                duration: reduce ? Duration.zero : const Duration(milliseconds: 260),
                transitionBuilder: (child, anim) {
                  final incoming = child.key == grid.key;
                  final from = (incoming ? _direction : -_direction).toDouble();
                  return SlideTransition(
                    position: Tween<Offset>(
                            begin: Offset(from * 0.35, 0), end: Offset.zero)
                        .animate(anim),
                    child: FadeTransition(opacity: anim, child: child),
                  );
                },
                layoutBuilder: (current, previous) => Stack(
                  alignment: Alignment.topCenter,
                  children: [...previous, if (current != null) current],
                ),
                child: grid,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            runSpacing: 4,
            children: [
              _legend(Icon(Icons.circle, size: 7, color: AppColors.accent), 'held'),
              _legend(Icon(Icons.circle_outlined, size: 8, color: AppColors.accent),
                  'minimum'),
              _legend(Icon(Icons.pause_rounded, size: 10, color: AppColors.grey),
                  'set aside'),
              _legend(Icon(Icons.circle, size: 3, color: AppColors.faint), 'missed'),
              _legend(Icon(Icons.flag_rounded, size: 10, color: AppColors.skill),
                  'month end'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _legend(Widget icon, String word) => ExcludeSemantics(
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          icon,
          const SizedBox(width: 4),
          Text(word, style: AppText.small(color: AppColors.grey)),
        ]),
      );
}
