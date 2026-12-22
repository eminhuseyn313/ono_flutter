import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../data/tool_index.dart';
import '../providers/personal_system_provider.dart';
import '../theme/app_theme.dart';
import '../time.dart';
import '../widgets/ono_ui.dart';

/// Ask ONO: questions answered from the person's own plan and days, on the
/// device. A question it can't answer gets the tools that fit its words.
class AskScreen extends StatefulWidget {
  const AskScreen({super.key});

  @override
  State<AskScreen> createState() => _AskScreenState();
}

class _AskScreenState extends State<AskScreen> {
  final _text = TextEditingController();
  final _woopText = TextEditingController();
  final _asked = <(String, AskAnswer, List<ToolEntry>)>[];

  /// The WOOP walk-through: the answers so far, null when not running.
  List<String>? _woop;

  @override
  void dispose() {
    _text.dispose();
    _woopText.dispose();
    super.dispose();
  }

  void _woopNext(PersonalSystemProvider system) {
    final t = _woopText.text.trim();
    final answers = _woop;
    if (t.isEmpty || answers == null) return;
    final next = [...answers, t];
    _woopText.clear();
    if (next.length < PersonalSystemProvider.woopSteps.length) {
      setState(() => _woop = next);
      return;
    }
    final goal = system.saveWoopGoal(
        wish: next[0], outcome: next[1], obstacle: next[2], plan: next[3]);
    setState(() {
      _woop = null;
      _asked.insert(
          0,
          (
            'Plan a goal with me',
            goal == null
                ? const AskAnswer('Not saved', [
                    'You have ${PersonalSystemProvider.maxActiveGoals} goals: close one to plan another.'
                  ], [('Your goals', '/goals')])
                : AskAnswer('Your plan', [
                    next[0],
                    'Best part: ${next[1]}',
                    goal.str('plan') ?? next[3],
                    'Saved as a goal, due in three months.',
                  ], [('Open the goal', '/goals/view?id=${goal.id}')]),
            const <ToolEntry>[]
          ));
    });
    FocusManager.instance.primaryFocus?.unfocus();
  }

  void _ask(PersonalSystemProvider system, String question, {String? intent}) {
    final q = question.trim();
    if (q.isEmpty) return;
    final which = intent ?? PersonalSystemProvider.askIntent(q);
    if (which == 'woop' &&
        system.activeGoals.length < PersonalSystemProvider.maxActiveGoals) {
      setState(() {
        _woop = [];
        _woopText.clear();
        _text.clear();
      });
      return;
    }
    final answer = system.ask(intent ?? q, timeNow());
    final known = intent != null || PersonalSystemProvider.askIntent(q) != null || system.askedAbout(q) != null;
    final tools = known
        ? const <ToolEntry>[]
        : [
            for (final t in toolIndex)
              if ((!t.builtInOnly || system.isBuiltInPerson) && t.matches(q)) t
          ].take(3).toList();
    setState(() {
      _asked.insert(0, (q, answer, tools));
      _text.clear();
    });
    FocusManager.instance.primaryFocus?.unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final system = context.watch<PersonalSystemProvider>();
    return OnoPage(
      showBack: true,
      eyebrow: 'Ask ONO',
      title: 'What do you want to know?',
      subtitle: 'Answers from your own plan and days. Nothing leaves your phone.',
      children: [
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final (id, label) in PersonalSystemProvider.askQuestions)
              ActionChip(
                key: Key('ask-$id'),
                label: Text(label),
                onPressed: () => _ask(system, label, intent: id),
              ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('ask-field'),
          controller: _text,
          textInputAction: TextInputAction.send,
          onSubmitted: (v) => _ask(system, v),
          style: AppText.body(color: AppColors.white),
          decoration: InputDecoration(
            hintText: 'Or ask in your own words, or type a name',
            suffixIcon: IconButton(
              key: const Key('ask-send'),
              tooltip: 'Ask',
              icon: const Icon(Icons.arrow_upward_rounded),
              onPressed: () => _ask(system, _text.text),
            ),
          ),
        ),
        if (_woop case final answers?) ...[
          const SizedBox(height: 16),
          OnoCard(
            key: const Key('ask-woop-card'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    '${PersonalSystemProvider.woopSteps[answers.length].$1} · ${answers.length + 1} of ${PersonalSystemProvider.woopSteps.length}',
                    style: AppText.eyebrow(color: AppColors.accent)),
                const SizedBox(height: 6),
                Text(PersonalSystemProvider.woopSteps[answers.length].$2,
                    style: AppText.heading()),
                if (answers.length == 3)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('If ${answers[2]}…',
                        style: AppText.small(color: AppColors.greyLight)),
                  ),
                const SizedBox(height: 10),
                TextField(
                  key: const Key('ask-woop-field'),
                  controller: _woopText,
                  autofocus: true,
                  textInputAction: TextInputAction.next,
                  onSubmitted: (_) => _woopNext(system),
                  style: AppText.body(color: AppColors.white),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    TextButton(
                      onPressed: () => setState(() => _woop = null),
                      child: const Text('Not now'),
                    ),
                    const Spacer(),
                    ListenableBuilder(
                      listenable: _woopText,
                      builder: (_, __) => FilledButton(
                        key: const Key('ask-woop-next'),
                        onPressed: _woopText.text.trim().isEmpty
                            ? null
                            : () => _woopNext(system),
                        child: Text(answers.length == 3 ? 'Save the goal' : 'Next'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
        for (final (q, a, tools) in _asked) ...[
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerRight,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.accentDeep,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(q, style: AppText.body(color: AppColors.white)),
            ),
          ),
          const SizedBox(height: 8),
          OnoCard(
            key: Key('ask-answer-${_asked.length}'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(a.title, style: AppText.heading()),
                for (final l in a.lines)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(l, style: AppText.body(color: AppColors.greyLight)),
                  ),
                if (a.actions.isNotEmpty || tools.isNotEmpty) const SizedBox(height: 6),
                Wrap(
                  spacing: 4,
                  children: [
                    for (final (label, route) in [
                      for (final t in tools) (t.title, t.route),
                      if (tools.isEmpty) ...a.actions,
                    ])
                      TextButton(
                        onPressed: () => context.push(route),
                        child: Text(label),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
      ],
    );
  }
}
