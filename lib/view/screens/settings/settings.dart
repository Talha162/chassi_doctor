import 'package:motorsport/config/routes/routes.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:motorsport/utils/app_error.dart';
import 'package:motorsport/utils/motion.dart';
import 'package:motorsport/utils/app_snackbar.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:motorsport/config/theme/theme_controller.dart';
import 'package:motorsport/constants/app_colors.dart';
import 'package:motorsport/constants/app_images.dart';
import 'package:motorsport/constants/app_sizes.dart';
import 'package:motorsport/main.dart';
import 'package:motorsport/models/app_user.dart';
import 'package:motorsport/services/auth/auth_service.dart';
import 'package:motorsport/services/notification_service.dart';
import 'package:motorsport/services/supabase/supabase_client_service.dart';
import 'package:motorsport/view/screens/settings/edit_profile.dart';
import 'package:motorsport/view/screens/settings/privacy_policy.dart';
import 'package:motorsport/view/widget/common_image_view_widget.dart';
import 'package:motorsport/view/widget/modern_ui.dart';
import 'package:motorsport/view/widget/my_text_widget.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class Settings extends StatefulWidget {
  const Settings({super.key, this.showBackButton = false});

  final bool showBackButton;

  @override
  State<Settings> createState() => _SettingsState();
}

class _SettingsState extends State<Settings> {
  final AuthService _authService = AuthService();
  final SupabaseService _service = SupabaseService.instance;

  AppUser? _user;
  bool _isLoadingUser = true;
  bool _notificationsEnabled = true;
  bool _isUpdatingNotificationPreference = false;
  bool _isDeletingAccount = false;

  @override
  void initState() {
    super.initState();
    _loadUser();
    _loadNotificationPreference();
  }

  Future<void> _loadUser() async {
    try {
      setState(() => _isLoadingUser = true);
      final current = await _service.getCurrentUserProfile();
      setState(() {
        _user = current;
      });
    } catch (e) {
      debugPrint('Error loading user profile in Settings: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoadingUser = false);
      }
    }
  }

  Future<void> _loadNotificationPreference() async {
    final enabled = await NotificationService.instance
        .areNotificationsEnabled();
    if (!mounted) return;
    setState(() {
      _notificationsEnabled = enabled;
    });
  }

  Future<void> _setNotificationsEnabled(bool value) async {
    AppHaptics.tap();
    final userId = Supabase.instance.client.auth.currentUser?.id;
    setState(() => _isUpdatingNotificationPreference = true);

    try {
      await NotificationService.instance.setNotificationsEnabled(
        value,
        userId: userId,
      );
      if (!mounted) return;
      if (value) {
        // Turning on in the app does nothing if iOS/Android has notifications
        // blocked for Chassis Doctor; say so instead of showing a fake "on".
        final settings = await FirebaseMessaging.instance
            .getNotificationSettings();
        if (!mounted) return;
        if (settings.authorizationStatus == AuthorizationStatus.denied) {
          await NotificationService.instance.setNotificationsEnabled(false);
          if (!mounted) return;
          setState(() => _notificationsEnabled = false);
          showInfoSnackbar(
            'Notifications are blocked for Chassis Doctor. Turn them on in '
            'your phone Settings, then try again.',
            title: 'Notifications are off',
          );
          return;
        }
      }
      setState(() {
        _notificationsEnabled = value;
      });
      showSuccessSnackbar(
        value ? 'Push notifications are on.' : 'Push notifications are off.',
      );
    } catch (e) {
      if (!mounted) return;
      showErrorSnackbar(
        friendlyError(e),
        title: "Couldn't change notifications",
      );
    } finally {
      if (mounted) {
        setState(() => _isUpdatingNotificationPreference = false);
      }
    }
  }

  Future<void> _logout() async {
    try {
      await _authService.signOut();
      Get.offAllNamed(AppLinks.welcome);
    } catch (e) {
      showErrorSnackbar(friendlyError(e), title: "Couldn't log out");
    }
  }

