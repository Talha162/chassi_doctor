import 'package:flutter/services.dart';
import 'package:motorsport/utils/motion.dart';
import 'package:flutter/material.dart';
import 'package:motorsport/view/screens/geometry/geometry.dart';
import 'package:get/get.dart';
import 'package:motorsport/constants/app_colors.dart';
import 'package:motorsport/constants/app_images.dart';
import 'package:motorsport/constants/app_sizes.dart';
import 'package:motorsport/models/app_user.dart';
import 'package:motorsport/models/track_configuration.dart' as track_models;
import 'package:motorsport/services/supabase/supabase_client_service.dart';
import 'package:motorsport/view/screens/auth/sign_up/track_configuration.dart'
    as track_ui;
import 'package:motorsport/view/screens/home/identify_issues.dart';
import 'package:motorsport/view/screens/notifications/notifications_screen.dart';
import 'package:motorsport/view/widget/custom_app_bar_widget.dart';
import 'package:motorsport/view/widget/my_text_widget.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../learning_hub/learning_hub.dart';
import 'package:motorsport/services/account_service.dart';
import 'package:motorsport/view/screens/setup_log/setup_log.dart';

class Home extends StatefulWidget {
  const Home({super.key});

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  final SupabaseService _service = SupabaseService.instance;

  AppUser? _user;
  bool _isLoadingUser = true;
  track_models.TrackConfiguration? _latestConfig;
  bool _isLoadingConfig = true;
  String _note = '';
  bool _isLoadingEvent = true;
  String? _lastTip;

  late final _buttons = <({String title, String subtitle, String? image, IconData? icon, VoidCallback onTap})>[
    (
      title: 'Setup Help',
      subtitle: 'Fix a handling issue',
      image: Assets.mainlogo,
      icon: null,
      onTap: _openSetupHelp,
    ),
    (
      title: 'Setup Log',
      subtitle: 'Record each session',
      image: null,
      icon: Icons.fact_check_outlined,
      onTap: () => _openLog(),
    ),
    (
      title: 'Start Learning',
      subtitle: 'Motorsport University',
      image: Assets.imagesLogo,
      icon: null,
      onTap: () => Get.to(() => LearningHub()),
    ),
    (
      title: 'Geometry Tools',
      subtitle: 'Free calculators',
      image: null,
      icon: Icons.architecture_rounded,
      onTap: () => Get.to(() => const Geometry()),
    ),
  ];

  @override
  void initState() {
    super.initState();
    _loadUser();
    _loadLatestConfig();
    _loadEvent();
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
  }

