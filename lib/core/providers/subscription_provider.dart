import 'package:flutter_riverpod/flutter_riverpod.dart';

class SubscriptionNotifier extends Notifier<bool> {
  @override
  bool build() {
    // 預設為免費版 (false)，日後可在此對接 RevenueCat 讀取實際訂閱狀態
    return false;
  }

  void setPro(bool value) {
    state = value;
  }

  void togglePro() {
    state = !state;
  }
}

final subscriptionProvider = NotifierProvider<SubscriptionNotifier, bool>(
  SubscriptionNotifier.new,
);
