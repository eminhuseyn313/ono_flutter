import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/personal_system.dart';

/// An accountability partner (two people) or a circle (up to eight) who
/// share a weekly update. Lives in Supabase (`circles`, `circle_members`,
/// `circle_updates`, migration 20261223120000_circles.sql); only what a
/// person chooses to share reaches the others.
class Circle {
  final String id;
  final String name;

  /// partner (two people) or circle (up to [maxCircle]).
  final String kind;
  final String code;
  const Circle({required this.id, required this.name, required this.kind, required this.code});

  bool get isPartner => kind == 'partner';
  int get capacity => isPartner ? 2 : maxCircle;

  static const maxCircle = 8;

  factory Circle.fromJson(Map m) => Circle(
        id: '${m['id']}',
        name: '${m['name'] ?? ''}',
        kind: '${m['kind'] ?? 'circle'}',
        code: '${m['invite_code'] ?? ''}',
      );
}

class CircleMember {
  final String userId;
  final String name;
  const CircleMember(this.userId, this.name);
}

/// One person's shared week: see [CircleUpdate.lines] for the words.
class CircleUpdate {
  final String circleId;
  final String userId;
  final DateTime week;
  final Map<String, dynamic> body;
  final DateTime at;
  const CircleUpdate({
    required this.circleId,
    required this.userId,
    required this.week,
    required this.body,
    required this.at,
  });

  /// The update in plain lines, as the sharer saw it before sharing.
  static List<String> lines(Map<String, dynamic> b) {
    int? n(String k) => (b[k] as num?)?.toInt();
    String s(String k) => '${b[k] ?? ''}'.trim();
    return [
      if (n('days') != null && n('days')! > 0) 'Daily plan held ${n('held') ?? 0} of ${n('days')} days',
      if ((n('hard') ?? 0) > 0) '${n('hard')} hard ${n('hard') == 1 ? 'day' : 'days'}',
      if ((n('three_set') ?? 0) > 0) 'Week\'s three: ${n('three_done') ?? 0} of ${n('three_set')} done',
      if (s('commitment').isNotEmpty)
        'Commitment: ${s('commitment')}${s('kept').isEmpty ? '' : ' — ${keptWords[s('kept')] ?? s('kept')}'}',
      if (s('win').isNotEmpty) 'A win: ${s('win')}',
      if (s('note').isNotEmpty) s('note'),
    ];
  }

  static const keptWords = {'kept': 'kept', 'partly': 'partly', 'missed': 'missed'};
}

abstract class CircleGateway {
  /// False without an account (the offline build): sharing needs one.
  bool get available;

  /// The signed-in person's id, or null.
  String? get me;

  Future<List<Circle>> circles();
  Future<Circle> create(String name, String kind, String displayName);
  Future<Circle> join(String code, String displayName);
  Future<List<CircleMember>> members(String circleId);
  Future<List<CircleUpdate>> updates(String circleId, DateTime since);

  /// Shares (or replaces) the signed-in person's update for [week].
  Future<void> share(String circleId, DateTime week, Map<String, dynamic> body);
  Future<void> leave(String circleId);
}

/// The offline build: no account, so nothing can be shared.
class OfflineCircleGateway implements CircleGateway {
  const OfflineCircleGateway();
  @override
  bool get available => false;
  @override
  String? get me => null;
  @override
  Future<List<Circle>> circles() async => const [];
  Never _no() => throw StateError('Sharing needs an account');
  @override
  Future<Circle> create(String name, String kind, String displayName) async => _no();
  @override
  Future<Circle> join(String code, String displayName) async => _no();
  @override
  Future<List<CircleMember>> members(String circleId) async => const [];
  @override
  Future<List<CircleUpdate>> updates(String circleId, DateTime since) async => const [];
  @override
  Future<void> share(String circleId, DateTime week, Map<String, dynamic> body) async => _no();
  @override
  Future<void> leave(String circleId) async {}
}

class SupabaseCircleGateway implements CircleGateway {
  final SupabaseClient _client;
  SupabaseCircleGateway(this._client);

  @override
  bool get available => _client.auth.currentUser != null;
  @override
  String? get me => _client.auth.currentUser?.id;

  Circle _row(dynamic r) => Circle.fromJson((r is List ? r.first : r) as Map);

  @override
  Future<List<Circle>> circles() async {
    if (me == null) return const [];
    final rows = await _client.from('circles').select('id, name, kind, invite_code').order('created_at');
    return [for (final r in rows) Circle.fromJson(r)];
  }

  @override
  Future<Circle> create(String name, String kind, String displayName) async => _row(await _client
      .rpc('create_circle', params: {'p_name': name, 'p_kind': kind, 'p_display_name': displayName}));

