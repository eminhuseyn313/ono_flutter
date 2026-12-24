import 'dart:math' as math;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/emin_system.dart';
import '../data/tool_index.dart';
import '../models/personal_system.dart';
import 'day_screen.dart' show workDaysLabel;
import '../providers/auth_provider.dart';
import '../providers/personal_system_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/ono_charts.dart';
import '../widgets/ono_ui.dart';
import '../time.dart';

/// ME — who you are becoming, measured. Every figure comes from your own
/// check-offs and logs. Settings that actually do something.
/// The sections Me folds its tools into; each opens as its own page
/// (`/me/section?id=`).
const meSections = [
  ('direction', 'Direction', Icons.explore_outlined, 'Goals, growth, values, money, your record'),
  ('practice', 'Practice', Icons.fitness_center_rounded, 'Learning, deep work, review deck, playbook'),
  ('people', 'People', Icons.people_outline_rounded, 'Your people, conversations, promises, feedback'),
  ('hard_days', 'Hard days', Icons.healing_outlined, 'Reset, thought check, worry time, rest'),
  ('body', 'Body', Icons.directions_run_rounded, 'Movement, sleep, care, training'),
  ('settings', 'Settings', Icons.settings_outlined, 'Profile, your plan, reminders, data'),
];

class MeScreen extends StatelessWidget {
  /// One of [meSections]: shows only that section's tools. Null = Me.
  final String? section;
  const MeScreen({super.key, this.section});

