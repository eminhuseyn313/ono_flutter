import 'package:ono/services/health_service.dart';

/// Apple Health stand-in: nights keyed by the morning they end on.
class FakeHealthService implements HealthService {
  final Map<DateTime, NightSleep> nights;
  final Vitals vitals;
  final bool grant;
  final bool unavailable;
  final List<double> weights = [];

  /// Workouts keyed by the day they started.
  final Map<DateTime, List<HealthWorkout>> workouts;

  FakeHealthService({
    this.nights = const {},
    this.vitals = const Vitals(hrvMs: 52, restingHr: 58),
    this.grant = true,
    this.unavailable = false,
    this.workouts = const {},
  });

  @override
  Future<List<HealthWorkout>> workoutsOn(DateTime day) async =>
      workouts[DateTime(day.year, day.month, day.day)] ?? const [];

  @override
  bool get isSupported => true;

  @override
  Future<bool> connect() async {
    if (unavailable) throw const HealthUnavailable('Enable HealthKit');
    return grant;
  }

  @override
  Future<NightSleep?> sleepEndingOn(DateTime day) async =>
      nights[DateTime(day.year, day.month, day.day)];

  @override
  Future<Vitals> vitalsOn(DateTime day) async => vitals;

  @override
  Future<bool> writeWeight(double kg, DateTime at) async {
    weights.add(kg);
    return true;
  }
}
