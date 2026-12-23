import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ono/data/plan_content.dart';

/// The made-up example person's full plan (test/support/example_plan.json).
PlanContent loadExamplePlan() => PlanContent.fromJson(
    jsonDecode(File('test/support/example_plan.json').readAsStringSync()) as Map);

/// For suites that test the example plan's own logic (its items, gym,
/// briefs, facts): they load it whatever the run's mode, so
/// ONO_NO_PLAN=1 and ONO_PLAN_FILE=… runs still pass. A newcomer's path is
/// covered by newcomer_test.dart and the widget suites, which follow the
/// mode.
void useExamplePlan() {
  PlanContent? before;
  setUpAll(() {
    before = fallbackPlan;
    fallbackPlan = loadExamplePlan();
  });
  tearDownAll(() => fallbackPlan = before);
}
