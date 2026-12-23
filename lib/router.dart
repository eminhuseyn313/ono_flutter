import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'providers/auth_provider.dart';
import 'screens/change_screen.dart';
import 'screens/area_editor_screen.dart';
import 'screens/career_screen.dart';
import 'screens/case_screen.dart';
import 'screens/checkin_screen.dart';
import 'screens/coach_screen.dart';
import 'screens/cockpit_screen.dart';
import 'screens/commission_screen.dart';
import 'screens/daily_screen.dart';
import 'screens/evidence_archive_screen.dart';
import 'screens/experiments_screen.dart';
import 'screens/focus_screen.dart';
import 'screens/forgot_password_screen.dart';
import 'screens/new_password_screen.dart';
import 'screens/gym_session_screen.dart';
import 'screens/goals_screen.dart';
import 'screens/growth_screen.dart';
import 'screens/habits_screen.dart';
import 'screens/home_screen.dart';
import 'screens/learning_screen.dart';
import 'screens/letters_screen.dart';
import 'screens/library_screen.dart';
import 'screens/log_screen.dart';
import 'screens/main_screen.dart';
import 'screens/usage_screen.dart';
import 'screens/manifesto_screen.dart';
import 'screens/me_screen.dart';
import 'screens/month_screen.dart';
import 'screens/note_screen.dart';
import 'screens/onboarding_welcome_screen.dart';
import 'screens/people_screen.dart';
import 'screens/plans_screen.dart';
import 'screens/profile_edit_screen.dart';
import 'screens/program_screen.dart';
import 'screens/protocols_screen.dart';
import 'screens/quarter_screen.dart';
import 'screens/rest_screen.dart';
import 'screens/round_screen.dart';
import 'screens/energy_screen.dart';
import 'screens/plan_builder_screen.dart';
import 'screens/privacy_screen.dart';
import 'screens/packs_screen.dart';
import 'screens/partner_screens.dart';
import 'screens/circle_screen.dart';
import 'screens/direction_screens.dart';
import 'screens/move_screen.dart';
import 'screens/conversation_screen.dart';
import 'screens/money_screen.dart';
import 'screens/upkeep_screen.dart';
import 'screens/inner_tools_screens.dart';
import 'screens/next_program_screen.dart';
import 'screens/negotiation_screen.dart';
import 'screens/playbook_screen.dart';
import 'screens/sleep_screen.dart';
import 'screens/routine_screen.dart';
import 'screens/strengths_board_screens.dart';
import 'screens/word_screens.dart';
import 'screens/year_ask_screens.dart';
import 'screens/tools_screen.dart';
import 'screens/mind_tools_screens.dart';
import 'screens/month_review_screen.dart';
import 'screens/together_screens.dart';
import 'screens/wellbeing_screen.dart';
import 'screens/proof_screen.dart';
import 'screens/brag_screen.dart';
import 'screens/need_screen.dart';
import 'screens/day_screen.dart';
import 'screens/review_screen.dart';
import 'screens/ritual_flow_screen.dart';
import 'screens/setback_screen.dart';
import 'screens/shutdown_screen.dart';
import 'screens/sign_in_screen.dart';
import 'screens/sign_up_screen.dart';
import 'screens/small_tools_screens.dart';
import 'screens/splash_screen.dart';
import 'screens/style_screen.dart';
import 'screens/tool_screens.dart';
import 'data/emin_personal_content.dart';
import 'widgets/ono_ui.dart';
import 'data/emin_system.dart';
import 'screens/plan_file_screen.dart';
import 'screens/for_you_screen.dart';
import 'screens/plan_more_screen.dart';
import 'screens/ask_screen.dart';
import 'screens/inbox_screen.dart';
import 'screens/day_plan_screen.dart';
import 'screens/week_screen.dart';
import 'screens/values_screen.dart';
import 'screens/weekly_coaching_screen.dart';

