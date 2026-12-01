// Default bridge for Google Play, web, and non-Bazaar builds.
// The CafeBazaar-only release workflow swaps this import for the native bridge.
class BazaarPoolakeyBridge {
  static const bool isAvailable = false;

  static Future<void> connect({
    required void Function() onConnected,
    required void Function() onFailed,
    required void Function() onDisconnected,
  }) async {
    throw UnsupportedError('پرداخت کافه‌بازار در این نسخه فعال نیست.');
  }

  static Future<Map<String, dynamic>> subscribe(String productId) async {
    throw UnsupportedError('پرداخت کافه‌بازار در این نسخه فعال نیست.');
  }

  static Future<List<Map<String, dynamic>>> restore() async {
    throw UnsupportedError('بازیابی خرید بازار در این نسخه فعال نیست.');
  }

  static Future<void> disconnect() async {}
}
