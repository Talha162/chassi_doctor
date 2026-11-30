import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/saved_setup.dart';

/// Session names for the Setup Log, agreed with Alan (27 Nov 2026). The
/// driver can also type their own ("Other"), e.g. Heat 3.
class SessionNames {
  SessionNames._();

  static const oval = ['Practice', 'Heat 1', 'Heat 2', 'Final', 'Test day'];
  static const circuit = ['Practice', 'Qualifying', 'Race 1', 'Race 2', 'Test day'];

  static List<String> forTrackType(String? trackType) =>
      (trackType ?? '').trim().toLowerCase() == 'oval' ? oval : circuit;
}

/// The member's current race event, shared with the website through
/// `get_my_current_event` / `save_my_current_event`.
class CurrentEvent {
  const CurrentEvent({
    required this.eventDate,
    this.eventName,
    this.trackName,
    this.session,
    this.updatedAt,
  });

  final String? eventName;
  final String? trackName;

  /// The event's day (date only).
  final DateTime eventDate;
  final String? session;
  final DateTime? updatedAt;

  static CurrentEvent? fromJson(Object? json) {
    if (json is! Map) return null;
    final date = DateTime.tryParse('${json['event_date']}');
    if (date == null) return null;
    String? text(Object? v) {
      final s = v?.toString().trim();
      return (s == null || s.isEmpty) ? null : s;
    }

    return CurrentEvent(
      eventName: text(json['event_name']),
      trackName: text(json['track_name']),
      eventDate: DateTime(date.year, date.month, date.day),
      session: text(json['session']),
      updatedAt: DateTime.tryParse('${json['updated_at']}')?.toLocal(),
    );
  }

  static DateTime _today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  /// Events roll over after two days: offered while the date is today or
  /// yesterday (Alan, 26 Nov 2026).
  bool get isCurrent {
    final days = _today().difference(eventDate).inDays;
    return days == 0 || days == 1;
  }

  /// "Club meeting · Mendips Raceway"
  String get title {
    final parts = [?eventName, ?trackName];
    return parts.isEmpty ? 'Race event' : parts.join(' · ');
  }

  /// "Today", "Yesterday" or the weekday, e.g. "Saturday".
  String get dayLabel {
    final days = _today().difference(eventDate).inDays;
    if (days == 0) return 'Today';
    if (days == 1) return 'Yesterday';
    const names = [
      'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday',
    ];
    return names[eventDate.weekday - 1];
  }

  String get isoDate =>
      '${eventDate.year.toString().padLeft(4, '0')}-'
      '${eventDate.month.toString().padLeft(2, '0')}-'
      '${eventDate.day.toString().padLeft(2, '0')}';
}

/// Car, driver and event shared between the app and the website, so a member
/// types them once (Alan's "Setup log: shared car, driver and event" brief).
class AccountService {
  AccountService._();
  static final AccountService instance = AccountService._();

  SupabaseClient get _client => Supabase.instance.client;

  static const setupLogTool = 'setup-record';
  static const _setupColumns =
      'id, tool, state_key, name, track_name, event_date, notes, data, source, created_at, updated_at';

  /// Null until loaded, or when the member has no event yet.
  final ValueNotifier<CurrentEvent?> currentEvent = ValueNotifier(null);

  Future<CurrentEvent?> loadCurrentEvent() async {
    if (_client.auth.currentUser == null) return null;
    try {
      final res = await _client.rpc('get_my_current_event');
      currentEvent.value = CurrentEvent.fromJson(res);
    } catch (e) {
      debugPrint('[ACCOUNT] current event could not be loaded: $e');
    }
    return currentEvent.value;
  }

  Future<CurrentEvent?> saveCurrentEvent({
    String? eventName,
    String? trackName,
    required DateTime eventDate,
    String? session,
  }) async {
    final date = DateTime(eventDate.year, eventDate.month, eventDate.day);
    final res = await _client.rpc(
      'save_my_current_event',
      params: {
        'event_name': eventName,
        'track_name': trackName,
        'event_date': CurrentEvent(eventDate: date).isoDate,
        'session': session,
      },
    );
    currentEvent.value = CurrentEvent.fromJson(res);
    return currentEvent.value;
  }

