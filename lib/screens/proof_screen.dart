import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../providers/personal_system_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/ono_ui.dart';

/// Proof of skill: a month's growth area, before and after — the first
/// and last rep in their own words and the ratings — and a card to share
/// that holds only the area, the ratings and the counts. Nothing they
/// wrote leaves ONO unless they copy it themselves.
class ProofScreen extends StatefulWidget {
  final int? month;
  const ProofScreen({super.key, this.month});

  @override
  State<ProofScreen> createState() => _ProofScreenState();
}

class _ProofScreenState extends State<ProofScreen> {
  final _card = GlobalKey();
  int? _month;
  bool _sharing = false;

  @override
  Widget build(BuildContext context) {
    final system = context.watch<PersonalSystemProvider>();
    final months = system.proofMonths;
    final m = _month ?? (months.contains(widget.month) ? widget.month : months.firstOrNull);
    final p = m == null ? null : system.skillProof(m);
    if (p == null) {
      return OnoPage(
        showBack: true,
        eyebrow: 'Growth',
        title: 'Proof of skill',
        subtitle: 'Choose an area to grow this month and log a rep or two: the before and after show up here.',
        children: [
          const SizedBox(height: 14),
          PrimaryButton('Open the growth plan',
              icon: Icons.trending_up_rounded, onPressed: () => context.go('/growth')),
        ],
      );
    }
    return OnoPage(
      showBack: true,
      eyebrow: '${p.area.name} · month ${p.month}',
      title: 'Proof of skill',
      subtitle: 'What a month of practice changed, in your own words.',
      children: [
        if (months.length > 1) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final x in months)
                ChoiceChip(
                  label: Text('Month $x'),
                  selected: x == p.month,
                  onSelected: (_) => setState(() => _month = x),
                ),
            ],
          ),
        ],
        const SizedBox(height: 14),
        _moment('BEFORE · ${shortDate(p.first.date)}', p.first.text,
            p.start == null ? 'Not rated at the start' : 'Rated ${p.start}/5'),
        const SizedBox(height: 10),
        _moment(
            p.last == null ? 'AFTER · one more rep shows it' : 'AFTER · ${shortDate(p.last!.date)}',
            p.last?.text ?? 'Log another rep this month.',
            p.end == null
                ? (p.month == system.programMonth
                    ? 'Rate yourself at the month\'s end'
                    : 'Not rated at the end')
                : 'Rated ${p.end}/5'),
        const SectionHeader('A card to share'),
        Center(
          child: RepaintBoundary(
            key: _card,
            child: _ShareCard(proof: p),
          ),
        ),
        const SizedBox(height: 12),
        PrimaryButton(_sharing ? 'Making the card…' : 'Share the card',
            key: const Key('proof-share'),
            icon: Icons.ios_share_rounded,
            onPressed: _sharing ? null : () => _share(p)),
        const SizedBox(height: 8),
        GhostButton('Copy the words',
            key: const Key('proof-copy'),
            icon: Icons.copy_rounded,
            onPressed: () => copyText(context, _text(p), message: 'Copied.')),
        const SizedBox(height: 10),
        Text('Shared by you, only when you choose. The card holds the area, your ratings and the counts — never your notes or anyone\'s name.',
            style: AppText.small()),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _moment(String label, String did, String rated) => OnoCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: AppText.eyebrow()),
            const SizedBox(height: 6),
            Text(did, style: AppText.body(color: AppColors.white), maxLines: 4, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 6),
            Text(rated, style: AppText.small()),
          ],
        ),
      );

  String _text(SkillProof p) =>
      '${PersonalSystemProvider.skillProofLine(p)}\nA month of deliberate practice, tracked in ONO.';

  /// The card as a picture; the words alone if it can't be drawn.
  Future<void> _share(SkillProof p) async {
    setState(() => _sharing = true);
    try {
      final boundary = _card.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      final image = await boundary?.toImage(pixelRatio: 3).timeout(const Duration(seconds: 5));
      final bytes = await image
          ?.toByteData(format: ui.ImageByteFormat.png)
          .timeout(const Duration(seconds: 5));
      if (bytes == null) throw StateError('no picture');
      await Share.shareXFiles([
        XFile.fromData(bytes.buffer.asUint8List(), mimeType: 'image/png', name: 'ono_proof.png'),
      ], text: _text(p));
    } catch (_) {
      // No picture (or no share sheet): the words, copied.
      if (mounted) {
        await copyText(context, _text(p), message: 'Copied — paste it where you want to share it.');
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }
}

/// The card itself: square, calm, only counts.
class _ShareCard extends StatelessWidget {
  final SkillProof proof;
  const _ShareCard({required this.proof});

  @override
  Widget build(BuildContext context) {
    final p = proof;
    final moved = p.start != null && p.end != null;
    return Container(
      key: const Key('proof-card'),
      width: 300,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: AppColors.navy,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('ONO · 30 DAYS OF PRACTICE', style: AppText.eyebrow()),
          const SizedBox(height: 14),
          Text(p.area.name, style: AppText.heading(), maxLines: 2, overflow: TextOverflow.ellipsis),
          if (moved) ...[
            const SizedBox(height: 4),
            Text('${p.start} → ${p.end}', style: AppText.serif(size: 40)),
          ],
          const SizedBox(height: 10),
          Text(
              '${p.reps} rep${p.reps == 1 ? '' : 's'}${p.feedbackPeople > 0 ? ' · ${p.feedbackPeople} ${p.feedbackPeople == 1 ? 'person' : 'people'} gave feedback' : ''}',
              style: AppText.small(color: AppColors.greyLight)),
        ],
      ),
    );
  }
}
