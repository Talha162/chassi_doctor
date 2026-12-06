class RevenueCatConfig {
  RevenueCatConfig._();

  static const String entitlementId = 'all_access';
  static const String offeringId = 'default';

  static const String iosPublicSdkKey = String.fromEnvironment(
    'REVENUECAT_IOS_PUBLIC_SDK_KEY',
    defaultValue: 'appl_FIMEVQmNenhxBiPDrUsnCBQpddK',
  );
  // RevenueCat app "Chassis Doctor (Play Store)". Android only shows the
  // paywall once `hard_paywall_android` is on in app_config.
  static const String androidPublicSdkKey = String.fromEnvironment(
    'REVENUECAT_ANDROID_PUBLIC_SDK_KEY',
    defaultValue: 'goog_fjvwbRRyTiWHoztMTfObtsDiTrF',
  );

  static bool get hasAnyPlatformKey =>
      iosPublicSdkKey.isNotEmpty || androidPublicSdkKey.isNotEmpty;
}
