import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:go_router/go_router.dart';
import '../models/personal_system.dart';
import '../providers/personal_system_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/ono_ui.dart';
import '../time.dart';

/// This week's Big 3: outcomes that would make the week a win. From
/// Saturday the next week can be planned too.
class WeekScreen extends StatelessWidget {
  const WeekScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final system = context.watch<PersonalSystemProvider>();
    final now = timeNow();
    final week = weekStartOf(now);
    final next = week.plusDays(7);
    final planNext = now.weekday >= DateTime.saturday;
    final (done, set) = system.weekOutcomeScore(now);
    return OnoPage(
      showBack: true,
      // Week A: the three first, then the days, then something good.
      eyebrow: 'Week of ${shortDate(week)}',
      title: 'This week',
      children: [
        const SizedBox(height: 14),
        _Outcomes(
            key: ValueKey(dateKey(week)),
            week: week,
            tickable: true,
            label: 'THREE OUTCOMES${set == 0 ? '' : ' · $done/$set'}'),
        if (planNext) ...[
          SectionHeader('Next week · ${shortDate(next)}'),
          _Outcomes(
              key: ValueKey(dateKey(next)),
              week: next,
              tickable: false,
              label: 'NEXT WEEK\'S THREE'),
        ],
        const SizedBox(height: 16),
      ],
    );
  }
}

/// Monday to Sunday as dots: held (filled), not held (ringed), a day set
/// aside (soft) and days still ahead (dashed).
class _WeekDays extends StatelessWidget {
  final DateTime week;
  const _WeekDays({required this.week});

  @override
  Widget build(BuildContext context) {
    final system = context.watch<PersonalSystemProvider>();
    final today = system.logicalToday;
    var held = 0, counted = 0;
    final cells = <Widget>[];
    const names = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    for (var i = 0; i < 7; i++) {
      final d = week.plusDays(i);
      final future = d.isAfter(today) || d.isBefore(system.programStart);
      final excused = !future && (system.isExcused(d) || system.isPaused(d));
      final h = !future && system.isHeld(d);
      final open = d == today && !h;
      if (!future && !excused && !open) {
        counted++;
        if (h) held++;
      }
      final word = future
          ? 'ahead'
          : h
              ? 'held'
              : excused
                  ? 'set aside'
                  : open
                      ? 'still open'
                      : 'not held';
      cells.add(Expanded(
        child: Semantics(
          label: '${weekdayName(d.weekday)}: $word',
          excludeSemantics: true,
          child: Column(
            children: [
              Text(names[i], style: AppText.small()),
              const SizedBox(height: 6),
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: h
                      ? AppColors.accent
                      : excused
                          ? AppColors.navy
                          : null,
                  border: h
                      ? null
                      : Border.all(
                          color: future
                              ? AppColors.divider
                              : open
                                  ? AppColors.accent
                                  : AppColors.faint,
                          width: future ? 1 : 2),
                ),
              ),
            ],
          ),
        ),
      ));
    }
    return OnoCard(
      key: const Key('week-days'),
      onTap: () => context.go('/log'),
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: cells),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Text(
                counted == 0 ? 'No days counted yet' : '$held of $counted days held',
                style: AppText.small()),
          ),
        ],
      ),
    );
  }
}

class _Outcomes extends StatefulWidget {
  final DateTime week;
  final bool tickable;
  final String label;
  const _Outcomes(
      {super.key, required this.week, required this.tickable, required this.label});

  @override
  State<_Outcomes> createState() => _OutcomesState();
}

class _OutcomesState extends State<_Outcomes> {
  late final List<TextEditingController> _c;
  late final TextEditingController _forward;

  @override
  void initState() {
    super.initState();
    final o = context.read<PersonalSystemProvider>().weekOutcomes(widget.week);
    _c = List.generate(3, (i) => TextEditingController(text: o[i]));
    _forward = TextEditingController(
        text: context.read<PersonalSystemProvider>().lookForward(widget.week)?.text ?? '');
  }

