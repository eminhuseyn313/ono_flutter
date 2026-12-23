import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../data/emin_system.dart';
import '../gateways/circle_gateway.dart';
import '../models/personal_system.dart';
import '../providers/circle_provider.dart';
import '../providers/personal_system_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/ono_ui.dart';

/// Your partner and circles, live: a pact of two or a circle of up to
/// eight, joined with an invite code. Each week everyone shares a short
/// update — counts and a line of their own, shown in full before it goes.
/// Accountability to a partner (Matthews 2015; Harkin et al. 2016), made
/// mutual and seen.
class CircleScreen extends StatefulWidget {
  const CircleScreen({super.key});

  @override
  State<CircleScreen> createState() => _CircleScreenState();
}

class _CircleScreenState extends State<CircleScreen> {
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final c = context.read<CircleProvider>();
      c.refresh();
      // Live while open: what the others share shows up within a minute.
      _poll = Timer.periodic(const Duration(seconds: 60), (_) {
        if (mounted) c.refresh();
      });
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final circles = context.watch<CircleProvider>();
    final system = context.watch<PersonalSystemProvider>();
    if (!circles.available) {
      return OnoPage(
        showBack: true,
        eyebrow: 'People',
        title: 'Partner & circle',
        subtitle: 'Share a short weekly update with a partner or a small circle, and see theirs.',
        children: [
          const SizedBox(height: 12),
          OnoCard(
            padding: const EdgeInsets.all(16),
            child: Text(
                'Sharing needs an ONO account, so the others can see what you share. Sign in (the App Store app or the web app) to start one. Until then you can keep a pact by copying your update yourself.',
                style: AppText.small(color: AppColors.white)),
          ),
          const SizedBox(height: 12),
          GhostButton('Your pact, by message', icon: Icons.handshake_outlined, onPressed: () => context.push('/partner')),
        ],
      );
    }
    final week = weekStartOf(system.logicalToday);
    return OnoPage(
      showBack: true,
      eyebrow: 'People',
      title: 'Partner & circle',
      subtitle: 'A short weekly update to each other. You see what you share before it goes.',
      onRefresh: circles.refresh,
      children: [
        if (circles.error != null) ...[
          const SizedBox(height: 10),
          Text(circles.error!, key: const Key('circle-error'), style: AppText.small(color: AppColors.white)),
        ],
        if (!circles.loaded)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          ),
        if (circles.loaded && circles.circles.isEmpty) ...[
          const SizedBox(height: 12),
          OnoCard(
            padding: const EdgeInsets.all(16),
            child: Text(
                'People keep commitments more often when someone they respect sees how it went. Start a pact with one person, or a circle of up to ${Circle.maxCircle}, and send them the code.',
                style: AppText.small(color: AppColors.white)),
          ),
        ],
        for (final c in circles.circles) ...[
          const SizedBox(height: 14),
          _CircleCard(circle: c, week: week),
        ],
        const SizedBox(height: 18),
        PrimaryButton('Start a pact with one person',
            key: const Key('circle-new-partner'),
            icon: Icons.handshake_outlined,
            onPressed: () => _create(context, 'partner')),
        const SizedBox(height: 8),
        GhostButton('Start a circle (up to ${Circle.maxCircle})',
            key: const Key('circle-new'), icon: Icons.groups_outlined, onPressed: () => _create(context, 'circle')),
        const SizedBox(height: 8),
        GhostButton('Join with a code',
            key: const Key('circle-join'), icon: Icons.vpn_key_outlined, onPressed: () => _join(context)),
        const SizedBox(height: 14),
        Text(
            'Shared with the people in that circle only: your first name, and each week what you choose to share. Leaving a circle takes your updates with you.',
            style: AppText.small()),
        const SizedBox(height: 16),
      ],
    );
  }

  Future<void> _create(BuildContext context, String kind) async {
    final circles = context.read<CircleProvider>();
    final first = activeProfile.firstName.trim();
    final r = await showDialog<(String, String)>(
      context: context,
      builder: (_) => _TwoFields(
        title: kind == 'partner' ? 'A pact with one person' : 'A new circle',
        first: ('Name it', kind == 'partner' ? 'Our weekly check-in' : 'Our circle'),
        second: ('Your name, as they\'ll see it', first),
        action: 'Start',
      ),
    );
    if (r == null || !context.mounted) return;
    try {
      final c = await circles.create(r.$1, kind, r.$2);
      if (!context.mounted) return;
      await copyText(context, _invite(c), message: 'Started. The invite with its code is copied — send it to them.');
    } catch (e) {
      if (context.mounted) toast(context, '$e');
    }
  }

  Future<void> _join(BuildContext context) async {
    final circles = context.read<CircleProvider>();
    final r = await showDialog<(String, String)>(
      context: context,
      builder: (_) => _TwoFields(
        title: 'Join with a code',
        first: ('The code they sent', ''),
        second: ('Your name, as they\'ll see it', activeProfile.firstName.trim()),
        action: 'Join',
      ),
    );
    if (r == null || !context.mounted) return;
    try {
      final c = await circles.join(r.$1, r.$2);
      if (context.mounted) toast(context, 'You joined ${c.name}.');
    } catch (e) {
      if (context.mounted) toast(context, '$e');
    }
  }
}

