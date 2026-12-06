// Walks the signed-out start (splash → welcome → sign-up / log-in), then the
// trial paywall with one free Setup Help go. Prints `SHOT:<name>` at each
// step for scripts/screenshot_tour.sh-style capture. Dev tool only.
//
//   --dart-define=TOUR_EMAIL=... --dart-define=TOUR_PASSWORD=...

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:integration_test/integration_test.dart';
import 'package:motorsport/config/routes/routes.dart';
import 'package:motorsport/main.dart' as app;
import 'package:motorsport/services/access_policy.dart';
import 'package:motorsport/view/screens/subscriptions/paywall_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _email = String.fromEnvironment('TOUR_EMAIL');
const _password = String.fromEnvironment('TOUR_PASSWORD');

Future<void> _wait(WidgetTester t, int ms) async {
  final end = DateTime.now().add(Duration(milliseconds: ms));
  while (DateTime.now().isBefore(end)) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _shot(WidgetTester t, String name, {int settle = 1500}) async {
  await _wait(t, settle);
  // ignore: avoid_print
  print('SHOT:$name');
  await _wait(t, 1200);
}

void _check(bool ok, String what) {
  // ignore: avoid_print
  print('CHECK:${ok ? 'PASS' : 'FAIL'} $what');
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('welcome flow', (t) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('push_notifications_enabled', false);

    await app.main();
    await _wait(t, 3000);
    final auth = Supabase.instance.client.auth;
    if (auth.currentSession != null) {
      await auth.signOut();
      await _wait(t, 2000);
    }

    // 1. Splash, then the welcome screen by itself.
    Get.offAllNamed(AppLinks.splash_screen);
    await _shot(t, '01_splash', settle: 700);
    await _wait(t, 1500);
    _check(Get.currentRoute == AppLinks.welcome, 'splash → welcome when signed out');
    await _shot(t, '02_welcome');
    await t.drag(find.byType(SingleChildScrollView).first, const Offset(0, -400));
    await _shot(t, '03_welcome_bottom');

    // 2. Free-trial button → sign-up, back → welcome.
    await t.tap(find.text('Start 3-day free trial'));
    await _wait(t, 1200);
    _check(Get.currentRoute == AppLinks.signUp, 'trial button → sign-up');
    await _shot(t, '04_sign_up');
    Get.back();
    await _wait(t, 1200);
    _check(Get.currentRoute == AppLinks.welcome, 'back from sign-up → welcome');

    // 3. "I already have an account" → log-in.
    await t.tap(find.text('I already have an account'));
    await _wait(t, 1200);
    _check(Get.currentRoute == AppLinks.login, 'account button → log-in');
    await _shot(t, '05_login');

    if (_email.isEmpty) return;

    // 4. Sign in → into the app.
    await auth.signInWithPassword(email: _email, password: _password);
    await _wait(t, 6000);
    _check(Get.currentRoute == AppLinks.bottomNavBar, 'sign-in → app');
    await _shot(t, '06_signed_in');

    // 5. Trial paywall with one free Setup Help go (setting forced on for
    // this run only; the live setting is untouched).
    final key = 'free_diagnoses_used_${auth.currentUser!.id}';
    await prefs.remove(key);
    final c = AccessPolicy.instance.config.value ?? const AppConfig();
    AccessPolicy.instance.config.value = AppConfig(
      hardPaywall: c.hardPaywall,
      paywallSince: c.paywallSince,
      legacyGraceUntil: c.legacyGraceUntil,
      minBuild: c.minBuild,
      freeDiagnoses: 1,
    );
    Get.to(() => const PaywallScreen(gate: true));
    await _wait(t, 2500);
    _check(find.text('Try Setup Help free').evaluate().isNotEmpty,
        'paywall shows the free go');
    await _shot(t, '07_paywall_free_try');

    await t.tap(find.text('Try Setup Help free'));
    await _wait(t, 3500);
    await _shot(t, '08_setup_help');
    final issue = find.textContaining('nderst');
    if (issue.evaluate().isNotEmpty) {
      await t.tap(issue.first);
      await _wait(t, 4000);
      _check((prefs.getInt(key) ?? 0) == 0, 'free go not used before advice');
      await t.tap(find.text('Corner Entry'));
      await _wait(t, 600);
      await t.tap(find.text('Recommend Adjustments'));
      await _wait(t, 6000);
      await _shot(t, '09_advice');
    }
    _check((prefs.getInt(key) ?? 0) == 1, 'free go counted once advice shown');
    Get.back();
    await _wait(t, 1000);
    Get.back();
    await _wait(t, 2500);
    _check(find.text('Try Setup Help free').evaluate().isEmpty,
        'free go gone from the paywall afterwards');
    await _shot(t, '10_paywall_after');
    Get.back();
    await _wait(t, 1000);

    // 6. Log out → welcome.
    await auth.signOut();
    await _wait(t, 3000);
    _check(Get.currentRoute == AppLinks.welcome, 'log-out → welcome');
    await _shot(t, '11_after_logout');
    await prefs.remove(key);
    // ignore: avoid_print
    print('TOUR_DONE');
  });
}
