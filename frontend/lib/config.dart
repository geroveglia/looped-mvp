class AppConfig {
  /// Base API URL for all backend requests.
  ///
  /// Defaults to the production API so release builds work with no extra flags.
  /// Override per environment with --dart-define, e.g.:
  ///   Android Emulator:  flutter run --dart-define=API_URL=http://10.0.2.2:3000
  ///   Physical Device:   flutter run --dart-define=API_URL=http://192.168.1.XX:3000
  static const String baseUrl = String.fromEnvironment(
    'API_URL',
    defaultValue: 'https://looped-api-q8lq.onrender.com',
  );

  /// Google Sign-In Client ID for OAuth authentication.
  static const String googleClientId = '71666521444-lkcv3d737qu8oqbg17md5cjf99d5o29v.apps.googleusercontent.com';

  /// Facebook App ID, required by Instagram to accept an ADD_TO_STORY intent.
  ///
  /// With a real id here, the "Instagram Stories" button opens the Stories
  /// composer directly (see InstagramShareService). While it is empty, that
  /// button falls back to the native OS share sheet, from which the user can
  /// still pick Instagram by hand.
  ///
  /// TODO: create an app at https://developers.facebook.com/ and paste its id.
  static const String facebookAppId = '';
}
