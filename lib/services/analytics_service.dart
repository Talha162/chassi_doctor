import 'dart:async';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

/// Firebase Analytics and Crashlytics in one place.
///
/// Anonymous by design (agreed with Alan, 1 Dec 2026): no user id, email or
/// name is sent, and no advertising id is collected. Nothing is collected in
/// debug builds, so testing never mixes with real members' numbers.
///
/// Event and parameter names follow Firebase's rules: letters, digits and
/// underscores, starting with a letter, up to 40 characters; text values are
/// cut to 100 characters.
class Analytics {
  Analytics._();

  static FirebaseAnalytics get _fa => FirebaseAnalytics.instance;

  /// Screen views for every named route (GetX pages and Get.to screens).
  static final NavigatorObserver observer = FirebaseAnalyticsObserver(
    analytics: FirebaseAnalytics.instance,
    nameExtractor: (settings) {
      final name = settings.name;
      if (name == null || name.isEmpty || name == '/') return null;
      return name.startsWith('/') ? name.substring(1) : name;
    },
  );

  /// Call once, right after Firebase.initializeApp.
  static Future<void> init() async {
    const collect = !kDebugMode;
    try {
      await _fa.setAnalyticsCollectionEnabled(collect);
      await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(collect);
    } catch (e) {
      debugPrint('[ANALYTICS] init failed: $e');
    }

    // Flutter framework errors (build, layout, paint) and uncaught async
    // errors both go to Crashlytics.
    FlutterError.onError = (details) {
      FlutterError.presentError(details);
      FirebaseCrashlytics.instance.recordFlutterFatalError(details);
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
      return true;
    };
  }

  /// Lets RevenueCat send trial and subscription events to the same
  /// Analytics, so trials can be matched to what members did in the app.
  static Future<void> linkRevenueCat() async {
    try {
      final id = await _fa.appInstanceId;
      if (id != null) await Purchases.setFirebaseAppInstanceId(id);
    } catch (e) {
      debugPrint('[ANALYTICS] RevenueCat link skipped: $e');
    }
  }

  /// Logs [name] with [params]. Null params are dropped, text is trimmed to
  /// Firebase's limit, and bools become 'yes' / 'no'.
  static void log(String name, [Map<String, Object?> params = const {}]) {
    final clean = <String, Object>{};
    params.forEach((k, v) {
      if (v == null) return;
      if (v is num) {
        clean[k] = v;
      } else if (v is bool) {
        clean[k] = v ? 'yes' : 'no';
      } else {
        final s = v.toString().trim();
        if (s.isNotEmpty) clean[k] = s.length > 100 ? s.substring(0, 100) : s;
      }
    });
    unawaited(
      _fa
          .logEvent(name: name, parameters: clean.isEmpty ? null : clean)
          .catchError((Object e) => debugPrint('[ANALYTICS] $name: $e')),
    );
  }

  /// Car setup as user properties, so every report can be split by it.
  static void setCar({
    String? trackType,
    String? surface,
    String? engine,
    String? drive,
  }) {
    void prop(String name, String? value) => unawaited(
      _fa
          .setUserProperty(name: name, value: value)
          .catchError((Object e) => debugPrint('[ANALYTICS] $name: $e')),
    );
    prop('track_type', trackType);
    prop('surface', surface);
    prop('engine', engine);
    prop('drive', drive);
  }

  /// Records a handled error in Crashlytics without crashing.
  static void recordError(Object error, StackTrace? stack, {String? reason}) {
    unawaited(
      FirebaseCrashlytics.instance
          .recordError(error, stack, reason: reason)
          .catchError((Object _) {}),
    );
  }
}