  @override
  Widget build(BuildContext context) {
    final system = context.watch<PersonalSystemProvider>();
    if (!system.isLoaded) {
      return Scaffold(backgroundColor: AppColors.background);
    }
    final today = dayOnly(timeNow());
    final weeks = ((today.daysSince(weekStartOf(system.programStart))) ~/ 7 + 1)
        .clamp(1, 26);
    // The plan's key lifts (marked in its training plan).
    final keyLifts = <String>{
      for (final d in gymPlan)
        for (final e in d.exercises)
          if (e.keyLift) e.name
    }.toList();

    final s = section;
    final here = meSections.where((m) => m.$1 == s).firstOrNull;
    final becoming = activeProfile.targetRole.trim().isNotEmpty
        ? 'Becoming ${activeProfile.targetRole.trim()}'
        : activeProfile.archetype.trim().isEmpty
            ? null
            : activeProfile.archetype;
    return OnoPage(
      showBack: here != null,
      // Look A: on Me itself, the forest block holds who you are becoming,
      // your name and the weeks held.
      hero: s != null
          ? null
          : ForestBlock(
              key: const Key('me-forest'),
              align: CrossAxisAlignment.start,
              children: [
                if (becoming != null)
                  Text(becoming,
                      style: AppText.small(color: AppColors.onForestMuted)
                          .copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(activeProfile.name,
                    style: AppText.display(color: AppColors.onForest)),
                const SizedBox(height: 14),
                const _Story(hero: true),
              ],
            ),
      // Me B: who you are becoming, then your name.
      eyebrow: here != null
          ? 'Me'
          : activeProfile.targetRole.trim().isNotEmpty
              ? 'Becoming ${activeProfile.targetRole.trim()}'
              : activeProfile.archetype.trim().isEmpty
                  ? null
                  : activeProfile.archetype,
      title: here?.$2 ?? activeProfile.name,
      children: [
        if (s == null) ...[
        const SizedBox(height: 14),
        // Me B: the story so far — weeks held as bars (in the forest block),
        // where you are, then what changed, then the six sections.
        const _Story(hero: false),
        if (system.whatChanged() case final changed when changed.isNotEmpty) ...[
          const SectionHeader('What changed'),
          OnoCard(
            key: const Key('me-changed'),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                for (final (i, c) in changed.indexed) ...[
                  if (i > 0) Divider(height: 1, color: AppColors.divider),
                  InkWell(
                    onTap: () => context.push(c.route),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 52),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(c.label,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.body(color: AppColors.white)),
                          ),
                          const SizedBox(width: 10),
                          Text(c.value,
                              style: AppText.heading(color: AppColors.accent)),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        const _Sections(),
        const SizedBox(height: 16),
        const _SearchBox(),
        const SizedBox(height: 10),
        OnoCard(
          padding: EdgeInsets.zero,
          child: LinkRow(
            key: const Key('me-ask'),
            icon: Icons.chat_bubble_outline_rounded,
            color: AppColors.accent,
            title: 'Ask ONO',
            onTap: () => context.push('/ask'),
          ),
        ),
        // History, mornings and patterns appear once there is something
        // to show; on day one they are empty grids.
        if (system.programDay >= 7 || system.daysHeld > 0) ...[
          const SectionHeader('Every day so far'),
          OnoCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _EveryDay(today: today, weeks: weeks),
              ],
            ),
          ),
        ],
        if (system.isBuiltInPerson || system.logsOf('checkin').isNotEmpty) ...[
          SectionHeader('Mornings',
              action: 'Check in', onAction: () => context.push('/checkin')),
          const _Mornings(),
        ],
        // Patterns and experiments need a couple of weeks of days first
        // (an experiment already running always shows).
        if (system.programDay >= 14 ||
            system.logsOf('experiment').isNotEmpty) ...[
          const SectionHeader('What moves your day'),
          const _Patterns(),
          const SizedBox(height: 10),
          OnoCard(
            padding: EdgeInsets.zero,
            child: LinkRow(
              icon: Icons.science_outlined,
              color: AppColors.mind,
              title: 'Experiments',
              subtitle: system.experimentsWith('running').isEmpty
                  ? null
                  : 'Running: ${system.experimentsWith('running').map((e) => e.text).join(' · ')}',
              onTap: () => context.push('/experiments'),
            ),
          ),
        ],
          const _UsedLately(),
        ],
        if (s == 'body') ...[
        const SizedBox(height: 8),
        SectionHeader('Body',
            action: '${system.moveMinutesInWeek(timeNow())} min moved',
            onAction: () => context.push('/move')),
        OnoCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              LinkRow(
                icon: Icons.spa_outlined,
                color: AppColors.body,
                title: 'Care',
                subtitle: system.upkeep.isEmpty
                    ? 'Check-ups, haircut, nails, the car — what slips when busy'
                    : system.upkeepDue.isEmpty
                        ? '${system.upkeep.length} tracked · nothing due'
                        : 'Due: ${system.upkeepDue.map((u) => u.text).join(' · ')}',
                onTap: () => context.push('/upkeep'),
              ),
              const Divider(indent: 66),
              LinkRow(
                icon: Icons.bedtime_outlined,
                color: AppColors.body,
                title: 'Steady sleep',
                subtitle: system.wakeSpread(system.logicalToday) == null
                    ? 'One wake time and a few rules that work'
                    : 'Wake times within ${system.wakeSpread(system.logicalToday)} min this week',
                onTap: () => context.push('/sleep'),
              ),
              const Divider(indent: 66),
              LinkRow(
                icon: Icons.sentiment_satisfied_alt_outlined,
                color: AppColors.body,
                title: 'Wellbeing',
                subtitle: switch (system.latestWellbeing) {
                  null => 'Five questions once a month: is life getting better?',
                  final w => '${w.score} / 100${w.change == null ? '' : ' · ${w.change! >= 0 ? '+' : ''}${w.change} since last time'}',
                },
                onTap: () => context.push('/wellbeing'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (!system.isBuiltInPerson)
          const _MoveSummary()
        else
          OnoCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: StatTile(
                          system.latestWeight?.toStringAsFixed(1) ?? '—',
                          'kg now',
                          unit: 'kg'),
                    ),
                    Expanded(
                      child: StatTile(
                          system.startWeight == null ||
                                  system.latestWeight == null
                              ? '—'
                              : (system.latestWeight! - system.startWeight!)
                                  .toStringAsFixed(1),
                          'since Day 1'),
                    ),
                    Expanded(
                        child:
                            StatTile('${system.countOf('gym')}', 'sessions')),
                  ],
                ),
                const SizedBox(height: 14),
                for (final l in keyLifts)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: [
                        Expanded(child: Text(l, style: AppText.small())),
                        Text(
                            system.bestLift(l) > 0
                                ? '${system.bestLift(l).toStringAsFixed(1)} kg'
                                : '—',
                            style: AppText.small(color: AppColors.white)
                                .copyWith(fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
        if (s == 'body') const _AppleHealth(),
        if (s == 'direction')
        _LinkGroup(
          id: 'direction',
          core: const {'/for-you', '/goals', '/growth', '/values'},
          rows: [
              LinkRow(
                key: const Key('me-for-you'),
                route: '/for-you',
                icon: Icons.auto_awesome_outlined,
                color: AppColors.accent,
                title: 'Ideas for you',
                subtitle: 'Books, films, practices and steps from your plan',
                onTap: () => context.push('/for-you'),
              ),
              LinkRow(
                route: '/goals',
                icon: Icons.flag_circle_outlined,
                color: AppColors.accent,
                title: 'Goals',
                subtitle: system.activeGoals.isEmpty
                    ? 'The outcomes everything else serves'
                    : system.activeGoals.map((g) => g.text).join(' · '),
                onTap: () => context.push('/goals'),
              ),
              LinkRow(
                route: '/growth',
                icon: Icons.trending_up_rounded,
                color: AppColors.accent,
                title: 'Growth plan',
                subtitle: system.focusArea() == null
                    ? 'Choose this month\'s area'
                    : '${system.focusArea()!.name} · ${system.repsIn(system.focusArea()!.id, system.programMonth).length} reps this month',
                onTap: () => context.push('/growth'),
              ),
              LinkRow(
                route: '/odyssey',
                icon: Icons.explore_outlined,
                color: AppColors.skill,
                title: 'Three possible lives',
                subtitle: system.odysseyLeaning == null
                    ? 'An Odyssey plan: your options for the next five years'
                    : 'Leaning towards: ${system.odysseyLeaning}',
                onTap: () => context.push('/odyssey'),
              ),
              LinkRow(
                route: '/best-future',
                icon: Icons.wb_sunny_outlined,
                color: AppColors.skill,
                title: 'Your best possible future',
                subtitle: system.bestFuture == null
                    ? 'Write it as if it already happened'
                    : 'Last written ${shortDate(system.bestFuture!.date)}',
                onTap: () => context.push('/best-future'),
              ),
              LinkRow(
                route: '/strengths',
                icon: Icons.bolt_outlined,
                color: AppColors.skill,
                title: 'Signature strengths',
                subtitle: system.signatureStrengths.isEmpty
                    ? 'Pick your top five, use one in a new way'
                    : system.signatureStrengths.join(' · '),
                onTap: () => context.push('/strengths'),
              ),
              LinkRow(
                route: '/chapters',
                icon: Icons.auto_stories_outlined,
                color: AppColors.mind,
                title: 'Life chapters',
                subtitle: system.lifeChapters.isEmpty
                    ? 'Your story so far, and the next chapter'
                    : '${system.lifeChapters.length} chapters${(system.lifeStory?.str('next') ?? '').isEmpty ? '' : ' · next: ${system.lifeStory!.str('next')}'}',
                onTap: () => context.push('/chapters'),
              ),
              LinkRow(
                route: '/values',
                icon: Icons.diamond_outlined,
                color: AppColors.mind,
                title: 'Your values',
                subtitle: system.values.isEmpty
                    ? 'Three to five, in your own words'
                    : system.values.map((v) => v.name).join(' · '),
                onTap: () => context.push('/values'),
              ),
              if (system.tracksReadiness)
                LinkRow(
                route: '/cockpit?tab=2',
                  icon: Icons.trending_up_rounded,
                  color: AppColors.skill,
                  title: '${activeProfile.targetRole} readiness',
                  subtitle: system.readiness.isEmpty
                      ? 'Not rated yet'
                      : system.readinessGap == null
                          ? 'At the bar on every dimension'
                          : 'Gap: ${system.readinessGap!.name}',
                  onTap: () => context.push('/cockpit?tab=2'),
                ),
              LinkRow(
                route: '/money',
                icon: Icons.savings_outlined,
                color: AppColors.body,
                title: 'Money check-in',
                subtitle:
                    system.moneySummary == null || system.moneySummary!.isEmpty
                        ? 'Once a month: in, out, set aside, one decision'
                        : 'Last: ${system.moneySummary}',
                onTap: () {
                  system.setDone('money:on', true);
                  context.push('/money');
                },
              ),
              LinkRow(
                route: '/quarter',
                icon: Icons.donut_large_rounded,
                color: AppColors.accent,
                title: 'Quarterly review',
                subtitle: system.lowestLifeArea == null
                    ? 'Life wheel, wins, lessons, next 90 days'
                    : 'Lowest last time: ${system.lowestLifeArea!.name}',
                onTap: () => context.push('/quarter'),
              ),
              LinkRow(
                route: '/stories',
                icon: Icons.menu_book_outlined,
                color: AppColors.accent,
                title: 'Story bank',
                subtitle: system.stories.isEmpty
                    ? 'Your best stories, ready for an interview or review'
                    : '${system.stories.length} stories${system.storyGaps.isEmpty ? '' : ' · none yet for ${system.storyGaps.first.toLowerCase()}'}',
                onTap: () => context.push('/stories'),
              ),
              LinkRow(
                route: '/record',
                icon: Icons.workspace_premium_outlined,
                color: AppColors.accent,
                title: 'Your record',
                subtitle: 'What you\'ve done, for a review, a CV or your coach',
                onTap: () => context.push('/record'),
              ),
              LinkRow(
                route: '/year',
                icon: Icons.celebration_outlined,
                color: AppColors.accent,
                title: 'Year in review',
                subtitle: system.wordForTheYear != null
                    ? 'Your word for this year: ${system.wordForTheYear}'
                    : 'What the year added up to, and one word for the next',
                onTap: () => context.push('/year'),
              ),
              LinkRow(
                route: '/letters',
                icon: Icons.mail_outline_rounded,
                color: AppColors.accent,
                title: 'Letters to future you',
                subtitle: system.letters.isEmpty
                    ? 'Seal one for the next phase or the last day'
                    : '${system.letters.where((l) => !system.letterIsOpen(l)).length} sealed · ${system.letters.where(system.letterIsOpen).length} opened',
                onTap: () => context.push('/letters'),
              ),
          ],
        ),
        if (s == 'practice')
        _LinkGroup(
          id: 'practice',
          core: const {'/learning', '/playbook', '/focus'},
          rows: [
              LinkRow(
                route: '/learning',
                icon: Icons.school_outlined,
                color: AppColors.skill,
                title: 'Learning',
                subtitle: system.learningWith('active').isEmpty
                    ? 'Learn it, then apply it'
                    : 'Now: ${system.learningWith('active').map((l) => l.text).join(' · ')}',
                onTap: () => context.push('/learning'),
              ),
              LinkRow(
                route: '/aar',
                icon: Icons.flag_outlined,
                color: AppColors.skill,
                title: 'After-action review',
                subtitle: system.aars.isEmpty
                    ? 'After something that mattered: keep one thing, change one'
                    : 'Last: ${system.aars.first.text}',
                onTap: () => context.push('/aar'),
              ),
              LinkRow(
                route: '/proof',
                icon: Icons.workspace_premium_outlined,
                color: AppColors.skill,
                title: 'Proof of skill',
                subtitle: system.proofMonths.isEmpty
                    ? 'A month\'s practice, before and after'
                    : '${system.proofMonths.length} month${system.proofMonths.length == 1 ? '' : 's'} of practice to show',
                onTap: () => context.push('/proof'),
              ),
              LinkRow(
                route: '/playbook',
                icon: Icons.menu_book_outlined,
                color: AppColors.skill,
                title: 'Your playbook',
                subtitle: system.playbook().isEmpty
                    ? 'Every lesson you write gathers here'
                    : '${system.playbook().length} lessons in your own words',
                onTap: () => context.push('/playbook'),
              ),
              LinkRow(
                route: '/courage',
                icon: Icons.stairs_outlined,
                color: AppColors.skill,
                title: 'Courage ladder',
                subtitle: system.nextCourageStep == null
                    ? 'What you avoid, one rung at a time'
                    : 'Next rung: ${system.nextCourageStep!.text}',
                onTap: () => context.push('/courage'),
              ),
              LinkRow(
                route: '/focus',
                icon: Icons.center_focus_strong_rounded,
                color: AppColors.skill,
                title: 'Deep work',
                subtitle: system.isBuiltInPerson
                    ? '${(system.focusMinutesInWeek(timeNow()) / 60).toStringAsFixed(1)} h this week · ${(system.artifactMinutesThisMonth / 60).toStringAsFixed(1)} h on the artifact this month'
                    : '${(system.focusMinutesInWeek(timeNow()) / 60).toStringAsFixed(1)} h this week · one block, one thing',
                onTap: () => context.push('/focus'),
              ),
              LinkRow(
                route: '/review',
                icon: Icons.style_rounded,
                color: AppColors.mind,
                title: 'Review deck',
                subtitle:
                    '${system.deckStats.total} cards · ${system.deckStats.mature} mature',
                onTap: () => context.push('/review'),
              ),
              LinkRow(
                route: '/habits',
                icon: Icons.autorenew_rounded,
                color: AppColors.body,
                title: 'Is it a habit yet?',
                subtitle:
                    '${system.automaticItems.length} of ${system.dailyCount} automatic',
                onTap: () => context.push('/habits'),
              ),
              LinkRow(
                route: '/energy',
                icon: Icons.bolt_outlined,
                color: AppColors.mind,
                title: 'Energy map',
                subtitle: system.energyPeak == null
                    ? 'Find the hours you are sharpest'
                    : 'Peak: ${system.energyPeak!.label.toLowerCase()}',
                onTap: () => context.push('/energy'),
              ),
              LinkRow(
                route: '/crafting',
                icon: Icons.battery_charging_full_rounded,
                color: AppColors.skill,
                title: 'What gives and drains you',
                subtitle: system.craftingMove ??
                    'Rate a normal week, then change one thing',
                onTap: () => context.push('/crafting'),
              ),
              LinkRow(
                route: '/stop',
                icon: Icons.do_not_disturb_on_outlined,
                color: AppColors.warning,
                title: 'Stop doing',
                subtitle: system.stopList.isEmpty
                    ? 'What you give up to make room'
                    : '${system.stopList.length} given up',
                onTap: () => context.push('/stop'),
              ),
          ],
        ),
        if (s == 'practice' && system.isBuiltInPerson) ...[
          const SectionHeader('Protocol mastery'),
          OnoCard(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
            child: Column(
              children: [
                for (final p in protocols)
                  InkWell(
                    onTap: () =>
                        context.push(protocolTools[p.id] ?? '/protocols'),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        children: [
                          Icon(p.icon, size: 18, color: AppColors.lane(p.lane)),
                          const SizedBox(width: 12),
                          Expanded(child: Text(p.name, style: AppText.body())),
                          Text('${system.usesOf(p.id)}',
                              style: AppText.small(color: AppColors.white)
                                  .copyWith(fontWeight: FontWeight.w700)),
                          const SizedBox(width: 10),
                          SizedBox(
                            width: 86,
                            child: Text(system.masteryOf(p.id),
                                textAlign: TextAlign.right,
                                style: AppText.small(
                                    color: system.usesOf(p.id) >= 20
                                        ? AppColors.accent
                                        : AppColors.grey)),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
        if (s == 'people')
        _LinkGroup(
          id: 'people',
          core: const {'/people', '/promises', '/conversations'},
          rows: [
              LinkRow(
                route: '/people',
                icon: Icons.group_outlined,
                color: AppColors.social,
                title: 'People',
                subtitle: system.activePeople.isEmpty
                    ? 'Who you invest in, and how often'
                    : '${system.activePeople.length} people · ${system.peopleDue.length} due${system.peopleGrowing.isEmpty ? '' : ' · helping ${system.peopleGrowing.length} grow'}',
                onTap: () => context.push('/people'),
              ),
              LinkRow(
                route: '/note',
                icon: Icons.send_rounded,
                color: AppColors.social,
                title: 'Progress note',
                subtitle: system.noteSentInWeek(timeNow())
                    ? 'Sent this week'
                    : 'Tell one person how the week went',
                onTap: () => context.push('/note'),
              ),
              LinkRow(
                route: '/us',
                icon: Icons.favorite_outline_rounded,
                color: AppColors.social,
                title: 'A check-in for two',
                subtitle: system.usStreak == 0
                    ? 'Twenty minutes a week with your partner'
                    : '${system.usStreak} week${system.usStreak == 1 ? '' : 's'} in a row',
                onTap: () => context.push('/us'),
              ),
              LinkRow(
                route: '/manual',
                icon: Icons.menu_book_rounded,
                color: AppColors.social,
                title: 'How to work with me',
                subtitle: system.manual == null
                    ? 'A one-page user manual for your team or partner'
                    : 'Updated ${shortDate(system.manual!.date)}',
                onTap: () => context.push('/manual'),
              ),
              LinkRow(
                route: '/conversations',
                icon: Icons.forum_outlined,
                color: AppColors.social,
                title: 'Hard conversations',
                subtitle: system.plannedConversations.isEmpty
                    ? 'Prepare the one you\'ve been avoiding'
                    : '${system.plannedConversations.length} ahead · with ${system.plannedConversations.map((c) => c.str('with')).join(', ')}',
                onTap: () => context.push('/conversations'),
              ),
              LinkRow(
                route: '/partner',
                icon: Icons.handshake_outlined,
                color: AppColors.social,
                title: 'Accountability partner',
                subtitle: system.partner == null
                    ? 'One promise each, one check-in a week'
                    : 'With ${system.partner!.text}',
                onTap: () => context.push('/partner'),
              ),
              LinkRow(
                route: '/circle',
                icon: Icons.groups_outlined,
                color: AppColors.social,
                title: 'Partner & circle, live',
                subtitle: 'Share a weekly update with each other in ONO',
                onTap: () => context.push('/circle'),
              ),
              LinkRow(
                route: '/360',
                icon: Icons.groups_2_outlined,
                color: AppColors.social,
                title: 'Feedback round',
                subtitle: system.roundFor(system.programQuarter) == null
                    ? 'One question, three people, once a quarter'
                    : 'Quarter ${system.programQuarter}: ${system.roundAnswers(system.roundFor(system.programQuarter)!).length} answers',
                onTap: () => context.push('/360'),
              ),
              LinkRow(
                route: '/best-self',
                icon: Icons.auto_awesome_outlined,
                color: AppColors.skill,
                title: 'You, at your best',
                subtitle: system.bestSelfPortrait ??
                    'Stories from people who have seen it',
                onTap: () => context.push('/best-self'),
              ),
              LinkRow(
                route: '/asks',
                icon: Icons.pan_tool_alt_outlined,
                color: AppColors.social,
                title: 'Ask for help',
                subtitle: system.askRecord() != null
                    ? '${system.askRecord()!.yes} of ${system.askRecord()!.asked} said yes or partly · you expected ${system.askRecord()!.guess}%'
                    : system.openAsks.isEmpty
                        ? 'Guess the chance of a yes, then ask'
                        : '${system.openAsks.length} waiting for an answer',
                onTap: () => context.push('/asks'),
              ),
              LinkRow(
                route: '/advice',
                icon: Icons.tips_and_updates_outlined,
                color: AppColors.social,
                title: 'Advice',
                subtitle: system.adviceToReport.isNotEmpty
                    ? '${system.adviceToReport.length} to report back on'
                    : 'Write it down, try it, tell them how it went',
                onTap: () => context.push('/advice'),
              ),
              LinkRow(
                route: '/visibility',
                icon: Icons.visibility_outlined,
                color: AppColors.social,
                title: 'Seen by the people who decide',
                subtitle: system.deciders.isEmpty
                    ? 'Mark who decides your next step on your board'
                    : '${system.decidersSeen.$1} of ${system.decidersSeen.$2} saw your work in 90 days',
                onTap: () => context.push('/visibility'),
              ),
              LinkRow(
                route: '/negotiate',
                icon: Icons.handshake_outlined,
                color: AppColors.social,
                title: 'Negotiation planner',
                subtitle: 'A raise, a scope, rent: prepare in 15 minutes',
                onTap: () => context.push('/negotiate'),
              ),
              LinkRow(
                route: '/promises',
                icon: Icons.handshake_outlined,
                color: AppColors.social,
                title: 'Promises',
                subtitle: system.sayDo() != null
                    ? 'Kept ${system.sayDo()!.kept} of ${system.sayDo()!.kept + system.sayDo()!.missed} · ${system.openPromises.length} open'
                    : system.openPromises.isEmpty
                        ? 'What you said you\'d do, kept or renegotiated in time'
                        : '${system.openPromises.length} open',
                onTap: () => context.push('/promises'),
              ),
              LinkRow(
                route: '/board',
                icon: Icons.groups_outlined,
                color: AppColors.social,
                title: 'Your personal board',
                subtitle: system.boardGaps.isNotEmpty
                    ? 'Missing: ${system.boardGaps.join(', ')}'
                    : system.board.values.every((v) => v.isEmpty)
                        ? 'Mentor, sponsor, peer, challenger — who is yours?'
                        : 'Every role has someone',
                onTap: () => context.push('/board'),
              ),
              LinkRow(
                route: '/kindness',
                icon: Icons.volunteer_activism_outlined,
                color: AppColors.social,
                title: 'Kindness day',
                subtitle: system.kindnessDay == null
                    ? 'Five small kind acts, one day a week'
                    : '${weekdayName(system.kindnessDay!)}s · ${system.kindnessInWeek(timeNow())} this week',
                onTap: () => context.push('/kindness'),
              ),
              LinkRow(
                route: '/gratitude',
                icon: Icons.favorite_outline_rounded,
                color: AppColors.social,
                title: 'Gratitude letter',
                subtitle: 'To someone who changed your life',
                onTap: () => context.push('/gratitude'),
              ),
          ],
        ),
        if (s == 'hard_days')
        _LinkGroup(
          id: 'hard_days',
          core: const {'/setback', '/thought', '/worry', '/rest'},
          rows: [
              LinkRow(
                route: '/setback',
                icon: Icons.replay_rounded,
                color: AppColors.warning,
                title: 'It slipped — reset',
                subtitle: 'Kindness, facts, the smallest next step',
                onTap: () => context.push('/setback'),
              ),
              LinkRow(
                route: '/stepback',
                icon: Icons.zoom_out_map_rounded,
                color: AppColors.mind,
                title: 'Step back',
                subtitle: 'Talk to yourself by name when it all feels close',
                onTap: () => context.push('/stepback'),
              ),
              LinkRow(
                route: '/thought',
                icon: Icons.psychology_outlined,
                color: AppColors.mind,
                title: 'Thought check',
                subtitle: system.thoughtRelief == null
                    ? 'Put a painful thought to the test'
                    : 'Takes the feeling down ${system.thoughtRelief!.round()} points on average',
                onTap: () => context.push('/thought'),
              ),
              LinkRow(
                route: '/worry',
                icon: Icons.local_parking_rounded,
                color: AppColors.mind,
                title: 'Worry time',
                subtitle: system.parkedWorries.isEmpty
                    ? 'Park worries, deal with them once a day'
                    : '${system.parkedWorries.length} parked',
                onTap: () => context.push('/worry'),
              ),
              LinkRow(
                route: '/decide',
                icon: Icons.alt_route_rounded,
                color: AppColors.mind,
                title: 'Decide with your values',
                subtitle: 'Options, what matters, 10/10/10, a premortem',
                onTap: () => context.push('/decide'),
              ),
              LinkRow(
                route: '/coach',
                icon: Icons.psychology_alt_outlined,
                color: AppColors.mind,
                title: 'Think it through',
                subtitle: 'Coach yourself on a problem that keeps circling',
                onTap: () => context.push('/coach'),
              ),
              LinkRow(
                route: '/change',
                icon: Icons.swap_horiz_rounded,
                color: AppColors.mind,
                title: 'When life changes',
                subtitle: system.activeTransition == null
                    ? 'A move, a new job, a baby, an ending'
                    : 'Settling: ${PersonalSystemProvider.transitionKinds[system.activeTransition!.str('kind')]}',
                onTap: () => context.push('/change'),
              ),
              LinkRow(
                route: '/rest',
                icon: Icons.beach_access_outlined,
                color: AppColors.body,
                title: 'Plan your rest',
                subtitle: system.restPlannedSoon
                    ? 'Rest is in the plan'
                    : 'Nothing planned in the next 8 weeks',
                onTap: () => context.push('/rest'),
              ),
          ],
        ),
        if (s == 'settings') const _CalendarLink(),
        if (s == 'settings') ...[
        const SizedBox(height: 8),
        OnoCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              // In a browser: ONO can live on the phone's Home Screen like
              // an app, with nothing to install and nothing that expires.
              if (kIsWeb) ...[
                LinkRow(
                  key: const Key('me-home-screen'),
                  icon: Icons.add_to_home_screen_rounded,
                  color: AppColors.accent,
                  title: 'ONO on your Home Screen',
                  subtitle: 'Open it like an app, from your phone',
                  onTap: () => _showHomeScreenHowTo(context),
                ),
                const Divider(indent: 66),
              ],
              // On the iPhone: the list widget, Focus and the watch.
              if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) ...[
                LinkRow(
                  key: const Key('me-iphone'),
                  icon: Icons.phone_iphone_rounded,
                  color: AppColors.accent,
                  title: 'ONO around your iPhone',
                  subtitle: 'Tick from the Home Screen, Focus, Apple Watch',
                  onTap: () => _showIphoneHowTo(context),
                ),
                const Divider(indent: 66),
              ],
              LinkRow(
                icon: Icons.auto_awesome_outlined,
                color: AppColors.accent,
                title: 'Build your plan',
                subtitle: system.planBuilt
                    ? 'Rebuild: profile, life wheel, focus, goal, daily items'
                    : '5 minutes: who you are becoming, one goal, daily actions',
                onTap: () => context.push('/start'),
              ),
              const Divider(indent: 66),
              LinkRow(
                icon: Icons.inventory_2_outlined,
                color: AppColors.accent,
                title: 'Plan packs',
                subtitle: 'Start from a ready plan, or share yours',
                onTap: () => context.push('/packs'),
              ),
              const Divider(indent: 66),
              LinkRow(
                icon: Icons.badge_outlined,
                color: AppColors.accent,
                title: 'Your profile',
                subtitle:
                    '${[activeProfile.currentRole, activeProfile.targetRole].where((s) => s.trim().isNotEmpty).join(' → ')}${system.profileEdited ? ' · edited' : ''}',
                onTap: () => context.push('/profile/edit'),
              ),
              const Divider(indent: 66),
              LinkRow(
                icon: Icons.event_rounded,
                color: AppColors.accent,
                title: 'Program start',
                subtitle:
                    '${weekdayName(system.programStart.weekday)} ${shortDate(system.programStart)} ${system.programStart.year}',
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: system.programStart,
                    // A start further back than the picker's range (a long
                    // program, paused days) must still be the initial date.
                    firstDate:
                        system.programStart.isBefore(today.minusDays(540))
                            ? system.programStart
                            : today.minusDays(540),
                    lastDate: today.plusDays(60),
                  );
                  if (picked != null) system.setProgramStart(picked);
                },
              ),
              if (system.isBuiltInPerson && gymPlan.isNotEmpty) ...[
                const Divider(indent: 66),
                LinkRow(
                  icon: Icons.fitness_center_rounded,
                  color: AppColors.body,
                  title: 'Gym days',
                  subtitle: [
                    for (var i = 0; i < gymPlan.length && i < system.gymDays.length; i++)
                      '${gymPlan[i].letter} ${weekdayName(system.gymDays[i]).substring(0, 3)}'
                  ].join(' · '),
                  onTap: () => _gymDaysSheet(context, system),
                ),
              ],
              const Divider(indent: 66),
              if (!system.isBuiltInPerson) ...[
                LinkRow(
                  icon: Icons.schedule_rounded,
                  color: AppColors.mind,
                  title: 'Your day',
                  subtitle: system.dayShape == null
                      ? 'Wake, work and bed times'
                      : 'Wake ${(system.dayShape!.wake ~/ 60).toString().padLeft(2, '0')}:${(system.dayShape!.wake % 60).toString().padLeft(2, '0')} · lights out ${(system.dayShape!.bed ~/ 60).toString().padLeft(2, '0')}:${(system.dayShape!.bed % 60).toString().padLeft(2, '0')}',
                  onTap: () => context.push('/day'),
                ),
                const Divider(indent: 66),
              ] else ...[
                // His schedule is a working day; days off get a plain one.
                LinkRow(
                  icon: Icons.schedule_rounded,
                  color: AppColors.mind,
                  title: 'Work days',
                  subtitle: '${workDaysLabel(system.workDays)} · other days are days off',
                  onTap: () => context.push('/day'),
                ),
                const Divider(indent: 66),
              ],
              if (system.remindersSupported) ...[
                LinkRow(
                  icon: Icons.notifications_none_rounded,
                  color: AppColors.mind,
                  title: 'Reminders',
                  subtitle:
                      '${system.activeReminderDefs.where((r) => system.reminderOn(r.id)).length} of ${system.activeReminderDefs.length} on',
                  onTap: () => _remindersSheet(context),
                ),
                const Divider(indent: 66),
              ],
              LinkRow(
                icon: Icons.timelapse_rounded,
                color: AppColors.accent,
                title: 'Program length',
                subtitle:
                    '${system.programLengthLabel}${system.cycle > 1 ? ' · program ${system.cycle}' : ''}',
                onTap: () => _lengthSheet(context, system),
              ),
              const Divider(indent: 66),
              LinkRow(
                icon: Icons.flash_on_outlined,
                color: AppColors.mind,
                title: 'Emergency skips',
                subtitle:
                    '${system.passesPerWeek} a week · for days you couldn\'t plan for',
                onTap: () => _skipsSheet(context, system),
              ),
              const Divider(indent: 66),
              LinkRow(
                icon: Icons.ios_share_rounded,
                color: AppColors.steel,
                title: 'Export backup',
                subtitle: 'Everything as a JSON file you keep',
                onTap: () async {
                  final json = system.exportJson();
                  try {
                    await Share.share(json,
                        subject: 'ONO backup ${dateKey(today)}');
                  } catch (_) {
                    if (context.mounted) {
                      await copyText(context, json,
                          message: 'Backup copied to clipboard');
                    }
                  }
                },
              ),
              const Divider(indent: 66),
              LinkRow(
                icon: Icons.restore_rounded,
                color: AppColors.steel,
                title: 'Restore from clipboard',
                subtitle: 'Paste an exported backup',
                onTap: () => _restore(context, system),
              ),
              const Divider(indent: 66),
              LinkRow(
                key: const Key('me-plan-file'),
                icon: Icons.description_outlined,
                color: AppColors.steel,
                title: system.hasPersonalPlan ? 'Your full plan' : 'Get a full plan, made for you',
                subtitle: system.hasPersonalPlan
                    ? 'Loaded · copy, replace or remove it'
                    : 'An AI writes it from your answers; you load it',
                onTap: () => context.push('/plan-file'),
              ),
              const Divider(indent: 66),
              LinkRow(
                icon: Icons.shield_outlined,
                color: AppColors.steel,
                title: 'Your data & privacy',
                subtitle: system.syncsToCloud
                    ? 'On this phone and your private cloud · delete anytime'
                    : 'Only on this phone · export or delete anytime',
                onTap: () => context.push('/privacy'),
              ),
              const Divider(indent: 66),
              LinkRow(
                key: const Key('me-usage'),
                icon: Icons.bar_chart_rounded,
                color: AppColors.steel,
                title: 'Share usage counts',
                subtitle: system.sharesUsage ? 'On · three numbers a week' : 'Off',
                onTap: () => context.push('/usage'),
              ),
              const Divider(indent: 66),
              LinkRow(
                icon: Icons.logout_rounded,
                color: AppColors.danger,
                title: 'Sign out',
                subtitle: 'Your data stays on this device',
                onTap: () async {
                  final auth = context.read<AuthProvider>();
                  await auth.signOut();
                  if (!context.mounted) return;
                  if (auth.isAuthenticated) {
                    toast(context, 'Couldn\'t sign out. Check your connection and try again.');
                    return;
                  }
                  context.go('/welcome');
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(
            system.syncsToCloud
                ? 'Data is on this device with a copy in your private cloud. Export a backup to keep your own copy.'
                : 'Data is stored on this device. Export a backup before deleting the app or changing phones.',
            style: AppText.small()),
        ],
        const SizedBox(height: 16),
      ],
    );
  }

  void _lengthSheet(BuildContext context, PersonalSystemProvider system) {
    showModalBottomSheet<void>(
      isScrollControlled: true,
      useRootNavigator: true,
      context: context,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Program length', style: AppText.title()),
              const SizedBox(height: 4),
              Text(
                  'The four phases spread over it, and at the end you look back and start the next. You are on day ${system.programDay}; a length shorter than that ends this program today.',
                  style: AppText.small()),
              const SizedBox(height: 14),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final e in PersonalSystemProvider.programLengths.entries)
                    ChoiceChip(
                      label: Text(e.value),
                      selected: system.programDays == e.key,
                      onSelected: (_) async {
                        // Shorter than the day you're on ends the program
                        // today: ask, so a stray tap doesn't.
                        if (e.key < system.programDay) {
                          final yes = await showDialog<bool>(
                            context: ctx,
                            builder: (d) => AlertDialog(
                              title: const Text('End this program today?'),
                              content: Text(
                                  'You are on day ${system.programDay}. ${e.value} ends it now and opens the look back.'),
                              actions: [
                                TextButton(
                                    onPressed: () => Navigator.pop(d, false),
                                    child: const Text('Keep going')),
                                TextButton(
                                    onPressed: () => Navigator.pop(d, true),
                                    child: const Text('End it')),
                              ],
                            ),
                          );
                          if (yes != true) return;
                        }
                        system.setProgramLength(e.key);
                        if (ctx.mounted) Navigator.of(ctx).pop();
                      },
                    ),
                ],
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  context.push('/next-program');
                },
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                child: Text(system.programComplete
                    ? 'Close this program and start the next'
                    : 'Close this program early'),
              ),
            ],
          ),
        )),
      ),
    );
  }

