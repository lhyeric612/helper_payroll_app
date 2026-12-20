import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import '../../core/providers/settings_provider.dart';
import '../../core/providers/subscription_provider.dart';

Future<void> showPaywallSheet(BuildContext context) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => const PaywallSheet(),
  );
}

class PaywallSheet extends ConsumerStatefulWidget {
  const PaywallSheet({super.key});

  @override
  ConsumerState<PaywallSheet> createState() => _PaywallSheetState();
}

class _PaywallSheetState extends ConsumerState<PaywallSheet> {
  bool _isYearly = true;
  bool _isLoadingProducts = true;
  bool _isPurchasing = false;
  ProductDetails? _monthlyProduct;
  ProductDetails? _yearlyProduct;

  @override
  void initState() {
    super.initState();
    _loadProducts();
  }

  Future<void> _loadProducts() async {
    try {
      final products = await ref.read(subscriptionProvider.notifier).fetchProducts();
      if (!mounted) return;
      for (final p in products) {
        if (p.id == SubscriptionNotifier.monthlyProductId) {
          _monthlyProduct = p;
        } else if (p.id == SubscriptionNotifier.yearlyProductId) {
          _yearlyProduct = p;
        }
      }
    } finally {
      if (mounted) {
        setState(() => _isLoadingProducts = false);
      }
    }
  }

