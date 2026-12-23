import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../models/personal_system.dart';
import '../providers/personal_system_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/ono_ui.dart';
import '../time.dart';

/// Fifteen-second morning check-in: energy, mood, sleep, shoulder pain and
/// morning stiffness. A painful or stiff morning turns the day's gym session
/// shoulder-sparing. The log is for you and your doctor — ONO never
/// changes medication or supplements.
class CheckinScreen extends StatefulWidget {
  const CheckinScreen({super.key});

  @override
  State<CheckinScreen> createState() => _CheckinScreenState();
}

const energyLabels = ['Drained', 'Low', 'OK', 'Good', 'Sharp'];
const moodLabels = [
  'Very unpleasant',
  'Unpleasant',
  'Neutral',
  'Pleasant',
  'Very pleasant'
];
const stiffnessLabels = ['None', '< 15 min', '15–30 min', '30–60 min', '60+ min'];

class _CheckinScreenState extends State<CheckinScreen> {
  int _energy = 3; // 1–5
  int _mood = 0; // −2 … +2
  double _sleep = 7.5;
  int _pain = 0; // 0–10
  int _stiffness = 0; // bucket 0–4
  bool _loaded = false;
  bool _sleepFromHealth = false;
  final _feelings = <String>[];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    final system = context.read<PersonalSystemProvider>();
    final c = system.checkinFor(dayOnly(timeNow()));
    final fromHealth = system.sleepHoursFor(dayOnly(timeNow()));
    if (fromHealth != null) {
      _sleep = ((fromHealth * 2).round() / 2).clamp(0, 14).toDouble();
      _sleepFromHealth = true;
    }
    if (c != null) {
      _energy = c.number('energy')?.toInt() ?? _energy;
      _mood = c.number('mood')?.toInt() ?? _mood;
      _sleep = (c.number('sleep')?.toDouble() ?? _sleep).clamp(0, 14);
      _pain = c.number('pain')?.toInt() ?? _pain;
      _stiffness = c.number('stiffness')?.toInt() ?? _stiffness;
      _feelings.addAll([for (final f in (c.data['feelings'] as List? ?? const [])) '$f']);
      _step = 3;
      _existing = true;
    }
  }

  /// Check-in B: one question at a time. Step 0 energy, 1 sleep, 2 mood;
  /// the third tap saves. Step 3 is the result, with feelings, exact
  /// sleep and (where the plan asks) shoulders as optional extras.
  int _step = 0;
  bool _more = false;
  // Nothing looks chosen before the first answer, unless today's
  // check-in is being changed.
  bool _existing = false;

  static const _sleepChoices = [
    ('Under 6 h', 5.5),
    ('6–7 h', 6.5),
    ('7–8 h', 7.5),
    ('Over 8 h', 8.5),
  ];

  void _save({bool leave = false}) {
    final system = context.read<PersonalSystemProvider>();
    final today = dayOnly(timeNow());
    system.saveCheckin(today,
        energy: _energy,
        mood: _mood,
        sleep: _sleep,
        pain: _pain,
        stiffness: _stiffness,
        feelings: _feelings);
    HapticFeedback.mediumImpact();
    if (!leave) return;
    final gym = system.gymDayOn(today);
    toast(
        context,
        system.shoulderFlag(today)
            ? gym == null
                ? 'Logged. Shoulders flagged — go easy on them today.'
                : 'Logged. Today\'s Day ${gym.letter} is shoulder-sparing.'
            : 'Morning logged.');
    context.canPop() ? context.pop() : context.go('/home');
  }

  void _answer(VoidCallback set) {
    HapticFeedback.selectionClick();
    setState(() {
      set();
      _step++;
    });
    if (_step == 3) _save();
  }

  @override
  Widget build(BuildContext context) {
    final flagged = _pain >= 5 || _stiffness >= 3;
    // Shoulder pain and stiffness: only when the person's plan names
    // shoulder limits.
    final builtIn = context.watch<PersonalSystemProvider>().checksShoulders;
    final done = _step >= 3;
    final questions = [
      'How\'s your energy?',
      _sleepFromHealth ? 'Sleep: ${_fmtHours(_sleep)} h, says Apple Health' : 'How long did you sleep?',
      'And your mood?',
    ];
    Widget progress() => Row(
          children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: Container(
                  height: 5,
                  decoration: BoxDecoration(
                    color: i <= _step || done ? AppColors.accent : AppColors.divider,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ],
          ],
        );
    final low = _energy <= 2 || _sleep < 6;
    return OnoPage(
      showBack: true,
      eyebrow: done ? 'Checked in · 3 taps' : '${_step + 1} of 3',
      title: done ? (low ? 'Go gently today' : 'Ready for today') : 'Morning',
      bottomBar: done
          ? PrimaryButton('Done', icon: Icons.check_rounded,
              onPressed: () => _save(leave: true))
          : _step > 0
              ? GhostButton('Back a step',
                  onPressed: () => setState(() => _step--))
              : null,
      children: [
        const SizedBox(height: 14),
        Semantics(label: done ? 'Done' : 'Step ${_step + 1} of 3', child: progress()),
        if (!done) ...[
          const SizedBox(height: 48),
          Center(
            child: Text(questions[_step],
                key: Key('checkin-q-$_step'),
                textAlign: TextAlign.center,
                style: AppText.title()),
          ),
          const SizedBox(height: 24),
          if (_step == 0)
            _Dots(
              keyPrefix: 'checkin-energy',
              labels: energyLabels,
              selected: _existing ? _energy - 1 : -1,
              ends: ('Empty', 'Full'),
              onSelected: (i) => _answer(() => _energy = i + 1),
            )
          else if (_step == 1)
            Column(
              children: [
                for (final (label, h) in _sleepChoices) ...[
                  _Option(
                    key: Key('checkin-sleep-$h'),
                    label: label,
                    selected: (_existing || _sleepFromHealth) && (_sleep - h).abs() < 0.5,
                    onTap: () => _answer(() {
                      // A night Health measured keeps its exact hours when
                      // the bucket agrees with it.
                      if (!(_sleepFromHealth && (_sleep - h).abs() < 0.5)) _sleep = h;
                    }),
                  ),
                  const SizedBox(height: 10),
                ],
              ],
            )
          else
            _Dots(
              keyPrefix: 'checkin-mood',
              labels: moodLabels,
              selected: _existing ? _mood + 2 : -1,
              ends: ('Low', 'Great'),
              onSelected: (i) => _answer(() => _mood = i - 2),
            ),
        ] else ...[
          const SizedBox(height: 16),
          Text(
              low
                  ? 'A minimum day is a fair choice. Today can ask for less.'
                  : 'Today can ask for your full plan.',
              style: AppText.body()),
          const SizedBox(height: 16),
          OnoCard(
            key: const Key('checkin-summary'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Energy: ${energyLabels[_energy - 1]}', style: AppText.body(color: AppColors.white)),
                const SizedBox(height: 6),
                Text('Sleep: ${_fmtHours(_sleep)} h', style: AppText.body(color: AppColors.white)),
                const SizedBox(height: 6),
                Text('Mood: ${moodLabels[_mood + 2]}', style: AppText.body(color: AppColors.white)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (!_more && !builtIn)
            GhostButton('Add feelings or exact sleep (optional)',
                key: const Key('checkin-more'),
                onPressed: () => setState(() => _more = true)),
          if (_more || builtIn) ...[
            _Section(
              label: 'Energy',
              child: _Choices(
                labels: energyLabels,
                selected: _energy - 1,
                onSelected: (i) => setState(() => _energy = i + 1),
              ),
            ),
            _Section(
              label: 'Mood',
              child: _Choices(
                labels: moodLabels,
                selected: _mood + 2,
                onSelected: (i) => setState(() => _mood = i - 2),
              ),
            ),
            _Section(
              label: 'Name it (optional, up to two)',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final group in PersonalSystemProvider.feelingWords.entries)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final w in group.value)
                            FilterChip(
                              key: Key('feeling-$w'),
                              label: Text(w),
                              tooltip: group.key,
                              selected: _feelings.contains(w),
                              showCheckmark: false,
                              visualDensity: VisualDensity.compact,
                              onSelected: (on) => setState(() {
                                if (!on) {
                                  _feelings.remove(w);
                                } else if (_feelings.length < PersonalSystemProvider.maxFeelings) {
                                  _feelings.add(w);
                                } else {
                                  _feelings
                                    ..removeAt(0)
                                    ..add(w);
                                }
                              }),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            _Section(
              label: _sleepFromHealth
                  ? 'Sleep last night · Apple Health'
                  : 'Sleep last night',
              trailing: '${_fmtHours(_sleep)} h',
              child: Slider(
                value: _sleep,
                min: 0,
                max: 14,
                divisions: 28,
                label: '${_fmtHours(_sleep)} h',
                onChanged: (v) => setState(() => _sleep = v),
              ),
            ),
          ],
          if (builtIn) ...[
            _Section(
              label: 'Shoulder pain',
              trailing: '$_pain / 10',
              child: Slider(
                value: _pain.toDouble(),
                max: 10,
                divisions: 10,
                label: '$_pain',
                onChanged: (v) => setState(() => _pain = v.round()),
              ),
            ),
            _Section(
              label: 'Morning stiffness',
              child: _Choices(
                labels: stiffnessLabels,
                selected: _stiffness,
                onSelected: (i) => setState(() => _stiffness = i),
              ),
            ),
            const SizedBox(height: 16),
            OnoCard(
              accent: flagged ? AppColors.warning : AppColors.body,
              padding: const EdgeInsets.all(14),
              child: Text(
                flagged
                    ? 'Shoulder-sparing day: presses, flyes and pulldowns are swapped for legs and trunk work. Stiffness past 30 minutes most mornings is worth mentioning to your doctor.'
                    : 'Normal training day.',
                style: AppText.small(color: AppColors.greyLight),
              ),
            ),
          ],
        ],
      ],
    );
  }

  static String _fmtHours(double h) =>
      h == h.roundToDouble() ? h.toInt().toString() : h.toStringAsFixed(1);
}

class _Section extends StatelessWidget {
  final String label;
  final String? trailing;
  final Widget child;
  const _Section({required this.label, required this.child, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                  child: Text(label.toUpperCase(), style: AppText.eyebrow())),
              if (trailing != null)
                Text(trailing!,
                    style: AppText.small(color: AppColors.white)
                        .copyWith(fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

class _Choices extends StatelessWidget {
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelected;
  const _Choices(
      {required this.labels, required this.selected, required this.onSelected});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var i = 0; i < labels.length; i++)
          ChoiceChip(
            label: Text(labels[i]),
            selected: i == selected,
            showCheckmark: false,
            selectedColor: AppColors.accent,
            side: BorderSide(
                color: i == selected ? AppColors.accent : AppColors.divider),
            labelStyle: AppText.small(
                    color: i == selected ? AppColors.ink : AppColors.greyLight)
                .copyWith(fontWeight: FontWeight.w700),
            onSelected: (_) {
              HapticFeedback.selectionClick();
              onSelected(i);
            },
          ),
      ],
    );
  }
}

/// Five round choices in a row (1–5), the chosen one filled; the words
/// at each end say what the scale means. One tap answers.
class _Dots extends StatelessWidget {
  final String keyPrefix;
  final List<String> labels;
  final int selected;
  final (String, String) ends;
  final ValueChanged<int> onSelected;
  const _Dots(
      {required this.keyPrefix,
      required this.labels,
      required this.selected,
      required this.ends,
      required this.onSelected});

  @override
  Widget build(BuildContext context) => Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var i = 0; i < labels.length; i++)
                Semantics(
                  button: true,
                  selected: i == selected,
                  label: labels[i],
                  excludeSemantics: true,
                  child: Material(
                    key: Key('$keyPrefix-${i + 1}'),
                    color: i == selected ? AppColors.accent : AppColors.card,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => onSelected(i),
                      child: SizedBox(
                        width: 56,
                        height: 56,
                        child: Center(
                          child: Text('${i + 1}',
                              style: AppText.heading(
                                  color: i == selected ? AppColors.ink : AppColors.white)),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(ends.$1, style: AppText.small()),
              const Spacer(),
              Text(ends.$2, style: AppText.small()),
            ],
          ),
        ],
      );
}

/// A full-width answer: one tap picks it.
class _Option extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _Option({super.key, required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? AppColors.accent : AppColors.card,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Container(
              height: 56,
              width: double.infinity,
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Text(label,
                  style: AppText.heading(
                      color: selected ? AppColors.ink : AppColors.white)),
            ),
          ),
        ),
      );
}
