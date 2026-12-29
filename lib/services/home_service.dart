import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'account_service.dart';

/// "Dampers · 2 of 3" on the Start Learning button.
class CourseInProgress {
  const CourseInProgress({
    required this.courseTitle,
    required this.lesson,
    required this.total,
    required this.fraction,
  });

  final String courseTitle;
  final int lesson;
  final int total;

  /// 0 to 1, for the gold bar along the bottom of the picture.
  final double fraction;

  String get label => '$courseTitle · $lesson of $total';
}

/// The get-started steps (Alan's brief, 29 Dec 2026). Worked out from the
/// member's own data, so a step ticks off wherever in the app it was done.
class GetStartedSteps {
  const GetStartedSteps({
    required this.car,
    required this.photo,
    required this.session,
  });

  final bool car;
  final bool photo;
  final bool session;

  bool get allDone => car && photo && session;

  /// 0, 1 or 2 for the next unfinished step; null when all are done.
  int? get next => !car
      ? 0
      : !photo
          ? 1
          : !session
              ? 2
              : null;
}

/// Data for the redesigned home screen: the car photo, the lap-time preview
/// on the Setup Log button and the course in progress.
class HomeService {
  HomeService._();
  static final HomeService instance = HomeService._();

  SupabaseClient get _client => Supabase.instance.client;

  /// Kept in the account (auth user metadata), so it shows on every device
  /// the member signs in on.
  static const _photoKey = 'car_photo_url';
  static const _bucket = 'user-avatars';

  /// "Skip for now" on the get-started screen lasts for this launch only, and
  /// the screen opens at most once per launch.
  bool getStartedSeenThisLaunch = false;

  final ValueNotifier<String?> carPhotoUrl = ValueNotifier(null);

  String? _photoFromAccount() {
    final v = _client.auth.currentUser?.userMetadata?[_photoKey];
    return v is String && v.isNotEmpty ? v : null;
  }

  void loadCarPhoto() => carPhotoUrl.value = _photoFromAccount();

  /// Opens the camera or the photo library and saves the chosen photo to the
  /// account. Any size is accepted; a display copy (at most 1600 px) is kept.
  /// Returns false when the member cancels.
  Future<bool> pickCarPhoto(ImageSource source) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) throw const AuthException('Please log in again.');

    final picked = await ImagePicker().pickImage(
      source: source,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 85,
      requestFullMetadata: false,
    );
    if (picked == null) return false;

    final path = 'cars/$userId-${DateTime.now().millisecondsSinceEpoch}.jpg';
    await _client.storage.from(_bucket).upload(
          path,
          File(picked.path),
          fileOptions: const FileOptions(
            upsert: true,
            contentType: 'image/jpeg',
          ),
        );
    final url = _client.storage.from(_bucket).getPublicUrl(path);
    await _client.auth.updateUser(UserAttributes(data: {_photoKey: url}));
    carPhotoUrl.value = url;
    return true;
  }

  Future<List<Map<String, dynamic>>> _setupLogs() async {
    final res = await _client
        .from('saved_setups')
        .select('data, created_at')
        .eq('tool', AccountService.setupLogTool)
        .order('created_at', ascending: true)
        .limit(200);
    return (res as List).whereType<Map>().map(Map<String, dynamic>.from).toList();
  }

  static double? _seconds(Object? v) {
    if (v is num) return v > 0 ? v.toDouble() : null;
    if (v is String) {
      final d = double.tryParse(v.trim());
      return d != null && d > 0 ? d : null;
    }
    return null;
  }

  /// Every session in a saved Setup Log: the saved ones, then the one being
  /// filled in.
  static List<Map<String, dynamic>> _sessionsOf(Object? data) {
    if (data is! Map) return const [];
    final history = data['history'];
    return [
      if (history is List) ...history.whereType<Map>().map(Map<String, dynamic>.from),
      if (data['current'] is Map) Map<String, dynamic>.from(data['current'] as Map),
    ];
  }

  /// Best lap of each session, oldest first, for the last [count] sessions
  /// that have one. The same session saved in two logs counts once.
  Future<List<double>> recentBestLaps({int count = 6}) async {
    try {
      final seen = <String>{};
      final laps = <double>[];
      for (final row in await _setupLogs()) {
        for (final s in _sessionsOf(row['data'])) {
          final result = s['result'];
          final best = result is Map ? _seconds(result['best']) : null;
          if (best == null) continue;
          final meta = s['meta'] is Map ? s['meta'] as Map : const {};
          final key = '${meta['date']}|${meta['event']}|${meta['session']}|$best';
          if (seen.add(key)) laps.add(best);
        }
      }
      return laps.length > count ? laps.sublist(laps.length - count) : laps;
    } catch (e) {
      debugPrint('[HOME] lap times could not be loaded: $e');
      return const [];
    }
  }

  /// A Setup Log saved from the Setup Log page (not only a kept tip).
  Future<bool> hasLoggedSession() async {
    try {
      return (await _setupLogs()).any((r) {
        final data = r['data'];
        return data is Map && (data['current'] is Map || data['history'] is List);
      });
    } catch (_) {
      return false;
    }
  }

  /// The course with the lesson watched most recently.
  Future<CourseInProgress?> courseInProgress() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return null;
    try {
      final last = await _client
          .from('video_progress')
          .select('video_id')
          .eq('user_id', userId)
          .order('updated_at', ascending: false)
          .limit(1)
          .maybeSingle();
      if (last == null) return null;
      final video = await _client
          .from('module_videos')
          .select('id, module_id')
          .eq('id', last['video_id'])
          .maybeSingle();
      if (video == null) return null;
      final module = await _client
          .from('course_modules')
          .select('course_id')
          .eq('id', video['module_id'])
          .maybeSingle();
      if (module == null) return null;
      final courseId = module['course_id'];
      final course = await _client
          .from('courses')
          .select('title')
          .eq('id', courseId)
          .maybeSingle();
      if (course == null) return null;

      final modules = await _client
          .from('course_modules')
          .select('id, order_index, module_videos(id, order_index)')
          .eq('course_id', courseId)
          .order('order_index', ascending: true);
      final ids = <String>[];
      for (final m in (modules as List).whereType<Map>()) {
        final videos = (m['module_videos'] as List? ?? const [])
            .whereType<Map>()
            .toList()
          ..sort((a, b) => ((a['order_index'] as num?) ?? 0)
              .compareTo((b['order_index'] as num?) ?? 0));
        ids.addAll(videos.map((v) => '${v['id']}'));
      }
      if (ids.isEmpty) return null;
      final position = ids.indexOf('${video['id']}');

      final summary = await _client
          .from('course_progress_summary')
          .select('progress_percentage')
          .eq('user_id', userId)
          .eq('course_id', courseId)
          .maybeSingle();
      final pct = (summary?['progress_percentage'] as num?)?.toDouble() ?? 0;

      return CourseInProgress(
        courseTitle: '${course['title']}',
        lesson: position < 0 ? 1 : position + 1,
        total: ids.length,
        fraction: (pct / 100).clamp(0, 1).toDouble(),
      );
    } catch (e) {
      debugPrint('[HOME] course progress could not be loaded: $e');
      return null;
    }
  }

  Future<GetStartedSteps> steps({required bool carSet}) async {
    loadCarPhoto();
    return GetStartedSteps(
      car: carSet,
      photo: carPhotoUrl.value != null,
      session: await hasLoggedSession(),
    );
  }
}
