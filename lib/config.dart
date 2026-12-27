/// App-wide settings. Change [storeUrl] to point the app at another store
/// (for example a staging copy). It must be https and have no trailing slash.
class AppConfig {
  static const String storeUrl = String.fromEnvironment(
    'STORE_URL',
    defaultValue: 'https://akshay.aristo.org.in',
  );

  /// The store's own "Lost your password?" page. Update it if the address of
  /// the My Account page changes in WooCommerce > Settings > Advanced.
  static const String lostPasswordUrl = '$storeUrl/my-account-3/lost-password/';

  static const String storeName = 'The Short Listed';

  /// Shown on the bag and checkout when the companion plugin is not installed.
  static const List<String> codBlockedStatesFallback = ['UP', 'BR'];

  /// WhatsApp support number in international format without "+", or empty.
  static const String whatsappNumber = '';
}