  Future<void> _skipsSheet(
          BuildContext context, PersonalSystemProvider system) =>
      showModalBottomSheet<void>(
      isScrollControlled: true,
      useRootNavigator: true,
        context: context,
        backgroundColor: AppColors.card,
        builder: (ctx) => SafeArea(
          child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Emergency skips', style: AppText.title()),
                const SizedBox(height: 4),
                Text(
                    'A skip sets a day aside without breaking your streak. A small reserve keeps people going; a big one stops meaning anything. They come back every Monday. Most people do well with 2.',
                    style: AppText.small()),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (var n = 0;
                        n <= PersonalSystemProvider.maxPassesPerWeek;
                        n++)
                      ChoiceChip(
                        label: Text('$n a week'),
                        selected: system.passesPerWeek == n,
                        onSelected: (_) {
                          system.setPassesPerWeek(n);
                          Navigator.of(ctx).pop();
                        },
                      ),
                  ],
                ),
              ],
            ),
          )),
      ),
      );

  Future<void> _restore(
      BuildContext context, PersonalSystemProvider system) async {
    final data = await Clipboard.getData('text/plain');
    final text = data?.text ?? '';
    if (!context.mounted) return;
    final preview = system.importPreview(text);
    if (preview == null) {
      toast(context, 'That isn\'t an ONO backup. Copy the whole backup, then try again.');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Replace all data?', style: AppText.title()),
        content: Text(
            'The backup holds ${preview.entries} entries${preview.latest == null ? '' : ', the latest from ${shortDate(preview.latest!)} ${preview.latest!.year}'}.'
            '${preview.missingHere == 0 ? '' : ' ${preview.missingHere} entries here aren\'t in it and will be removed — on every device that syncs.'}',
            style: AppText.body()),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Replace')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    if (!system.importJson(text)) {
      toast(context, 'That isn\'t an ONO backup.');
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        duration: const Duration(seconds: 10),
        content: const Text('Backup restored.'),
        action: SnackBarAction(label: 'Undo', onPressed: system.undoImport),
      ));
  }

  void _gymDaysSheet(BuildContext context, PersonalSystemProvider system) {
    var days = List<int>.from(system.gymDays);
    showModalBottomSheet<void>(
      useRootNavigator: true,
      isScrollControlled: true,
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Gym days', style: AppText.title()),
              const SizedBox(height: 14),
              for (var i = 0; i < 3; i++) ...[
                Text(
                    'DAY ${gymPlan[i].letter} · ${gymPlan[i].name.toUpperCase()}',
                    style: AppText.eyebrow()),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: [
                    for (var d = 1; d <= 7; d++)
                      ChoiceChip(
                        label: Text(weekdayName(d).substring(0, 3)),
                        selected: days[i] == d,
                        onSelected: days.contains(d) && days[i] != d
                            ? null
                            : (_) => set(() => days[i] = d),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              PrimaryButton('Save', onPressed: () {
                system.setGymDays(days);
                Navigator.pop(ctx);
              }),
            ],
          ),
        ),
      ),
    );
  }

  void _remindersSheet(BuildContext context) {
    showModalBottomSheet<void>(
      useRootNavigator: true,
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Consumer<PersonalSystemProvider>(
        builder: (ctx, system, _) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            children: [
              Text('Reminders', style: AppText.title()),
              const SizedBox(height: 6),
              Text('Each opens the tool for that moment.',
                  style: AppText.small()),
              const SizedBox(height: 10),
              for (final r in system.activeReminderDefs)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: system.reminderOn(r.id),
                  onChanged: (v) => system.setReminder(r.id, v),
                  title: Text(r.label,
                      style: AppText.body(color: AppColors.white)
                          .copyWith(fontSize: 14.5)),
                  subtitle: Text(
                      r.id == 'gym'
                          ? '18:45 on gym days'
                          : '${r.timeLabel}${r.weekdays == null ? ' daily' : ' · ${r.weekdays!.map((d) => weekdayName(d).substring(0, 3)).join(', ')}'}',
                      style: AppText.small()),
                ),
              const SizedBox(height: 8),
              GhostButton('Allow notifications',
                  icon: Icons.notifications_active_outlined,
                  onPressed: () async {
                final ok = await system.requestReminderPermission();
                if (ctx.mounted) {
                  toast(ctx,
                      ok ? 'Notifications on.' : 'Enable in Settings › ONO.');
                }
              }),
            ],
          ),
        ),
      ),
    );
  }
}

