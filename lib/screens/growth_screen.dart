import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../data/emin_system.dart';
import '../data/growth_templates.dart';
import '../providers/personal_system_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/ono_ui.dart';
import '../time.dart';

/// The growth plan: one area a month, practised on real work, each rep
/// reflected on, with feedback from someone who sees it.
class GrowthScreen extends StatelessWidget {
  /// Choose next month's area (from the month review), leaving this
  /// month's alone.
  final bool next;
  const GrowthScreen({super.key, this.next = false});

  @override
  Widget build(BuildContext context) {
    final system = context.watch<PersonalSystemProvider>();
    if (next) {
      final m = system.programMonth + 1;
      final chosen = system.focusArea(m);
      return OnoPage(
        showBack: true,
        eyebrow: 'Month $m · growth plan',
        title: 'Next month\'s area',
        subtitle: chosen == null
            ? 'Decide now, while this month is fresh. It starts on day 1 of month $m.'
            : 'Chosen: ${chosen.name}. You can change it until month $m begins.',
        children: [
          if (system.monthGrowthLine(system.programMonth) case final l?) ...[
            const SizedBox(height: 12),
            Text('This month: $l',
                style: AppText.small(color: AppColors.white)),
          ],
          _Chooser(
              suggested: system.suggestedAreaFor(m).id,
              current: chosen?.id,
              month: m),
        ],
      );
    }
    final area = system.focusArea();
    return OnoPage(
      showBack: true,
      eyebrow: area == null
          ? 'Month ${system.programMonth} · growth plan'
          : 'Month ${system.programMonth} · day ${system.dayOfMonth}',
      title: area?.name ?? 'Choose what to grow',
      subtitle: area != null
          ? null
          : 'One area a month. Practise it on your real work, reflect on every rep, and ask someone who sees you do it.',
      children: area == null
          ? [
              if (system.programMonth > 1 &&
                  system.monthGrowthLine(system.programMonth - 1) != null) ...[
                const SizedBox(height: 12),
                Text(
                    'Last month: ${system.monthGrowthLine(system.programMonth - 1)}',
                    style: AppText.small(color: AppColors.white)),
              ],
              _Chooser(suggested: system.suggestedArea.id),
            ]
          : [_Plan(area: area)],
    );
  }
}

class _Chooser extends StatefulWidget {
  final String suggested;
  final String? current;

  /// The month being chosen for (null: this month).
  final int? month;
  const _Chooser({required this.suggested, this.current, this.month});

  @override
  State<_Chooser> createState() => _ChooserState();
}

class _ChooserState extends State<_Chooser> {
  late String _area = widget.current ?? widget.suggested;
  late int _rating = _startRating();

  /// Keeping last month's area starts from where it ended.
  int _startRating() {
    final system = context.read<PersonalSystemProvider>();
    final m = widget.month ?? system.programMonth;
    if (m > 1 && system.focusArea(m - 1)?.id == _area) {
      final (_, end) = system.focusRatings(m - 1);
      if (end != null) return end;
    }
    return 2;
  }

