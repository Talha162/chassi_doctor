import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:motorsport/config/routes/routes.dart';
import 'package:motorsport/constants/app_images.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Brand colours for the screens before sign-in, fixed so they look the same
/// in light and dark mode (Alan's mock-ups, 6 Dec 2026).
const kBrandNavy = Color(0xff05174D);
const kBrandGold = Color(0xffE8C670);

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  static const _shownFor = Duration(milliseconds: 1500);

  late final AnimationController _bar = AnimationController(
    vsync: this,
    duration: _shownFor,
  )..forward();

  @override
  void initState() {
    super.initState();
    _redirect();
  }

  @override
  void dispose() {
    _bar.dispose();
    super.dispose();
  }

  Future<void> _redirect() async {
    await Future.delayed(_shownFor);
    if (!mounted) return;

    final session = Supabase.instance.client.auth.currentSession;
    // Signed in: straight into the app. Otherwise the welcome screen, which
    // leads with the free trial.
    Get.offAllNamed(session != null ? AppLinks.bottomNavBar : AppLinks.welcome);
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: kBrandNavy,
      child: SafeArea(
        child: Column(
          children: [
            const Spacer(flex: 5),
            ClipOval(
              child: Image.asset(
                Assets.mainlogo,
                width: 168,
                height: 168,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(height: 32),
            const BrandWordmark(size: 34),
            const SizedBox(height: 12),
            const Text(
              'SETUP DIAGNOSIS · OVAL AND CIRCUIT',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'WorkSans',
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
                letterSpacing: 1.6,
                color: kBrandGold,
              ),
            ),
            const Spacer(flex: 6),
            // Fills while the splash is shown.
            SizedBox(
              width: 200,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: AnimatedBuilder(
                  animation: _bar,
                  builder: (_, _) => LinearProgressIndicator(
                    value: Curves.easeOut.transform(_bar.value),
                    minHeight: 4,
                    color: kBrandGold,
                    backgroundColor: Colors.white.withValues(alpha: 0.12),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 72),
          ],
        ),
      ),
    );
  }
}

/// "CHASSIS DOCTOR", white then gold.
class BrandWordmark extends StatelessWidget {
  const BrandWordmark({super.key, this.size = 34});

  final double size;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontFamily: 'WorkSans',
      fontWeight: FontWeight.w900,
      fontSize: size,
      height: 1,
      letterSpacing: 0.5,
    );
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: 'CHASSIS ',
              style: style.copyWith(color: Colors.white),
            ),
            TextSpan(
              text: 'DOCTOR',
              style: style.copyWith(color: kBrandGold),
            ),
          ],
        ),
      ),
    );
  }
}