/// Last 7 days of check-ins: energy, sleep and shoulders, plus the pain
/// trend for 30 days — the log to bring to your doctor.
/// Personal patterns from his own logs: days with a habit vs without.
/// A section of links: its core tools and the ones used in the last 30
/// days stay in view, the rest fold behind "N more" (remembered).
/// A section's tools, all of them: the section page is the place to see
/// every one. [core] keeps the ones a person needs most at the top.
class _LinkGroup extends StatelessWidget {
  final String id;
  final Set<String> core;
  final List<LinkRow> rows;
  const _LinkGroup({required this.id, required this.core, required this.rows});

  @override
  Widget build(BuildContext context) {
    bool isCore(LinkRow r) => core.contains((r.route ?? '').split('?').first);
    final shown = [...rows.where(isCore), ...rows.where((r) => !isCore(r))];
    return Padding(
      key: Key('me-section-$id'),
      padding: const EdgeInsets.only(top: 8),
      child: OnoCard(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            for (var i = 0; i < shown.length; i++) ...[
              if (i > 0) const Divider(indent: 66),
              shown[i],
            ],
          ],
        ),
      ),
    );
  }
}

/// Looks like a search field; opens Find a tool with the keyboard up.
class _SearchBox extends StatelessWidget {
  const _SearchBox();

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Search all tools',
        child: InkWell(
          key: const Key('me-search'),
          borderRadius: BorderRadius.circular(14),
          onTap: () => context.push('/tools?focus=1'),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.divider),
            ),
            child: Row(
              children: [
                Icon(Icons.search_rounded, color: AppColors.grey, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('Search: sleep, money, a hard talk…',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.body(color: AppColors.grey)),
                ),
              ],
            ),
          ),
        ),
      );
}

