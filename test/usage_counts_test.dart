import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ono/gateways/mock_personal_system_gateway.dart';
import 'package:ono/providers/personal_system_provider.dart';
import 'package:ono/services/usage_counts.dart';

import 'support/example_plan.dart';

void main() {
  useExamplePlan();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => usageSender = null);

  test('usage counts: off by default, three numbers once a week, a random id',
      () async {
    var now = DateTime(2026, 12, 16, 10); // a Wednesday
    final p = PersonalSystemProvider(gateway: MockPersonalSystemGateway())
      ..clock = () => now;
    await p.load('test');
    await p.commission(
        start: DateTime(2026, 12, 1), gymDays: const [1, 3, 5], reminders: const {});
    final sent = <UsageRow>[];
    usageSender = (row) async => sent.add(row);

    // Off: nothing recorded, nothing sent.
    expect(p.sharesUsage, isFalse);
    p.noteOpened();
    now = DateTime(2026, 12, 21, 10); // the next Monday
    expect(await p.maybeSendUsage(), isFalse);
    expect(sent, isEmpty);

    // On during a week: the days opened count; last week goes once.
    now = DateTime(2026, 12, 23, 10);
    p.setShareUsage(true);
    final id = p.usageId;
    expect(id, isNotNull);
    expect(id!.length, 24);
    now = DateTime(2026, 12, 24, 10);
    p.noteOpened();
    now = DateTime(2026, 12, 28, 10); // Monday after
    expect(await p.maybeSendUsage(), isTrue);
    expect(sent.single.daysOpened, 2);
    expect(sent.single.week, DateTime(2026, 12, 21));
    expect(sent.single.anonId, id);
    expect(sent.single.toJson().keys,
        unorderedEquals(['anon_id', 'week', 'days_opened', 'days_held', 'weeks_in']));
    expect(await p.maybeSendUsage(), isFalse, reason: 'a week goes once');

    // A new id; switching off stops sending.
    p.resetUsageId();
    expect(p.usageId, isNot(id));
    p.setShareUsage(false);
    now = DateTime(2027, 1, 4, 10);
    expect(await p.maybeSendUsage(), isFalse);
    expect(sent, hasLength(1));
  });
}
