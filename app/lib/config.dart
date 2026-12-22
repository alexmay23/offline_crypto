/// Build-time configuration.
///
/// Pass values with `--dart-define=BASE_URL=https://...`. Do not commit real
/// production endpoints or secrets as defaults.
class AppConfig {
  static const String defaultBaseUrl = 'https://api.example.com/';

  final String baseUrl;

  const AppConfig({required this.baseUrl});

  factory AppConfig.fromEnv() {
    const baseUrl = String.fromEnvironment(
      'BASE_URL',
      defaultValue: defaultBaseUrl,
    );
    return const AppConfig(baseUrl: baseUrl);
  }
}
