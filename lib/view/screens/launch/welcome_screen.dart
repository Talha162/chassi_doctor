import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../../../config/routes/routes.dart';
import '../../../constants/app_images.dart';
import '../../../services/analytics_service.dart';
import '../../../services/subscription_service.dart';
import 'splash_screen.dart';

/// First screen for someone who isn't signed in (Alan's mock-up, 6 Dec 2026):
/// what the app does in three steps and a big free-trial button, with
/// "I already have an account" for returning members.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  static const _ink = Color(0xff05174D);

  @override
  void initState() {
    super.initState();
    // The trial pitch counts as a paywall view in RevenueCat.
    Analytics.log('paywall_view', {'gate': false, 'placement': 'welcome'});
    SubscriptionService.instance.trackPaywallImpression('welcome');
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      backgroundColor: Colors.white,
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Hero(),
            Padding(
              padding: EdgeInsets.fromLTRB(24, 24, 24, 24 + bottom),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _Step(
                    n: 1,
                    title: 'Tell us your car.',
                    text: 'Track, surface, engine and drive.',
                  ),
                  const _Step(
                    n: 2,
                    title: 'Pick the problem.',
                    text: '“Pushing mid-corner”, “Loose on exit”…',
                  ),
                  const _Step(
                    n: 3,
                    title: 'Get the fix.',
                    text: 'The change to make first, and the reason.',
                  ),
                  const SizedBox(height: 22),
                  SizedBox(
                    height: 58,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: kBrandGold,
                        foregroundColor: _ink,
                        shape: const StadiumBorder(),
                      ),
                      onPressed: () {
                        Analytics.log('welcome_start_trial');
                        Get.toNamed(AppLinks.signUp);
                      },
                      child: const Text(
                        'Start 3-day free trial',
                        style: TextStyle(
                          fontFamily: 'WorkSans',
                          fontWeight: FontWeight.w800,
                          fontSize: 18,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ValueListenableBuilder<SubscriptionState>(
                    valueListenable: SubscriptionService.instance.state,
                    builder: (_, _, _) => Text(
                      'Full access to everything for 3 days. Then '
                      '${_prices()}. Cancel any time.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: 'WorkSans',
                        fontWeight: FontWeight.w500,
                        fontSize: 13,
                        height: 1.45,
                        color: Color(0xff4A5578),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 54,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _ink,
                        side: const BorderSide(
                          color: Color(0xff98A2B3),
                          width: 1.5,
                        ),
                        shape: const StadiumBorder(),
                      ),
                      onPressed: () {
                        Analytics.log('welcome_sign_in');
                        Get.toNamed(AppLinks.login);
                      },
                      child: const Text(
                        'I already have an account',
                        style: TextStyle(
                          fontFamily: 'WorkSans',
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The store's own prices when RevenueCat has them (members outside the UK
  /// see their currency), otherwise the UK prices.
  static String _prices() {
    String? price(PackageType type) {
      for (final p in SubscriptionService.instance.currentPackages) {
        if (p.packageType == type) return p.storeProduct.priceString;
      }
      return null;
    }

    final month = price(PackageType.monthly) ?? '£7.99';
    final year = price(PackageType.annual) ?? '£69.99';
    return '$month a month or $year a year';
  }
}

class _Hero extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      color: kBrandNavy,
      padding: EdgeInsets.fromLTRB(
        24,
        MediaQuery.paddingOf(context).top + 16,
        24,
        30,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipOval(
            child: Image.asset(
              Assets.mainlogo,
              width: 64,
              height: 64,
              fit: BoxFit.cover,
            ),
          ),
          const SizedBox(height: 22),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: kBrandGold,
              borderRadius: BorderRadius.circular(999),
            ),
            child: const Text(
              '3-DAY FREE TRIAL · FULL ACCESS',
              style: TextStyle(
                fontFamily: 'WorkSans',
                fontWeight: FontWeight.w800,
                fontSize: 12,
                letterSpacing: 1.2,
                color: kBrandNavy,
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Fix your car’s\nhandling.',
            style: TextStyle(
              fontFamily: 'WorkSans',
              fontWeight: FontWeight.w900,
              fontSize: 38,
              height: 1.05,
              letterSpacing: -0.8,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Tell us the problem and where in the corner it happens. '
            'Get the setup change, and why it works.',
            style: TextStyle(
              fontFamily: 'WorkSans',
              fontWeight: FontWeight.w500,
              fontSize: 16,
              height: 1.45,
              color: Color(0xffC9D3EE),
            ),
          ),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.n, required this.title, required this.text});

  final int n;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      decoration: BoxDecoration(
        color: const Color(0xffEFF2F8),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 15,
            backgroundColor: kBrandNavy,
            child: Text(
              '$n',
              style: const TextStyle(
                fontFamily: 'WorkSans',
                fontWeight: FontWeight.w800,
                fontSize: 14,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '$title ',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  TextSpan(text: text),
                ],
              ),
              style: const TextStyle(
                fontFamily: 'WorkSans',
                fontWeight: FontWeight.w500,
                fontSize: 15,
                height: 1.4,
                color: kBrandNavy,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
