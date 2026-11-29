import 'dart:io';

class LegalConfig {
  LegalConfig._();

  static const privacyPolicyUrl =
      'https://doc-hosting.flycricket.io/chassis-doctor-privacy-policy/570d3225-1aff-47fa-833c-97b19bb0cc3a/privacy';
  static const privacyContactEmail = 'hello@chassisdoctor.co.uk';
  /// Apple's standard EULA on iOS; the website's terms on Android.
  static String get termsOfUseUrl => Platform.isIOS
      ? 'https://www.apple.com/legal/internet-services/itunes/dev/stdeula/'
      : 'https://chassis-doctor.com/terms';
}
