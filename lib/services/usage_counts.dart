/// Opt-in usage counts (Me → Settings → Share usage counts). Off by
/// default. Once a week, when switched on, ONO sends three numbers about
/// the week just ended — days it was opened, days the list was held and
/// weeks since starting — under a random id. No name, no email, no account
/// id, no words, no health data.
///
/// [usageSender] is where they go: the production app sets it to an insert
/// into Supabase's `usage_counts`; without one (the offline build, tests)
/// nothing is sent and the screen says so.
typedef UsageSend = Future<void> Function(UsageRow row);

UsageSend? usageSender;

class UsageRow {
  final String anonId;
  final DateTime week;
  final int daysOpened;
  final int daysHeld;
  final int weeksIn;

  const UsageRow({
    required this.anonId,
    required this.week,
    required this.daysOpened,
    required this.daysHeld,
    required this.weeksIn,
  });

  Map<String, dynamic> toJson() => {
        'anon_id': anonId,
        'week':
            '${week.year.toString().padLeft(4, '0')}-${week.month.toString().padLeft(2, '0')}-${week.day.toString().padLeft(2, '0')}',
        'days_opened': daysOpened,
        'days_held': daysHeld,
        'weeks_in': weeksIn,
      };
}
