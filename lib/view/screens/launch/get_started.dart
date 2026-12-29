import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:motorsport/config/routes/routes.dart';
import 'package:motorsport/constants/app_colors.dart';
import 'package:motorsport/constants/app_images.dart';
import 'package:motorsport/services/access_policy.dart';
import 'package:motorsport/services/home_service.dart';
import 'package:motorsport/services/supabase/supabase_client_service.dart';
import 'package:motorsport/utils/motion.dart';
import 'package:motorsport/view/screens/auth/sign_up/track_configuration.dart';
import 'package:motorsport/view/screens/home/car_photo_sheet.dart';
import 'package:motorsport/view/screens/setup_log/setup_log.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player/video_player.dart';

const _muted = Color(0xffaab6d6);

/// Get started (Alan's brief, 29 Dec 2026): the one-minute tour, then three
/// set-up steps. Shown after sign-up, before the trial screen, and on launch
/// until all three steps are done.
class GetStarted extends StatefulWidget {
  const GetStarted({super.key, this.fromSignUp = false});

  /// Straight after sign-up: leaving goes on to the trial screen and Home.
  final bool fromSignUp;

  @override
  State<GetStarted> createState() => _GetStartedState();
}

class _GetStartedState extends State<GetStarted> {
  final _home = HomeService.instance;
  GetStartedSteps? _steps;

  static const _titles = [
    'Set your car and track',
    'Add a photo of your car',
    'Log your first session',
  ];
  static const _lines = [
    'Track, surface, engine position and drive. Setup Help uses it for every fix.',
    'Take one now or pick one from your photos.',
    'Record your setup and lap times, so you can see what made the car faster.',
  ];

  @override
  void initState() {
    super.initState();
    _home.getStartedSeenThisLaunch = true;
    // Fresh settings each time, so a newly added tour video shows at once.
    AccessPolicy.instance.load();
    _refresh();
  }

  Future<void> _refresh() async {
    final uid = Supabase.instance.client.auth.currentUser?.id;
    var carSet = false;
    if (uid != null) {
      try {
        carSet = await SupabaseService.instance
                .getLatestTrackConfigurationForUser(uid) !=
            null;
      } catch (_) {}
    }
    final steps = await _home.steps(carSet: carSet);
    if (mounted) setState(() => _steps = steps);
  }

  void _leave() {
    if (widget.fromSignUp || !Navigator.of(context).canPop()) {
      Get.offAllNamed(AppLinks.bottomNavBar);
    } else {
      Navigator.of(context).pop();
    }
  }

  Future<void> _open(int step) async {
    HapticFeedback.selectionClick();
    switch (step) {
      case 0:
        // Saving goes on to the trial screen and Home, as before.
        await Get.to(() => TrackConfiguration());
      case 1:
        await showCarPhotoSheet(context);
      case 2:
        await openSetupLog(context);
    }
    await _refresh();
    if (mounted && (_steps?.allDone ?? false)) _leave();
  }

  bool _done(int i) => switch (i) {
        0 => _steps?.car ?? false,
        1 => _steps?.photo ?? false,
        _ => _steps?.session ?? false,
      };

  @override
  Widget build(BuildContext context) {
    final gold = kSecondaryColor;
    final next = _steps?.next;
    return Scaffold(
      backgroundColor: kPrimaryColor,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 20),
              Row(
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: kQuaternaryColor,
                    child: ClipOval(
                      child: Image.asset(Assets.mainlogo, height: 44, fit: BoxFit.cover),
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Welcome to Chassis Doctor',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Watch the one-minute tour, then three quick steps.',
                          style: TextStyle(color: _muted, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.only(top: 18, bottom: 12),
                  children: [
                    FadeInUp(
                      child: ValueListenableBuilder<AppConfig?>(
                        valueListenable: AccessPolicy.instance.config,
                        builder: (context, config, _) =>
                            TourVideoCard(url: config?.tourVideoUrl),
                      ),
                    ),
                    const SizedBox(height: 18),
                    for (var i = 0; i < 3; i++)
                      FadeInUp(
                        delay: staggerDelay(i + 1),
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _StepCard(
                            number: i + 1,
                            title: _titles[i],
                            line: _lines[i],
                            done: _done(i),
                            current: next == i,
                            // Later steps open once the ones before are done.
                            onTap: _steps == null || (next != null && i > next)
                                ? null
                                : () => _open(i),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              ElevatedButton(
                onPressed: next == null ? _leave : () => _open(next),
                style: ElevatedButton.styleFrom(
                  backgroundColor: gold,
                  foregroundColor: kPrimaryColor,
                  elevation: 0,
                  minimumSize: const Size.fromHeight(54),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(27)),
                  textStyle: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
                ),
                child: Text(next == null ? 'Go to Home' : _titles[next]),
              ),
              TextButton(
                onPressed: _leave,
                style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                child: const Text(
                  'Skip for now',
                  style: TextStyle(color: _muted, fontSize: 15),
                ),
              ),
              const SizedBox(height: 4),
            ],
          ),
        ),
      ),
    );
  }
}