/// Every route in the app. Tabs: Today · Program · Log · Me.
const appRoutes = [
  '/home',
  '/program',
  '/log',
  '/profile',
  '/commission',
  '/manifesto',
  '/protocols',
  '/evidence',
  '/library',
  '/style',
  '/career',
  '/weekly-coaching',
  '/ritual-flow/ritual_morning_default',
  '/gym',
  '/month/1',
  '/tool/sigh',
  '/tool/excited',
  '/tool/pause',
  '/tool/still',
  '/tool/bluf',
  '/tool/sixq',
  '/tool/read',
  '/tool/feynman',
  '/tool/scan',
  '/tool/pennebaker',
  '/tool/anki',
  '/tool/artifact',
  '/tool/linkedin',
  '/tool/metta',
  '/checkin',
  '/plans',
  '/review',
  '/habits',
  '/cockpit',
  '/cockpit?tab=1',
  '/cockpit?tab=2',
  '/shutdown',
  '/focus',
  '/letters',
  '/week',
  '/people',
  '/growth',
  '/goals',
  '/note',
  '/setback',
  '/quarter',
  '/profile/edit',
  '/daily',
  '/learning',
  '/experiments',
  '/rest',
  '/stop',
  '/gratitude',
  '/models',
  '/360',
  '/energy',
  '/start',
  '/privacy',
  '/usage',
  '/plan-file',
  '/for-you',
  '/plan-more',
  '/ask',
  '/inbox',
  '/plan-day',
  '/packs',
  '/partner',
  '/circle',
  '/coach-report',
  '/record',
  '/odyssey',
  '/crafting',
  '/best-self',
  '/move',
  '/conversations',
  '/money',
  '/upkeep',
  '/stepback',
  '/decide',
  '/month-review',
  '/manual',
  '/us',
  '/know',
  '/remember',
  '/change',
  '/courage',
  '/playbook',
  '/advice',
  '/compassion',
  '/routine',
  '/carer',
  '/negotiate',
  '/rehearse',
  '/sleep',
  '/wellbeing',
  '/proof',
  '/visibility',
  '/brag',
  '/need',
  '/thought',
  '/best-future',
  '/kindness',
  '/worry',
  '/chapters',
  '/strengths',
  '/board',
  '/aar',
  '/next-program',
  '/promises',
  '/stories',
  '/year',
  '/asks',
  '/tools',
  '/me/section?id=direction',
  '/me/section?id=practice',
  '/me/section?id=people',
  '/me/section?id=hard_days',
  '/me/section?id=body',
  '/me/section?id=settings',
  '/day',
  '/goals/edit',
  '/growth/area',
  '/growth/area?template=t_strength',
  '/values',
  '/coach',
  '/case',
];

