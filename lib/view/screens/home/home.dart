import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:motorsport/utils/motion.dart';
import 'package:flutter/material.dart';
import 'package:motorsport/view/screens/geometry/geometry.dart';
import 'package:get/get.dart';
import 'package:motorsport/constants/app_colors.dart';
import 'package:motorsport/constants/app_images.dart';
import 'package:motorsport/constants/app_sizes.dart';
import 'package:motorsport/models/app_user.dart';
import 'package:motorsport/models/track_configuration.dart' as track_models;
import 'package:motorsport/services/home_service.dart';
import 'package:motorsport/services/supabase/supabase_client_service.dart';
import 'package:motorsport/view/screens/auth/sign_up/track_configuration.dart'
    as track_ui;
import 'package:motorsport/view/screens/home/car_photo_sheet.dart';
import 'package:motorsport/view/screens/home/identify_issues.dart';
import 'package:motorsport/view/screens/launch/get_started.dart';
import 'package:motorsport/view/screens/notifications/notifications_screen.dart';
import 'package:motorsport/view/widget/custom_app_bar_widget.dart';
import 'package:motorsport/view/widget/my_text_widget.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../learning_hub/learning_hub.dart';
import 'package:motorsport/services/account_service.dart';
import 'package:motorsport/view/screens/setup_log/setup_log.dart';

// Alan's home screen brief (29 Dec 2026).
const _muted = Color(0xffaab6d6);
const _panelFill = Color(0xff1a2a5e);
const _panelBorder = Color(0xff4a5c96);
const _cardBorder = Color(0xff3a4c86);
const _red = Color(0xffef4b43);

class Home extends StatefulWidget {
  const Home({super.key});

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  final SupabaseService _service = SupabaseService.instance;
  final HomeService _home = HomeService.instance;

  AppUser? _user;
  bool _isLoadingUser = true;
  track_models.TrackConfiguration? _latestConfig;
  bool _isLoadingConfig = true;
  bool _isLoadingEvent = true;
  String? _lastTip;
  List<double> _laps = const [];
  CourseInProgress? _course;

  @override
  void initState() {
    super.initState();
    _home.loadCarPhoto();
    _loadUser();
    _loadEvent();
    _loadPreviews();
    _loadLatestConfig().then((_) => _maybeShowGetStarted());
  }

  /// Get started opens on launch until its three steps are done; "Skip for
  /// now" lasts for this launch.
  Future<void> _maybeShowGetStarted() async {
    if (_home.getStartedSeenThisLaunch || !mounted) return;
    final steps = await _home.steps(carSet: _latestConfig != null);
    if (!mounted || steps.allDone || _home.getStartedSeenThisLaunch) return;
    await Get.to(() => const GetStarted());
    _refreshAll();
  }

  void _refreshAll() {
    if (!mounted) return;
    _home.loadCarPhoto();
    _loadLatestConfig();
    _loadEvent();
    _loadPreviews();
  }

  Future<void> _loadPreviews() async {
    final results = await Future.wait([
      _home.recentBestLaps(),
      _home.courseInProgress(),
    ]);
    if (!mounted) return;
    setState(() {
      _laps = results[0] as List<double>;
      _course = results[1] as CourseInProgress?;
    });
  }

  Future<void> _loadEvent() async {
    final account = AccountService.instance;
    final event = await account.loadCurrentEvent();
    String? tip;
    if (event != null && event.isCurrent) {
      try {
        tip = AccountService.lastTip(await account.setupLogFor(event));
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _lastTip = tip;
      _isLoadingEvent = false;
    });
  }

  Future<void> _openLog({bool newEvent = false}) async {
    await openSetupLog(context, newEvent: newEvent);
    _loadEvent();
    _loadPreviews();
  }

  /// Setup Help no longer asks for an event first (Alan, 29 Dec 2026). "Try
  /// this" still asks when a tip is kept in the Setup Log.
  Future<void> _openSetupHelp() async {
    await Get.to(() => const IdentifyIssues());
    _loadEvent();
  }

  Future<void> _loadUser() async {
    try {
      setState(() => _isLoadingUser = true);
      final current = await _service.getCurrentUserProfile();
      setState(() {
        _user = current;
      });
    } catch (e) {
      debugPrint('Error loading user profile in Home: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoadingUser = false);
      }
    }
  }