  Future<void> _deleteAccount() async {
    if (_isDeletingAccount) return;

    Navigator.of(context).pop();
    setState(() => _isDeletingAccount = true);

    try {
      await _authService.deleteCurrentAccount();
      if (!mounted) return;
      showSuccessSnackbar('Your account has been deleted.');
      Get.offAllNamed(AppLinks.welcome);
    } catch (e) {
      if (!mounted) return;
      showErrorSnackbar(
        friendlyError(e),
        title: "Couldn't delete your account",
      );
    } finally {
      if (mounted) {
        setState(() => _isDeletingAccount = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeController = Get.find<ThemeController>();

    return Obx(
      () => AppPageScaffold(
        title: 'Settings',
        showBack: widget.showBackButton,
        body: ListView(
          padding: AppSizes.DEFAULT,
          physics: const BouncingScrollPhysics(),
          children: [
            const SizedBox(height: 16),

            // ---------- HEADER (stable height, better UX) ----------
            FadeInUp(child: _buildHeader()),

            // ---------- FIRST SETTINGS CARD ----------
            FadeInUp(
              delay: const Duration(milliseconds: 120),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: kQuaternaryColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _SettingsTile(
                      imagePath: Assets.imagesProfile,
                      title: 'Profile information',
                      onTap: () async {
                        final updated = await Get.to(() => const EditProfile());
                        if (updated != null) {
                          _loadUser();
                        }
                      },
                    ),
                    const _Divider(),
                    _SettingsTile(
                      imagePath: Assets.imagesNotifications,
                      title: 'Push notification',
                      trailing: Transform.scale(
                        scale: 0.65,
                        alignment: Alignment.centerRight,
                        child: Container(
                          margin: const EdgeInsets.only(right: 10),
                          height: 20 / 0.65,
                          width: 20 / 0.65,
                          child: CupertinoSwitch(
                            value: _notificationsEnabled,
                            thumbColor: kPrimaryColor,
                            activeTrackColor: kSecondaryColor,
                            onChanged: _isUpdatingNotificationPreference
                                ? null
                                : _setNotificationsEnabled,
                          ),
                        ),
                      ),
                      onTap: _isUpdatingNotificationPreference
                          ? null
                          : () => _setNotificationsEnabled(
                              !_notificationsEnabled,
                            ),
                    ),

                    const _Divider(),
                    _SettingsTile(
                      imagePath: Assets.imagesData,
                      title: 'Data and Privacy',
                      onTap: () {
                        Get.to(() => const PrivacyPolicy());
                      },
                    ),
                    const _Divider(),
                    _SettingsTile(
                      imagePath: Assets.imagesTheme,
                      title: themeController.isDarkMode
                          ? 'Switch to Blue Theme'
                          : 'Switch to Dark Theme',
                      onTap: () {
                        AppHaptics.tap();
                        themeController.toggleTheme();
                      },
                      trailing: Transform.scale(
                        scale: 0.65,
                        alignment: Alignment.centerRight,
                        child: Container(
                          margin: const EdgeInsets.only(right: 10),
                          height: 20 / 0.65,
                          width: 20 / 0.65,
                          child: CupertinoSwitch(
                            value: themeController.isDarkMode,
                            thumbColor: kPrimaryColor,
                            activeTrackColor: kSecondaryColor,
                            onChanged: (bool value) {
                              AppHaptics.tap();
                              themeController.toggleTheme();
                            },
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 12),

            // ---------- SECOND SETTINGS CARD ----------
            FadeInUp(
              delay: const Duration(milliseconds: 220),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: kQuaternaryColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _SettingsTile(
                      imagePath: Assets.imagesLogout,
                      title: 'Logout',
                      onTap: () {
                        showCupertinoModalPopup(
                          context: context,
                          builder: (context) => Theme(
                            data: Theme.of(context).copyWith(
                              cupertinoOverrideTheme: CupertinoThemeData(
                                scaffoldBackgroundColor: kPrimaryColor,
                              ),
                            ),
                            child: CupertinoAlertDialog(
                              title: Column(
                                children: [
                                  Image.asset(
                                    Assets.imagesLogoutIcon,
                                    height: 38,
                                  ),
                                  const SizedBox(height: 8),
                                  MyText(
                                    text: 'Logout',
                                    size: 16,
                                    color: Colors.black,
                                    weight: FontWeight.w700,
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 6),
                                  MyText(
                                    text: 'Do you really want to logout?',
                                    size: 12,
                                    color: Colors.black,
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                              ),
                              content: Container(),
                              actions: [
                                CupertinoDialogAction(
                                  child: MyText(
                                    text: 'Cancel',
                                    size: 14,
                                    color: Colors.black,
                                  ),
                                  onPressed: () => Navigator.of(context).pop(),
                                ),
                                CupertinoDialogAction(
                                  child: MyText(
                                    text: 'Logout',
                                    size: 14,
                                    color: CupertinoColors.destructiveRed,
                                  ),
                                  isDestructiveAction: true,
                                  onPressed: () {
                                    _logout();
                                  },
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                    const _Divider(),
                    _SettingsTile(
                      imagePath: Assets.imagesDelete,
                      title: 'Delete Account',
                      onTap: () {
                        showCupertinoModalPopup(
                          context: context,
                          builder: (context) => Theme(
                            data: Theme.of(context).copyWith(
                              cupertinoOverrideTheme: CupertinoThemeData(
                                scaffoldBackgroundColor: kPrimaryColor,
                              ),
                            ),
                            child: CupertinoAlertDialog(
                              title: Column(
                                children: [
                                  Image.asset(
                                    Assets.imagesDeleteProfile,
                                    height: 38,
                                  ),
                                  const SizedBox(height: 8),
                                  MyText(
                                    text: 'Delete Account',
                                    size: 16,
                                    color: Colors.black,
                                    weight: FontWeight.w700,
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 6),
                                  MyText(
                                    text:
                                        'Are you sure you want to delete your account? This will permanently erase your account.',
                                    size: 12,
                                    color: Colors.black,
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                              ),
                              content: Container(),
                              actions: [
                                CupertinoDialogAction(
                                  child: MyText(
                                    text: 'Cancel',
                                    size: 14,
                                    color: Colors.black,
                                  ),
                                  onPressed: () => Navigator.of(context).pop(),
                                ),
                                CupertinoDialogAction(
                                  child: MyText(
                                    text: 'Delete',
                                    size: 14,
                                    color: CupertinoColors.destructiveRed,
                                  ),
                                  isDestructiveAction: true,
                                  onPressed: () {
                                    _deleteAccount();
                                  },
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 12),

            // // ---------- DEMO ADMIN CARD ----------
            // Container(
            //   padding: const EdgeInsets.all(12),
            //   decoration: BoxDecoration(
            //     color: Color(0xffE8618C).withAlpha(51),
            //     borderRadius: BorderRadius.circular(12),
            //     border: Border.all(color: Color(0xffE8618C), width: 1),
            //   ),
            //   child: _SettingsTile(
            //     imagePath: Assets.imagesSettings,
            //     title: 'Demo Admin (Recommendations)',
            //     onTap: () {
            //       Get.to(() => const DemoAdminRecommendationsScreen());
            //     },
            //   ),
            // ),
          ],
        ),
      ),
    );
  }

  /// Header widget that keeps a fixed layout but shows a subtle loader overlay
  /// while user data is being fetched.
  Widget _buildHeader() {
    final isLoading = _isLoadingUser;
    final avatarUrl = _user?.avatarUrl ?? dummyImg;
    final name = _user?.fullName ?? (isLoading ? 'Loading...' : 'Your name');
    final email = _user?.email ?? (isLoading ? '' : '');

    return Column(
      children: [
        Center(
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                decoration: BoxDecoration(
                  border: Border.all(color: kSecondaryColor, width: 4),
                  shape: BoxShape.circle,
                ),
                child: ClipOval(
                  child: SizedBox(
                    height: 120,
                    width: 120,
                    child: CommonImageView(
                      height: 120,
                      width: 120,
                      radius: 100,
                      fit: BoxFit.cover,
                      url: avatarUrl,
                    ),
                  ),
                ),
              ),
              if (isLoading)
                const Shimmer(
                  child: SkeletonBox(width: 120, height: 120, radius: 60),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (isLoading && _user == null)
          const Shimmer(
            child: Column(
              children: [
                SkeletonBox(width: 150, height: 18),
                SizedBox(height: 10),
                SkeletonBox(width: 190, height: 13),
              ],
            ),
          )
        else
          MyText(
            text: name,
            size: 18,
            weight: FontWeight.bold,
            textAlign: TextAlign.center,
          ),
        const SizedBox(height: 8),
        if (email.isNotEmpty)
          MyText(
            text: email,
            size: 14,
            textAlign: TextAlign.center,
            color: kTertiaryColor.withValues(alpha: 0.8),
            paddingBottom: 30,
          )
        else
          const SizedBox(height: 30),
      ],
    );
  }
}

class _SettingsTile extends StatelessWidget {
  final String imagePath;
  final String title;
  final VoidCallback? onTap;
  final Widget? trailing;

  const _SettingsTile({
    required this.imagePath,
    required this.title,
    this.onTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Row(
        children: [
          Image.asset(imagePath, height: 24, color: kTertiaryColor),
          const SizedBox(width: 12),
          Expanded(
            child: MyText(text: title, size: 16, weight: FontWeight.w500),
          ),
          trailing ?? const SizedBox(),
        ],
      ),
    );
  }
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 1,
      color: kBorderColor2,
      margin: const EdgeInsets.symmetric(vertical: 12),
    );
  }
}