  /// The newest Setup Log saved for [event]'s day, if any.
  Future<SavedSetup?> setupLogFor(CurrentEvent event) async {
    final res = await _client
        .from('saved_setups')
        .select(_setupColumns)
        .eq('tool', setupLogTool)
        .eq('event_date', event.isoDate)
        .order('updated_at', ascending: false)
        .limit(1)
        .maybeSingle();
    return res == null ? null : SavedSetup.fromJson(res);
  }

  /// The tip most recently kept in a Setup Log's `advice` list.
  static String? lastTip(SavedSetup? log) {
    final advice = log?.data['advice'];
    if (advice is! List || advice.isEmpty) return null;
    final last = advice.last;
    if (last is! Map) return null;
    final tip = last['tip'];
    return tip is Map ? tip['adjustment']?.toString() : null;
  }

  /// Keeps a tip the driver chose in Setup Help in the current event's Setup
  /// Log, as one new entry of `data.advice` (earlier entries are never
  /// changed), so the next session can ask whether it helped.
  ///
  /// The entry's format is the one agreed with Alan: askedAt, stage, symptom,
  /// car {trackType, surface, engine, aerofoils, weather, drive} and tip
  /// {rank, adjustment, reason, setupLevel, priority, area}.
  Future<SavedSetup> addAdviceToSetupLog({
    required CurrentEvent event,
    required Map<String, dynamic> entry,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) throw const AuthException('Please log in again.');

    // The session the tip was picked in, so the log can show it against that
    // session and ask about it in the next one.
    entry = {
      'askedAt': entry['askedAt'],
      if (event.session != null) 'session': event.session,
      ...entry,
    };

    final log = await setupLogFor(event);
    if (log != null) {
      final data = Map<String, dynamic>.from(log.data);
      data['advice'] = [...adviceOf(data), entry];
      final res = await _client
          .from('saved_setups')
          .update({'data': data})
          .eq('id', log.id)
          .select(_setupColumns)
          .single();
      return SavedSetup.fromJson(res);
    }

    // No Setup Log saved for this event yet: start one that holds the tip.
    // The figures join it when the driver saves the Setup Log.
    final res = await _client
        .from('saved_setups')
        .insert({
          'user_id': userId,
          'tool': setupLogTool,
          'state_key': 'chassis-doctor:setup-record:v1',
          'name': [event.eventName ?? 'Setup Log', ?event.session].join(' · '),
          'track_name': event.trackName,
          'event_date': event.isoDate,
          'data': {
            'advice': [entry],
          },
          'source': 'app',
        })
        .select(_setupColumns)
        .single();
    return SavedSetup.fromJson(res);
  }

  static List<Map<String, dynamic>> adviceOf(Map<String, dynamic>? data) {
    final advice = data?['advice'];
    if (advice is! List) return [];
    return advice
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  /// Joins two advice lists without losing or repeating an entry.
  static List<Map<String, dynamic>> mergeAdvice(
    List<Map<String, dynamic>> a,
    List<Map<String, dynamic>> b,
  ) {
    String key(Map<String, dynamic> e) {
      final tip = e['tip'];
      return '${e['askedAt']}|${tip is Map ? tip['adjustment'] : ''}';
    }

    final seen = <String>{};
    final out = <Map<String, dynamic>>[];
    for (final e in [...a, ...b]) {
      if (seen.add(key(e))) out.add(e);
    }
    out.sort((x, y) => '${x['askedAt']}'.compareTo('${y['askedAt']}'));
    return out;
  }

  /// The signed-in session for the website pages inside the app, so they can
  /// read My car and Current event from Supabase themselves.
  ///
  /// The page gets a fresh access token (at least 20 minutes left) but not
  /// the app's refresh token: Supabase rotates refresh tokens, and two
  /// clients refreshing the same one would sign the app out. The app hands
  /// the page a new token every time it opens one.
  Future<Map<String, dynamic>?> sessionForWebPage() async {
    var session = _client.auth.currentSession;
    if (session == null) return null;
    final expiresAt = session.expiresAt;
    final left = expiresAt == null
        ? Duration.zero
        : DateTime.fromMillisecondsSinceEpoch(expiresAt * 1000)
            .difference(DateTime.now());
    if (left < const Duration(minutes: 20)) {
      try {
        session = (await _client.auth.refreshSession()).session ?? session;
      } catch (e) {
        debugPrint('[ACCOUNT] session refresh failed: $e');
      }
    }
    final json = Map<String, dynamic>.from(session!.toJson());
    json['refresh_token'] = 'app-managed';
    return json;
  }
}
