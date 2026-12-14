/// App-wide settings. Change [storeUrl] to point the app at another store
/// (for example a staging copy). It must be https and have no trailing slash.
class AppConfig {
  static const String storeUrl = String.fromEnvironment(
    'STORE_URL',
    defaultValue: 'https://akshay.aristo.org.in',
  );

  static const String storeName = 'The Short Listed';

  /// Shown on the bag and checkout when the companion plugin is not installed.
  static const List<String> codBlockedStatesFallback = ['UP', 'BR'];

  /// WhatsApp support number in international format without "+", or empty.
  static const String whatsappNumber = '';
}
