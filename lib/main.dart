import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:motorsport/view/screens/launch/splash_screen.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:motorsport/config/theme/dark_theme.dart';
import 'package:motorsport/config/theme/theme_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import 'firebase_options.dart';
import 'config/routes/routes.dart';
import 'config/theme/light_theme.dart';
import 'services/analytics_service.dart';
import 'services/auth/auth_service.dart';
import 'services/notification_service.dart';
import 'services/subscription_service.dart';
import 'utils/app_page_transition.dart';
import 'utils/app_snackbar.dart';

String? _bootstrappedUserId;
String? _bootstrappingUserId;
Future<void>? _bootstrapFuture;

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  print('Background notification: ${message.messageId}');
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await Analytics.init();

  FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

  final themeController = Get.put(ThemeController());
  await themeController.loadTheme();

  await Supabase.initialize(
    url: 'https://pmhsmskjxywqtkyhdvgj.supabase.co',
    anonKey:
        'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InBtaHNtc2tqeHl3cXRreWhkdmdqIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NjIyNzYwMDgsImV4cCI6MjA3Nzg1MjAwOH0.XnYxiYdzpfGsJxAnccRj8SqQkOKwo693YI8AaInL9Tg',
  );

  final authService = AuthService();
  final subscriptionService = SubscriptionService.instance;
  final currentUser = Supabase.instance.client.auth.currentUser;

  Supabase.instance.client.auth.onAuthStateChange.listen(
    (data) async {
      final event = data.event;
      final session = data.session;
      if (session?.user != null) {
        if (event == AuthChangeEvent.passwordRecovery) {
          Get.offAllNamed(AppLinks.createNewPassword);
          unawaited(
            _scheduleSignedInBootstrap(
              user: session!.user,
              authService: authService,
              subscriptionService: subscriptionService,
            ),
          );
          return;
        }
        // A brand-new email sign-up gets a session immediately (email
        // confirmation is off), and must continue into onboarding + track setup
        // instead of being yanked to Home.
        const signUpFlowRoutes = {
          AppLinks.bottomNavBar,
          AppLinks.emailVerification,
          AppLinks.onboarding,
          AppLinks.trackConfiguration,
        };
        final isEmailSignUp =
            Get.currentRoute == AppLinks.signUp &&
            AuthService.emailSignUpInProgress;
        if (event == AuthChangeEvent.signedIn) {
          Analytics.log('login', {
            'method': session!.user.appMetadata['provider'] ?? 'email',
          });
        }
        if (event == AuthChangeEvent.signedIn &&
            !isEmailSignUp &&
            !signUpFlowRoutes.contains(Get.currentRoute)) {
          Get.offAllNamed(AppLinks.bottomNavBar);
        }
        unawaited(
          _scheduleSignedInBootstrap(
            user: session!.user,
            authService: authService,
            subscriptionService: subscriptionService,
          ),
        );
      } else {
        if (event == AuthChangeEvent.signedOut &&
            Get.currentRoute != AppLinks.login &&
            Get.currentRoute != AppLinks.welcome &&
            Get.currentRoute != AppLinks.splash_screen) {
          Get.offAllNamed(AppLinks.welcome);
        }
        _bootstrappedUserId = null;
        unawaited(_bootstrapSignedOutUser(subscriptionService));
      }
    },
    onError: (Object error, StackTrace stack) {
      // A failed token refresh (e.g. "refresh token already used" after the
      // app was in the background) arrives here. Without this handler it was
      // reported as a crash. Supabase signs out when the session can't be
      // recovered, and the signedOut event above takes the member to welcome.
      debugPrint('[AUTH] auth stream error: $error');
      FirebaseCrashlytics.instance.recordError(error, stack, fatal: false);
    },
  );

  runApp(MyApp());

  unawaited(subscriptionService.initialize(appUserId: currentUser?.id));
  if (currentUser != null) {
    unawaited(
      _scheduleSignedInBootstrap(
        user: currentUser,
        authService: authService,
        subscriptionService: subscriptionService,
      ),
    );
  }
}

Future<void> _scheduleSignedInBootstrap({
  required User user,
  required AuthService authService,
  required SubscriptionService subscriptionService,
}) {
  if (_bootstrappedUserId == user.id) {
    return Future.value();
  }
  if (_bootstrappingUserId == user.id && _bootstrapFuture != null) {
    return _bootstrapFuture!;
  }

  _bootstrappingUserId = user.id;
  final future = _bootstrapSignedInUser(
    user: user,
    authService: authService,
    subscriptionService: subscriptionService,
  );
  _bootstrapFuture = future;
  return future.whenComplete(() {
    if (_bootstrappingUserId == user.id) {
      _bootstrappedUserId = user.id;
      _bootstrappingUserId = null;
      _bootstrapFuture = null;
    }
  });
}

String dummyImg =
    'https://images.unsplash.com/photo-1597290282695-edc43d0e7129?q=80&w=2075&auto=format&fit=crop&ixlib=rb-4.0.3&ixid=M3wxMjA3fDB8MHxwaG90by1wYWdlfHx8fGVufDB8fHx8fA%3D%3D';

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
    final ThemeController themeController = Get.find<ThemeController>();
    return Obx(
      () => GetMaterialApp(
        debugShowCheckedModeBanner: false,
        scaffoldMessengerKey: rootScaffoldMessengerKey,
        debugShowMaterialGrid: false,
        title: 'Chassis Doctor',
        theme: lightTheme,
        darkTheme: darkTheme,
        themeMode: themeController.themeMode.value,
        initialRoute: AppLinks.splash_screen,
        getPages: AppRoutes.pages,
        // An address with no screen (e.g. a link) restarts at the splash,
        // which goes home or to welcome, instead of crashing GetX.
        unknownRoute: GetPage(
          name: '/not-found',
          page: () => const SplashScreen(),
        ),
        navigatorObservers: [Analytics.observer],
        // App-wide page motion (fade + short slide, edge swipe-back).
        customTransition: AppPageTransition(),
        transitionDuration: const Duration(milliseconds: 340),
      ),
    );
  }
}

Future<void> _bootstrapSignedInUser({
  required User user,
  required AuthService authService,
  required SubscriptionService subscriptionService,
}) async {
  try {
    await authService
        .ensurePublicUserProfile(user)
        .timeout(const Duration(seconds: 12));
  } catch (e) {
    debugPrint('Profile bootstrap failed: $e');
  }

  try {
    await subscriptionService
        .initialize(appUserId: user.id)
        .timeout(const Duration(seconds: 15));
    await subscriptionService
        .logIn(user.id)
        .timeout(const Duration(seconds: 15));
    await Analytics.linkRevenueCat();
  } catch (e) {
    debugPrint('Subscription bootstrap failed: $e');
  }

  try {
    await NotificationService.instance
        .init(userId: user.id)
        .timeout(const Duration(seconds: 12));
  } catch (e) {
    debugPrint('Notification bootstrap failed: $e');
  }
}

Future<void> _bootstrapSignedOutUser(
  SubscriptionService subscriptionService,
) async {
  try {
    await NotificationService.instance.clearCurrentDeviceToken();
  } catch (e) {
    debugPrint('Notification cleanup failed: $e');
  }

  try {
    await subscriptionService.logOut();
  } catch (e) {
    debugPrint('Subscription cleanup failed: $e');
  }
}
