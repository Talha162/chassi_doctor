class RevenueCatConfig {
  RevenueCatConfig._();

  static const String entitlementId = 'all_access';
  static const String offeringId = 'default';

  static const String iosPublicSdkKey = String.fromEnvironment(
    'REVENUECAT_IOS_PUBLIC_SDK_KEY',
    defaultValue: 'appl_FIMEVQmNenhxBiPDrUsnCBQpddK',
  );
  // Paste the RevenueCat Google Play key (starts with goog_) here.
  // Until it is set, Android skips the paywall and stays free.
  static const String androidPublicSdkKey = String.fromEnvironment(
    'REVENUECAT_ANDROID_PUBLIC_SDK_KEY',
    defaultValue: '',
  );

  static bool get hasAnyPlatformKey =>
      iosPublicSdkKey.isNotEmpty || androidPublicSdkKey.isNotEmpty;
}
