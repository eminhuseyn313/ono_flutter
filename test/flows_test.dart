import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthChangeEvent;

import 'package:ono/data/emin_system.dart';
import 'package:ono/data/growth_templates.dart';
import 'package:ono/main.dart';
import 'package:ono/gateways/mock_auth_gateway.dart';
import 'package:ono/gateways/mock_personal_system_gateway.dart';
import 'package:ono/models/personal_system.dart';
import 'package:ono/providers/auth_provider.dart';
import 'package:ono/providers/personal_system_provider.dart';
import 'package:ono/services/device_focus.dart';
import 'package:ono/services/reminder_service.dart';
import 'package:ono/widgets/ono_ui.dart';

import 'support/fake_health.dart';
import 'package:ono/time.dart';
import 'package:ono/gateways/circle_gateway.dart';
import 'package:ono/providers/circle_provider.dart';

/// Tapping through the newer tools as a person would, then checking what
/// was saved. The smoke test (widget_test.dart) only checks that screens
/// render; these check that they work.

Future<void> _pumpFor(WidgetTester tester, Duration total) async {
  const step = Duration(milliseconds: 100);
  for (var t = Duration.zero; t < total; t += step) {
    await tester.pump(step);
  }
}

Future<PersonalSystemProvider> _start(WidgetTester tester,
    {Size size = const Size(1179, 2556), MockAuthGateway? auth, CircleGateway? circles}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(OnoApp(
    authGateway: auth ?? MockAuthGateway(),
    personalGateway: MockPersonalSystemGateway(),
    reminders: NoopReminderService(),
    health: FakeHealthService(),
    circles: circles,
  ));
  await _pumpFor(tester, const Duration(seconds: 2));
  await Provider.of<AuthProvider>(tester.element(find.byType(Scaffold).first),
          listen: false)
      .signIn(email: 'flows@test.dev', password: 'password');
  await _pumpFor(tester, const Duration(seconds: 2));
  final system = Provider.of<PersonalSystemProvider>(
      tester.element(find.byType(Navigator).first),
      listen: false);
  await system.commission(
    start: dayOnly(timeNow()).minusDays(10),
    gymDays: const [1, 3, 5],
    reminders: const {},
  );
  // With no plan (ONO_NO_PLAN=1) a newcomer has no daily items yet; give
  // them three, as the plan builder would, so day-based flows have a list.
  if (system.dailyItems.isEmpty) {
    system.addDailyItem('Walk after lunch', lane: 'body', when: 'midday');
    system.addDailyItem('Read ten pages', lane: 'mind', when: 'evening');
    system.addDailyItem('Write tomorrow\'s three', lane: 'skill', when: 'evening');
    // As if they were built with the program ten days ago: no earlier,
    // empty list on record for the past days.
    for (final l in system.logsOf('daily_list').toList()) {
      system.removeLog(l.id);
    }
  }
  return system;
}

Future<void> _go(WidgetTester tester, String route) async {
  final ctx = tester.element(find.byType(Navigator).first);
  Navigator.of(ctx, rootNavigator: true).popUntil((r) => r is! PopupRoute);
  await tester.pump(const Duration(milliseconds: 400));
  GoRouter.of(ctx).go(route);
  await _pumpFor(tester, const Duration(milliseconds: 1200));
}

/// Scrolls the page until [f] is built and on screen.
Future<void> _reach(WidgetTester tester, Finder f) async {
  for (var i = 0; i < 30 && f.evaluate().isEmpty; i++) {
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -250));
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(f, findsWidgets, reason: 'never reached $f');
  await tester.ensureVisible(f.first);
  await tester.pump(const Duration(milliseconds: 200));
}

