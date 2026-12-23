import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb, debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SubscriptionNotifier extends Notifier<bool> {
  static const String _prefIsProKey = 'is_pro_subscribed';

  // iOS App Store (支援大楷) vs Android Google Play (強制全小楷)
  static String get monthlyProductId {
    if (!kIsWeb && Platform.isAndroid) {
      return 'com.ericlai.helperpayroll.pro.monthly';
    }
    return 'com.ericlai.helperPayroll.pro.monthly';
  }

  static String get yearlyProductId {
    if (!kIsWeb && Platform.isAndroid) {
      return 'com.ericlai.helperpayroll.pro.yearly';
    }
    return 'com.ericlai.helperPayroll.pro.yearly';
  }

  static Set<String> get productIds => {
        monthlyProductId,
        yearlyProductId,
      };

  StreamSubscription<List<PurchaseDetails>>? _purchaseSub;

  @override
  bool build() {
    ref.onDispose(() {
      _purchaseSub?.cancel();
    });

    // if (kDebugMode) {
    //   return true; // 僅限 Debug 模式截圖／開發測試用
    // }

    _loadSavedStatus();
    _initPurchaseListener();
    return false;
  }

  Future<void> _loadSavedStatus() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getBool(_prefIsProKey) ?? false;
    if (saved) {
      state = true;
    }
  }

  Future<void> _saveProStatus(bool value) async {
    state = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefIsProKey, value);
  }

  void _initPurchaseListener() {
    if (kIsWeb) return;
    final iap = InAppPurchase.instance;
    _purchaseSub = iap.purchaseStream.listen(
      (purchases) async {
        for (final purchase in purchases) {
          if (purchase.status == PurchaseStatus.purchased ||
              purchase.status == PurchaseStatus.restored) {
            if (productIds.contains(purchase.productID)) {
              await _saveProStatus(true);
            }
          } else if (purchase.status == PurchaseStatus.error) {
            debugPrint('⚠️ 內購錯誤: ${purchase.error}');
          }

          if (purchase.pendingCompletePurchase) {
            await iap.completePurchase(purchase);
          }
        }
      },
      onError: (Object error) {
        debugPrint('⚠️ purchaseStream 錯誤: $error');
      },
    );
  }

  /// 從 App Store / Google Play 讀取真實價格與商品資料
  Future<List<ProductDetails>> fetchProducts() async {
    if (kIsWeb) return [];
    final iap = InAppPurchase.instance;
    final available = await iap.isAvailable();
    if (!available) return [];

    final response = await iap.queryProductDetails(productIds);
    if (response.error != null) {
      debugPrint('⚠️ 讀取訂閱商品失敗: ${response.error}');
      return [];
    }
    return response.productDetails;
  }

  /// 發起訂閱購買（非消耗型／自動續期訂閱）
  Future<bool> buyProduct(ProductDetails product) async {
    final iap = InAppPurchase.instance;
    final purchaseParam = PurchaseParam(productDetails: product);
    return await iap.buyNonConsumable(purchaseParam: purchaseParam);
  }

  /// 恢復購買（Apple 審核必填功能）
  Future<void> restorePurchases() async {
    if (kIsWeb) return;
    await InAppPurchase.instance.restorePurchases();
  }

  /// 保留方法供內部同步使用（上架正式版前請移除 UI 上的免費切換測試按鈕）
  Future<void> setPro(bool value) async {
    await _saveProStatus(value);
  }
}

final subscriptionProvider = NotifierProvider<SubscriptionNotifier, bool>(
  SubscriptionNotifier.new,
);
