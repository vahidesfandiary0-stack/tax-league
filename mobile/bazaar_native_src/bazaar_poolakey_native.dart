import 'package:flutter_poolakey/flutter_poolakey.dart';

class BazaarPoolakeyBridge {
  static const bool isAvailable = true;

  static Future<void> connect({
    required void Function() onConnected,
    required void Function() onFailed,
    required void Function() onDisconnected,
  }) {
    // Local signature checks are intentionally disabled: the backend verifies
    // every purchase directly with CafeBazaar before granting subscription access.
    return FlutterPoolakey.connect(
      null,
      onSucceed: onConnected,
      onFailed: onFailed,
      onDisconnected: onDisconnected,
    );
  }

  static Future<Map<String, dynamic>> subscribe(String productId) async {
    final purchase = await FlutterPoolakey.subscribe(productId);
    return {
      'product_id': purchase.productId,
      'purchase_token': purchase.purchaseToken,
      'purchased': purchase.purchaseState == PurchaseState.PURCHASED,
    };
  }

  static Future<List<Map<String, dynamic>>> restore() async {
    final inventory = await FlutterPoolakey.getAllSubscribedProducts();
    return inventory.map((purchase) => {
      'product_id': purchase.productId,
      'purchase_token': purchase.purchaseToken,
      'purchased': purchase.purchaseState == PurchaseState.PURCHASED,
    }).toList();
  }

  static Future<void> disconnect() => FlutterPoolakey.disconnect();
}