String _invite(Circle c) =>
    'Join me in "${c.name}" on ONO: a short weekly update to each other.\nOpen ONO → Me → People → Partner & circle → Join with a code: ${c.code}';

class _CircleCard extends StatelessWidget {
  final Circle circle;
  final DateTime week;
  const _CircleCard({required this.circle, required this.week});

  @override
  Widget build(BuildContext context) {
    final circles = context.watch<CircleProvider>();
    final members = circles.members[circle.id] ?? const [];
    final mine = circles.me == null ? null : circles.updateOf(circle.id, circles.me!, week);
    final earlier = [
      for (final u in circles.updates[circle.id] ?? const <CircleUpdate>[])
        if (u.week != week) u
    ];
    String nameOf(String id) => members.where((m) => m.userId == id).firstOrNull?.name ?? 'Someone who left';
    return OnoCard(
      key: Key('circle-${circle.id}'),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(circle.isPartner ? 'PACT OF TWO' : 'CIRCLE · ${members.length} OF ${circle.capacity}',
              style: AppText.eyebrow()),
          const SizedBox(height: 4),
          Text(circle.name, style: AppText.heading()),
          const SizedBox(height: 4),
          Text(members.map((m) => m.userId == circles.me ? '${m.name} (you)' : m.name).join(' · '),
              style: AppText.small()),
          if (members.length < circle.capacity) ...[
            const SizedBox(height: 8),
            TextButton(
              key: Key('circle-invite-${circle.id}'),
              onPressed: () => copyText(context, _invite(circle), message: 'Invite copied — send it to them.'),
              child: Text('Copy the invite · code ${circle.code}', textAlign: TextAlign.left),
            ),
          ],
          const SizedBox(height: 10),
          Text('THIS WEEK', style: AppText.eyebrow()),
          for (final m in members) ...[
            const SizedBox(height: 6),
            _UpdateBlock(
              name: m.userId == circles.me ? 'You' : m.name,
              update: circles.updateOf(circle.id, m.userId, week),
            ),
          ],
          const SizedBox(height: 10),
          PrimaryButton(mine == null ? 'Share my week' : 'Update what I shared',
              key: Key('circle-share-${circle.id}'),
              icon: Icons.ios_share_rounded,
              onPressed: () => _share(context, circle, mine)),
          if (earlier.isNotEmpty)
            Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text('Earlier weeks', style: AppText.body(color: AppColors.white)),
                children: [
                  for (final u in earlier)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _UpdateBlock(name: '${u.userId == circles.me ? 'You' : nameOf(u.userId)} · week of ${shortDate(u.week)}', update: u),
                    ),
                ],
              ),
            ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              key: Key('circle-leave-${circle.id}'),
              onPressed: () => _leave(context, circle),
              child: const Text('Leave'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _share(BuildContext context, Circle c, CircleUpdate? mine) async {
    final system = context.read<PersonalSystemProvider>();
    final circles = context.read<CircleProvider>();
    final body = system.circleWeekBody(week);
    final shared = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: AppColors.card,
      builder: (_) => _ShareSheet(base: body, previous: mine?.body, circleName: c.name),
    );
    if (shared == null || !context.mounted) return;
    try {
      await circles.share(c.id, week, shared);
      if (context.mounted) toast(context, 'Shared with ${c.name}.');
    } catch (e) {
      if (context.mounted) toast(context, '$e');
    }
  }

  Future<void> _leave(BuildContext context, Circle c) async {
    final circles = context.read<CircleProvider>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Leave ${c.name}?'),
        content: const Text('Your updates leave with you. You can join again with the code.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Stay')),
          TextButton(key: const Key('circle-leave-yes'), onPressed: () => Navigator.pop(d, true), child: const Text('Leave')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await circles.leave(c.id);
      if (context.mounted) toast(context, 'You left ${c.name}.');
    } catch (e) {
      if (context.mounted) toast(context, '$e');
    }
  }
}