Future<void> _type(WidgetTester tester, String label, String text) async {
  final f = find.widgetWithText(TextField, label);
  await _reach(tester, f);
  await tester.enterText(f.first, text);
  await tester.pump();
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await _reach(tester, f);
  await tester.tap(f.first);
  await _pumpFor(tester, const Duration(milliseconds: 600));
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('thought check saves the thought, feeling and both ratings',
      (tester) async {
    final system = await _start(tester);
    await _go(tester, '/thought');
    await _type(tester, 'What happened?', 'The review meeting');
    await _type(tester, 'What went through your mind?', 'They think I am not ready');
    await _tap(tester, find.text('Anxious'));
    await _type(tester, 'A more balanced thought', 'One hard question is not a verdict');
    await tester.tap(find.text('Save'));
    await _pumpFor(tester, const Duration(seconds: 1));
    final t = system.thoughts.single;
    expect(t.text, 'They think I am not ready');
    expect(t.str('feeling'), 'Anxious');
    expect(t.str('balanced'), 'One hard question is not a verdict');
    expect(t.number('before'), 60);
  });

  testWidgets('worry time: park a worry, then turn it into a priority',
      (tester) async {
    final system = await _start(tester);
    system.setWorryTime(0); // the slot has passed: worries are due
    await _go(tester, '/worry');
    await _type(tester, 'What\'s on your mind?', 'The budget for next year');
    await tester.tap(find.byTooltip('Park it'));
    await _pumpFor(tester, const Duration(milliseconds: 600));
    expect(system.parkedWorries.single.text, 'The budget for next year');
    await _tap(tester, find.text('Deal with it'));
    await tester.enterText(
        find.widgetWithText(TextField, 'The smallest next step, if there is one'),
        'Ask finance for last year\'s numbers');
    await tester.tap(find.text('A next step'));
    await _pumpFor(tester, const Duration(seconds: 1));
    expect(system.parkedWorries, isEmpty);
    expect(system.prioritiesFor(timeNow()),
        contains('Ask finance for last year\'s numbers'));
  });

  testWidgets('a comeback after a missed day is marked on Today, then put away',
      (tester) async {
    final system = await _start(tester);
    final today = system.logicalToday;
    void hold(DateTime d) {
      for (final id in system.itemIdsOn(d)) {
        if (!system.isChecked(d, id)) system.toggleCheck(d, id);
      }
    }
    hold(today.minusDays(2));
    hold(today);
    expect(system.isComebackDay(today), isTrue);
    await _go(tester, '/home');
    await _reach(tester, find.byKey(const ValueKey('comeback')));
    expect(find.text('You came back. That counts more than the miss.'), findsOneWidget);
    expect(find.textContaining('skips left this week'), findsOneWidget);
    await _tap(tester, find.text('Got it'));
    expect(find.byKey(const ValueKey('comeback')), findsNothing);
  });

  testWidgets('Log calendar: marks each day, flips months, shows one day',
      (tester) async {
    final system = await _start(tester);
    final today = system.logicalToday;
    for (final id in system.itemIdsOn(today.minusDays(2))) {
      system.toggleCheck(today.minusDays(2), id);
    }
    system.toggleCheck(today.minusDays(1), system.itemIdsOn(today).first);
    system.addLog('win', text: 'Shipped the draft', date: today.minusDays(2));
    await _go(tester, '/log');
    expect(find.byKey(const Key('log-calendar')), findsOneWidget);
    // Started 10 days ago: the month before is there when the start was in it.
    final back = tester.widget<IconButton>(find.byKey(const Key('log-month-back')));
    expect(back.onPressed != null,
        today.minusDays(10).month != today.month || today.minusDays(10).year != today.year);
    final forward = tester.widget<IconButton>(find.byKey(const Key('log-month-forward')));
    expect(forward.onPressed, isNull, reason: 'no months after this one');
    final held = find.byKey(ValueKey('log-day-${dateKey(today.minusDays(2))}'));
    expect(
        tester.getSemantics(held).label,
        allOf(contains('Held'), contains('1 entry')));
    expect(tester.getSemantics(
            find.byKey(ValueKey('log-day-${dateKey(today.minusDays(1))}'))).label,
        contains('just information'));
    await tester.tap(held);
    await _pumpFor(tester, const Duration(milliseconds: 400));
    expect(find.byKey(const Key('log-day-status')), findsOneWidget);
    await _reach(tester, find.textContaining('Shipped the draft'));
    for (var i = 0; i < 30 && find.byKey(const Key('log-day-clear')).hitTestable().evaluate().isEmpty; i++) {
      await tester.drag(find.byType(ListView).first, const Offset(0, 250));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(find.byKey(const Key('log-day-clear')));
    await _pumpFor(tester, const Duration(milliseconds: 400));
    expect(find.byKey(const Key('log-day-status')), findsNothing);
  });

  testWidgets('Today leads with one thing now; Done ticks it and the next comes up',
      (tester) async {
    final system = await _start(tester);
    final today = system.logicalToday;
    system.setPriority(today, 0, 'Send the proposal draft');
    system.setPriority(today, 1, 'Call the bank');
    await _go(tester, '/home');
    await _reach(tester, find.byKey(const ValueKey('today-now')));
    expect(find.descendant(of: find.byKey(const ValueKey('today-now')),
        matching: find.text('Send the proposal draft')), findsOneWidget);
    await _tap(tester, find.byKey(const Key('today-now-done')));
    expect(system.priorityDone(today, 0), isTrue);
    expect(find.descendant(of: find.byKey(const ValueKey('today-now')),
        matching: find.text('Call the bank')), findsOneWidget);
  });

  testWidgets('kindness day: pick today, log an act', (tester) async {
    final system = await _start(tester);
    await _go(tester, '/kindness');
    final day = timeNow().weekday;
    const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    await _tap(tester, find.text(names[day - 1]));
    expect(system.kindnessDay, day);
    await _type(tester, 'What did you do, for whom?', 'Coffee for the night shift');
    await tester.tap(find.byIcon(Icons.add_circle_rounded));
    await _pumpFor(tester, const Duration(milliseconds: 600));
    expect(system.kindnessOn(timeNow()).single.text, 'Coffee for the night shift');
  });

  testWidgets('strengths: tick two, use one in a new way', (tester) async {
    final system = await _start(tester);
    await _go(tester, '/strengths');
    await _tap(tester, find.text('Curiosity'));
    await _tap(tester, find.text('Hope'));
    expect(system.signatureStrengths, ['Curiosity', 'Hope']);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000));
    await _pumpFor(tester, const Duration(milliseconds: 400));
    final how = find.byType(TextField).first;
    await tester.enterText(how, 'Asked three why-questions in the design review');
    await tester.tap(find.text('Save'));
    await _pumpFor(tester, const Duration(milliseconds: 600));
    expect(system.logsOf('strength_use').single.str('strength'), 'Curiosity');
  });

  testWidgets('personal board: put someone in a role', (tester) async {
    final system = await _start(tester);
    system.addPerson('Aysel', role: 'Former manager');
    await _go(tester, '/board');
    await tester.tap(find.text('+ Add').first); // Mentor
    await _pumpFor(tester, const Duration(milliseconds: 800));
    await tester.tap(find.text('Aysel'));
    await _pumpFor(tester, const Duration(milliseconds: 400));
    expect(system.board['mentor']!.single.text, 'Aysel');
    expect(system.boardGaps, contains('sponsor'));
  });

  testWidgets('/models opens the board at the role models, not the top',
      (tester) async {
    final system = await _start(tester, size: const Size(1125, 2001));
    system.addPerson('Aysel', role: 'Former manager');
    system.setRemembered(system.addPerson('Grandfather'), true);
    await _go(tester, '/models');
    final header = find.text('One step ahead');
    expect(header, findsOneWidget);
    final y = tester.getTopLeft(header).dy;
    expect(y, inInclusiveRange(0, 667 * 0.6), reason: 'section header on screen');
    // Someone remembered isn't offered for a role.
    await _go(tester, '/home');
    await _go(tester, '/board');
    await tester.tap(find.text('+ Add').first);
    await _pumpFor(tester, const Duration(milliseconds: 800));
    expect(find.text('Aysel'), findsOneWidget);
    expect(find.text('Grandfather'), findsNothing);
  });

  testWidgets('after-action review: "change" becomes a review card',
      (tester) async {
    final system = await _start(tester);
    await _go(tester, '/aar');
    await _type(tester, 'What was it?', 'The board presentation');
    await _type(tester, 'Change: one thing you\'ll do differently next time',
        'Rehearse the Q&A out loud');
    await tester.tap(find.text('Save'));
    await _pumpFor(tester, const Duration(seconds: 1));
    expect(system.aars.single.text, 'The board presentation');
    expect(system.allCards.any((c) => c.back == 'Rehearse the Q&A out loud'), isTrue);
  });

  testWidgets('best possible future and life chapters save', (tester) async {
    final system = await _start(tester);
    await _go(tester, '/best-future');
    await _type(tester, 'Work and what you build', 'I lead a team I am proud of.');
    await tester.tap(find.text('Save'));
    await _pumpFor(tester, const Duration(seconds: 1));
    expect((system.bestFuture!.data['areas'] as Map)['work'], 'I lead a team I am proud of.');

    await _go(tester, '/chapters');
    await tester.enterText(find.widgetWithText(TextField, 'Title').first, 'Leaving home');
    await _type(tester, 'The title of the next chapter', 'Leading');
    await tester.tap(find.text('Save'));
    await _pumpFor(tester, const Duration(seconds: 1));
    expect(system.lifeChapters.single['title'], 'Leaving home');
    expect(system.lifeStory!.str('next'), 'Leading');
  });

  testWidgets('closing a program early starts the next with the chosen length',
      (tester) async {
    final system = await _start(tester);
    system.addLog('win', text: 'Shipped it');
    await _go(tester, '/next-program');
    await _type(tester, 'What changed in you?', 'I ask for help sooner');
    await _tap(tester, find.text('6 months'));
    await tester.tap(find.text('Start the next 6 months'));
    await _pumpFor(tester, const Duration(seconds: 2));
    expect(system.cycle, 2);
    expect(system.programDays, 180);
    expect(system.programDay, 1);
    expect(system.pastPrograms.single.text, 'I ask for help sooner');
    expect(system.logsOf('win'), isNotEmpty);
  });

  testWidgets('promises: add one, then keep it', (tester) async {
    final system = await _start(tester);
    await _go(tester, '/promises');
    await _type(tester, 'What you promised', 'Send the draft');
    await _type(tester, 'To whom', 'Aysel');
    await _tap(tester, find.text('Add promise'));
    expect(system.openPromises.single.str('to'), 'Aysel');
    await _tap(tester, find.text('Close'));
    await tester.tap(find.text('Kept'));
    await _pumpFor(tester, const Duration(milliseconds: 600));
    expect(system.openPromises, isEmpty);
    expect(system.logsOf('promise').single.str('status'), 'kept');
  });

  testWidgets('story bank: turn a win into a STAR story', (tester) async {
    final system = await _start(tester);
    system.addLog('win', text: 'Shipped the onboarding redesign');
    await _go(tester, '/stories');
    await _tap(tester, find.text('Shipped the onboarding redesign'));
    await _type(tester, 'Result', 'Sign-ups up 18% in a month');
    await _tap(tester, find.text('Customer focus'));
    await tester.tap(find.text('Save'));
    await _pumpFor(tester, const Duration(seconds: 1));
    final s = system.stories.single;
    expect(s.text, 'Shipped the onboarding redesign');
    expect(s.str('result'), 'Sign-ups up 18% in a month');
    expect(system.skillsOf(s), ['Customer focus']);
    expect(system.storyIdeas, isEmpty);
  });

  testWidgets('the story editor fits an iPhone SE', (tester) async {
    await _start(tester, size: const Size(1125, 2001));
    await _go(tester, '/stories');
    await _tap(tester, find.text('New story'));
    expect(find.text('Tell it in four parts'), findsOneWidget);
    await _reach(tester, find.text('Creativity'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('find a tool: search narrows the list and opens the tool',
      (tester) async {
    await _start(tester);
    await _go(tester, '/tools');
    await tester.enterText(find.byType(TextField).first, 'interview');
    await _pumpFor(tester, const Duration(milliseconds: 400));
    expect(find.text('Story bank'), findsOneWidget);
    expect(find.text('Movement'), findsNothing);
    await tester.tap(find.text('Story bank'));
    await _pumpFor(tester, const Duration(seconds: 1));
    expect(find.text('Your best stories, ready'), findsOneWidget);
  });

  testWidgets('ask for help: guess, ask, note the yes', (tester) async {
    final system = await _start(tester);
    await _go(tester, '/asks');
    await _type(tester, 'What you\'ll ask for', 'Twenty minutes on my draft');
    await _type(tester, 'Who', 'Aysel');
    await _tap(tester, find.text('Add the ask'));
    expect(system.openAsks.single.str('of'), 'Aysel');
    await _tap(tester, find.text('Answer'));
    await tester.tap(find.text('Yes'));
    await _pumpFor(tester, const Duration(milliseconds: 600));
    expect(system.openAsks, isEmpty);
    expect(system.logsOf('ask').single.str('status'), 'yes');
  });

  testWidgets('year in review: answer, choose a word, save', (tester) async {
    final system = await _start(tester);
    final y = system.yearToReview;
    system.addLog('win',
        text: 'Ran my first 10k',
        date: y != null && y < timeNow().year ? DateTime(y, 12, 31) : null);
    // Out of season it shows the year so far, with nothing to save.
    if (system.yearToReview == null) {
      await _go(tester, '/year');
      expect(find.text('${system.yearOnScreen} so far'), findsOneWidget);
      expect(find.text('Save the review'), findsNothing);
      final now = timeNow();
      system.clock = () => DateTime(now.year, 12, 20, 9);
      await _go(tester, '/profile');
    }
    await _go(tester, '/year');
    expect(find.text('• Ran my first 10k'), findsOneWidget);
    await _reach(tester, find.byType(TextField));
    await tester.enterText(find.byType(TextField).first, 'Keeping the mornings');
    await _type(tester, 'e.g. Steady, Brave, Home, Build', 'Steady');
    await tester.tap(find.text('Save the review'));
    await _pumpFor(tester, const Duration(seconds: 1));
    final r = system.yearReviewFor(system.yearToReview!)!;
    expect(r.text, 'Steady');
    expect(r.str('proud'), 'Keeping the mornings');
  });

  testWidgets('the week\'s three: one tap fills them from the plan', (tester) async {
    final system = await _start(tester);
    system.saveGoal(title: 'Run a half marathon', milestones: const ['Run 10 km without stopping']);
    await _go(tester, '/week');
    // From Saturday next week is planned on the same page, with its own button.
    final before = find.text('Use these').evaluate().length;
    await _tap(tester, find.text('Use these').first);
    final week = weekStartOf(timeNow());
    expect(system.weekOutcomes(week).first, 'Run 10 km without stopping');
    expect(find.text('Use these'), findsNWidgets(before - 1));
  });

  testWidgets('the month-end rating shows the lessons and feedback first',
      (tester) async {
    final system = await _start(tester);
    if (system.focusArea(system.programMonth) == null) {
      // A plan's own area, else (no plan) the first general template.
      final first = system.allGrowthAreas.isNotEmpty
          ? system.allGrowthAreas.first.id
          : areaTemplates.first.id;
      system.focusOn(first, startRating: 2);
    }
    final area = system.focusArea(system.programMonth)!;
    final drill = system.drillsOf(area).first;
    system.logRep(area, drill, did: 'Ran the meeting', lesson: 'Say the ask first');
    system.logFeedback(area, from: 'Sam', said: 'Clearer than last month');
    await _go(tester, '/growth');
    await _reach(tester, find.text('WHAT YOU HAVE TO GO ON'));
    expect(find.text('• Say the ask first'), findsOneWidget);
    expect(find.text('• Sam said: "Clearer than last month"'), findsOneWidget);
  });

  testWidgets('Today keeps the plan\'s next step in view while folded',
      (tester) async {
    final system = await _start(tester);
    system.setWeekOutcome(timeNow(), 0, 'Send the proposal');
    await _go(tester, '/home');
    await _reach(tester, find.byKey(const Key('plan-next')));
    expect(find.text('Next: Send the proposal'), findsOneWidget);
  });

  testWidgets('a person opens from the link: log yesterday, change the rhythm',
      (tester) async {
    final system = await _start(tester);
    final mum = system.addPerson('Mum', every: 7);
    system.updatePerson(mum, askAbout: 'the garden');
    await _go(tester, '/people?id=${mum.id}');
    expect(find.text('Ask about: the garden'), findsOneWidget);
    await _tap(tester, find.text('Yesterday'));
    await _tap(tester, find.text('In touch yesterday'));
    expect(system.lastContact(system.personById(mum.id)!),
        dayOnly(timeNow()).minusDays(1));
    expect(system.askAboutOf(system.personById(mum.id)!), '');
    await _tap(tester, find.text('Mum'));
    await _tap(tester, find.byKey(const Key('person-details')));
    await _tap(tester, find.descendant(
        of: find.byType(BottomSheet), matching: find.text('Every 2 weeks')));
    await _tap(tester, find.text('Save details'));
    expect(system.cadenceOf(system.personById(mum.id)!), 14);
  });

  testWidgets('a goal: add a milestone, name the next step, decide at the date',
      (tester) async {
    final system = await _start(tester);
    final g = system.saveGoal(
        title: 'Write a book', deadline: dayOnly(timeNow()).minusDays(1))!;
    await _go(tester, '/goals/view?id=${g.id}');
    // Its date has passed, but with nothing to measure it isn't "past due".
    expect(find.text('How will you know it\'s moving?'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('goal-milestone')), 'Outline done');
    await _tap(tester, find.byKey(const Key('goal-milestone-add')));
    expect(system.milestonesOf(system.goalById(g.id)!).single.text, 'Outline done');
    expect(find.byKey(const Key('goal-decision')), findsOneWidget);
    await _tap(tester, find.text('3 more months'));
    expect(system.goalsAtDecision, isEmpty);
    await tester.enterText(find.byKey(const Key('goal-next')), 'Write 300 words on Saturday');
    await _tap(tester, find.byKey(const Key('goal-next-save')));
    expect(system.goalNextStep(system.goalById(g.id)!), 'Write 300 words on Saturday',
        reason: 'the step you name comes before the open milestone');
  });

  testWidgets('a low morning offers a minimum day; a set priority shows on Today',
      (tester) async {
    // A morning: the check-in card (and its offer) belongs to the morning.
    final shift = timeShift;
    final now = timeNow();
    timeShift += DateTime(now.year, now.month, now.day, 9).difference(now);
    addTearDown(() => timeShift = shift);
    final system = await _start(tester);
    final today = system.logicalToday;
    system.saveCheckin(today, energy: 2, mood: 0, sleep: 7, pain: 0, stiffness: 0);
    await _go(tester, '/home');
    await _tap(tester, find.text('Make it a minimum day'));
    expect(system.hardDayOn(today), 'minimum');
    // Something else fills today's first priority while Today is open.
    system.setPriority(today, 0, 'Send the two emails');
    await tester.pump(const Duration(milliseconds: 300));
    // Back to the top: the next of today's three sits under the list.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 4000));
    await tester.pump(const Duration(milliseconds: 300));
    await _reach(tester, find.text('Send the two emails'));
  });

  testWidgets('Log: fix a typo in a win, find it by searching', (tester) async {
    final system = await _start(tester);
    system.addLog('win', text: 'Ran 5 km withut stopping');
    await _go(tester, '/log');
    await _tap(tester, find.text('Ran 5 km withut stopping'));
    await tester.enterText(find.byKey(const Key('log-edit')), 'Ran 5 km without stopping');
    final save = find.descendant(
        of: find.byType(BottomSheet), matching: find.text('Save'));
    await tester.ensureVisible(save);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(save);
    await _pumpFor(tester, const Duration(milliseconds: 600));
    expect(system.logsOf('win').single.text, 'Ran 5 km without stopping');
    await tester.enterText(find.byKey(const Key('log-search')), 'without');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Ran 5 km without stopping'), findsOneWidget);
  });

  testWidgets('hard moments: help first, writing is kept, saving still leaves',
      (tester) async {
    final system = await _start(tester);
    await _go(tester, '/need');
    await _tap(tester, find.byKey(const Key('need-support')));
    expect(find.text('You don\'t have to carry this alone'), findsOneWidget);
    Navigator.of(tester.element(find.byType(BottomSheet)), rootNavigator: true).pop();
    await _pumpFor(tester, const Duration(milliseconds: 600));
    // Step back: writing, then the back arrow asks first.
    await _go(tester, '/home');
    GoRouter.of(tester.element(find.byType(Navigator).first)).push('/stepback');
    await _pumpFor(tester, const Duration(milliseconds: 1200));
    await tester.enterText(find.byType(TextField).first, 'The review went badly');
    await tester.pump();
    await tester.tap(find.byType(OnoBackButton));
    await _pumpFor(tester, const Duration(milliseconds: 600));
    expect(find.text('Leave without saving?'), findsOneWidget);
    await tester.tap(find.text('Keep writing'));
    await _pumpFor(tester, const Duration(milliseconds: 600));
    expect(find.textContaining('Talk to'), findsWidgets);
    await _tap(tester, find.text('Done'));
    expect(system.logsOf('stepback').single.text, 'The review went badly');
    expect(find.text('Leave without saving?'), findsNothing);
    // A setback with all three priorities taken says so.
    final today = dayOnly(timeNow());
    for (var i = 0; i < 3; i++) {
      system.setPriority(today, i, 'P$i');
    }
    expect(system.logSetback(kind: '', happened: 'Missed it', nextStep: 'Walk at 7'), isFalse);
  });

  testWidgets('progress note: an ask after editing keeps the edits',
      (tester) async {
    final system = await _start(tester);
    await _go(tester, '/note');
    final note = find.byKey(const Key('note-text'));
    await _reach(tester, note);
    await tester.enterText(note, 'My own words about the week.');
    await tester.pump();
    final ask = find.byType(TextField).first;
    await tester.enterText(ask, 'An intro to someone in design');
    await tester.pump();
    expect(tester.widget<TextField>(note).controller!.text,
        'My own words about the week.');
    await _tap(tester, find.byKey(const Key('note-rebuild')));
    expect(tester.widget<TextField>(note).controller!.text,
        contains('An intro to someone in design'));
    expect(system.logsOf('progress_note'), isEmpty);
  });

  testWidgets('partner: no answer until chosen, and a check-in can change',
      (tester) async {
    final system = await _start(tester);
    system.setPartner('Aysel Karimova',
        mine: 'Train three times', theirs: 'Write daily', weekday: 1);
    await _go(tester, '/partner');
    await _tap(tester, find.text('Record the check-in'));
    expect(system.partnerCheckinFor(timeNow()), isNull);
    await _tap(tester, find.text('Partly').first);
    await _tap(tester, find.text('Kept').last);
    await _tap(tester, find.text('Record the check-in'));
    expect(system.partnerCheckinFor(timeNow())!.str('mine'), 'partly');
    await _tap(tester, find.byKey(const Key('partner-change')));
    await _tap(tester, find.text('Missed').first);
    await _tap(tester, find.text('Record the check-in'));
    expect(system.partnerCheckinFor(timeNow())!.str('mine'), 'missed');
    expect(system.logsOf('partner_checkin').length, 1);
  });

  testWidgets('a password reset link opens the new password page, with a way out',
      (tester) async {
    final auth = MockAuthGateway();
    await _start(tester, auth: auth);
    await _go(tester, '/home');
    auth.emit(AuthChangeEvent.passwordRecovery);
    await _pumpFor(tester, const Duration(seconds: 1));
    expect(find.text('Choose a new password'), findsOneWidget);
    await _tap(tester, find.text('Not now — sign out'));
    await _pumpFor(tester, const Duration(seconds: 1));
    expect(find.text('Choose a new password'), findsNothing);
  });

  testWidgets('what you know about them: write it, save it, see what to ask',
      (tester) async {
    final system = await _start(tester);
    final p = system.addPerson('Aysel Karimova', role: 'Friend', every: 14);
    await _go(tester, '/know?id=${p.id}');
    expect(find.text('What you know about Aysel'), findsOneWidget);
    expect(find.byKey(const Key('know-next')), findsOneWidget);
    await _reach(tester, find.byKey(const Key('know-working_on')));
    await tester.enterText(find.byKey(const Key('know-working_on')), 'Her first marathon');
    await tester.pump();
    await _tap(tester, find.text('Save'));
    expect(system.knowAnswer(system.personById(p.id)!, 'working_on'), 'Her first marathon');
    expect(system.nextQuestionFor(system.personById(p.id)!)!.$1, 'weighing');
  });

  testWidgets('courage ladder: add a rung, climb it, rate how it felt',
      (tester) async {
    final system = await _start(tester);
    await _go(tester, '/courage');
    await tester.enterText(find.byKey(const Key('courage-what')), 'Speak first in the meeting');
    await tester.pump();
    await _tap(tester, find.text('Add to the ladder'));
    expect(system.nextCourageStep!.text, 'Speak first in the meeting');
    await _tap(tester, find.byKey(const Key('courage-did')));
    await tester.tap(find.text('Save').last);
    await _pumpFor(tester, const Duration(milliseconds: 600));
    expect(system.courageDone.single.str('status'), 'done');
    expect(system.courageDone.single.number('felt'), 5);
  });

  testWidgets('playbook: a lesson shows up, can be pinned and searched',
      (tester) async {
    final system = await _start(tester);
    system.logAar(event: 'The launch', improve: 'Rehearse the demo twice');
    system.logAar(event: 'Board meeting', improve: 'Send the memo a day early');
    await _go(tester, '/playbook');
    expect(find.text('Rehearse the demo twice'), findsOneWidget);
    final key = system.playbook().firstWhere((e) => e.text.startsWith('Send')).key;
    await _tap(tester, find.byKey(Key('pin-$key')));
    expect(system.playbook().first.text, 'Send the memo a day early');
    await tester.enterText(find.byType(TextField).first, 'demo');
    await tester.pump();
    expect(find.text('Send the memo a day early'), findsNothing);
    expect(find.text('Rehearse the demo twice'), findsOneWidget);
  });

  testWidgets('advice: save it, say how it went, then that you told them',
      (tester) async {
    final system = await _start(tester);
    await _go(tester, '/advice');
    await tester.enterText(find.byKey(const Key('advice-text')), 'Send the agenda the day before');
    await _type(tester, 'From', 'Rashad');
    await _tap(tester, find.text('Save the advice'));
    final a = system.adviceLog.single;
    await _tap(tester, find.byKey(Key('advice-close-${a.id}')));
    await tester.enterText(find.byKey(const Key('advice-result')), 'Shorter meetings');
    await tester.tap(find.text('I tried it'));
    await _pumpFor(tester, const Duration(milliseconds: 800));
    expect(system.adviceToReport.single.str('result'), 'Shorter meetings');
    await _tap(tester, find.text('I told them'));
    expect(system.adviceToReport, isEmpty);
  });

  testWidgets('self-compassion break: name it, be kind, it is kept',
      (tester) async {
    final system = await _start(tester);
    await _go(tester, '/compassion');
    await tester.enterText(find.byKey(const Key('compassion-hard')), 'I missed the deadline');
    await _reach(tester, find.byKey(const Key('compassion-kind')));
    await tester.enterText(find.byKey(const Key('compassion-kind')), 'You were stretched thin; ask for a day.');
    await tester.pump();
    await tester.tap(find.text('Done'));
    await _pumpFor(tester, const Duration(milliseconds: 800));
    final l = system.logsOf('compassion').single;
    expect(l.text, 'I missed the deadline');
    expect(l.str('kind'), 'You were stretched thin; ask for a day.');
    expect(system.journalText(), contains('Was on my own side about: I missed the deadline'));
  });

  testWidgets('after a focus block: a walk break, logged as movement',
      (tester) async {
    final system = await _start(tester);
    await _go(tester, '/focus');
    await _tap(tester, find.textContaining('Already did a'));
    await _reach(tester, find.byKey(const Key('focus-break')));
    await _tap(tester, find.text('I walked'));
    expect(system.movesInWeek(timeNow()).single.number('minutes'), 3);
    expect(find.byKey(const Key('focus-break')), findsNothing);
  });

  testWidgets('a routine: step through it, finishing ticks the item',
      (tester) async {
    final system = await _start(tester);
    final id = system.addDailyItem('Evening care', lane: 'body', when: 'evening')!.id;
    system.setSteps(id, const ['Brush your teeth', 'Wash your face']);
    await _go(tester, '/routine?id=$id');
    expect(find.text('Brush your teeth'), findsWidgets);
    await _tap(tester, find.byKey(const Key('routine-next')));
    await _tap(tester, find.byKey(const Key('routine-next')));
    expect(system.isChecked(system.logicalToday, id), isTrue);
  });

  testWidgets('in my care: their story on the know screen, care under their name',
      (tester) async {
    final system = await _start(tester);
    final mum = system.addPerson('Leyla Huseynova', role: 'Mother', every: 7);
    system.setInMyCare(mum, true);
    await _go(tester, '/know?id=${mum.id}');
    await _reach(tester, find.byKey(const Key('story-grew_up')));
    await tester.enterText(find.byKey(const Key('story-grew_up')), 'Sheki');
    await tester.pump();
    await _tap(tester, find.text('Save'));
    expect(system.storyAnswer(system.personById(mum.id)!, 'grew_up'), 'Sheki');
    await _go(tester, '/upkeep');
    await _tap(tester, find.byKey(Key('care-for-${mum.id}-Eye test')));
    expect(system.careFor(system.personById(mum.id)!).single.text, 'Leyla: Eye test');
  });

  testWidgets('negotiation: prepare it, then close it with a lesson',
      (tester) async {
    final system = await _start(tester);
    await _go(tester, '/negotiate');
    await _tap(tester, find.byKey(const Key('negotiation-new')));
    await tester.enterText(find.byKey(const Key('negotiation-about')), 'My salary');
    await _type(tester, 'Your first offer', '20% more');
    await tester.tap(find.text('Save').last);
    await _pumpFor(tester, const Duration(milliseconds: 800));
    final l = system.negotiations.single;
    expect(l.str('first_offer'), '20% more');
    system.closeNegotiation(l.id, outcome: 'better', lesson: 'Ask for the range first');
    expect(system.playbook().any((e) => e.text == 'Ask for the range first'), isTrue);
  });

  testWidgets('rehearse: tick the parts that landed, it is saved',
      (tester) async {
    final system = await _start(tester);
    await _go(tester, '/rehearse');
    expect(find.byKey(const Key('rehearse-question')), findsOneWidget);
    await _tap(tester, find.byKey(const Key('star-Situation')));
    await _tap(tester, find.byKey(const Key('star-Result')));
    await _tap(tester, find.text('Save the rehearsal'));
    final l = system.logsOf('rehearsal').single;
    expect((l.data['star'] as List).toSet(), {'Situation', 'Result'});
  });

  testWidgets('Me: a search box, six sections, and the tools used lately', (tester) async {
    final system = await _start(tester);
    await _go(tester, '/profile');
    // The search box opens Find a tool.
    await _tap(tester, find.byKey(const Key('me-search')));
    expect(find.text('stress, interview, sleep…'), findsOneWidget);
    await _go(tester, '/profile');
    // Me is short: no long lists of tools on it.
    expect(find.text('Courage ladder'), findsNothing);
    expect(find.text('Gratitude letter'), findsNothing);
    await _reach(tester, find.byKey(const Key('me-open-people')));
    expect(find.text('Used lately'), findsNothing);
    system.addCourageStep('Speak first in the meeting', fear: 6);
    await tester.pump(const Duration(milliseconds: 300));
    await _reach(tester, find.text('Used lately'));
    expect(find.text('Courage ladder'), findsOneWidget);
    // A section opens with every one of its tools.
    await _tap(tester, find.byKey(const Key('me-open-people')));
    await _reach(tester, find.text('Gratitude letter'));
    expect(find.byKey(const Key('me-section-people')), findsOneWidget);
  });

  testWidgets('Ask ONO walks through WOOP and saves the goal with its if-then plan',
      (tester) async {
    final system = await _start(tester);
    await _go(tester, '/ask');
    await _tap(tester, find.byKey(const Key('ask-woop')));
    for (final a in ['Run 10 km', 'Feeling strong', 'Tired after work', 'do the 10-minute version']) {
      await tester.enterText(find.byKey(const Key('ask-woop-field')), a);
      await tester.pump();
      await _tap(tester, find.byKey(const Key('ask-woop-next')));
    }
    final g = system.activeGoals.single;
    expect(g.text, 'Run 10 km');
    expect(g.str('why'), 'Feeling strong');
    expect(g.str('obstacle'), 'Tired after work');
    expect(g.str('plan'), 'If tired after work, then I will do the 10-minute version');
    expect(find.text('Your plan'), findsOneWidget);
  });

  testWidgets('Ask ONO: a question, your own words, and ⌘K finds a tool', (tester) async {
    final system = await _start(tester);
    system.setPriority(system.logicalToday, 0, 'Call the bank about the loan');
    await _go(tester, '/ask');
    await _tap(tester, find.byKey(const Key('ask-now')));
    expect(find.text('Do this now'), findsOneWidget);
    expect(find.text('Call the bank about the loan'), findsOneWidget);
    // Words it has no answer for bring the tools that fit them.
    await tester.enterText(find.byKey(const Key('ask-field')), 'negotiate a raise');
    await _tap(tester, find.byKey(const Key('ask-send')));
    expect(find.text('Negotiation planner'), findsOneWidget);
    // Keyboard: ⌘K (Ctrl+K) opens Find a tool, ⌘1 goes to Today.
    await _go(tester, '/home');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await _pumpFor(tester, const Duration(milliseconds: 1200));
    expect(find.text('stress, interview, sleep…'), findsOneWidget);
    // ⌘J (Ctrl+J) asks ONO from anywhere.
    await _go(tester, '/home');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await _pumpFor(tester, const Duration(milliseconds: 1200));
    expect(find.byKey(const Key('ask-field')), findsOneWidget);
  });

  testWidgets('Continue with Apple shows on the iPhone and the Mac, not elsewhere', (tester) async {
    for (final (platform, shown) in [
      (TargetPlatform.macOS, true),
      (TargetPlatform.iOS, true),
      (TargetPlatform.android, false),
    ]) {
      debugDefaultTargetPlatformOverride = platform;
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3;
      await tester.pumpWidget(OnoApp(
        key: UniqueKey(),
        authGateway: _AppleAuth(),
        personalGateway: MockPersonalSystemGateway(),
        reminders: NoopReminderService(),
        health: FakeHealthService(),
      ));
      await _pumpFor(tester, const Duration(seconds: 2));
      GoRouter.of(tester.element(find.byType(Navigator).first)).go('/sign-in');
      await _pumpFor(tester, const Duration(seconds: 1));
      expect(find.text('Continue with Apple'), shown ? findsOneWidget : findsNothing, reason: '$platform');
    }
    debugDefaultTargetPlatformOverride = null;
    tester.view.reset();
  });

  testWidgets('wellbeing: five answers, a score out of 100, then the change', (tester) async {
    final system = await _start(tester);
    await _go(tester, '/wellbeing');
    // "Most of the time" (4) for each: 20 of 25 → 80.
    for (var i = 0; i < 5; i++) {
      expect(find.byKey(const Key('wellbeing-question')), findsOneWidget);
      await _tap(tester, find.byKey(const Key('wellbeing-answer-1')));
    }
    expect(find.byKey(const Key('wellbeing-result')), findsOneWidget);
    expect(find.text('80'), findsOneWidget);
    expect(system.latestWellbeing?.score, 80);
    expect(system.wellbeingDue, isFalse);
    // Asked again this month, it replaces the answers: "At no time" → 0,
    // with the help line under 50.
    await _tap(tester, find.byKey(const Key('wellbeing-again')));
    for (var i = 0; i < 5; i++) {
      await _tap(tester, find.byKey(const Key('wellbeing-answer-5')));
    }
    expect(system.logsOf('wellbeing'), hasLength(1));
    expect(system.latestWellbeing?.score, 0);
    expect(find.byKey(const Key('support-link')), findsOneWidget);
  });

  testWidgets('partner & circle: start, they join, share a week, both see it, leave', (tester) async {
    final server = MemoryCircleServer();
    final system = await _start(tester, circles: MemoryCircleGateway(server, 'me'));
    system.setWeekOutcome(system.logicalToday, 0, 'Ship the draft');
    await _go(tester, '/circle');
    await _tap(tester, find.byKey(const Key('circle-new-partner')));
    await tester.enterText(find.byKey(const Key('circle-field-2')), 'Ana');
    await _tap(tester, find.byKey(const Key('circle-field-ok')));
    await _pumpFor(tester, const Duration(seconds: 1));
    final circle = server.circles.values.single;
    expect(circle.isPartner, isTrue);
    // The other person joins with the code, from their own account.
    final them = CircleProvider(gateway: MemoryCircleGateway(server, 'them'));
    await them.join(circle.code.toLowerCase(), 'Sam');
    expect(server.members[circle.id]!.length, 2);
    // A third can't: a pact holds two.
    final third = CircleProvider(gateway: MemoryCircleGateway(server, 'third'));
    await expectLater(third.join(circle.code, 'Lee'), throwsA(contains('full')));
    // Share: the preview shows exactly what goes.
    final circles = Provider.of<CircleProvider>(tester.element(find.byType(Navigator).first), listen: false);
    await circles.refresh();
    await tester.pump();
    await _tap(tester, find.byKey(Key('circle-share-${circle.id}')));
    expect(find.byKey(const Key('circle-preview')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('circle-preview')), matching: find.textContaining("Week's three: 0 of 1")),
        findsOneWidget);
    await tester.enterText(find.byKey(const Key('circle-win')), 'Finished the outline');
    await tester.pump();
    await _tap(tester, find.byKey(const Key('circle-share-send')));
    await _pumpFor(tester, const Duration(seconds: 1));
    final mine = server.updates.single;
    expect(mine.userId, 'me');
    expect(mine.body['win'], 'Finished the outline');
    // Only counts and what they typed: no other logs, no names.
    expect(mine.body.keys.toSet().difference({'held', 'days', 'hard', 'three_done', 'three_set', 'commitment', 'kept', 'win', 'note'}),
        isEmpty);
    // They see it from their side, and share back.
    await them.refresh();
    expect(them.updateOf(circle.id, 'me', system.logicalToday)!.body['win'], 'Finished the outline');
    await them.share(circle.id, system.logicalToday, {'held': 4, 'days': 5, 'note': 'Good week'});
    await circles.refresh();
    await tester.pump();
    expect(find.text('Good week'), findsOneWidget);
    // A full circle card fits an iPhone SE with the largest standard text.
    tester.view.physicalSize = const Size(750, 1334);
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = 1.35;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pump();
    for (var i = 0; i < 6; i++) {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -300), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.takeException(), isNull);
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    await tester.pump();
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000), warnIfMissed: false);
    await tester.pump();
    // Leaving takes my updates with me.
    await _tap(tester, find.byKey(Key('circle-leave-${circle.id}')));
    await _tap(tester, find.byKey(const Key('circle-leave-yes')));
    await _pumpFor(tester, const Duration(seconds: 1));
    expect(server.updates.where((u) => u.userId == 'me'), isEmpty);
    expect(server.members[circle.id]!.map((m) => m.userId), ['them']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('partner & circle without an account says so, and keeps the pact by message', (tester) async {
    await _start(tester);
    await _go(tester, '/circle');
    expect(find.textContaining('Sharing needs an ONO account'), findsOneWidget);
  });

  testWidgets('proof of skill: before and after, and a card with only the counts', (tester) async {
    final system = await _start(tester);
    if (system.focusArea(system.programMonth) == null) {
      final first = system.allGrowthAreas.isNotEmpty
          ? system.allGrowthAreas.first.id
          : areaTemplates.first.id;
      system.focusOn(first, startRating: 2);
    }
    final area = system.focusArea(system.programMonth)!;
    final drill = system.drillsOf(area).first;
    system.logRep(area, drill, did: 'First try, notes everywhere', lesson: 'Fewer slides');
    system.logRep(area, drill, did: 'Ran it from one card', lesson: 'Say the ask first');
    system.logFeedback(area, from: 'Sam', said: 'Much clearer');
    system.rateFocusEnd(4);
    final p = system.skillProof()!;
    expect(p.reps, 2);
    expect(p.feedbackPeople, 1);
    await _go(tester, '/proof');
    expect(find.text('First try, notes everywhere'), findsOneWidget);
    expect(find.text('Ran it from one card'), findsOneWidget);
    // The card: the area, ratings and counts — never notes or names.
    final card = find.byKey(const Key('proof-card'));
    expect(find.descendant(of: card, matching: find.textContaining('2 reps')), findsOneWidget);
    expect(find.descendant(of: card, matching: find.textContaining('Ran it')), findsNothing);
    expect(find.descendant(of: card, matching: find.textContaining('Sam')), findsNothing);
    expect(PersonalSystemProvider.skillProofLine(p), isNot(contains('Sam')));
    // Sharing never fails loudly: a picture, else the words copied.
    await _tap(tester, find.byKey(const Key('proof-share')));
    await _pumpFor(tester, const Duration(seconds: 11));
    expect(tester.takeException(), isNull);
  });

  testWidgets('delete my account: type DELETE, the data and the sign-in go', (tester) async {
    final system = await _start(tester);
    system.addLog('win', text: 'Something to lose');
    await _go(tester, '/privacy');
    await _tap(tester, find.byKey(const Key('delete-account')));
    final delete = find.widgetWithText(TextButton, 'Delete');
    expect(tester.widget<TextButton>(delete).onPressed, isNull,
        reason: 'nothing happens until DELETE is typed');
    await tester.enterText(find.widgetWithText(TextField, 'Type DELETE'), 'DELETE');
    await tester.pump();
    await tester.tap(delete);
    await _pumpFor(tester, const Duration(seconds: 3));
    final auth = Provider.of<AuthProvider>(
        tester.element(find.byType(Navigator).first),
        listen: false);
    expect(auth.isAuthenticated, isFalse);
    expect(system.logsOf('win'), isEmpty);
    expect(find.text('Delete my account'), findsNothing);
  });

  testWidgets('a notification opens its own page, and the action is right there', (tester) async {
    final system = await _start(tester);
    // One about a daily item when the plan has such reminders (the example
    // plan's bed time), else any of today's (a general or partial plan).
    final all = system.inboxToday();
    final about = all.where((i) => i.itemId != null).toList();
    final n = about.isNotEmpty ? about.first : all.first;
    // As a tapped notification does.
    await _go(tester, '/inbox?id=${n.id}');
    expect(find.byKey(Key('inbox-${n.id}')), findsOneWidget);
    if (n.itemId != null) {
      await _tap(tester, find.byKey(Key('inbox-act-${n.id}')));
      expect(system.isChecked(system.logicalToday, n.itemId!), isTrue);
    } else {
      expect(find.byKey(Key('inbox-act-${n.id}')), findsOneWidget);
    }
    // Today's bell opens the centre.
    await _go(tester, '/home');
    await _tap(tester, find.byKey(const Key('inbox-bell')));
    await _reach(tester, find.byKey(Key('inbox-${n.id}')));
  });

  testWidgets('plan the day: give one of today\'s three a time', (tester) async {
    final system = await _start(tester);
    system.setPriority(system.logicalToday, 0, 'Draft the budget');
    await _go(tester, '/plan-day');
    await _tap(tester, find.byKey(const Key('place-Draft the budget')));
    final slot = find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('slot-'));
    if (slot.evaluate().isEmpty) return; // late in the day: no free time left
    await tester.tap(slot.first);
    await _pumpFor(tester, const Duration(milliseconds: 600));
    expect(system.dayPlanFor(system.logicalToday).single.title, 'Draft the budget');
    expect(find.text('Draft the budget'), findsWidgets);
  });

  testWidgets('remember someone: the switch, then writing about them', (tester) async {
    final system = await _start(tester);
    final p = system.addPerson('Ana Silva', role: 'Grandmother', every: 14);
    await _go(tester, '/people');
    await _tap(tester, find.text('Ana Silva'));
    await _tap(tester, find.byKey(const Key('person-remembered')));
    expect(system.isRemembered(system.personById(p.id)!), isTrue);
    expect(find.text('What I miss'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('remember-carry')), 'Her patience');
    await _tap(tester, find.byKey(const Key('remember-save')));
    expect(system.remembrancesOf(p).single.str('carry'), 'Her patience');
    await _go(tester, '/people');
    await _reach(tester, find.text('Remembered'));
  });

  testWidgets('savour: stay with one of the week\'s wins in the Sunday report', (tester) async {
    final system = await _start(tester);
    system.addLog('win', date: system.reportWeekFor(timeNow()).plusDays(1), text: 'Finished the hardest chapter of the thesis draft, at last, before the deadline');
    await _go(tester, '/weekly-coaching');
    await _tap(tester, find.textContaining('Finished the hardest chapter'));
    await _type(tester, 'What made it good?', 'Quiet morning, it finally clicked');
    await _tap(tester, find.byKey(const Key('savour-keep')));
    final w = system.logsOf('win').single;
    expect(w.str('savoured'), 'Quiet morning, it finally clicked');
    expect(find.textContaining('You stayed with'), findsOneWidget);
    expect(system.journalText(), contains('What made it good: Quiet morning'));
  });

  testWidgets('giving time: where and how long, counted for the year', (tester) async {
    final system = await _start(tester);
    await _go(tester, '/kindness');
    await _tap(tester, find.byKey(const Key('giving-2')));
    expect(system.logsOf('giving'), isEmpty, reason: 'needs a cause');
    await _type(tester, 'Where you gave time', 'Food bank');
    await _tap(tester, find.byKey(const Key('giving-2')));
    expect(system.givingThisYear.$1, 2);
    expect(system.yearSummary(timeNow().year).hoursGiven, 2);
    expect(system.journalText(), contains('Gave 2 h to Food bank'));
  });

  testWidgets('when life changes: start it, steps on Today, what stays', (tester) async {
    final system = await _start(tester);
    await _go(tester, '/change');
    await _tap(tester, find.byKey(const Key('change-kind-job')));
    await _tap(tester, find.byKey(const Key('change-start')));
    final t = system.activeTransition!;
    expect(t.str('kind'), 'job');
    expect(system.nextTransitionStep!.$1, 'cues');
    await _tap(tester, find.byKey(const Key('change-cues')));
    expect(system.nextTransitionStep!.$1, 'three');
    await _type(tester, 'e.g. Sunday calls with my mother, how I treat people', 'Morning walks');
    await _tap(tester, find.text('Keep it'));
    expect(system.activeTransition!.str('keep'), 'Morning walks');
    system.setTransitionStep(t, 'three', true);
    system.setTransitionStep(t, 'lean', true);
    expect(system.nextTransitionStep, isNull);
    await _tap(tester, find.text('It has settled — close this'));
    expect(system.activeTransition, isNull);
    expect(system.journalText(), contains('What stays: Morning walks'));
  });

  testWidgets('my child: the switch shows, and the questions fit a child', (tester) async {
    final system = await _start(tester);
    final p = system.addPerson('Leo', role: 'Son', every: 7);
    await _go(tester, '/people');
    await _tap(tester, find.text('Leo'));
    await _tap(tester, find.byKey(const Key('person-child')));
    expect(system.isChild(system.personById(p.id)!), isTrue);
    final sw = tester.widget<SwitchListTile>(find.byKey(const Key('person-child')));
    expect(sw.value, isTrue, reason: 'the switch shows the change at once');
    await _go(tester, '/know?id=${p.id}');
    await _reach(tester, find.text('What makes them laugh?'));
    expect(system.nextQuestionFor(system.personById(p.id)!)!.$1, 'loves');
  });

  testWidgets('wish people well: five steps, then the daily item is ticked', (tester) async {
    final system = await _start(tester);
    final item = system.addDailyItem('Wish three people well', lane: 'mind', when: 'morning')!;
    expect(system.dailyItem(item.id)!.route, '/tool/metta');
    await _go(tester, '/tool/metta');
    for (var i = 0; i < 5; i++) {
      await _tap(tester, find.byKey(const Key('metta-next')));
    }
    expect(system.isChecked(system.logicalToday, item.id), isTrue);
  });

  testWidgets('Sunday report: what you finished becomes a win, what you learned a lesson', (tester) async {
    final system = await _start(tester);
    await _go(tester, '/weekly-coaching');
    await _reach(tester, find.byKey(const Key('week-shipped')));
    await tester.enterText(find.byKey(const Key('week-shipped')), 'The onboarding redesign');
    await tester.enterText(find.byKey(const Key('week-learned')), 'Show the prototype before the deck');
    await tester.pump();
    final week = system.reportWeekFor(timeNow());
    system.saveWeekLines(week, shipped: 'The onboarding redesign', learned: 'Show the prototype before the deck');
    system.saveWeekLines(week, shipped: 'The onboarding redesign v2', learned: 'Show the prototype before the deck');
    expect(system.logsOf('win').single.text, 'The onboarding redesign v2');
    expect(system.playbook().any((e) => e.text == 'Show the prototype before the deck'), isTrue);
    system.saveWeekLines(week, shipped: '', learned: '');
    expect(system.logsOf('win'), isEmpty);
    expect(system.logsOf('lesson'), isEmpty);
  });

  testWidgets('hand something off, then check in on the day', (tester) async {
    final system = await _start(tester);
    final ana = system.addPerson('Ana Lima', role: 'Analyst', every: 14);
    await _go(tester, '/cockpit');
    await _tap(tester, find.byKey(const Key('handoff-new')));
    await tester.enterText(find.widgetWithText(TextField, 'What you\'re handing off'), 'The weekly metrics report');
    await tester.enterText(find.widgetWithText(TextField, 'To whom'), 'Ana Lima');
    await _tap(tester, find.text('Save'));
    final h = system.openHandoffs.single;
    expect(h.str('to'), 'Ana Lima');
    expect(system.handoffsDue(timeNow()), isEmpty);
    expect(system.handoffsDue(timeNow().add(const Duration(days: 15))), hasLength(1));
    system.closeHandoff(h.id, 'well', lesson: 'Say what done looks like');
    expect(system.openHandoffs, isEmpty);
    expect(system.helpsFor(system.personById(ana.id)!).single.text, 'Trusted with: The weekly metrics report');
    expect(system.playbook().any((e) => e.text == 'Say what done looks like'), isTrue);
  });

  testWidgets('your record: for a review, then for a coach', (tester) async {
    final system = await _start(tester);
    system.addLog('win', text: 'Shipped the new onboarding');
    await _go(tester, '/record');
    expect(find.textContaining('Shipped the new onboarding'), findsWidgets);
    await _tap(tester, find.text('For a coach'));
    expect(find.text('Include energy and sleep'), findsOneWidget);
    await _go(tester, '/coach-report');
    expect(find.text('Include energy and sleep'), findsOneWidget, reason: 'the old link opens the coach view');
    await _go(tester, '/models');
    await _reach(tester, find.text('One step ahead'));
  });

  for (final builtIn in [true, false]) {
    testWidgets('a day off gets its own card, not the working day\'s (${builtIn ? 'built-in' : 'someone else'})',
        (tester) async {
      final shift = timeShift;
      addTearDown(() => timeShift = shift);
      Future<void> at(DateTime t) async => timeShift = t.difference(DateTime.now());
      await at(DateTime(2026, 10, 31, 11)); // a Saturday
      final system = await _start(tester);
      if (!builtIn) {
        system.saveProfile(activeProfile.copyWith(name: 'Sam Rivera', firstName: 'Sam'));
      }
      await _go(tester, '/home');
      expect(find.textContaining('A day off,'), findsOneWidget);
      await _reach(tester, find.byKey(const Key('mode-day-off')));
      expect(find.text('6Q prep'), findsNothing);
      await at(DateTime(2026, 11, 3, 11)); // a Tuesday
      await _go(tester, '/profile');
      await _go(tester, '/home');
      await _pumpFor(tester, const Duration(seconds: 61)); // Today's minute tick
      for (var i = 0; i < 12; i++) {
        expect(find.byKey(const Key('mode-day-off')), findsNothing);
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -250));
        await tester.pump(const Duration(milliseconds: 100));
      }
    });
  }

  testWidgets('money: what you own and owe becomes a net worth', (tester) async {
    final system = await _start(tester);
    await _go(tester, '/money');
    await _type(tester, 'Came in this month', '3000');
    await _type(tester, 'Went out this month', '2400');
    await _type(tester, 'Own in total', '40,000');
    await _type(tester, 'Owe in total (optional)', '15000');
    await _reach(tester, find.byKey(const Key('money-net')));
    expect(find.text('Net worth: 25,000'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await _pumpFor(tester, const Duration(milliseconds: 600));
    expect(system.netWorthSeries.single.y, 25000);
  });

  testWidgets('an iPhone Focus with ONO\'s filter sets what Today shows', (tester) async {
    // A Wednesday morning, when the clock alone would say morning.
    final before = timeShift;
    timeShift += DateTime(2026, 11, 18, 9).difference(timeNow());
    addTearDown(() => timeShift = before);
    final previous = focusBridge;
    final focus = _FakeFocus();
    focusBridge = focus;
    addTearDown(() => focusBridge = previous);
    final system = await _start(tester);
    system.saveProfile(builtInProfile.copyWith(name: 'Sam Rivera', firstName: 'Sam'));
    await _go(tester, '/home');
    expect(find.text('Good morning, Sam.'), findsOneWidget);
    focus.set(DeviceFocus.work);
    await _pumpFor(tester, const Duration(milliseconds: 300));
    expect(find.text('Stay deliberate, Sam.'), findsOneWidget);
    focus.set(DeviceFocus.personal);
    await _pumpFor(tester, const Duration(milliseconds: 300));
    expect(find.text('A day off, Sam.'), findsOneWidget);
    focus.set(DeviceFocus.winddown);
    await _pumpFor(tester, const Duration(milliseconds: 300));
    expect(find.text('Good evening, Sam.'), findsOneWidget);
    // The Focus ends: the clock decides again.
    focus.set(null);
    await _pumpFor(tester, const Duration(milliseconds: 300));
    expect(find.text('Good morning, Sam.'), findsOneWidget);
  });

  testWidgets('on an iPhone, Me explains the list widget, Focus and the watch', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await _start(tester);
    await _go(tester, '/me/section?id=settings');
    await _tap(tester, find.byKey(const Key('me-iphone')));
    expect(find.text('Match your Focus'), findsOneWidget);
    expect(find.text('Apple Watch'), findsOneWidget);
    await tester.tap(find.text('Got it'));
    await _pumpFor(tester, const Duration(milliseconds: 600));
    expect(find.text('Match your Focus'), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });
}

class _AppleAuth extends MockAuthGateway {
  @override
  bool get offersAppleSignIn => true;
}

class _FakeFocus extends FocusBridge {
  DeviceFocus? now;
  void Function(DeviceFocus?)? _onChange;

  void set(DeviceFocus? f) {
    now = f;
    _onChange?.call(f);
  }

  @override
  Future<DeviceFocus?> current() async => now;

  @override
  void listen(void Function(DeviceFocus?) onChange) => _onChange = onChange;
}