  @override
  Widget build(BuildContext context) {
    final system = context.read<PersonalSystemProvider>();
    Widget group(String title, List<GrowthArea> areas) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHeader(title),
            OnoCard(
              padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
              child: Column(
                children: [
                  for (final a in areas)
                    InkWell(
                      key: Key('area-${a.id}'),
                      onTap: () => setState(() => _area = a.id),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 10, 0, 10),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                                _area == a.id
                                    ? Icons.radio_button_checked_rounded
                                    : Icons.radio_button_unchecked_rounded,
                                size: 20,
                                color: _area == a.id
                                    ? AppColors.accent
                                    : AppColors.faint),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                      a.id == widget.suggested
                                          ? '${a.name} · suggested'
                                          : a.name,
                                      style: AppText.heading()),
                                  Text(a.bar, style: AppText.small()),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (system.isBuiltInPerson) ...[
          group('Career · ${activeProfile.targetRole}',
              growthAreas.where((a) => !a.personal).toList()),
          group('Personal', growthAreas.where((a) => a.personal).toList()),
        ],
        if (system.customAreas.isNotEmpty)
          group('Your own areas', system.customAreas),
        if (!system.isBuiltInPerson)
          group('Start from a template', [
            for (final t in areaTemplates)
              if (!system.customAreas.any((a) => a.name == t.name)) t
          ]),
        const SizedBox(height: 8),
        GhostButton('Create your own area',
            icon: Icons.add_rounded,
            onPressed: () => context.push('/growth/area')),
        const SectionHeader('Where are you now?'),
        Text('Pick the description that sounds like you today.',
            style: AppText.small()),
        const SizedBox(height: 8),
        _RatingRow(
            value: _rating,
            levels: levelsOf(system.areaById(_area)),
            onChanged: (v) => setState(() => _rating = v)),
        const SizedBox(height: 16),
        PrimaryButton(
            'Grow this for month ${widget.month ?? system.programMonth}',
            icon: Icons.trending_up_rounded, onPressed: () {
          system.focusOn(_area, startRating: _rating, month: widget.month);
          HapticFeedback.mediumImpact();
          if (widget.month != null) {
            toast(
                context, 'Set for month ${widget.month}. It starts on day 1.');
            if (Navigator.of(context).canPop()) Navigator.of(context).pop();
            return;
          }
          if (Navigator.of(context).canPop() && widget.current != null) {
            Navigator.of(context).pop();
          }
        }),
        const SizedBox(height: 16),
      ],
    );
  }
}

class _RatingRow extends StatelessWidget {
  final int value;
  final ValueChanged<int> onChanged;

  /// Level descriptions; the selected one shows under the chips.
  final List<String> levels;
  const _RatingRow(
      {required this.value, required this.onChanged, this.levels = const []});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              for (var i = 1; i <= 5; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text('$i'),
                    selected: value == i,
                    showCheckmark: false,
                    onSelected: (_) => onChanged(i),
                  ),
                ),
            ],
          ),
          if (levels.length == 5 && value >= 1 && value <= 5)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('$value · ${levels[value - 1]}',
                  key: const Key('level-description'),
                  style: AppText.small(color: AppColors.greyLight)),
            ),
        ],
      );
}

class _Plan extends StatelessWidget {
  final GrowthArea area;
  _Plan({required this.area});

  final _feedbackKey = GlobalKey();

  void _show(GlobalKey key) {
    final c = key.currentContext;
    if (c != null) {
      Scrollable.ensureVisible(c,
          duration: const Duration(milliseconds: 300), alignment: 0.05);
    }
  }