  Future<void> _handleSubscribe(String Function(String, String, String) t) async {
    final messenger = ScaffoldMessenger.of(context);
    final selectedProduct = _isYearly ? _yearlyProduct : _monthlyProduct;

    if (selectedProduct == null) {
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: Colors.orange,
          content: Text(
            t(
              '暫時無法連線至 App Store 讀取訂閱方案，請稍後再試。',
              '暂时无法连接至 App Store 读取订阅方案，请稍后再试。',
              'Unable to load subscription plans from App Store. Please try again later.',
            ),
          ),
        ),
      );
      return;
    }

    setState(() => _isPurchasing = true);
    try {
      final started = await ref.read(subscriptionProvider.notifier).buyProduct(selectedProduct);
      if (!started && mounted) {
        messenger.showSnackBar(
          SnackBar(
            backgroundColor: Colors.red,
            content: Text(
              t('無法啟動購買流程，請稍後再試。', '无法启动购买流程，请稍后再试。', 'Unable to start purchase flow.'),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            backgroundColor: Colors.red,
            content: Text('$e'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isPurchasing = false);
      }
    }
  }

  Future<void> _handleRestore(String Function(String, String, String) t) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _isPurchasing = true);
    try {
      await ref.read(subscriptionProvider.notifier).restorePurchases();
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              t('正在查詢您的購買紀錄...', '正在查询您的购买记录...', 'Checking your purchase history...'),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            backgroundColor: Colors.red,
            content: Text('$e'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isPurchasing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final lang = settings.language;
    final themeColor = settings.themeColor;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    String t(String zhHant, String zhHans, String en) => switch (lang) {
          AppLanguage.zhHant => zhHant,
          AppLanguage.zhHans => zhHans,
          AppLanguage.en => en,
        };

    // 當 StoreKit 購買或恢復成功令 isPro 變成 true 時，自動關閉彈窗
    ref.listen<bool>(subscriptionProvider, (prev, next) {
      if (prev == false && next == true && mounted) {
        final messenger = ScaffoldMessenger.of(context);
        Navigator.of(context).pop();
        messenger.showSnackBar(
          SnackBar(
            backgroundColor: Colors.green,
            content: Text(
              t('已成功解鎖 Pro 專業版！', '已成功解锁 Pro 专业版！', 'Pro Plan unlocked!'),
            ),
          ),
        );
      }
    });

    final features = [
      (
        Icons.draw_outlined,
        t('電子糧單簽名及分享', '电子薪资单签名及分享', 'E-Sign & Share Payslip'),
        t('僱員手寫電子簽名，一鍵匯出高清圖片經 WhatsApp 傳送', '雇员手写电子签名，一键导出高清图片经 WhatsApp 发送', 'Employee e-signature & instant WhatsApp payslip sharing'),
      ),
      (
        Icons.people_outline,
        t('管理多名僱員', '管理多名雇员', 'Manage Multiple Helpers'),
        t('同時管理多於一名外傭，或保留已離職外傭歷史紀錄', '同时管理多于一名外佣，或保留已离职外佣历史记录', 'Manage multiple helpers or keep past helper records'),
      ),
      (
        Icons.account_balance_wallet_outlined,
        t('多種付款方式拆帳', '多种付款方式分账', 'Split Payment Methods'),
        t('支援 FPS、現金、八達通等混合拆帳並自動計算餘額', '支持 FPS、现金、八达通等混合分账并自动计算余额', 'Split salary across FPS, Cash, Octopus with auto-balance'),
      ),
      (
        Icons.calculate_outlined,
        t('終止合約 / 約滿結算計算機', '终止合约 / 约满结算计算器', 'Termination Settlement Calculator'),
        t('自動計算 Pro-rata 工資及未放有薪年假折現金額', '自动计算 Pro-rata 工资及未放带薪年假折现金额', 'Auto-calculate pro-rata salary & unused annual leave pay'),
      ),
      (
        Icons.cloud_sync_outlined,
        t('雲端備份與自動同步', '云端备份与自动同步', 'Cloud Backup & Auto-Sync'),
        t('支援 iCloud / Google Drive 自動靜默備份及一鍵還原', '支持 iCloud / Google Drive 自动静默备份及一键还原', 'Auto-sync silently & restore via iCloud / Google Drive'),
      ),
      (
        Icons.notifications_active_outlined,
        t('自訂放假提醒', '自定义放假提醒', 'Custom Leave Reminders'),
        t('於僱員休假前 1 至 5 日自動發送手機通知提醒', '于雇员休假前 1 至 5 日自动发送手机通知提醒', 'Get notified 1 to 5 days before scheduled helper leave'),
      ),
      (
        Icons.palette_outlined,
        t('自訂主題顏色', '自定义主题颜色', 'Custom Theme Colors'),
        t('解鎖多種個人化配色，打造專屬介面風格', '解锁多种个性化配色，打造专属界面风格', 'Unlock multiple color themes to personalize your app'),
      ),
      (
        Icons.block_outlined,
        t('隱藏所有廣告', '隐藏所有广告', 'Ad-Free Experience'),
        t('移除底部橫幅廣告，享受更簡潔流暢的操作體驗', '移除底部横幅广告，享受更简洁流畅的操作体验', 'Remove bottom banner ads for a cleaner experience'),
      ),
    ];

    final yearlyPriceText = _yearlyProduct?.price ?? 'HK\$ 128';
    final monthlyPriceText = _monthlyProduct?.price ?? 'HK\$ 18';

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey.shade400,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: themeColor.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.workspace_premium, size: 36, color: themeColor),
          ),
          const SizedBox(height: 12),
          Text(
            t('升級至專業版 Pro', '升级至专业版 Pro', 'Upgrade to Pro'),
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          Text(
            t('解鎖全部進階計糧與僱員管理功能', '解锁全部进阶计薪与雇员管理功能', 'Unlock all advanced payroll & helper management features'),
            style: TextStyle(
              fontSize: 13,
              color: isDark ? Colors.white70 : Colors.black54,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          ...features.map(
            (f) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(f.$1, color: themeColor, size: 22),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          f.$2,
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          f.$3,
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark ? Colors.white60 : Colors.black54,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _PlanCard(
                  title: t('年費方案', '年费方案', 'Yearly'),
                  price: yearlyPriceText,
                  period: t('/ 年', '/ 年', '/ year'),
                  badge: t('最抵', '最划算', 'Best Value'),
                  isSelected: _isYearly,
                  themeColor: themeColor,
                  onTap: () => setState(() => _isYearly = true),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _PlanCard(
                  title: t('月費方案', '月费方案', 'Monthly'),
                  price: monthlyPriceText,
                  period: t('/ 月', '/ 月', '/ month'),
                  isSelected: !_isYearly,
                  themeColor: themeColor,
                  onTap: () => setState(() => _isYearly = false),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: FilledButton(
              onPressed: (_isLoadingProducts || _isPurchasing)
                  ? null
                  : () => _handleSubscribe(t),
              child: _isPurchasing
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      t('免費試用 7 天並訂閱', '免费试用 7 天并订阅', 'Start 7-Day Free Trial'),
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _isPurchasing ? null : () => _handleRestore(t),
            child: Text(
              t('恢復購買 Restore Purchases', '恢复购买 Restore Purchases', 'Restore Purchases'),
              style: TextStyle(
                fontSize: 13,
                color: isDark ? Colors.white60 : Colors.black54,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  final String title;
  final String price;
  final String period;
  final String? badge;
  final bool isSelected;
  final Color themeColor;
  final VoidCallback onTap;

  const _PlanCard({
    required this.title,
    required this.price,
    required this.period,
    this.badge,
    required this.isSelected,
    required this.themeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
            decoration: BoxDecoration(
              color: isSelected
                  ? themeColor.withValues(alpha: 0.1)
                  : (isDark ? Colors.white.withValues(alpha: 0.05) : Colors.grey.shade50),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isSelected ? themeColor : Colors.grey.shade300,
                width: isSelected ? 2 : 1,
              ),
            ),
            child: Column(
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isSelected ? themeColor : null,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      price,
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(width: 2),
                    Text(
                      period,
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.white60 : Colors.black54,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (badge != null)
            Positioned(
              top: -10,
              right: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: themeColor,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  badge!,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
