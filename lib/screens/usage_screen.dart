import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/personal_system.dart';
import '../providers/personal_system_provider.dart';
import '../services/usage_counts.dart';
import '../theme/app_theme.dart';
import '../widgets/ono_ui.dart';

/// Me → Settings → Share usage counts: off by default. Shows exactly the
/// three numbers that would go, once a week, under a random id.
class UsageScreen extends StatelessWidget {
  const UsageScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final system = context.watch<PersonalSystemProvider>();
    final on = system.sharesUsage;
    final week = weekStartOf(system.logicalToday).minusDays(7);
    final row = system.usageRowFor(week);
    final canSend = usageSender != null;
    Widget line(String label, int value) => ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              Expanded(child: Text(label, style: AppText.body(color: AppColors.white))),
              Text('$value', style: AppText.heading()),
            ],
          ),
        );
    return OnoPage(
      showBack: true,
      eyebrow: 'Help improve ONO',
      title: 'Share usage counts',
      children: [
        const SizedBox(height: 16),
        OnoCard(
          padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
          child: SwitchListTile(
            key: const Key('usage-switch'),
            contentPadding: EdgeInsets.zero,
            title: Text(on ? 'On' : 'Off', style: AppText.heading()),
            value: on,
            onChanged: (v) {
              system.setShareUsage(v);
              if (v) system.maybeSendUsage();
            },
          ),
        ),
        const SectionHeader('Exactly what is sent, once a week'),
        Opacity(
          opacity: on ? 1 : 0.5,
          child: OnoCard(
            key: const Key('usage-counts'),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Column(
              children: [
                line('Days ONO was opened', row.daysOpened),
                Divider(height: 1, color: AppColors.divider),
                line('Days the list was held', row.daysHeld),
                Divider(height: 1, color: AppColors.divider),
                line('Weeks since you started', row.weeksIn),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
            'No name, no email, no words you wrote, no health data. A random id that changes if you reset it. Off by default.',
            style: AppText.body()),
        const SizedBox(height: 14),
        OnoCard(
          key: const Key('usage-status'),
          color: AppColors.navy,
          child: Text(
              !on
                  ? 'Nothing is sent while this is off.'
                  : !canSend
                      ? 'This version of ONO has nowhere to send them, so nothing leaves your device.'
                      : 'Thank you. Last week goes once the new week starts. You can turn it off any time.',
              style: AppText.body(color: AppColors.white)),
        ),
        if (on && system.usageId != null) ...[
          const SizedBox(height: 8),
          TextButton(
            key: const Key('usage-reset'),
            onPressed: () {
              system.resetUsageId();
              toast(context, 'New random id. Earlier weeks stay under the old one.');
            },
            child: const Text('Reset the random id'),
          ),
        ],
        const SizedBox(height: 16),
      ],
    );
  }
}