  Future<void> _loadLatestConfig() async {
    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId == null) {
        if (!mounted) return;
        setState(() {
          _latestConfig = null;
          _isLoadingConfig = false;
        });
        return;
      }
      final latest = await _service.getLatestTrackConfigurationForUser(userId);
      if (!mounted) return;
      setState(() => _latestConfig = latest);
    } catch (e) {
      debugPrint('Error loading latest track configuration in Home: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoadingConfig = false);
      }
    }
  }

  Future<void> _editTrackConfiguration() async {
    await Get.to(
      () => track_ui.TrackConfiguration(
        initialTrackType: _latestConfig?.trackType,
        initialSurfaceType: _latestConfig?.surfaceType,
        initialWeatherCondition: _latestConfig?.weatherCondition,
      ),
    );
    _loadLatestConfig();
  }

  Future<void> _addPhoto() async {
    await showCarPhotoSheet(context);
  }

  String get _greetingName {
    if (_isLoadingUser) return 'Driver';
    final full = _user?.fullName;
    if (full == null || full.trim().isEmpty) return 'Driver';
    return full.trim().split(' ').first;
  }

  List<Widget> _buttons() {
    final laps = _laps;
    return [
      _PictureButton(
        title: 'Setup Help',
        subtitle: 'Find the fix',
        picture: const _SetupHelpPicture(),
        onTap: _openSetupHelp,
      ),
      _PictureButton(
        title: 'Setup Log',
        subtitle: laps.isEmpty ? 'Record your first session' : 'Record each session',
        picture: _LapChart(laps: laps),
        onTap: () => _openLog(),
      ),
      _PictureButton(
        title: 'Start Learning',
        subtitle: _course?.label ?? 'Video courses',
        picture: _CoursePicture(fraction: _course?.fraction),
        onTap: () async {
          await Get.to(() => LearningHub());
          _loadPreviews();
        },
      ),
      _PictureButton(
        title: 'Geometry Tools',
        subtitle: '6 calculators',
        picture: Image.asset('assets/images/home/geometry_3d.jpg', fit: BoxFit.cover),
        onTap: () => Get.to(() => const Geometry()),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final buttons = _buttons();
    return Scaffold(
      appBar: simpleAppBar(
        title: 'Chassis Doctor',
        centerTitle: false,
        leadingWidth: 88,
        leading: Padding(
          padding: const EdgeInsets.only(left: 16),
          child: CircleAvatar(
            radius: 34,
            backgroundColor: kPrimaryColor,
            child: ClipOval(
              child: Image.asset(
                Assets.mainlogo,
                height: 68,
                fit: BoxFit.contain,
              ),
            ),
          ),
        ),
        actions: [
          GestureDetector(
            onTap: () => Get.to(() => const NotificationsScreen()),
            child: Center(
              child: Image.asset(Assets.imagesNotifications, height: 24),
            ),
          ),
          const SizedBox(width: 20),
        ],
      ),
      body: RefreshIndicator(
        color: kSecondaryColor,
        onRefresh: () async => _refreshAll(),
        child: ListView(
          padding: AppSizes.DEFAULT,
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          children: [
            FadeInUp(
              child: Text(
                "Hey $_greetingName!",
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 12),
            FadeInUp(
              delay: const Duration(milliseconds: 60),
              child: const _Hero(),
            ),
            const SizedBox(height: 12),
            FadeInUp(
              delay: const Duration(milliseconds: 120),
              child: _isLoadingConfig && _latestConfig == null
                  ? const SizedBox(height: 96)
                  : _latestConfig == null
                      ? _StartHereStrip(onTap: _editTrackConfiguration)
                      : ValueListenableBuilder<String?>(
                          valueListenable: _home.carPhotoUrl,
                          builder: (context, photo, _) => _CarAndTrackBox(
                            config: _latestConfig!,
                            photoUrl: photo,
                            onPhoto: _addPhoto,
                            onChange: _editTrackConfiguration,
                          ),
                        ),
            ),
            const SizedBox(height: 12),
            FadeInUp(
              delay: const Duration(milliseconds: 180),
              child: ValueListenableBuilder<CurrentEvent?>(
                valueListenable: AccountService.instance.currentEvent,
                builder: (context, event, _) => _CurrentEventCard(
                  event: (event != null && event.isCurrent) ? event : null,
                  loading: _isLoadingEvent,
                  lastTip: _lastTip,
                  onContinue: () => _openLog(),
                  onNewEvent: () => _openLog(newEvent: true),
                ),
              ),
            ),
            const SizedBox(height: 12),
            GridView.count(
              shrinkWrap: true,
              padding: AppSizes.ZERO,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 171 / 140,
              children: [
                for (final (i, b) in buttons.indexed)
                  FadeInUp(delay: staggerDelay(i + 3), child: b),
              ],
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

/// The hero picture, as before, at 104 px so the rest fits without scrolling.
class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        height: 104,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(Assets.racetracklogo, fit: BoxFit.cover),
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [Color(0x40303887), Color(0xA0151B4F)],
                ),
              ),
            ),
            Positioned(
              top: 14,
              right: 14,
              left: 120,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0x9A5B3A92),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      'Chassis Setup Made Simple.',
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        shadows: [
                          Shadow(color: Color(0xCC000000), blurRadius: 8, offset: Offset(0, 2)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Live Race Car Setup Feedback\nin your hands 24/7.',
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      color: Color(0xFFE6E8FF),
                      fontSize: 11.5,
                      height: 1.3,
                      fontWeight: FontWeight.w500,
                      shadows: [
                        Shadow(color: Color(0xB3000000), blurRadius: 6, offset: Offset(0, 1)),
                      ],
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
}

/// Before the car and track are set: "1 · START HERE · Set your car and track".
class _StartHereStrip extends StatelessWidget {
  const _StartHereStrip({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final gold = kSecondaryColor;
    return PressScale(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Container(
          height: 58,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: gold,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: kPrimaryColor,
                child: Text(
                  '1',
                  style: TextStyle(color: gold, fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'START HERE',
                      style: TextStyle(
                        color: kPrimaryColor,
                        fontSize: 11,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'Set your car and track',
                      style: TextStyle(
                        color: kPrimaryColor,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: kPrimaryColor, size: 28),
            ],
          ),
        ),
      ),
    );
  }
}

/// "YOUR CAR AND TRACK", with the member's car photo.
class _CarAndTrackBox extends StatelessWidget {
  const _CarAndTrackBox({
    required this.config,
    required this.photoUrl,
    required this.onPhoto,
    required this.onChange,
  });

  final track_models.TrackConfiguration config;
  final String? photoUrl;
  final VoidCallback onPhoto;
  final VoidCallback onChange;

  /// "Circuit/Road Course" shows as "Circuit", "Tarmac/Paved" as "Tarmac".
  /// Display only: the stored values stay as the website expects them.
  static String _short(String? v) => (v ?? '').split('/').first.trim();

  @override
  Widget build(BuildContext context) {
    final gold = kSecondaryColor;
    final c = config;
    final track = [_short(c.trackType), _short(c.surfaceType)]
        .where((s) => s.isNotEmpty)
        .join(' · ');
    final car = [
      if ((c.enginePosition ?? '').isNotEmpty) '${c.enginePosition} engine',
      ?c.driveType,
    ].join(' · ');
    return Container(
      height: 96,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: kQuaternaryColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _cardBorder),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              onPhoto();
            },
            child: SizedBox(
              width: 132 + 8,
              height: 76,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 132,
                    height: 76,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: _panelFill,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _panelBorder),
                    ),
                    child: photoUrl == null
                        ? const Center(
                            child: Padding(
                              padding: EdgeInsets.symmetric(horizontal: 8),
                              child: Text(
                                'Add a photo of your car',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: _muted, fontSize: 11.5),
                              ),
                            ),
                          )
                        : CachedNetworkImage(
                            imageUrl: photoUrl!,
                            fit: BoxFit.cover,
                            width: 132,
                            height: 76,
                            fadeInDuration: const Duration(milliseconds: 150),
                            errorWidget: (_, _, _) =>
                                const Icon(Icons.directions_car_rounded, color: _muted),
                          ),
                  ),
                  Positioned(
                    right: 0,
                    bottom: -6,
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: gold,
                        border: Border.all(color: kQuaternaryColor, width: 2),
                      ),
                      child: Icon(Icons.photo_camera_rounded, size: 15, color: kPrimaryColor),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onChange,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'YOUR CAR AND TRACK',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: gold,
                      fontSize: 10.5,
                      letterSpacing: 1.1,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    track,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    car,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _muted, fontSize: 12.5),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Change ›',
                    style: TextStyle(color: gold, fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One of the four home buttons: a picture of what's inside, then the title,
/// subtitle and a gold ›.
class _PictureButton extends StatelessWidget {
  const _PictureButton({
    required this.title,
    required this.subtitle,
    required this.picture,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final Widget picture;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final gold = kSecondaryColor;
    return PressScale(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: kQuaternaryColor,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: gold.withValues(alpha: 0.6), width: 1.5),
            boxShadow: const [
              BoxShadow(color: Color(0x40000000), offset: Offset(0, 2)),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 72,
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: _panelFill,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(color: _panelBorder),
                  ),
                  child: picture,
                ),
              ),
              Expanded(
                flex: 50,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(6, 4, 0, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: _muted, fontSize: 11.5),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded, color: gold, size: 24),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Alan's drawing: a car running wide on a corner, with a "PUSHING?" tag.
class _SetupHelpPicture extends StatelessWidget {
  const _SetupHelpPicture();

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 2),
          child: SvgPicture.asset('assets/images/home/setup_help.svg', fit: BoxFit.contain),
        ),
        Positioned(
          top: 6,
          left: 6,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: kPrimaryColor,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Text(
              'PUSHING?',
              style: TextStyle(
                color: _red,
                fontSize: 9.5,
                letterSpacing: 0.8,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Best lap of each recent session. The newest point is red, with a gold badge
/// for the change from the session before.
class _LapChart extends StatelessWidget {
  const _LapChart({required this.laps});

  final List<double> laps;

  static String _delta(double d) {
    final sign = d < 0 ? '−' : '+';
    var s = d.abs().toStringAsFixed(2);
    if (s.endsWith('0')) s = s.substring(0, s.length - 1);
    return '$sign${s}s';
  }

  @override
  Widget build(BuildContext context) {
    final gold = kSecondaryColor;
    final empty = laps.isEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 5, 6, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  empty ? 'Your lap times appear here' : 'Lap time by session',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _muted, fontSize: 9.5),
                ),
              ),
              if (laps.length >= 2)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: gold,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    _delta(laps.last - laps[laps.length - 2]),
                    style: TextStyle(
                      color: kPrimaryColor,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 3),
          Expanded(
            child: CustomPaint(
              painter: _LapChartPainter(laps: laps, gold: gold),
            ),
          ),
        ],
      ),
    );
  }
}

class _LapChartPainter extends CustomPainter {
  _LapChartPainter({required this.laps, required this.gold});

  final List<double> laps;
  final Color gold;

  /// The example line shown dashed before any lap times are saved.
  static const _example = [0.15, 0.35, 0.25, 0.6, 0.72, 0.95];

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = const Color(0xff2c3d74)
      ..strokeWidth = 1;
    for (final f in [0.1, 0.5, 0.9]) {
      canvas.drawLine(Offset(0, size.height * f), Offset(size.width, size.height * f), grid);
    }

    // Faster laps sit lower, so a falling line means the car got quicker.
    final List<double> ys;
    if (laps.isEmpty) {
      ys = _example;
    } else {
      final lo = laps.reduce((a, b) => a < b ? a : b);
      final hi = laps.reduce((a, b) => a > b ? a : b);
      final span = hi - lo;
      ys = [for (final l in laps) span == 0 ? 0.5 : 1 - (l - lo) / span];
    }
    final n = ys.length;
    final points = [
      for (var i = 0; i < n; i++)
        Offset(
          n == 1 ? size.width / 2 : 5 + (size.width - 10) * i / (n - 1),
          5 + (size.height - 10) * ys[i],
        ),
    ];

    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = laps.isEmpty ? _muted.withValues(alpha: 0.45) : gold;

    if (laps.isEmpty) {
      // Dashed.
      for (var i = 0; i + 1 < n; i++) {
        final a = points[i], b = points[i + 1];
        final d = (b - a).distance;
        const dash = 4.0, gap = 3.5;
        for (var t = 0.0; t < d; t += dash + gap) {
          final s = a + (b - a) * (t / d);
          final e = a + (b - a) * (((t + dash).clamp(0, d)) / d);
          canvas.drawLine(s, e, line);
        }
      }
      return;
    }

    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final p in points.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(path, line);
    final fill = Paint()..color = _panelFill;
    for (final p in points.take(n - 1)) {
      canvas.drawCircle(p, 3, fill);
      canvas.drawCircle(p, 3, line..strokeWidth = 1.6);
    }
    canvas.drawCircle(points.last, 4.2, Paint()..color = _red);
  }

  @override
  bool shouldRepaint(_LapChartPainter old) => old.laps != laps || old.gold != gold;
}

/// A frame from the course, a gold play button and, for a course in progress,
/// a gold progress bar along the bottom.
class _CoursePicture extends StatelessWidget {
  const _CoursePicture({required this.fraction});

  final double? fraction;

  @override
  Widget build(BuildContext context) {
    final gold = kSecondaryColor;
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.asset('assets/images/home/course_frame.jpg', fit: BoxFit.cover),
        Center(
          child: Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(shape: BoxShape.circle, color: gold),
            child: Icon(Icons.play_arrow_rounded, size: 20, color: kPrimaryColor),
          ),
        ),
        if (fraction != null)
          Align(
            alignment: Alignment.bottomLeft,
            child: FractionallySizedBox(
              widthFactor: fraction!.clamp(0.04, 1),
              child: Container(height: 4, color: gold),
            ),
          ),
      ],
    );
  }
}