  void _levelsSheet(BuildContext context, GrowthArea area) {
    final levels = levelsOf(area);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: AppColors.card,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
          child: Column(
            key: const Key('growth-levels'),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Levels', style: AppText.title()),
              const SizedBox(height: 6),
              Text('Where you want to be: ${area.bar}', style: AppText.body()),
              const SizedBox(height: 12),
              for (var i = 0; i < levels.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text('${i + 1}  ${levels[i]}',
                      style: AppText.body(color: AppColors.white)),
                ),
              const SizedBox(height: 4),
              PrimaryButton('Done', onPressed: () => Navigator.of(ctx).pop()),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final system = context.watch<PersonalSystemProvider>();
    final now = timeNow();
    final drill = system.drillFor(area, now);
    final reps = system.repsIn(area.id, system.programMonth);
    final feedback = system.feedbackIn(area.id, system.programMonth);
    final (start, end) = system.focusRatings();
    final practised = reps.map((r) => r.str('drill')).toSet();
    final lessons = [
      for (final r in reps)
        if ((r.str('lesson') ?? '').trim().isNotEmpty) r.str('lesson')!.trim()
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 14),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                  child: _Tile(
                      key: const Key('growth-rating'),
                      big: '${start ?? '–'} → ${end ?? '?'}',
                      small: 'where you are · of 5')),
              const SizedBox(width: 10),
              Expanded(
                  child: _Tile(
                      big: '${reps.length}',
                      small: feedback.isEmpty
                          ? 'reps this month'
                          : 'reps this month · ${feedback.length} feedback')),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _DrillCard(
          area: area,
          drill: drill,
          onRep: () => _repSheet(context, system, drill),
        ),
        if (lessons.isNotEmpty) ...[
          const SizedBox(height: 12),
          SizedBox(
              width: double.infinity,
              child: OnoCard(
                key: const Key('growth-last-lesson'),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('LAST LESSON', style: AppText.eyebrow()),
                    const SizedBox(height: 6),
                    Text(lessons.first,
                        style: AppText.body(color: AppColors.white)),
                  ],
                ),
              )),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
                child: _Pill('Feedback',
                    key: const Key('growth-pill-feedback'),
                    onTap: () => _show(_feedbackKey))),
            const SizedBox(width: 8),
            Expanded(
                child: _Pill('Levels',
                    key: const Key('growth-pill-levels'),
                    onTap: () => _levelsSheet(context, area))),
            const SizedBox(width: 8),
            Expanded(
                child: _Pill('Proof',
                    key: const Key('growth-pill-proof'),
                    onTap: () => system.skillProof() != null
                        ? context.push('/proof')
                        : toast(context,
                            'Log a rep first. Proof shows where you began and where you are now.'))),
          ],
        ),
        if (reps.isNotEmpty) ...[
          const SectionHeader('What you\'re learning'),
          for (final r in reps.take(4))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OnoCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${r.str('drill')} · ${shortDate(r.date)}',
                        style: AppText.eyebrow()),
                    const SizedBox(height: 4),
                    Text(
                        (r.str('lesson') ?? '').isNotEmpty
                            ? r.str('lesson')!
                            : r.text,
                        style: AppText.body(color: AppColors.white)),
                    if ((r.str('next') ?? '').isNotEmpty)
                      Text('Next time: ${r.str('next')}',
                          style: AppText.small()),
                  ],
                ),
              ),
            ),
        ],
        SectionHeader('Ask for feedback', key: _feedbackKey),
        OnoCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Ask one person who sees you do it:',
                  style: AppText.small()),
              const SizedBox(height: 6),
              Text('"${area.ask}"',
                  style: AppText.serif(size: 20, color: AppColors.white)),
              const SizedBox(height: 6),
              Text('Then just listen. Say thank you, not "but".',
                  style: AppText.small()),
              const SizedBox(height: 10),
              GhostButton('Copy the ask', icon: Icons.copy_rounded,
                  onPressed: () {
                Clipboard.setData(ClipboardData(
                    text:
                        'Quick question, I\'m working on ${area.name.toLowerCase()}: ${area.ask} One honest sentence is plenty.'));
                toast(context,
                    'Copied. Send it to one person who sees you do it.');
              }),
              const SizedBox(height: 8),
              GhostButton('Log what they said',
                  icon: Icons.record_voice_over_outlined,
                  onPressed: () => _feedbackSheet(context, system)),
              for (final f in feedback.take(3))
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                      '${f.str('from')}: "${f.text}"${(f.str('action') ?? '').isEmpty ? '' : ' → ${f.str('action')}'}',
                      style: AppText.small(color: AppColors.greyLight)),
                ),
            ],
          ),
        ),
        const SectionHeader('All ways to practise'),
        OnoCard(
          padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
          child: Column(
            children: [
              for (final d in system.drillsOf(area))
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  shape: const Border(),
                  leading: Icon(
                      practised.contains(d.title)
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 20,
                      color: practised.contains(d.title)
                          ? AppColors.accent
                          : AppColors.faint),
                  title: Text(d.title,
                      style: AppText.body(color: AppColors.white)),
                  childrenPadding: const EdgeInsets.fromLTRB(0, 0, 8, 12),
                  expandedCrossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(d.how,
                        style: AppText.small(color: AppColors.greyLight)),
                    const SizedBox(height: 4),
                    Text('Signal: ${d.signal}', style: AppText.small()),
                    TextButton(
                      onPressed: () => _repSheet(context, system, d),
                      child: const Text('Log a rep'),
                    ),
                  ],
                ),
            ],
          ),
        ),
        Row(
          children: [
            TextButton.icon(
              onPressed: () => _addDrillSheet(context, system),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add your own practice'),
            ),
            const Spacer(),
            if (area.custom)
              TextButton(
                onPressed: () => context.push('/growth/area?id=${area.id}'),
                child: const Text('Edit area'),
              ),
          ],
        ),
        const SectionHeader('End of the month'),
        OnoCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                  system.dayOfMonth < 22 && end == null
                      ? 'From day 22: rate yourself again against where you want to be, after a few weeks of practice. The gap is what you grew.'
                      : 'Rate yourself again against where you want to be. The gap is what you grew.',
                  style: AppText.small()),
              if (start != null) ...[
                const SizedBox(height: 6),
                Text('You started the month at $start.',
                    style: AppText.small(color: AppColors.white)),
              ],
              if (lessons.isNotEmpty || feedback.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text('WHAT YOU HAVE TO GO ON', style: AppText.eyebrow()),
                for (final l in lessons.take(4))
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('• $l',
                        style: AppText.small(color: AppColors.white)),
                  ),
                for (final f in feedback.take(3))
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                        '• ${(f.str('from') ?? '').isEmpty ? 'Someone' : f.str('from')} said: "${f.text}"',
                        style: AppText.small(color: AppColors.white)),
                  ),
              ],
              const SizedBox(height: 8),
              _RatingRow(
                  value: end ?? 0,
                  levels: levelsOf(area),
                  onChanged: (v) {
                    system.rateFocusEnd(v);
                    toast(
                        context,
                        start == null || v <= start
                            ? 'Rated $v. Keep this area next month if it isn\'t moving yet.'
                            : 'Up ${v - start} since the start of the month.');
                  }),
            ],
          ),
        ),
        if (system.skillProof() != null) ...[
          const SizedBox(height: 10),
          OnoCard(
            padding: EdgeInsets.zero,
            child: LinkRow(
              key: const Key('growth-proof'),
              icon: Icons.workspace_premium_outlined,
              color: AppColors.skill,
              title: 'Proof of skill',
              subtitle: 'Before and after this month, and a card to share',
              onTap: () => context.push('/proof'),
            ),
          ),
        ],
        const SizedBox(height: 10),
        Center(
          child: TextButton(
            onPressed: () => _changeArea(context, system),
            child: const Text('Change this month\'s area'),
          ),
        ),
        if (system.growthHistory.length > 1) ...[
          const SectionHeader('Earlier months'),
          // This program's earlier months only, counted by program month.
          for (final h in system.growthHistory.where((h) =>
              system.cycleOf(h) == system.cycle &&
              (h.number('month')?.toInt() ?? 0) < system.programMonth))
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                  'Month ${h.number('month')} · ${system.areaById(h.str('area') ?? '').name} · '
                  '${h.number('start') ?? '–'} → ${h.number('end') ?? '–'} · '
                  '${system.repsIn(h.str('area') ?? '', h.number('month')?.toInt() ?? 0).length} times practised',
                  style: AppText.small(color: AppColors.greyLight)),
            ),
        ],
        const SizedBox(height: 16),
      ],
    );
  }

  void _addDrillSheet(BuildContext context, PersonalSystemProvider system) {
    final c = List.generate(3, (_) => TextEditingController());
    const hints = [
      'Drill name',
      'What exactly to do',
      'How you\'ll know it worked'
    ];
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
            20, 20, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Your own practice', style: AppText.title()),
            for (var i = 0; i < 3; i++) ...[
              const SizedBox(height: 8),
              TextField(
                controller: c[i],
                minLines: i == 1 ? 2 : 1,
                maxLines: i == 1 ? 4 : 2,
                style: AppText.body(color: AppColors.white),
                decoration: InputDecoration(hintText: hints[i]),
              ),
            ],
            const SizedBox(height: 12),
            PrimaryButton('Add it', icon: Icons.check_rounded, onPressed: () {
              if (c[0].text.trim().isEmpty) {
                toast(ctx, 'Name it first.');
                return;
              }
              system.addDrill(area,
                  Drill(c[0].text.trim(), c[1].text.trim(), c[2].text.trim()));
              Navigator.of(ctx).pop();
            }),
          ],
        ),
      ),
    );
  }

  void _changeArea(BuildContext context, PersonalSystemProvider system) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => ChangeNotifierProvider.value(
        value: system,
        child: OnoPage(
          showBack: true,
          eyebrow: 'Month ${system.programMonth}',
          title: 'Change area',
          children: [
            _Chooser(suggested: system.suggestedArea.id, current: area.id),
          ],
        ),
      ),
    ));
  }

  void _repSheet(
      BuildContext context, PersonalSystemProvider system, Drill drill) {
    final c = List.generate(4, (_) => TextEditingController());
    // The two that matter first; noticing and next time behind "more".
    const prompts = [
      ('What did you do?', 'The situation, briefly'),
      ('The lesson', 'One sentence you\'d tell someone just starting'),
      ('What did you notice?', 'In them, in you — what actually happened'),
      ('Next time I will…', 'One specific change'),
    ];
    var more = false;
    String? feedbackFrom;
    bool? stretch;
    final subskill = TextEditingController();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      builder: (ctx) => StatefulBuilder(
          builder: (ctx, setSheet) => Padding(
                padding: EdgeInsets.fromLTRB(
                    20, 20, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(drill.title, style: AppText.title()),
                      for (var i = 0; i < (more ? 4 : 2); i++) ...[
                        const SizedBox(height: 10),
                        Text(prompts[i].$1,
                            style: AppText.small(color: AppColors.white)),
                        const SizedBox(height: 4),
                        TextField(
                          controller: c[i],
                          minLines: 1,
                          maxLines: 3,
                          style: AppText.body(color: AppColors.white),
                          decoration: InputDecoration(hintText: prompts[i].$2),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Text('Feedback from',
                          style: AppText.small(color: AppColors.white)),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final f
                              in PersonalSystemProvider.feedbackSources.entries)
                            ChoiceChip(
                              key: Key('rep-feedback-${f.key}'),
                              label: Text(f.value),
                              selected: feedbackFrom == f.key,
                              showCheckmark: false,
                              onSelected: (on) => setSheet(
                                  () => feedbackFrom = on ? f.key : null),
                            ),
                        ],
                      ),
                      if (more) ...[
                        const SizedBox(height: 10),
                        TextField(
                          controller: subskill,
                          style: AppText.body(color: AppColors.white),
                          decoration: const InputDecoration(
                              labelText: 'The one sub-skill this rep worked on',
                              hintText:
                                  'e.g. the first 30 seconds, pausing before answering'),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          value: stretch ?? false,
                          onChanged: (v) => setSheet(() => stretch = v),
                          title: Text('Just beyond comfort',
                              style: AppText.body(color: AppColors.white)),
                          subtitle: Text('Hard enough to fail sometimes',
                              style: AppText.small()),
                        ),
                      ],
                      if (!more)
                        TextButton(
                          onPressed: () => setSheet(() => more = true),
                          child: const Text(
                              'More: what you noticed, next time, the sub-skill'),
                        ),
                      const SizedBox(height: 14),
                      PrimaryButton('Save the rep', icon: Icons.check_rounded,
                          onPressed: () {
                        if (c[0].text.trim().isEmpty) {
                          toast(ctx, 'Write what you did first.');
                          return;
                        }
                        system.logRep(area, drill,
                            did: c[0].text,
                            lesson: c[1].text,
                            noticed: c[2].text,
                            next: c[3].text,
                            subskill: subskill.text,
                            feedbackFrom: feedbackFrom,
                            stretch: stretch);
                        Navigator.of(ctx).pop();
                        HapticFeedback.mediumImpact();
                        toast(context, 'Saved. That\'s how you grow.');
                      }),
                    ],
                  ),
                ),
              )),
    );
  }

  void _feedbackSheet(BuildContext context, PersonalSystemProvider system) {
    final from = TextEditingController();
    final said = TextEditingController();
    final action = TextEditingController();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
            20, 20, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Feedback', style: AppText.title()),
              const SizedBox(height: 10),
              TextField(
                  controller: from,
                  style: AppText.body(color: AppColors.white),
                  decoration: const InputDecoration(hintText: 'From whom')),
              const SizedBox(height: 8),
              TextField(
                  controller: said,
                  minLines: 2,
                  maxLines: 4,
                  style: AppText.body(color: AppColors.white),
                  decoration: const InputDecoration(
                      hintText: 'What they said, in their words')),
              const SizedBox(height: 8),
              TextField(
                  controller: action,
                  style: AppText.body(color: AppColors.white),
                  decoration: const InputDecoration(
                      hintText: 'What you\'ll do with it')),
              const SizedBox(height: 14),
              PrimaryButton('Save', icon: Icons.check_rounded, onPressed: () {
                if (said.text.trim().isEmpty) {
                  toast(ctx, 'Write what they said first.');
                  return;
                }
                system.logFeedback(area,
                    from: from.text.trim().isEmpty ? 'Someone' : from.text,
                    said: said.text,
                    action: action.text);
                Navigator.of(ctx).pop();
                toast(context, 'Saved. Thank them — then act on one thing.');
              }),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  final String big;
  final String small;
  const _Tile({super.key, required this.big, required this.small});

  @override
  Widget build(BuildContext context) => OnoCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(big, style: AppText.title()),
            const SizedBox(height: 2),
            Text(small, style: AppText.small()),
          ],
        ),
      );
}

