import 'dart:async';

import 'package:flutter/foundation.dart';

import '../gateways/circle_gateway.dart';
import '../models/personal_system.dart';
import '../time.dart';

/// Your partner and circles: who is in each, and the updates shared there
/// in the last [weeksShown] weeks. Nothing is shared without the person
/// tapping Share after seeing exactly what goes.
class CircleProvider extends ChangeNotifier {
  final CircleGateway gateway;
  CircleProvider({required this.gateway});

  static const weeksShown = 4;

  List<Circle> circles = const [];
  final Map<String, List<CircleMember>> members = {};
  final Map<String, List<CircleUpdate>> updates = {};
  bool loading = false;
  bool loaded = false;

  /// A problem with the last refresh, in plain words, or null.
  String? error;

  bool get available => gateway.available;
  String? get me => gateway.me;

  DateTime get _since => weekStartOf(dayOnly(timeNow())).minusDays(7 * (weeksShown - 1));

  Future<void> refresh() async {
    if (!gateway.available) {
      circles = const [];
      loaded = true;
      notifyListeners();
      return;
    }
    loading = true;
    notifyListeners();
    try {
      final list = await gateway.circles().timeout(const Duration(seconds: 15));
      for (final c in list) {
        members[c.id] = await gateway.members(c.id);
        updates[c.id] = await gateway.updates(c.id, _since);
      }
      circles = list;
      error = null;
    } catch (e) {
      error = friendly(e);
    } finally {
      loading = false;
      loaded = true;
      notifyListeners();
    }
  }

  /// Creates a circle (or a partner pact of two) and returns it with its
  /// invite code, or throws a plain message.
  Future<Circle> create(String name, String kind, String displayName) async {
    try {
      final c = await gateway.create(name, kind, displayName);
      await refresh();
      return c;
    } catch (e) {
      throw friendly(e);
    }
  }

  Future<Circle> join(String code, String displayName) async {
    try {
      final c = await gateway.join(code, displayName);
      await refresh();
      return c;
    } catch (e) {
      throw friendly(e);
    }
  }

  Future<void> share(String circleId, DateTime week, Map<String, dynamic> body) async {
    try {
      await gateway.share(circleId, weekStartOf(week), body);
      await refresh();
    } catch (e) {
      throw friendly(e);
    }
  }

  Future<void> leave(String circleId) async {
    try {
      await gateway.leave(circleId);
      members.remove(circleId);
      updates.remove(circleId);
      await refresh();
    } catch (e) {
      throw friendly(e);
    }
  }

  /// [userId]'s update for the week of [week] in [circleId], or null.
  CircleUpdate? updateOf(String circleId, String userId, DateTime week) => (updates[circleId] ?? const [])
      .where((u) => u.userId == userId && u.week == weekStartOf(week))
      .firstOrNull;

  /// Others' updates this week you haven't shared back to yet.
  int waitingOn(DateTime week) {
    var n = 0;
    for (final c in circles) {
      final mine = me == null ? null : updateOf(c.id, me!, week);
      if (mine != null) continue;
      n += (updates[c.id] ?? const []).where((u) => u.userId != me && u.week == weekStartOf(week)).length;
    }
    return n;
  }

  /// Signed out: forget everything shown.
  void clear() {
    circles = const [];
    members.clear();
    updates.clear();
    loaded = false;
    error = null;
    notifyListeners();
  }

  static String friendly(Object e) {
    final s = '$e'.toLowerCase();
    if (s.contains('full')) return 'That circle is full.';
    if (s.contains('no circle')) return 'No circle with that code — check it and try again.';
    if (s.contains('account') || s.contains('not signed')) return 'Sign in to share with others.';
    if (s.contains('timeout') || s.contains('socket') || s.contains('network') || s.contains('failed host')) {
      return 'Couldn\'t reach ONO\'s server. Check your connection and try again.';
    }
    return 'Something went wrong. Try again in a minute.';
  }
}
