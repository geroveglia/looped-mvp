import 'package:flutter_test/flutter_test.dart';
import 'package:looped_app/models/leaderboard_model.dart';
import 'package:looped_app/models/solo_session.dart';

void main() {
  group('LeaderboardEntry.fromJson', () {
    test('reads the /events/:id/leaderboard shape', () {
      final entry = LeaderboardEntry.fromJson({
        'user_id': 'u1',
        'username': 'gero',
        'avatar_url': '/uploads/a.jpg',
        'points': 4200,
        'rank': 'pistero',
      });

      expect(entry.userId, 'u1');
      expect(entry.username, 'gero');
      expect(entry.avatarUrl, '/uploads/a.jpg');
      expect(entry.points, 4200);
      expect(entry.rank, 'pistero');
    });

    test('reads the aggregation shape (_id / totalPoints)', () {
      // The global and monthly leaderboards come out of a $group stage, so the
      // field names differ from the per-event endpoint. Both must parse.
      final entry = LeaderboardEntry.fromJson({
        '_id': 'u2',
        'username': 'nico',
        'totalPoints': 999,
      });

      expect(entry.userId, 'u2');
      expect(entry.points, 999);
    });

    test('coerces a numeric _id to a String', () {
      // Mongo ids arrive as strings, but aggregations can group by other keys.
      final entry = LeaderboardEntry.fromJson({'_id': 42, 'points': 1});
      expect(entry.userId, '42');
    });

    test('truncates a fractional point total', () {
      // $avg and multiplier maths can yield a double.
      final entry = LeaderboardEntry.fromJson({'points': 1234.7});
      expect(entry.points, 1234);
    });

    test('falls back for every missing field', () {
      final entry = LeaderboardEntry.fromJson({});
      expect(entry.userId, '');
      expect(entry.username, 'Anonymous');
      expect(entry.avatarUrl, isNull);
      expect(entry.points, 0);
      expect(entry.rank, 'ghost');
    });
  });

  group('LeaderboardResponse.fromJson', () {
    test('parses a full payload', () {
      final res = LeaderboardResponse.fromJson({
        'event_id': 'e1',
        'leaderboard': [
          {'user_id': 'u1', 'username': 'a', 'points': 10},
          {'user_id': 'u2', 'username': 'b', 'points': 5},
        ],
        'my_position': {'rank': 2, 'points': 5},
      });

      expect(res.eventId, 'e1');
      expect(res.leaderboard, hasLength(2));
      expect(res.leaderboard.first.username, 'a');
      expect(res.myPosition.rank, 2);
      expect(res.myPosition.points, 5);
    });

    test('yields an empty board and a zeroed position when fields are absent', () {
      // What the UI gets before anyone has scored in an event.
      final res = LeaderboardResponse.fromJson({});
      expect(res.eventId, '');
      expect(res.leaderboard, isEmpty);
      expect(res.myPosition.rank, 0);
      expect(res.myPosition.points, 0);
    });

    test('handles a null leaderboard key', () {
      final res = LeaderboardResponse.fromJson({
        'event_id': 'e1',
        'leaderboard': null,
        'my_position': null,
      });
      expect(res.leaderboard, isEmpty);
      expect(res.myPosition.rank, 0);
    });
  });

  group('SoloSession', () {
    final json = {
      '_id': 's1',
      'user_id': 'u1',
      'started_at': '2026-08-19T20:00:00.000Z',
      'ended_at': '2026-08-19T20:45:00.000Z',
      'duration_seconds': 2700,
      'points': 1500,
      'avg_intensity': 0.82,
      'created_at': '2026-08-19T20:45:01.000Z',
    };

    test('parses a completed session', () {
      final s = SoloSession.fromJson(json);

      expect(s.id, 's1');
      expect(s.userId, 'u1');
      expect(s.startedAt.toUtc(), DateTime.utc(2026, 8, 19, 20, 0, 0));
      expect(s.endedAt!.toUtc(), DateTime.utc(2026, 8, 19, 20, 45, 0));
      expect(s.durationSeconds, 2700);
      expect(s.points, 1500);
      expect(s.avgIntensity, closeTo(0.82, 1e-9));
    });

    test('parses a session still in progress', () {
      final s = SoloSession.fromJson({
        'user_id': 'u1',
        'started_at': '2026-08-19T20:00:00.000Z',
        'created_at': '2026-08-19T20:00:00.000Z',
      });

      expect(s.id, isNull);
      expect(s.endedAt, isNull);
      expect(s.durationSeconds, isNull);
      expect(s.points, 0);
      expect(s.avgIntensity, isNull);
    });

    test('widens an integral avg_intensity to double', () {
      // Mongo stores a whole number as an int; ?.toDouble() must cope.
      final s = SoloSession.fromJson({
        'user_id': 'u1',
        'started_at': '2026-08-19T20:00:00.000Z',
        'created_at': '2026-08-19T20:00:00.000Z',
        'avg_intensity': 1,
      });
      expect(s.avgIntensity, 1.0);
    });

    test('survives a toJson/fromJson round trip', () {
      // This pair is what backs offline session queueing, so a lossy round
      // trip means silently corrupted sessions once connectivity returns.
      final original = SoloSession.fromJson(json);
      final restored = SoloSession.fromJson(original.toJson());

      expect(restored.id, original.id);
      expect(restored.userId, original.userId);
      expect(restored.startedAt, original.startedAt);
      expect(restored.endedAt, original.endedAt);
      expect(restored.durationSeconds, original.durationSeconds);
      expect(restored.points, original.points);
      expect(restored.avgIntensity, original.avgIntensity);
      expect(restored.createdAt, original.createdAt);
    });

    test('omits _id from toJson for an unsaved session', () {
      final s = SoloSession(
        userId: 'u1',
        startedAt: DateTime.utc(2026, 8, 19, 20),
        createdAt: DateTime.utc(2026, 8, 19, 20),
      );
      expect(s.toJson().containsKey('_id'), isFalse);
    });
  });
}