/// The six sections, one row each.
class _Sections extends StatelessWidget {
  const _Sections();

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final m in meSections)
            Semantics(
              button: true,
              label: m.$2,
              excludeSemantics: true,
              child: Material(
                key: Key('me-open-${m.$1}'),
                color: AppColors.card,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: AppColors.divider)),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => context.push('/me/section?id=${m.$1}'),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 44),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                      child: Text(m.$2,
                          style: AppText.small(color: AppColors.white)
                              .copyWith(fontWeight: FontWeight.w600)),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
}

/// Me B: the weeks so far as bars (days held of counted days), how many
/// of this month's days held, and where you are in one line.
class _Story extends StatelessWidget {
  /// True: the bars and the month's held line, on the forest block.
  /// False: the day, streak and lately lines under it.
  final bool hero;
  const _Story({required this.hero});

  @override
  Widget build(BuildContext context) {
    final system = context.watch<PersonalSystemProvider>();
    final weeks = system.weeksHeld(12);
    final held = system.heldThisMonth;
    final any = weeks.any((w) => w.counted > 0);
    final line = [
      system.programComplete
          ? 'Program complete'
          : 'Day ${system.hasStarted ? system.programDay : 0} of ${system.programDays}',
      if (system.streak > 0) '${system.streak}-day streak',
      if (system.pausedDays > 0) 'paused ${system.pausedDays} d',
    ].join(' · ');
    if (!hero) {
      return Column(
        key: const Key('me-tiles'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(line, key: const Key('me-streak'), style: AppText.small()),
          Text(system.heldRule, style: AppText.small()),
          if (system.latelyLine case final l?)
            Text(l,
                key: const Key('me-lately'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppText.small()),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          key: const Key('me-held'),
          onTap: () => context.go('/log'),
          borderRadius: BorderRadius.circular(12),
          child: Semantics(
            label: any
                ? 'Last ${weeks.length} weeks: ${weeks.map((w) => '${w.held} of ${w.counted}').join(', ')} days held'
                : 'No days counted yet',
            excludeSemantics: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 90,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final (i, w) in weeks.indexed) ...[
                        if (i > 0) const SizedBox(width: 6),
                        Expanded(
                          child: FractionallySizedBox(
                            heightFactor: w.counted == 0
                                ? 0.06
                                : (0.12 + 0.88 * w.held / 7).clamp(0.12, 1.0),
                            // A week with nothing counted (before the
                            // start) is drawn dashed: not a failure.
                            child: w.counted == 0
                                ? DashedBox(
                                    color: Colors.white.withValues(alpha: 0.35),
                                    radius: 3)
                                : Container(
                              decoration: BoxDecoration(
                                color: i == weeks.length - 1
                                        ? AppColors.lime
                                        : w.held * 2 >= w.counted
                                            ? Colors.white.withValues(alpha: 0.55)
                                            : Colors.white.withValues(alpha: 0.25),
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text(weeks.length == 1 ? 'This week' : '${weeks.length} weeks',
                        style: AppText.small(color: AppColors.onForest)
                            .copyWith(fontWeight: FontWeight.w600)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                          held.counted == 0
                              ? 'Nothing held yet'
                              : '${held.held} of ${held.counted} days held this month',
                          maxLines: 2,
                          textAlign: TextAlign.end,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.small(color: AppColors.onForestMuted)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Tools used in the last 30 days, so the ones in use are one tap away.
class _UsedLately extends StatelessWidget {
  const _UsedLately();

  @override
  Widget build(BuildContext context) {
    final system = context.watch<PersonalSystemProvider>();
    final recent = system.recentToolRoutes();
    final tools = [
      for (final t in toolIndex)
        if (recent.contains(t.route.split('?').first) && (!t.builtInOnly || system.isBuiltInPerson)) t
    ].take(4).toList();
    if (tools.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        const SectionHeader('Used lately'),
        OnoCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < tools.length; i++) ...[
                if (i > 0) const Divider(indent: 66),
                LinkRow(
                  icon: Icons.history_rounded,
                  color: AppColors.accent,
                  title: tools[i].title,
                  route: tools[i].route,
                  onTap: () => context.push(tools[i].route),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Patterns extends StatelessWidget {
  const _Patterns();

  @override
  Widget build(BuildContext context) {
    final system = context.watch<PersonalSystemProvider>();
    final found = system.patterns();
    if (found.isEmpty) {
      return const EmptyNote(
          'Patterns appear after a couple of weeks. Check-ins bring them sooner.',
          icon: Icons.insights_rounded);
    }
    return OnoCard(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final p in found.take(4))
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2, right: 10),
                    child: Icon(
                        p.delta >= 0
                            ? Icons.trending_up_rounded
                            : Icons.trending_down_rounded,
                        size: 18,
                        color:
                            p.delta >= 0 ? AppColors.body : AppColors.warning),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(p.habit,
                            style: AppText.body(color: AppColors.white)),
                        // The outcome, with and without it: two numbers
                        // and what they are.
                        Text(
                            '${p.outcome}: ${p.fmt(p.withHabit)} with it · ${p.fmt(p.without)} without',
                            style: AppText.small()),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 10),
          Text('Last 60 days. Patterns, not proof.',
              style:
                  AppText.small(color: AppColors.faint).copyWith(fontSize: 12)),
        ],
      ),
    );
  }
}

class _Mornings extends StatelessWidget {
  const _Mornings();

  @override
  Widget build(BuildContext context) {
    final system = context.watch<PersonalSystemProvider>();
    final today = timeNow();
    final week = system.checkinsEnding(today, 7);
    if (week.isEmpty) {
      return const EmptyNote(
          'No check-ins yet. Thirty seconds a morning.',
          icon: Icons.wb_twilight_rounded);
    }
    String avg(String key, int digits) {
      final v = system.averageOf(week, key);
      return v == null ? '—' : v.toStringAsFixed(digits);
    }

    // Mood in words: a signed number means little at a glance.
    String moodWord() {
      final v = system.averageOf(week, 'mood');
      if (v == null) return '—';
      return v < -1 ? 'Low' : v < -0.3 ? 'A bit low' : v < 0.3 ? 'Okay' : v < 1 ? 'Good' : 'Great';
    }

    final month = system.checkinsEnding(today, 30);
    final flags = system.flagDaysInWeekEnding(today);
    return OnoCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: StatTile(avg('energy', 1), 'energy', unit: '/5')),
              Expanded(child: StatTile(avg('sleep', 1), 'sleep', unit: 'h')),
              Expanded(
                  child: system.checksShoulders
                      ? StatTile(avg('pain', 1), 'shoulder pain', unit: '/10')
                      : StatTile(moodWord(), 'mood')),
            ],
          ),
          const SizedBox(height: 4),
          Text(
              week.length == 1
                  ? 'From your last check-in'
                  : 'Average of your last ${week.length} check-ins',
              style: AppText.small().copyWith(fontSize: 11.5)),
          if (system.feelingsNamed().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
                'Named this month: ${system.feelingsNamed().take(4).map((f) => f.$2 > 1 ? '${f.$1} ×${f.$2}' : f.$1).join(' · ')}',
                key: const Key('feelings-named'),
                style: AppText.small(color: AppColors.white)),
          ],
          if (month.length >= 2 && system.checksShoulders) ...[
            const SizedBox(height: 14),
            Text('SHOULDER PAIN · 30 DAYS', style: AppText.eyebrow()),
            const SizedBox(height: 8),
            TrendLine(
              points: [
                for (final c in month)
                  (x: c.date, y: (c.number('pain') ?? 0).toDouble())
              ],
              color: AppColors.warning,
              height: 110,
              unit: '/10',
              minY: 0,
              maxY: 10,
              lastPrefix: 'Latest ',
            ),
          ],
          if (flags >= 3 && system.checksShoulders) ...[
            const SizedBox(height: 12),
            OnoCard(
              accent: AppColors.warning,
              padding: const EdgeInsets.all(12),
              child: Text(
                  'Shoulders flagged on $flags of the last 7 mornings. Worth mentioning to your doctor — this log shows the pattern.',
                  style: AppText.small(color: AppColors.greyLight)),
            ),
          ],
        ],
      ),
    );
  }
}

/// Apple Health link: last night's sleep, HRV and resting heart rate.
/// Sleep before 22:45 ticks "In bed by 10:30pm" automatically.
/// Calendar link for meeting prep; meetings stay on the phone.
class _CalendarLink extends StatelessWidget {
  const _CalendarLink();

  @override
  Widget build(BuildContext context) {
    final system = context.watch<PersonalSystemProvider>();
    if (!system.calendarSupported) return const SizedBox.shrink();
    final on = system.calendarConnected;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: OnoCard(
        padding: EdgeInsets.zero,
        child: LinkRow(
          icon: Icons.event_rounded,
          color: AppColors.skill,
          title: on ? 'Calendar connected' : 'Connect your calendar',
          subtitle: on ? 'Meetings on Today · tap to disconnect' : 'Meetings on Today, a nudge before each · read-only',
          onTap: () async {
            if (on) {
              await system.disconnectCalendar();
              if (context.mounted) toast(context, 'Calendar disconnected.');
              return;
            }
            final err = await system.connectCalendar();
            if (context.mounted) {
              toast(context,
                  err ?? 'Connected — today\'s meetings are on Today.');
            }
          },
        ),
      ),
    );
  }
}

class _AppleHealth extends StatelessWidget {
  const _AppleHealth();

  @override
  Widget build(BuildContext context) {
    final system = context.watch<PersonalSystemProvider>();
    if (!system.healthSupported) return const SizedBox.shrink();
    if (!system.healthConnected) {
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: OnoCard(
          padding: EdgeInsets.zero,
          child: LinkRow(
            icon: Icons.favorite_outline_rounded,
            color: AppColors.danger,
            title: 'Connect Apple Health',
            subtitle: 'Sleep fills your check-in; workouts, heart rate and weigh-ins sync',
            onTap: () async {
              final err = await system.connectHealth();
              if (context.mounted) {
                toast(context, err ?? 'Connected — last 3 nights synced.');
              }
            },
          ),
        ),
      );
    }
    final today = dayOnly(timeNow());
    final sleep = system.logsOn(today, 'sleep');
    final vitals = system.logsOf('vitals');
    final v = vitals.isEmpty ? null : vitals.first;
    final bed = sleep.isEmpty
        ? null
        : DateTime.tryParse(sleep.last.str('bed_start') ?? '');
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: OnoCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.favorite_rounded,
                    size: 16, color: AppColors.danger),
                const SizedBox(width: 6),
                Expanded(child: Text('APPLE HEALTH', style: AppText.eyebrow())),
                GestureDetector(
                  onTap: () async {
                    await system.syncHealth();
                    if (context.mounted) toast(context, 'Synced.');
                  },
                  child: Text('Sync',
                      style: AppText.small(color: AppColors.accent)
                          .copyWith(fontWeight: FontWeight.w700)),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                    child: StatTile(
                        sleep.isEmpty
                            ? '—'
                            : '${sleep.last.number('asleep_h')}',
                        'asleep last night',
                        unit: 'h')),
                Expanded(
                    child: StatTile(
                        v?.number('hrv') == null ? '—' : '${v!.number('hrv')}',
                        'HRV',
                        unit: 'ms')),
                Expanded(
                    child: StatTile(
                        v?.number('rhr') == null ? '—' : '${v!.number('rhr')}',
                        'resting HR')),
              ],
            ),
            if (bed != null) ...[
              const SizedBox(height: 6),
              Text(
                  'In bed ${bed.hour.toString().padLeft(2, '0')}:${bed.minute.toString().padLeft(2, '0')}${bed.hour >= 12 && system.isChecked(dayOnly(bed), 'bed') ? ' — "bed by 22:30" ticked' : ''}',
                  style: AppText.small().copyWith(fontSize: 12)),
            ],
            const SizedBox(height: 8),
            GestureDetector(
              onTap: system.disconnectHealth,
              child: Text('Disconnect',
                  style: AppText.small().copyWith(fontSize: 12)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Movement this week for someone without the built-in training plan.
class _MoveSummary extends StatelessWidget {
  const _MoveSummary();

  @override
  Widget build(BuildContext context) {
    final system = context.watch<PersonalSystemProvider>();
    final now = timeNow();
    return OnoCard(
      onTap: () => context.push('/move'),
      child: Row(
        children: [
          Expanded(
              child: StatTile(
                  '${system.moveMinutesInWeek(now)}', 'of 150 min this week')),
          Expanded(
              child: StatTile(
                  '${system.strengthDaysInWeek(now)}', 'of 2 strength days')),
          if (system.latestWeight != null)
            Expanded(
                child: StatTile(
                    system.latestWeight!.toStringAsFixed(1), 'weight',
                    unit: 'kg')),
        ],
      ),
    );
  }
}

/// How to put the web app on a phone's Home Screen.
void _showHomeScreenHowTo(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('ONO on your Home Screen', style: AppText.title()),
            const SizedBox(height: 8),
            Text('It opens full screen, like an app. Nothing to install, nothing that expires, and it stays in sync with your account.',
                style: AppText.small()),
            const SectionHeader('iPhone'),
            Text('1. Open this page in Safari.\n2. Tap Share (the square with the arrow).\n3. Tap "Add to Home Screen", then Add.',
                style: AppText.body(color: AppColors.white)),
            const SectionHeader('Android'),
            Text('1. Open this page in Chrome.\n2. Tap the menu (three dots).\n3. Tap "Add to Home screen" or "Install app".',
                style: AppText.body(color: AppColors.white)),
            const SizedBox(height: 12),
            Text('Reminders, Apple Health and your calendar need the installed app; everything else works here.',
                style: AppText.small()),
            const SizedBox(height: 16),
            PrimaryButton('Got it', onPressed: () => Navigator.of(ctx).pop()),
          ],
        ),
      ),
    ),
  );
}