  @override
  void dispose() {
    for (final c in _c) {
      c.dispose();
    }
    _forward.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final system = context.watch<PersonalSystemProvider>();
    final proposals = system.proposedOutcomes(widget.week);
    final empty = _c.where((c) => c.text.trim().isEmpty).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _card(context, system),
        if (widget.tickable) ...[
          const SizedBox(height: 10),
          _WeekDays(week: widget.week),
        ],
        const SizedBox(height: 10),
        _forwardCard(system),
        // Not a blank page: what the goal, the growth area and the latest
        // feedback point to, in one tap.
        if (empty > 0 && proposals.isNotEmpty) ...[
          const SizedBox(height: 10),
          OnoCard(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('SUGGESTED FROM YOUR PLAN',
                    style: AppText.eyebrow(color: AppColors.accent)),
                const SizedBox(height: 6),
                for (final p in proposals.take(empty))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text('• ${p.text}',
                        style: AppText.body(color: AppColors.white)),
                  ),
                TextButton(
                  key: Key('use-proposals-${dateKey(widget.week)}'),
                  onPressed: () {
                    system.useProposedOutcomes(widget.week);
                    final o = system.weekOutcomes(widget.week);
                    setState(() {
                      for (var i = 0; i < 3; i++) {
                        _c[i].text = o[i];
                      }
                    });
                  },
                  style: TextButton.styleFrom(padding: EdgeInsets.zero),
                  child: Text(empty == 3 ? 'Use these' : 'Fill the empty ones'),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  /// Not a task: one good thing on the calendar, so the week isn't only
  /// outcomes.
  Widget _forwardCard(PersonalSystemProvider system) {
    final f = system.lookForward(widget.week);
    return OnoCard(
      padding: const EdgeInsets.fromLTRB(12, 6, 16, 6),
      child: Row(
        children: [
          if (widget.tickable)
            IconButton(
              key: Key('forward-done-${dateKey(widget.week)}'),
              tooltip: f?.happened == true ? 'It happened — undo' : 'It happened',
              visualDensity: VisualDensity.compact,
              onPressed: f == null
                  ? null
                  : () => system.markLookForward(
                      widget.week, f.happened == true ? null : true),
              icon: Icon(
                f?.happened == true
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                color: f?.happened == true ? AppColors.accent : AppColors.faint,
              ),
            )
          else
            SizedBox(
              width: 40,
              child: Center(
                child: Icon(Icons.favorite_border_rounded,
                    size: 20, color: AppColors.accent),
              ),
            ),
          Expanded(
            child: TextField(
              key: Key('forward-${dateKey(widget.week)}'),
              maxLines: null,
              controller: _forward,
              style: AppText.body(color: AppColors.white),
              onChanged: (v) {
                system.setLookForward(widget.week, v);
                setState(() {});
              },
              decoration: const InputDecoration(
                  labelText: 'To look forward to',
                  hintText: 'e.g. Friday dinner with a friend',
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false),
            ),
          ),
        ],
      ),
    );
  }

  Widget _card(BuildContext context, PersonalSystemProvider system) {
    return OnoCard(
      padding: const EdgeInsets.fromLTRB(12, 14, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 4),
            child: Text(widget.label, style: AppText.eyebrow()),
          ),
          for (var i = 0; i < 3; i++) ...[
            Row(
              children: [
                if (widget.tickable)
                  IconButton(
                    tooltip: 'Mark this outcome done',
                    visualDensity: VisualDensity.compact,
                    onPressed: _c[i].text.trim().isEmpty
                        ? null
                        : () => system.toggleWeekOutcome(widget.week, i),
                    icon: Icon(
                      system.weekOutcomeDone(widget.week, i)
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      color: system.weekOutcomeDone(widget.week, i)
                          ? AppColors.accent
                          : AppColors.faint,
                    ),
                  )
                else
                  SizedBox(
                    width: 40,
                    child: Center(
                      child: Text('${i + 1}',
                          style:
                              AppText.serif(size: 20, color: AppColors.accent)),
                    ),
                  ),
                Expanded(
                  child: TextField(
                    key: Key('week-${dateKey(widget.week)}-$i'),
                    controller: _c[i],
                    style: AppText.body(color: AppColors.white),
                    textInputAction: TextInputAction.next,
                    onChanged: (v) {
                      system.setWeekOutcome(widget.week, i, v);
                      setState(() {});
                    },
                    decoration: InputDecoration(
                        hintText: const [
                          'e.g. The hard email sent',
                          'e.g. Two evenings fully offline',
                          'e.g. Three workouts done',
                        ][i],
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false),
                  ),
                ),
              ],
            ),
            if (_c[i].text.trim().isNotEmpty && system.activeGoals.isNotEmpty)
              if (system.activeGoals
                      .where((g) => g.id == system.weekOutcomeGoal(widget.week, i))
                      .firstOrNull
                  case final g?)
                // Chosen: one short line; tapping it lets the goal change.
                Padding(
                  padding: const EdgeInsets.only(left: 40, bottom: 6),
                  child: InkWell(
                    key: Key('week-for-${dateKey(widget.week)}-$i'),
                    onTap: () => system.setWeekOutcomeGoal(widget.week, i, null),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 32),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text('for: ${g.text}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.small(color: AppColors.accent)),
                      ),
                    ),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.only(left: 40, bottom: 6),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final g in system.activeGoals)
                        ChoiceChip(
                          visualDensity: VisualDensity.compact,
                          label: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 200),
                            child: Text(g.text, overflow: TextOverflow.ellipsis),
                          ),
                          selected: false,
                          showCheckmark: false,
                          onSelected: (on) => system.setWeekOutcomeGoal(
                              widget.week, i, on ? g.id : null),
                        ),
                    ],
                  ),
                ),
          ],
        ],
      ),
    );
  }
}