  /// Setup Help asks for the event once (or the driver skips), so the tip
  /// they try can go into that event's Setup Log.
  Future<void> _openSetupHelp() async {
    await ensureCurrentEvent(context, allowSkip: true);
    if (!mounted) return;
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
      setState(() => _isLoadingConfig = true);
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
      if (latest != null) {
        final historyNote = await _service.getHistoryNote(
          userId: userId,
          sourceType: 'track',
          sourceId: 'track-${latest.id}',
        );
        if (!mounted) return;
        setState(() => _note = historyNote?.note ?? '');
      }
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

  String get _greetingName {
    if (_isLoadingUser) return 'Driver';
    final full = _user?.fullName;
    if (full == null || full.trim().isEmpty) return 'Driver';
    return full.trim().split(' ').first;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: simpleAppBar(
        title: 'Chassis Doctor',
        centerTitle: false,
        leadingWidth: 88,
        // Profile avatar on the LEFT
        leading: GestureDetector(
          // onTap: () async {
          //   final _ = await Get.to(() => const Settings(showBackButton: true));
          //   _loadUser(); // refresh after returning
          // },
          child: Padding(
            padding: const EdgeInsets.only(left: 16),
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Container(
                //   decoration: BoxDecoration(
                //     shape: BoxShape.circle,
                //     border: Border.all(color: kSecondaryColor, width: 2),
                //   ),
                //   child: ClipOval(
                //     child: SizedBox(
                //       height: 32,
                //       width: 32,
                //       child: CommonImageView(
                //         height: 32,
                //         width: 32,
                //         radius: 100,
                //         url: avatarUrl, // 👈 dynamic user avatar or default
                //         fit: BoxFit.cover,
                //       ),
                //     ),
                //   ),
                // ),
                // Small loading overlay if user is loading
                // if (_isLoadingUser)
                //   Container(
                //     height: 32,
                //     width: 32,
                //     decoration: BoxDecoration(
                //       color: Colors.black.withOpacity(0.25),
                //       shape: BoxShape.circle,
                //     ),
                //     child: const SizedBox(
                //       height: 14,
                //       width: 14,
                //       child: CircularProgressIndicator(strokeWidth: 2),
                //     ),
                //   ),
                CircleAvatar(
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
              ],
            ),
          ),
        ),

        // Notification icon on RIGHT side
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

      body: ListView(
        shrinkWrap: true,
        padding: AppSizes.DEFAULT,
        physics: const BouncingScrollPhysics(),
        children: [
          FadeInUp(
            delay: const Duration(milliseconds: 0),
            child: Text(
              "Hey $_greetingName!",
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 15),

          FadeInUp(
            delay: const Duration(milliseconds: 80),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                height: 180,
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
                      top: 18,
                      right: 16,
                      left: 120,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0x9A5B3A92),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'Chassis Setup Made Simple.',
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                shadows: [
                                  Shadow(
                                    color: Color(0xCC000000),
                                    blurRadius: 8,
                                    offset: Offset(0, 2),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Live Race Car Setup Feedback\nin your hands 24/7.',
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              color: Color(0xFFE6E8FF),
                              fontSize: 12,
                              height: 1.3,
                              fontWeight: FontWeight.w500,
                              shadows: [
                                Shadow(
                                  color: Color(0xB3000000),
                                  blurRadius: 6,
                                  offset: Offset(0, 1),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),

          GridView.count(
            shrinkWrap: true,
            padding: AppSizes.ZERO,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 1.32,
            children: [
              for (final (i, b) in _buttons.indexed)
                FadeInUp(
                  delay: staggerDelay(i),
                  child: _HomeButton(
                    title: b.title,
                    subtitle: b.subtitle,
                    image: b.image,
                    icon: b.icon,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      b.onTap();
                    },
                  ),
                ),
            ],
          ),
          const SizedBox(height: 20),
          FadeInUp(
            delay: const Duration(milliseconds: 220),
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
          const SizedBox(height: 16),
          FadeInUp(
            delay: const Duration(milliseconds: 280),
            child: _MyCarCard(
              config: _latestConfig,
              loading: _isLoadingConfig,
              note: _note,
              onEdit: _editTrackConfiguration,
            ),
          ),
          const SizedBox(height: 18),
          // Center(child: Image.asset(Assets.imagesChassisDoc, height: 36)),
          const SizedBox(height: 20),

          // // Recent Activity card (unchanged)
          // Container(
          //   width: Get.width,
          //   padding: const EdgeInsets.all(10),
          //   decoration: BoxDecoration(
          //     border: Border.all(color: kBorderColor2, width: 1),
          //     color: kQuaternaryColor,
          //     borderRadius: BorderRadius.circular(12),
          //   ),
          //   child: Column(
          //     crossAxisAlignment: CrossAxisAlignment.stretch,
          //     children: [
          //        MyText(
          //         text: 'Recent Activity',
          //         size: 14,
          //         weight: FontWeight.w700,
          //       ),
          //       const SizedBox(height: 12),
          //       Row(
          //         children: [
          //           Image.asset(Assets.imagesSelected, height: 20),
          //            Expanded(
          //             child: MyText(
          //               paddingLeft: 8,
          //               text:
          //               'Chassis Doctor Diagnosis completed for poor traction',
          //               size: 12,
          //               weight: FontWeight.w500,
          //             ),
          //           ),
          //         ],
          //       ),
          //       MyText(
          //         paddingTop: 2,
          //         textAlign: TextAlign.end,
          //         text: '2 hours ago',
          //         size: 10,
          //         color: kTertiaryColor.withValues(alpha: 0.5),
          //       ),
          //       const SizedBox(height: 12),
          //       Row(
          //         children: [
          //           Image.asset(Assets.imagesTc, height: 20),
          //            Expanded(
          //             child: MyText(
          //               paddingLeft: 8,
          //               text:
          //               'Track configuration updated to "Nürburgring - Wet.',
          //               size: 12,
          //               weight: FontWeight.w500,
          //             ),
          //           ),
          //         ],
          //       ),
          //       MyText(
          //         paddingTop: 2,
          //         textAlign: TextAlign.end,
          //         text: '2 hours ago',
          //         size: 10,
          //         color: kTertiaryColor.withValues(alpha: 0.5),
          //       ),
          //       const SizedBox(height: 12),
          //       Row(
          //         children: [
          //           Image.asset(Assets.imagesInfo, height: 20),
          //            Expanded(
          //             child: MyText(
          //               paddingLeft: 8,
          //               text:
          //               'New learning module "Suspension Basics" added.',
          //               size: 12,
          //               weight: FontWeight.w500,
          //             ),
          //           ),
          //         ],
          //       ),
          //       MyText(
          //         paddingTop: 2,
          //         textAlign: TextAlign.end,
          //         text: '2 hours ago',
          //         size: 10,
          //         color: kTertiaryColor.withValues(alpha: 0.5),
          //       ),
          //       const SizedBox(height: 12),
          //     ],
          //   ),
          // ),
        ],
      ),
    );
  }
}


/// One of the four home buttons.
class _HomeButton extends StatelessWidget {
  const _HomeButton({
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.image,
    this.icon,
  });

  final String title;
  final String subtitle;
  final String? image;
  final IconData? icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final gold = kSecondaryColor;
    return PressScale(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
          decoration: BoxDecoration(
            border: Border.all(color: kBorderColor2),
            color: kQuaternaryColor,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Stack(
            children: [
              Positioned(
                bottom: -10,
                right: -4,
                child: Image.asset(Assets.imagesCardBg, height: 58),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: image != null
                        ? kPrimaryColor
                        : gold.withValues(alpha: 0.16),
                    child: image != null
                        ? ClipOval(
                            child: Image.asset(image!, height: 48, fit: BoxFit.contain),
                          )
                        : Icon(icon, color: gold, size: 26),
                  ),
                  const Spacer(),
                  MyText(text: title, size: 14.5, weight: FontWeight.w700),
                  MyText(
                    paddingTop: 2,
                    text: subtitle,
                    size: 11.5,
                    maxLines: 1,
                    textOverflow: TextOverflow.ellipsis,
                    color: kTertiaryColor.withValues(alpha: 0.7),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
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

/// The car, driver and configuration shared with the website.
class _MyCarCard extends StatelessWidget {
  const _MyCarCard({
    required this.config,
    required this.loading,
    required this.note,
    required this.onEdit,
  });

  final track_models.TrackConfiguration? config;
  final bool loading;
  final String note;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final c = config;
    final name = [
      c?.displayName ?? 'My car',
      if ((c?.carNumber ?? '').isNotEmpty) 'No. ${c!.carNumber}',
    ].join(' · ');
    final track = [?c?.trackType, ?c?.surfaceType, ?c?.weatherCondition];
    final car = [
      if (c?.enginePosition != null) '${c!.enginePosition} engine',
      ?c?.driveType,
      if (c?.aerofoils != null) c!.aerofoils == 'Yes' ? 'Aerofoils' : 'No aerofoils',
    ];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: MyText(text: 'Track & car type', size: 17, weight: FontWeight.w700)),
              OutlinedButton(
                onPressed: onEdit,
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: kSecondaryColor),
                  minimumSize: const Size(72, 32),
                ),
                child: const Text('Edit'),
              ),
            ],
          ),
          if (loading && c == null)
            _line('Loading…')
          else if (c == null)
            _line('Not set yet. Tap Edit to add your car once: the app and the website both use it.')
          else ...[
            _line(name, strong: true),
            if ((c.driverName ?? '').isNotEmpty)
              _line('Driver: ${c.driverName}', icon: Icons.person_outline_rounded),
            if (track.isNotEmpty) _line(track.join(' · '), icon: Icons.flag_circle_outlined),
            if (car.isNotEmpty) _line(car.join(' · '), icon: Icons.directions_car_outlined),
            if (note.isNotEmpty) _line(note, icon: Icons.sticky_note_2_outlined),
          ],
        ],
      ),
    );
  }
}
