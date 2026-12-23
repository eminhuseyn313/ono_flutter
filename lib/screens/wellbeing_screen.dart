import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/personal_system_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/ono_charts.dart';
import '../widgets/ono_ui.dart';
import '../widgets/support_sheet.dart';

/// Once a month, five questions about the last two weeks (WHO-5): a score
/// out of 100 that shows whether life is getting better, not only whether
/// the list was ticked. One question at a time; under a minute.
class WellbeingScreen extends StatefulWidget {
  const WellbeingScreen({super.key});

  @override
  State<WellbeingScreen> createState() => _WellbeingScreenState();
}

class _WellbeingScreenState extends State<WellbeingScreen> {
  final _answers = <int>[];

  /// Answering (true) or looking at the result (false). Opens on the result
  /// when this month's is already done.
  bool? _asking;

  @override
  Widget build(BuildContext context) {
    final system = context.watch<PersonalSystemProvider>();
    final done = system.wellbeingFor(system.programMonth);
    final asking = _asking ?? done == null;
    const qs = PersonalSystemProvider.wellbeingQuestions;
    final i = _answers.length;
    return OnoPage(
      showBack: true,
      eyebrow: 'Month ${system.programMonth} · how life has been',
      title: asking ? 'Wellbeing' : 'Your wellbeing',
      subtitle: asking
          ? 'Over the last two weeks · ${i + 1} of ${qs.length}'
          : 'Five questions, once a month',
      children: [
        if (asking) ..._question(system, i) else ..._result(system),
        const SizedBox(height: 16),
      ],
    );
  }

  List<Widget> _question(PersonalSystemProvider system, int i) {
    const qs = PersonalSystemProvider.wellbeingQuestions;
    const labels = PersonalSystemProvider.wellbeingAnswers;
    return [
      const SizedBox(height: 8),
      TickSegments(total: qs.length, filled: i),
      const SizedBox(height: 18),
      Text(qs[i], key: const Key('wellbeing-question'), style: AppText.serif(size: 22)),
      const SizedBox(height: 18),
      for (var k = 0; k < labels.length; k++) ...[
        SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            key: Key('wellbeing-answer-$k'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 48),
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              side: BorderSide(color: AppColors.divider),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () {
              setState(() => _answers.add(labels.length - 1 - k));
              if (_answers.length == qs.length) {
                system.saveWellbeing(_answers);
                setState(() => _asking = false);
              }
            },
            child: Text(labels[k], style: AppText.body(color: AppColors.white)),
          ),
        ),
        const SizedBox(height: 8),
      ],
      if (i > 0)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => setState(() => _answers.removeLast()),
            child: const Text('Back a question'),
          ),
        ),
      const SizedBox(height: 6),
      Text('The WHO-5 wellbeing questions. Not a diagnosis, and never sent anywhere.',
          style: AppText.small()),
    ];
  }

  List<Widget> _result(PersonalSystemProvider system) {
    final w = system.latestWellbeing;
    if (w == null) return const [];
    final series = system.wellbeingSeries;
    final change = w.change;
    return [
      const SizedBox(height: 8),
      OnoCard(
        key: const Key('wellbeing-result'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('${w.score}', style: AppText.serif(size: 48)),
                const SizedBox(width: 6),
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text('/ 100', style: AppText.small()),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              change == null
                  ? 'Your first one. Next month shows the change.'
                  : change == 0
                      ? 'The same as last time.'
                      : '${change > 0 ? 'Up' : 'Down'} ${change.abs()} points since last time.',
              style: AppText.body(color: AppColors.greyLight),
            ),
          ],
        ),
      ),
      if (series.length > 1) ...[
        const SectionHeader('Over time'),
        OnoCard(child: TrendLine(points: series, color: AppColors.accent, unit: '')),
      ],
      if (w.score < PersonalSystemProvider.lowWellbeing) ...[
        const SizedBox(height: 12),
        OnoCard(
          accent: AppColors.social,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                  'That is lower than most people report. If it stays this low for a few weeks, talk to a doctor or someone you trust.',
                  style: AppText.body(color: AppColors.white)),
              const SupportLink(),
            ],
          ),
        ),
      ],
      const SizedBox(height: 12),
      Text('Shows whether life is getting better, not only streaks. Not a diagnosis, and never sent anywhere.',
          style: AppText.small()),
      const SizedBox(height: 8),
      GhostButton('Answer again',
          key: const Key('wellbeing-again'),
          icon: Icons.refresh_rounded,
          onPressed: () => setState(() {
                _answers.clear();
                _asking = true;
              })),
    ];
  }
}