GoRouter createRouter(AuthProvider authProvider,
    {GlobalKey<NavigatorState>? navigatorKey}) {
  return GoRouter(
    navigatorKey: navigatorKey,
    refreshListenable: authProvider,
    initialLocation: '/splash',
    redirect: (context, state) {
      final status = authProvider.status;
      final location = state.matchedLocation;

      // Arrived from a password-reset link: set the new password first.
      if (authProvider.passwordRecovery) {
        return location == '/new-password' ? null : '/new-password';
      }
      if (status == AuthStatus.uninitialized) {
        return location == '/splash' ? null : '/splash';
      }
      if (location == '/splash') {
        return status == AuthStatus.authenticated ? '/home' : '/welcome';
      }
      const open = ['/welcome', '/sign-up', '/sign-in', '/forgot-password'];
      if (status == AuthStatus.unauthenticated && !open.contains(location)) {
        return '/welcome';
      }
      if (status == AuthStatus.authenticated &&
          (location == '/welcome' ||
              location == '/sign-in' ||
              location == '/sign-up')) {
        return '/home';
      }
      return null;
    },
    routes: [
      _fade('/splash', (_) => const SplashScreen()),
      _fade('/welcome', (_) => const OnboardingWelcomeScreen()),
      _fade('/sign-up', (_) => const SignUpScreen()),
      _fade('/sign-in', (_) => const SignInScreen()),
      _fade('/forgot-password', (_) => const ForgotPasswordScreen()),
      _fade('/new-password', (_) => const NewPasswordScreen()),
      _fade('/commission', (_) => const CommissionScreen()),
      _slide('/manifesto', (_) => const ManifestoScreen()),
      _slide('/protocols', (_) => const ProtocolsScreen()),
      _slide('/evidence', (_) => const EvidenceArchiveScreen()),
      _slide('/library', (_) => const LibraryScreen()),
      _slide('/style', (_) => const StyleScreen()),
      _slide('/career', (_) => const CareerScreen()),
      _slide('/weekly-coaching', (_) => const WeeklyCoachingScreen()),
      _slide('/checkin', (_) => const CheckinScreen()),
      _slide('/plans', (_) => const PlansScreen()),
      _slide('/review', (_) => const ReviewScreen()),
      _slide('/habits', (_) => const HabitsScreen()),
      _slide('/shutdown', (_) => const ShutdownScreen()),
      _slide('/focus', (_) => const FocusScreen()),
      _slide('/letters', (_) => const LettersScreen()),
      _slide('/week', (_) => const WeekScreen()),
      _slide('/people',
          (s) => PeopleScreen(openId: s.uri.queryParameters['id'])),
      _slide('/growth',
          (s) => GrowthScreen(next: s.uri.queryParameters['next'] == '1')),
      _slide('/goals', (_) => const GoalsScreen()),
      _slide('/note', (_) => const NoteScreen()),
      _slide('/setback', (_) => const SetbackScreen()),
      _slide('/quarter', (_) => const QuarterScreen()),
      _slide('/profile/edit', (_) => const ProfileEditScreen()),
      _slide('/daily', (_) => const DailyScreen()),
      _slide('/learning', (_) => const LearningScreen()),
      _slide('/experiments', (_) => const ExperimentsScreen()),
      _slide('/rest', (_) => const RestScreen()),
      _slide('/stop', (_) => const StopScreen()),
      _slide('/gratitude', (_) => const GratitudeScreen()),
      _slide('/models', (_) => const BoardScreen(toModels: true)),
      _slide('/360', (_) => const RoundScreen()),
      _slide('/energy', (_) => const EnergyScreen()),
      _slide('/start', (_) => const PlanBuilderScreen()),
      _slide('/privacy', (_) => const PrivacyScreen()),
      _slide('/usage', (_) => const UsageScreen()),
      _slide('/plan-file', (_) => const PlanFileScreen()),
      _slide('/ask', (_) => const AskScreen()),
      _slide('/plan-day', (_) => const DayPlanScreen()),
      _slide('/inbox', (s) => InboxScreen(focus: s.uri.queryParameters['id'])),
      _slide('/for-you', (s) => ForYouScreen(first: s.uri.queryParameters['first'] == '1')),
      _slide('/plan-more', (s) => const PlanMoreScreen()),
      _slide('/packs', (_) => const PacksScreen()),
      _slide('/partner', (_) => const PartnerScreen()),
      _slide('/circle', (_) => const CircleScreen()),
      _slide('/coach-report', (_) => const RecordScreen(initialFor: 1)),
      _slide('/record', (s) => RecordScreen(initialFor: s.uri.queryParameters['for'] == 'coach' ? 1 : 0)),
      _slide('/odyssey', (_) => const OdysseyScreen()),
      _slide('/crafting', (_) => const CraftingScreen()),
      _slide('/best-self', (_) => const BestSelfScreen()),
      _slide('/move', (_) => const MoveScreen()),
      _slide('/conversations', (_) => const ConversationsScreen()),
      _slide('/money', (_) => const MoneyScreen()),
      _slide('/upkeep', (_) => const UpkeepScreen()),
      _slide('/stepback', (_) => const StepBackScreen()),
      _slide('/decide', (_) => const DecideScreen()),
      _slide('/month-review', (_) => const MonthReviewScreen()),
      _slide('/manual', (_) => const ManualScreen()),
      _slide('/us', (_) => const UsScreen()),
      _slide('/courage', (_) => const CourageScreen()),
      _slide('/playbook', (_) => const PlaybookScreen()),
      _slide('/advice', (_) => const AdviceScreen()),
      _slide('/compassion', (_) => const CompassionScreen()),
      _slide('/routine', (s) => RoutineScreen(itemId: s.uri.queryParameters['id'])),
      _slide('/carer', (_) => const CarerScreen()),
      _slide('/negotiate', (_) => const NegotiationsScreen()),
      _slide('/rehearse', (_) => const RehearseScreen()),
      _slide('/sleep', (_) => const SleepScreen()),
      _slide('/wellbeing', (_) => const WellbeingScreen()),
      _slide('/proof', (s) => ProofScreen(month: int.tryParse(s.uri.queryParameters['month'] ?? ''))),
      _slide('/visibility', (_) => const VisibilityScreen()),
      _slide('/know', (s) => KnowScreen(personId: s.uri.queryParameters['id'])),
      _slide('/change', (_) => const ChangeScreen()),
      _slide('/remember', (s) => RememberScreen(personId: s.uri.queryParameters['id'])),
      _slide('/brag', (_) => const RecordScreen()),
      _slide('/need', (_) => const NeedScreen()),
      _slide('/thought', (_) => const ThoughtScreen()),
      _slide('/best-future', (_) => const BestFutureScreen()),
      _slide('/kindness', (_) => const KindnessScreen()),
      _slide('/worry', (_) => const WorryScreen()),
      _slide('/chapters', (_) => const ChaptersScreen()),
      _slide('/strengths', (_) => const StrengthsScreen()),
      _slide('/board', (_) => const BoardScreen()),
      _slide('/aar', (_) => const AarScreen()),
      _slide('/next-program', (_) => const NextProgramScreen()),
      _slide('/promises', (_) => const PromisesScreen()),
      _slide('/stories', (_) => const StoriesScreen()),
      _slide('/year', (_) => const YearReviewScreen()),
      _slide('/asks', (_) => const AsksScreen()),
      _slide('/tools', (s) => ToolsScreen(focus: s.uri.queryParameters['focus'] == '1')),
      _slide('/me/section', (s) => MeScreen(section: s.uri.queryParameters['id'])),
      _slide('/day', (_) => const DayScreen()),
      _slide(
          '/goals/edit',
          (s) => GoalEditScreen(
              key: ValueKey(s.uri.toString()),
              id: s.uri.queryParameters['id'],
              title: s.uri.queryParameters['title'])),
      _slide('/goals/view',
          (s) => GoalScreen(id: s.uri.queryParameters['id'] ?? '')),
      _slide(
          '/growth/area',
          (s) => AreaEditorScreen(
              key: ValueKey(s.uri.toString()),
              areaId: s.uri.queryParameters['id'],
              templateId: s.uri.queryParameters['template'])),
      _slide('/values', (_) => const ValuesScreen()),
      _slide('/coach', (_) => const CoachScreen()),
      _slide('/case', (_) => const CaseScreen()),
      _slide(
          '/cockpit',
          (s) => CockpitScreen(
              initialTab:
                  int.tryParse(s.uri.queryParameters['tab'] ?? '') ?? 0)),
      // A ritual and a training plan come with a full plan; without one
      // these say so and point to what fits.
      _slide('/ritual-flow/:ritualId',
          (s) => eminMorningRitual.isEmpty
              ? const NotInPlanScreen(
                  title: 'No morning ritual in your plan',
                  body: 'Your mornings run on your own daily items. Add a routine of a few steps to one of them on Your daily items.',
                  action: 'Your daily items',
                  route: '/daily')
              : RitualFlowScreen(ritualId: s.pathParameters['ritualId']!)),
      _slide('/gym', (_) => gymPlan.isEmpty ? const _NoGym() : const GymSessionScreen()),
      _slide('/gym/:dayId',
          (s) => gymPlan.isEmpty
              ? const _NoGym()
              : GymSessionScreen(dayId: s.pathParameters['dayId'])),
      _slide('/month/:m',
          (s) => MonthScreen(month: int.tryParse(s.pathParameters['m']!) ?? 1)),
      _slide(
          '/tool/:id',
          (s) => ToolScreen(
              id: s.pathParameters['id']!, params: s.uri.queryParameters)),
      ShellRoute(
        builder: (_, state, child) => MainScreen(child: child),
        routes: [
          GoRoute(
            path: '/home',
            pageBuilder: (_, __) =>
                const NoTransitionPage(child: HomeScreen()),
          ),
          GoRoute(
            path: '/program',
            pageBuilder: (_, s) => NoTransitionPage(
                child: ProgramScreen(
                    initialTab:
                        int.tryParse(s.uri.queryParameters['tab'] ?? '') ??
                            0)),
          ),
          GoRoute(
            path: '/log',
            pageBuilder: (_, s) => NoTransitionPage(
                child: LogScreen(add: s.uri.queryParameters['add'])),
          ),
          GoRoute(
            path: '/profile',
            pageBuilder: (_, __) => const NoTransitionPage(child: MeScreen()),
          ),
        ],
      ),
    ],
  );
}

