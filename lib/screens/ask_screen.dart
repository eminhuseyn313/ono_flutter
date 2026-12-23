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
  bool _showEarlier = false;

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
    // Ask ONO A: the field, the questions as chips, then one answer card.
    return OnoPage(
      showBack: true,
      eyebrow: 'On your phone · nothing sent',
      title: 'Ask ONO',
      children: [
        const SizedBox(height: 14),
        TextField(
          key: const Key('ask-field'),
          controller: _text,
          textInputAction: TextInputAction.send,
          onSubmitted: (v) => _ask(system, v),
          style: AppText.body(color: AppColors.white),
          decoration: InputDecoration(
            hintText: 'Ask about your plan, a person, a goal…',
            suffixIcon: IconButton(
              key: const Key('ask-send'),
              tooltip: 'Ask',
              icon: const Icon(Icons.arrow_upward_rounded),
              onPressed: () => _ask(system, _text.text),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (id, label) in PersonalSystemProvider.askQuestions)
              Material(
                key: Key('ask-$id'),
                color: AppColors.cardLight,
                borderRadius: BorderRadius.circular(22),
                child: InkWell(
                  borderRadius: BorderRadius.circular(22),
                  onTap: () => _ask(system, label, intent: id),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 44),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                      child: Text(label,
                          style: AppText.small(color: AppColors.white)
                              .copyWith(fontWeight: FontWeight.w600)),
                    ),
                  ),
                ),
              ),
          ],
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
        if (_asked.firstOrNull case (final q, final a, final tools)) ...[
          const SizedBox(height: 16),
          _AnswerCard(
              key: Key('ask-answer-${_asked.length}'), question: q, answer: a, tools: tools),
        ],
        // Earlier answers stay, folded.
        if (_asked.length > 1) ...[
          const SizedBox(height: 6),
          TextButton(
            key: const Key('ask-earlier'),
            onPressed: () => setState(() => _showEarlier = !_showEarlier),
            style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
            child: Text(_showEarlier
                ? 'Hide earlier answers'
                : 'Earlier answers (${_asked.length - 1})'),
          ),
          if (_showEarlier)
            for (final (q, a, tools) in _asked.skip(1)) ...[
              const SizedBox(height: 10),
              _AnswerCard(question: q, answer: a, tools: tools),
            ],
        ],
        const SizedBox(height: 16),
      ],
    );
  }
}

/// One answer: the question as a label, a ring when the answer is a count
/// ("22 of 29"), the first two lines, the rest folded, and the first
/// action as a button.
class _AnswerCard extends StatefulWidget {
  final String question;
  final AskAnswer answer;
  final List<ToolEntry> tools;
  const _AnswerCard(
      {super.key, required this.question, required this.answer, required this.tools});

  @override
  State<_AnswerCard> createState() => _AnswerCardState();
}

class _AnswerCardState extends State<_AnswerCard> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final a = widget.answer;
    final actions = [
      for (final t in widget.tools) (t.title, t.route),
      if (widget.tools.isEmpty) ...a.actions,
    ];
    final count = RegExp(r'(\d+) of (\d+)').firstMatch(a.lines.firstOrNull ?? '');
    final n = int.tryParse(count?.group(1) ?? ''), m = int.tryParse(count?.group(2) ?? '');
    final ring = n != null && m != null && m > 0 && n <= m;
    final lines = _all ? a.lines : a.lines.take(2).toList();
    return OnoCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.question.toUpperCase(),
              maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.eyebrow()),
          const SizedBox(height: 8),
          Row(
            children: [
              if (ring) ...[
                ScoreRing(
                  progress: n / m,
                  size: 60,
                  stroke: 7,
                  center: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text('$n/$m', style: AppText.small(color: AppColors.white)
                          .copyWith(fontWeight: FontWeight.w700)),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
              ],
              Expanded(child: Text(a.title, style: AppText.heading())),
            ],
          ),
          for (final l in lines)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(l, style: AppText.body(color: AppColors.greyLight)),
            ),
          if (a.lines.length > 2)
            TextButton(
              onPressed: () => setState(() => _all = !_all),
              style: TextButton.styleFrom(
                  padding: EdgeInsets.zero, minimumSize: const Size(44, 44)),
              child: Text(_all ? 'Less' : '${a.lines.length - 2} more'),
            ),
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 10),
            GhostButton(actions.first.$1,
                onPressed: () => context.push(actions.first.$2)),
          ],
          if (actions.length > 1)
            Wrap(
              spacing: 4,
              children: [
                for (final (label, route) in actions.skip(1))
                  TextButton(
                    onPressed: () => context.push(route),
                    child: Text(label),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
