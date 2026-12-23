import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/personal_system.dart';
import '../providers/auth_provider.dart';
import '../providers/personal_system_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/ono_ui.dart';
import '../time.dart';

/// Your data, in plain words: what ONO keeps, where it lives, what the
/// coach sees, and how to take it with you or delete it.
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  Widget _point(IconData icon, String title, String body) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: AppColors.accent),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppText.heading()),
                  const SizedBox(height: 2),
                  Text(body, style: AppText.small()),
                ],
              ),
            ),
          ],
        ),
      );

  /// Asks for DELETE typed out before anything is deleted for good.
  Future<bool> _confirmDelete(BuildContext context,
      {required String title, required String body, required String keep}) async {
    final typed = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          backgroundColor: AppColors.card,
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(body, style: AppText.small()),
              const SizedBox(height: 12),
              TextField(
                controller: typed,
                onChanged: (_) => setState(() {}),
                style: AppText.body(color: AppColors.white),
                decoration: const InputDecoration(hintText: 'Type DELETE'),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: Text(keep)),
            TextButton(
                onPressed: typed.text.trim() == 'DELETE'
                    ? () => Navigator.of(ctx).pop(true)
                    : null,
                child: Text('Delete',
                    style: TextStyle(color: AppColors.danger))),
          ],
        ),
      ),
    );
    // The dialog's field still animates out after this returns: leave the
    // controller to be collected rather than dispose it under the dialog.
    return ok == true;
  }

  Future<void> _erase(BuildContext context, PersonalSystemProvider system) async {
    final ok = await _confirmDelete(context,
        title: 'Delete everything?',
        body:
            'Every check, log, note, letter, goal and brief is deleted${system.syncsToCloud ? ' from this phone and from the cloud' : ' from this phone'}. This cannot be undone. Export a backup first if you might want it.',
        keep: 'Keep my data');
    if (!ok || !context.mounted) return;
    try {
      await system.eraseEverything();
      if (context.mounted) {
        toast(context, 'Everything is deleted.');
        context.go('/start');
      }
    } catch (_) {
      if (context.mounted) {
        toast(context, 'Could not reach the cloud, so nothing was deleted. Try again online.');
      }
    }
  }

  /// The App Store asks that an account made here can be deleted here:
  /// the data first (this phone and the cloud), then the sign-in itself.
  Future<void> _deleteAccount(
      BuildContext context, PersonalSystemProvider system, AuthProvider auth) async {
    final ok = await _confirmDelete(context,
        title: 'Delete your account?',
        body:
            'Your account and everything in it are deleted${system.syncsToCloud ? ', on this phone and in the cloud' : ''}. You can make a new account later, but nothing comes back. Export a backup first if you might want it.',
        keep: 'Keep my account');
    if (!ok || !context.mounted) return;
    try {
      await system.eraseEverything();
    } catch (_) {
      if (context.mounted) {
        toast(context, 'Could not reach the cloud, so nothing was deleted. Try again online.');
      }
      return;
    }
    final error = await auth.deleteAccount();
    if (!context.mounted) return;
    if (error != null) {
      toast(context, 'Your data is deleted, but the account is not: $error');
      return;
    }
    // OnoApp hears the sign-out and closes this person's data (signedOut).
    toast(context, 'Your account is deleted.');
    context.go('/welcome');
  }

  @override
  Widget build(BuildContext context) {
    final system = context.watch<PersonalSystemProvider>();
    final d = system.dataSummary;
    return OnoPage(
      showBack: true,
      eyebrow: 'Privacy',
      title: 'Your data is yours',
      subtitle:
          'What ONO keeps, where it lives and who sees it. No ads, no selling, no tracking.',
      children: [
        const SizedBox(height: 14),
        OnoCard(
          child: Column(
            children: [
              _point(
                  Icons.phone_iphone_rounded,
                  'Where it lives',
                  system.syncsToCloud
                      ? 'On this phone, with a copy in your private cloud account so it survives a lost phone. Only your sign-in can read it (row-level security).'
                      : 'Only on this phone. Nothing leaves it unless you export a backup.'),
              _point(
                  Icons.event_note_outlined,
                  'Calendar',
                  'Meetings are read to plan your day and kept in memory only. They are never saved, exported or synced. ONO writes to your calendar only when you tap "Put these in my calendar" on Plan the day.'),
              _point(
                  Icons.favorite_border_rounded,
                  'Health',
                  'If you connect Apple Health, ONO saves one sleep and one vitals summary per night and each workout (its kind, minutes and the app that recorded it) as movement, the same way as your own logs. Only the week\'s average sleep and movement totals go to the weekly coach (below); nothing else from Health leaves your devices.'),
              _point(
                  Icons.psychology_outlined,
                  'The weekly coach',
                  system.coachIsRemote
                      ? 'On Sundays your report, your profile (with your key people) and a summary of the week go to the coach to write your brief: whether it is the plan ONO ships with, scores (sick, skipped and rest days left out, with how many there were), goals, growth, your Big 3 and the outcomes ONO proposes for next week (which can quote feedback you logged), the names of people you\'re overdue to contact, helping grow or in a pact with, how many of your people you were in touch with and how many wins you logged (counts), how often you helped each person you\'re helping grow, whether you sent a progress note, how many setbacks you met with a next step and how many 1:1 follow-ups are open (counts), whether rest is planned, what you finished learning and applied (the principle in your words and its experiment), your readiness gap if your plan tracks one, your if-then plans for your daily items, patterns, morning averages (energy and sleep hours, how much your wake time varied, and flagged mornings if your plan tracks a condition), movement minutes, hard days, experiments you\'re running and their result, open self-coaching commitments, where your Odyssey plan leans and your job-crafting move, the value your week reflected least, your lowest life area, the time of day your energy peaks, the theme of your latest feedback round (in your words), what last month\'s review said to carry and this quarter\'s focus, how many thoughts you checked, kind acts you logged, courage-ladder steps you took and practice reps without feedback (counts only), your signature strengths and how often you used one this week, the roles missing on your personal board, how many of the people who decide your next step saw your work in 90 days (a count, no names), how many promises you kept and how many are overdue, how often you asked for help, how many said yes and how likely you expected a yes to be (counts only), your word for the year, whether life has felt heavy two months running and where from, a big change in your life in the last 90 days (its kind and how long ago), and your savings rate and months of buffer (never amounts). Your weight, what you own, owe and are worth, notes, letters, other journal entries, thoughts, worries, conversations, what you know about your people, what you write remembering someone, your birth year and sex (kept only for check-ups to ask about), your monthly wellbeing answers and score, and your life story are never sent; people you remember aren\'t counted or named.'
                      : 'Your Sunday brief is written on this phone. Nothing is sent.'),
              _point(
                  Icons.health_and_safety_outlined,
                  'Birth year and sex',
                  'Only if you add them on Care, to list check-ups worth asking your doctor about. Stored like your other data, never sent to the coach; "Forget these" on Care removes them.'),
              _point(
                  Icons.bar_chart_rounded,
                  'Usage counts',
                  system.sharesUsage
                      ? 'On (Settings → Share usage counts): once a week, three numbers about the week before — days ONO was opened, days your list was held, weeks since you started — under a random id. No name, email, account, words or health data. Turn it off there any time.'
                      : 'Off unless you switch it on (Settings → Share usage counts). Then only three numbers a week go, under a random id.'),
              _point(
                  Icons.send_outlined,
                  'What others see',
                  'Only in a partner pact or circle you started or joined (Partner & circle): the people in it see your first name and, each week, the update you share — days you held your plan, hard days, how many of the week\'s three you did, your commitment and how it went, and a win or a line if you add them. You see it in full before it goes, and nothing goes without you tapping Share. They never see anything else you keep in ONO. Leaving a circle removes your updates; deleting your account removes everything. Progress notes, coach reports, feedback asks and gratitude letters are still copied for you to send yourself.'),
            ],
          ),
        ),
        const SectionHeader('What is stored'),
        Row(
          children: [
            Expanded(child: StatTile('${d.days}', 'days tracked')),
            Expanded(child: StatTile('${d.entries}', 'entries')),
            Expanded(child: StatTile('${d.health}', 'health entries')),
          ],
        ),
        const SizedBox(height: 14),
        OnoCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              LinkRow(
                icon: Icons.ios_share_rounded,
                color: AppColors.steel,
                title: 'Export everything',
                subtitle: 'One JSON file — readable, and yours to keep or move',
                onTap: () async {
                  final json = system.exportJson();
                  try {
                    await Share.share(json,
                        subject: 'ONO backup ${dateKey(timeNow())}');
                  } catch (_) {
                    if (context.mounted) {
                      await copyText(context, json, message: 'Backup copied to clipboard');
                    }
                  }
                },
              ),
              const Divider(indent: 66),
              LinkRow(
                icon: Icons.menu_book_outlined,
                color: AppColors.steel,
                title: 'Export your journal',
                subtitle: 'Wins, lessons, reflections and reviews as readable text',
                onTap: () async {
                  final text = system.journalText();
                  try {
                    await Share.share(text, subject: 'My ONO journal');
                  } catch (_) {
                    if (context.mounted) {
                      await copyText(context, text, message: 'Journal copied to clipboard');
                    }
                  }
                },
              ),
              const Divider(indent: 66),
              LinkRow(
                icon: Icons.delete_forever_outlined,
                color: AppColors.danger,
                title: 'Delete everything',
                subtitle: system.syncsToCloud
                    ? 'From this phone and the cloud, for good'
                    : 'From this phone, for good',
                onTap: () => _erase(context, system),
              ),
              if (context.watch<AuthProvider>().isAuthenticated) ...[
                const Divider(indent: 66),
                LinkRow(
                  key: const Key('delete-account'),
                  icon: Icons.person_remove_outlined,
                  color: AppColors.danger,
                  title: 'Delete my account',
                  subtitle: 'The account and everything in it, for good',
                  onTap: () => _deleteAccount(context, system, context.read<AuthProvider>()),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}