void _showIphoneHowTo(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('ONO around your iPhone', style: AppText.title()),
            const SizedBox(height: 8),
            Text('Each is optional. What you tick or start on them lands in ONO the next time you open it.',
                style: AppText.small()),
            const SectionHeader('Tick from the Home Screen'),
            Text('Touch and hold the Home Screen → Edit → Add Widget → ONO → "Today\'s list" (medium or large). Tap an item to tick it.',
                style: AppText.body(color: AppColors.white)),
            const SectionHeader('Match your Focus'),
            Text('Settings → Focus → Work → Focus Filters → Add Filter → ONO → "Work". Do the same for Personal ("Personal time") and Sleep ("Winding down"). While that Focus is on, Today shows that part of your day.',
                style: AppText.body(color: AppColors.white)),
            const SectionHeader('Apple Watch'),
            Text('Open the Watch app on the iPhone → My Watch → ONO → Install. The watch shows today\'s list to tick, the first of today\'s three, and a running timer or rest.',
                style: AppText.body(color: AppColors.white)),
            const SizedBox(height: 16),
            PrimaryButton('Got it', onPressed: () => Navigator.of(ctx).pop()),
          ],
        ),
      ),
    ),
  );
}

/// "Every day so far": the last eight weeks as a calendar, all of them
/// (up to 26) one tap away.
class _EveryDay extends StatefulWidget {
  final DateTime today;
  final int weeks;
  const _EveryDay({required this.today, required this.weeks});

  @override
  State<_EveryDay> createState() => _EveryDayState();
}

class _EveryDayState extends State<_EveryDay> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final system = context.watch<PersonalSystemProvider>();
    final shown = _all ? widget.weeks : math.min(widget.weeks, 8);
    final from = weekStartOf(widget.today).minusDays((shown - 1) * 7);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        WeekCalendar(
          key: const Key('every-day'),
          from: from,
          weeks: shown,
          start: system.programStart,
          scoreFor: (d) => system.scoreOutOf10(d),
          isHeld: (d) => !d.isBefore(system.programStart) && system.isHeld(d),
        ),
        if (widget.weeks > 8)
          TextButton(
            key: const Key('every-day-all'),
            onPressed: () => setState(() => _all = !_all),
            child: Text(_all ? 'Show the last 8 weeks' : 'Show all ${widget.weeks} weeks'),
          ),
      ],
    );
  }
}