class _UpdateBlock extends StatelessWidget {
  final String name;
  final CircleUpdate? update;
  const _UpdateBlock({required this.name, required this.update});

  @override
  Widget build(BuildContext context) {
    final lines = update == null ? const <String>[] : CircleUpdate.lines(update!.body);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: AppColors.cardLight, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(name, style: AppText.body(color: AppColors.white)),
          const SizedBox(height: 2),
          if (update == null)
            Text('Not shared yet', style: AppText.small())
          else
            for (final l in lines) Text(l, style: AppText.small(color: AppColors.greyLight)),
        ],
      ),
    );
  }
}

/// What goes, shown in full, plus how the commitment went, a win and a
/// line of their own. Nothing is sent until Share.
class _ShareSheet extends StatefulWidget {
  final Map<String, dynamic> base;
  final Map<String, dynamic>? previous;
  final String circleName;
  const _ShareSheet({required this.base, required this.previous, required this.circleName});

  @override
  State<_ShareSheet> createState() => _ShareSheetState();
}

class _ShareSheetState extends State<_ShareSheet> {
  late final _win = TextEditingController(text: '${widget.previous?['win'] ?? ''}');
  late final _note = TextEditingController(text: '${widget.previous?['note'] ?? ''}');
  late String? _kept = widget.previous?['kept'] as String?;

  Map<String, dynamic> get _body => {
        ...widget.base,
        if (widget.base['commitment'] != null && _kept != null) 'kept': _kept,
        if (_win.text.trim().isNotEmpty) 'win': _clip(_win.text),
        if (_note.text.trim().isNotEmpty) 'note': _clip(_note.text),
      };

  static String _clip(String s) => s.trim().length > 280 ? '${s.trim().substring(0, 280)}…' : s.trim();

  @override
  Widget build(BuildContext context) {
    final lines = CircleUpdate.lines(_body);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Share with ${widget.circleName}', style: AppText.heading()),
              const SizedBox(height: 4),
              Text('They see exactly this:', style: AppText.small()),
              const SizedBox(height: 10),
              Container(
                key: const Key('circle-preview'),
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: AppColors.cardLight, borderRadius: BorderRadius.circular(12)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (lines.isEmpty) Text('Nothing yet — add a line below.', style: AppText.small()),
                    for (final l in lines) Text(l, style: AppText.small(color: AppColors.white)),
                  ],
                ),
              ),
              if (widget.base['commitment'] != null) ...[
                const SizedBox(height: 14),
                Text('Your commitment this week', style: AppText.small()),
                const SizedBox(height: 6),
                Segmented(
                  labels: const ['Kept', 'Partly', 'Missed'],
                  index: _kept == null ? -1 : const ['kept', 'partly', 'missed'].indexOf(_kept!),
                  onChanged: (i) => setState(() => _kept = const ['kept', 'partly', 'missed'][i]),
                ),
              ],
              const SizedBox(height: 14),
              TextField(
                key: const Key('circle-win'),
                controller: _win,
                maxLength: 280,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(labelText: 'A win (optional)'),
              ),
              TextField(
                key: const Key('circle-note'),
                controller: _note,
                maxLength: 280,
                maxLines: 3,
                minLines: 1,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(labelText: 'A line for them (optional)'),
              ),
              const SizedBox(height: 8),
              PrimaryButton('Share',
                  key: const Key('circle-share-send'),
                  icon: Icons.send_rounded,
                  onPressed: () => Navigator.pop(context, _body)),
            ],
          ),
        ),
      ),
    );
  }
}

class _TwoFields extends StatefulWidget {
  final String title;
  final (String, String) first;
  final (String, String) second;
  final String action;
  const _TwoFields({required this.title, required this.first, required this.second, required this.action});

  @override
  State<_TwoFields> createState() => _TwoFieldsState();
}

class _TwoFieldsState extends State<_TwoFields> {
  late final _a = TextEditingController(text: widget.first.$2);
  late final _b = TextEditingController(text: widget.second.$2);

  bool get _ok => _a.text.trim().isNotEmpty && _b.text.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const Key('circle-field-1'),
                controller: _a,
                maxLength: 60,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(labelText: widget.first.$1),
              ),
              TextField(
                key: const Key('circle-field-2'),
                controller: _b,
                maxLength: 40,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(labelText: widget.second.$1),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          TextButton(
            key: const Key('circle-field-ok'),
            onPressed: _ok ? () => Navigator.pop(context, (_a.text.trim(), _b.text.trim())) : null,
            child: Text(widget.action),
          ),
        ],
      );
}