class _StepCard extends StatelessWidget {
  const _StepCard({
    required this.number,
    required this.title,
    required this.line,
    required this.done,
    required this.current,
    required this.onTap,
  });

  final int number;
  final String title;
  final String line;
  final bool done;
  final bool current;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final gold = kSecondaryColor;
    final grey = !done && !current;
    return PressScale(
      child: Material(
        color: kQuaternaryColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: current ? gold : const Color(0xff3a4c86),
            width: current ? 1.5 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: current || done ? gold : Colors.transparent,
                    border: grey ? Border.all(color: _muted, width: 1.5) : null,
                  ),
                  child: done
                      ? Icon(Icons.check_rounded, size: 20, color: kPrimaryColor)
                      : Text(
                          '$number',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: current ? kPrimaryColor : _muted,
                          ),
                        ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color: grey ? Colors.white.withValues(alpha: 0.85) : Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        line,
                        style: const TextStyle(color: _muted, fontSize: 13, height: 1.35),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "How Setup Help works · 1 min". Plays full screen when the video is set
/// (app_config `tour_video_url`); until then it says the video is coming.
class TourVideoCard extends StatefulWidget {
  const TourVideoCard({super.key, required this.url});

  final String? url;

  @override
  State<TourVideoCard> createState() => _TourVideoCardState();
}

class _TourVideoCardState extends State<TourVideoCard> {
  VideoPlayerController? _preview;

  @override
  void initState() {
    super.initState();
    _loadPreview();
  }

  @override
  void didUpdateWidget(covariant TourVideoCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _preview?.dispose();
      _preview = null;
      _loadPreview();
    }
  }

  // Shows a still frame from the video itself, so the card always matches
  // whatever video is set in app_config.
  Future<void> _loadPreview() async {
    final url = widget.url;
    if (url == null) return;
    final c = VideoPlayerController.networkUrl(Uri.parse(url));
    _preview = c;
    try {
      await c.initialize();
      await c.setVolume(0);
      final len = c.value.duration;
      await c.seekTo(len > const Duration(seconds: 2)
          ? const Duration(seconds: 1)
          : Duration.zero);
      if (mounted && _preview == c) setState(() {});
    } catch (_) {
      // No preview; the plain card still works.
    }
  }

  @override
  void dispose() {
    _preview?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gold = kSecondaryColor;
    final url = widget.url;
    final ready = url != null;
    final c = _preview;
    final showFrame = c != null && c.value.isInitialized;
    return PressScale(
      child: GestureDetector(
        onTap: ready
            ? () => Get.to(() => TourVideoPlayer(url: url), fullscreenDialog: true)
            : null,
        child: Container(
          height: 190,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: const Color(0xff1a2a5e),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: gold.withValues(alpha: 0.6), width: 1.5),
          ),
          child: Column(
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (showFrame)
                      FittedBox(
                        fit: BoxFit.cover,
                        clipBehavior: Clip.hardEdge,
                        child: SizedBox(
                          width: c.value.size.width,
                          height: c.value.size.height,
                          child: VideoPlayer(c),
                        ),
                      ),
                    Center(
                      child: Container(
                        width: showFrame ? 46 : 64,
                        height: showFrame ? 46 : 64,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: ready ? gold : gold.withValues(alpha: 0.35),
                          boxShadow: showFrame
                              ? [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.4),
                                    blurRadius: 10,
                                  ),
                                ]
                              : null,
                        ),
                        child: Icon(
                          Icons.play_arrow_rounded,
                          size: showFrame ? 30 : 40,
                          color: kPrimaryColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                color: kPrimaryColor.withValues(alpha: 0.85),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'How Setup Help works',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Text(
                      ready ? '1 min' : 'Coming soon',
                      style: TextStyle(color: gold, fontSize: 13.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class TourVideoPlayer extends StatefulWidget {
  const TourVideoPlayer({super.key, required this.url});

  final String url;

  @override
  State<TourVideoPlayer> createState() => _TourVideoPlayerState();
}

class _TourVideoPlayerState extends State<TourVideoPlayer> {
  late final VideoPlayerController _c =
      VideoPlayerController.networkUrl(Uri.parse(widget.url));
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _c.addListener(_tick);
    _c.initialize().then((_) => _c.play(), onError: (_) {
      if (mounted) setState(() => _failed = true);
    });
  }

  void _tick() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _c.removeListener(_tick);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = _c.value;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            Center(
              child: _failed
                  ? const Text(
                      "The video couldn't load. Check your connection.",
                      style: TextStyle(color: Colors.white),
                    )
                  : v.isInitialized
                      ? GestureDetector(
                          onTap: () => v.isPlaying ? _c.pause() : _c.play(),
                          child: AspectRatio(
                            aspectRatio: v.aspectRatio,
                            child: VideoPlayer(_c),
                          ),
                        )
                      : CircularProgressIndicator(color: kSecondaryColor),
            ),
            if (v.isInitialized)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: VideoProgressIndicator(
                  _c,
                  allowScrubbing: true,
                  colors: VideoProgressColors(playedColor: kSecondaryColor),
                ),
              ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded, color: Colors.white, size: 28),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