BoxDecoration _cardDecoration() => BoxDecoration(
      border: Border.all(color: kBorderColor2),
      color: kQuaternaryColor,
      borderRadius: BorderRadius.circular(12),
    );

Widget _line(String text, {bool strong = false, IconData? icon}) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(icon, size: 16, color: kSecondaryColor),
            ),
            const SizedBox(width: 6),
          ],
          Expanded(
            child: MyText(
              text: text,
              size: strong ? 14.5 : 13,
              weight: strong ? FontWeight.w600 : FontWeight.w400,
              color: strong ? null : kTertiaryColor.withValues(alpha: 0.78),
            ),
          ),
        ],
      ),
    );

/// Today's event: where, which day, the next session and the last tip tried,
/// with Continue log / New event.
class _CurrentEventCard extends StatelessWidget {
  const _CurrentEventCard({
    required this.event,
    required this.loading,
    required this.lastTip,
    required this.onContinue,
    required this.onNewEvent,
  });

  final CurrentEvent? event;
  final bool loading;
  final String? lastTip;
  final VoidCallback onContinue;
  final VoidCallback onNewEvent;

  @override
  Widget build(BuildContext context) {
    final gold = kSecondaryColor;
    final e = event;
    final buttonShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(22));
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MyText(text: 'Current event', size: 17, weight: FontWeight.w700),
          if (loading && e == null)
            _line('Loading…')
          else if (e == null)
            _line('No event today. Start one and every tool fills in the track and day for you.')
          else ...[
            _line(e.title, strong: true),
            _line(
              [e.dayLabel, if (e.session != null) '${e.session} next'].join(' · '),
              icon: Icons.event_rounded,
            ),
            if (lastTip != null)
              _line('Last tip tried: $lastTip', icon: Icons.flag_outlined),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              if (e != null) ...[
                Expanded(
                  child: ElevatedButton(
                    onPressed: onContinue,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: gold,
                      foregroundColor: kPrimaryColor,
                      elevation: 0,
                      minimumSize: const Size(0, 44),
                      shape: buttonShape,
                    ),
                    child: const Text('Continue log', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: OutlinedButton(
                  onPressed: onNewEvent,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: gold,
                    side: BorderSide(color: gold.withValues(alpha: 0.8)),
                    minimumSize: const Size(0, 44),
                    shape: buttonShape,
                  ),
                  child: const Text('New event', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
