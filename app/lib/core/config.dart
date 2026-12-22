/// Build-time settings, passed with --dart-define (see README):
///
///   flutter run --release --dart-define=REELS_API=http://192.168.1.20:8000
///
/// Everything except REELS_API is optional: without Firebase the app offers "Continue as guest",
/// without RevenueCat the Pro screen explains that the store is not connected yet.
abstract final class Config {
  /// The AtLast studio (backend). Android emulator: http://10.0.2.2:8000 reaches your computer.
  static const apiBase = String.fromEnvironment('REELS_API', defaultValue: 'http://10.0.2.2:8000');
  static const apiKey = String.fromEnvironment('REELS_KEY');

  // Firebase (sign in with Apple / Google / email). Either add GoogleService-Info.plist and
  // google-services.json to the native projects, or pass these four values.
  static const firebaseApiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const firebaseAppIdIos = String.fromEnvironment('FIREBASE_APP_ID_IOS');
  static const firebaseAppIdAndroid = String.fromEnvironment('FIREBASE_APP_ID_ANDROID');
  static const firebaseProjectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const firebaseSenderId = String.fromEnvironment('FIREBASE_SENDER_ID');
  static const firebaseIosBundleId = String.fromEnvironment('FIREBASE_IOS_BUNDLE_ID');

  /// Google sign-in: the "Web client ID" from Firebase > Authentication > Google (Android needs it),
  /// and the iOS client ID (also add its reversed form as a URL scheme in Info.plist).
  static const googleServerClientId = String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');
  static const googleIosClientId = String.fromEnvironment('GOOGLE_IOS_CLIENT_ID');

  // RevenueCat public SDK keys (Project settings > API keys).
  static const revenueCatIos = String.fromEnvironment('REVENUECAT_IOS_KEY');
  static const revenueCatAndroid = String.fromEnvironment('REVENUECAT_ANDROID_KEY');
  static const proEntitlement = String.fromEnvironment('REVENUECAT_ENTITLEMENT', defaultValue: 'pro');
  static const studioEntitlement = String.fromEnvironment('REVENUECAT_STUDIO_ENTITLEMENT', defaultValue: 'studio');

  // RevenueCat offerings (see README "Plans"): Pro monthly/yearly, Studio monthly/yearly, picture packs.
  static const proOffering = String.fromEnvironment('REVENUECAT_PRO_OFFERING', defaultValue: 'default');
  static const studioOffering = String.fromEnvironment('REVENUECAT_STUDIO_OFFERING', defaultValue: 'studio');
  static const packsOffering = String.fromEnvironment('REVENUECAT_PACKS_OFFERING', defaultValue: 'packs');

  // Placeholder prices shown before the stores are connected (set the real ones in the stores).
  static const plans = {
    'pro': (monthly: r'$9.99', yearly: r'$59.99', perMonth: r'$5.00', pictures: 100),
    'studio': (monthly: r'$29.99', yearly: r'$299.99', perMonth: r'$25.00', pictures: 500),
  };

  static const termsUrl = String.fromEnvironment('TERMS_URL', defaultValue: '$apiBase/terms');
  static const privacyUrl = String.fromEnvironment('PRIVACY_URL', defaultValue: '$apiBase/privacy');
}