GoRoute _fade(String path, Widget Function(GoRouterState) build) => GoRoute(
      path: path,
      pageBuilder: (_, s) => CustomTransitionPage(
        child: build(s),
        transitionsBuilder: (_, a, __, child) =>
            FadeTransition(opacity: a, child: child),
      ),
    );

GoRoute _slide(String path, Widget Function(GoRouterState) build) => GoRoute(
      path: path,
      pageBuilder: (_, s) => CustomTransitionPage(
        child: build(s),
        transitionDuration: const Duration(milliseconds: 280),
        transitionsBuilder: (_, a, __, child) => SlideTransition(
          position: Tween(begin: const Offset(0.08, 0), end: Offset.zero)
              .animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
          child: FadeTransition(opacity: a, child: child),
        ),
      ),
    );

class _NoGym extends StatelessWidget {
  const _NoGym();

  @override
  Widget build(BuildContext context) => const NotInPlanScreen(
      title: 'No training plan yet',
      body: 'Log any movement or strength session on Movement; ONO counts it towards the week.',
      action: 'Movement',
      route: '/move');
}

/// Shown for a part that comes with a full plan when none is loaded.
class NotInPlanScreen extends StatelessWidget {
  final String title;
  final String body;
  final String action;
  final String route;

  const NotInPlanScreen(
      {super.key, required this.title, required this.body, required this.action, required this.route});

  @override
  Widget build(BuildContext context) => OnoPage(
        showBack: true,
        eyebrow: 'Not in your plan',
        title: title,
        subtitle: body,
        children: [
          const SizedBox(height: 16),
          PrimaryButton(action, onPressed: () => context.pushReplacement(route)),
          const SizedBox(height: 16),
        ],
      );
}