  @override
  Future<Circle> join(String code, String displayName) async =>
      _row(await _client.rpc('join_circle', params: {'p_code': code, 'p_display_name': displayName}));

  @override
  Future<List<CircleMember>> members(String circleId) async {
    final rows = await _client
        .from('circle_members')
        .select('user_id, display_name')
        .eq('circle_id', circleId)
        .order('joined_at');
    return [for (final r in rows) CircleMember('${r['user_id']}', '${r['display_name']}')];
  }

  @override
  Future<List<CircleUpdate>> updates(String circleId, DateTime since) async {
    final rows = await _client
        .from('circle_updates')
        .select('circle_id, user_id, week, body, created_at')
        .eq('circle_id', circleId)
        .gte('week', dateKey(since))
        .order('week', ascending: false);
    return [
      for (final r in rows)
        CircleUpdate(
          circleId: '${r['circle_id']}',
          userId: '${r['user_id']}',
          week: DateTime.parse('${r['week']}'),
          body: Map<String, dynamic>.from(r['body'] as Map),
          at: DateTime.tryParse('${r['created_at']}') ?? DateTime.parse('${r['week']}'),
        )
    ];
  }

  @override
  Future<void> share(String circleId, DateTime week, Map<String, dynamic> body) async {
    final uid = me;
    if (uid == null) throw StateError('Not signed in');
    await _client.from('circle_updates').upsert({
      'circle_id': circleId,
      'user_id': uid,
      'week': dateKey(week),
      'body': body,
    }, onConflict: 'circle_id,user_id,week');
  }

  @override
  Future<void> leave(String circleId) async {
    final uid = me;
    if (uid == null) return;
    await _client.from('circle_members').delete().eq('circle_id', circleId).eq('user_id', uid);
  }
}

/// The server's rules in memory, for tests and previews: several
/// [MemoryCircleGateway]s (one per person) share one [MemoryCircleServer].
class MemoryCircleServer {
  final circles = <String, Circle>{};
  final members = <String, List<CircleMember>>{};
  final updates = <CircleUpdate>[];
  final _rnd = Random(3);
  var _n = 0;

  String _code() => List.generate(8, (_) => 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'[_rnd.nextInt(32)]).join();
  String nextId() => 'c${_n++}';
}

class MemoryCircleGateway implements CircleGateway {
  final MemoryCircleServer server;
  final String userId;
  MemoryCircleGateway(this.server, this.userId);

  @override
  bool get available => true;
  @override
  String? get me => userId;

  bool _member(String c) => (server.members[c] ?? const []).any((m) => m.userId == userId);

  @override
  Future<List<Circle>> circles() async => [for (final c in server.circles.values) if (_member(c.id)) c];

  @override
  Future<Circle> create(String name, String kind, String displayName) async {
    final c = Circle(id: server.nextId(), name: name.trim(), kind: kind, code: server._code());
    server.circles[c.id] = c;
    server.members[c.id] = [CircleMember(userId, displayName.trim())];
    return c;
  }

  @override
  Future<Circle> join(String code, String displayName) async {
    final c = server.circles.values.where((c) => c.code == code.trim().toUpperCase()).firstOrNull;
    if (c == null) throw StateError('no circle with that code');
    if (_member(c.id)) return c;
    if (server.members[c.id]!.length >= c.capacity) throw StateError('that circle is full');
    server.members[c.id]!.add(CircleMember(userId, displayName.trim()));
    return c;
  }

  @override
  Future<List<CircleMember>> members(String circleId) async =>
      _member(circleId) ? List.of(server.members[circleId]!) : const [];

  @override
  Future<List<CircleUpdate>> updates(String circleId, DateTime since) async => _member(circleId)
      ? [
          for (final u in server.updates.reversed)
            if (u.circleId == circleId && !u.week.isBefore(since)) u
        ]
      : const [];

  @override
  Future<void> share(String circleId, DateTime week, Map<String, dynamic> body) async {
    if (!_member(circleId)) throw StateError('not a member');
    server.updates.removeWhere((u) => u.circleId == circleId && u.userId == userId && u.week == week);
    server.updates.add(CircleUpdate(circleId: circleId, userId: userId, week: week, body: body, at: week));
  }

  @override
  Future<void> leave(String circleId) async {
    server.members[circleId]?.removeWhere((m) => m.userId == userId);
    server.updates.removeWhere((u) => u.circleId == circleId && u.userId == userId);
    if (server.members[circleId]?.isEmpty ?? false) {
      server.members.remove(circleId);
      server.circles.remove(circleId);
    }
  }
}