class _Pill extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _Pill(this.label, {super.key, required this.onTap});

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.cardLight,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 46),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.heading()),
              ),
            ),
          ),
        ),
      );
}

/// This week's drill, in the accent colour: what to do, how far this week,
/// one button to log a rep.
class _DrillCard extends StatelessWidget {
  final GrowthArea area;
  final Drill drill;
  final VoidCallback onRep;
  const _DrillCard(
      {required this.area, required this.drill, required this.onRep});

  @override
  Widget build(BuildContext context) {
    final system = context.watch<PersonalSystemProvider>();
    final done = system.drillRepsThisWeek(area, drill, timeNow());
    const goal = PersonalSystemProvider.repsPerDrill;
    final next = system.lastNextStep(area);
    return Container(
      key: const Key('growth-drill'),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
          color: AppColors.accent, borderRadius: BorderRadius.circular(20)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('THIS WEEK\'S DRILL',
              style: AppText.eyebrow(
                  color: AppColors.ink.withValues(alpha: 0.75))),
          const SizedBox(height: 8),
          Text(drill.title, style: AppText.title(color: AppColors.ink)),
          const SizedBox(height: 6),
          Text(drill.how,
              style:
                  AppText.body(color: AppColors.ink.withValues(alpha: 0.85))),
          Text('You\'ll know it worked: ${drill.signal}',
              style:
                  AppText.small(color: AppColors.ink.withValues(alpha: 0.75))),
          if (next != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('Last time you said: $next',
                  style: AppText.small(
                      color: AppColors.ink.withValues(alpha: 0.85))),
            ),
          const SizedBox(height: 12),
          Semantics(
            label: '$done of $goal reps this week',
            child: Row(
              children: [
                for (var i = 0; i < goal; i++)
                  Container(
                    width: 28,
                    height: 6,
                    margin: const EdgeInsets.only(right: 6),
                    decoration: BoxDecoration(
                        color: AppColors.ink
                            .withValues(alpha: i < done ? 1 : 0.35),
                        borderRadius: BorderRadius.circular(3)),
                  ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text('${done.clamp(0, 99)} of $goal reps',
                      style: AppText.small(color: AppColors.ink)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              key: const Key('growth-log-rep'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.ink,
                foregroundColor: AppColors.accent,
                minimumSize: const Size.fromHeight(50),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: onRep,
              child: Text('Log a rep',
                  style: AppText.heading(color: AppColors.accent)),
            ),
          ),
        ],
      ),
    );
  }
}
