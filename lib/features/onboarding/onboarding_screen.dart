import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/database/db_helper.dart';
import '../../core/providers/helper_provider.dart';
import '../../core/providers/settings_provider.dart';
import '../../core/services/notification_service.dart';
import '../../main.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;
  bool _isSaving = false;

  late final TextEditingController _nameController;
  late final TextEditingController _fullNameController;
  late final TextEditingController _salaryController;
  late final TextEditingController _foodController;
  late DateTime _contractDate;
  int _payDay = 28;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: 'Maria');
    _fullNameController = TextEditingController();
    _salaryController = TextEditingController(text: '4990');
    _foodController = TextEditingController(text: '1236');
    _contractDate = DateTime.now();
  }

  @override
  void dispose() {
    _pageController.dispose();
    _nameController.dispose();
    _fullNameController.dispose();
    _salaryController.dispose();
    _foodController.dispose();
    super.dispose();
  }

  void _goToPage(int index) {
    HapticFeedback.selectionClick();
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _pickContractDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _contractDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null) {
      setState(() => _contractDate = picked);
    }
  }

  Future<void> _completeOnboarding() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);

    try {
      final name = _nameController.text.trim().isEmpty
          ? 'Maria'
          : _nameController.text.trim();
      final fullName = _fullNameController.text.trim();
      final salary = double.tryParse(_salaryController.text.trim()) ?? 4990;
      final dailyRate = double.parse((salary / 30).toStringAsFixed(1));
      final food = double.tryParse(_foodController.text.trim()) ?? 1236;
      final visaExpiryDate = DateTime(
        _contractDate.year + 2,
        _contractDate.month,
        _contractDate.day,
      );
      final visaExpiryStr = DateFormat('yyyy-MM-dd').format(visaExpiryDate);

      final newId = await ref.read(helperProfileProvider.notifier).createHelper(
            fullName: fullName,
            name: name,
            monthlySalary: salary,
            dailyRate: dailyRate,
            foodAllowance: food,
            startDate: _contractDate,
            visaExpiry: visaExpiryStr,
            annualLeaveDays: 7,
            renewalCount: 0,
            payDay: _payDay,
          );

      await DbHelper.instance.importStatutoryHolidays(newId);
      final reminderDate = DateTime(
        visaExpiryDate.year,
        visaExpiryDate.month - 3,
        visaExpiryDate.day,
      );
      await NotificationService.instance.scheduleReminder(
        id: 9998 + newId,
        title: '合約及簽證續約提醒',
        body: '$name 的合約及簽證將於 3 個月後（$visaExpiryStr）到期，請準備續約事宜。',
        scheduledDate: reminderDate,
      );

      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const MainScaffold()),
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final strings = AppStrings(settings.language);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final themeColor = settings.themeColor;

    String t(String zhHant, String zhHans, String en) => switch (settings.language) {
          AppLanguage.zhHant => zhHant,
          AppLanguage.zhHans => zhHans,
          AppLanguage.en => en,
        };

    final visaPreview = DateFormat('yyyy-MM-dd').format(
      DateTime(_contractDate.year + 2, _contractDate.month, _contractDate.day),
    );

    // SafeArea 已會自動避開 iPhone Duo 右側圓形狀態列，無需額外扣減 right padding
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isCompactWidth = constraints.maxWidth < 380;

            return Column(
              children: [
                // 頂部進度指示與語言快速切換
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Row(
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: List.generate(3, (index) {
                          final isActive = _currentPage == index;
                          return AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            margin: const EdgeInsets.only(right: 5),
                            height: 8,
                            width: isActive ? 20 : 8,
                            decoration: BoxDecoration(
                              color: isActive
                                  ? themeColor
                                  : themeColor.withValues(alpha: 0.25),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          );
                        }),
                      ),
                      const Spacer(),
                      SegmentedButton<AppLanguage>(
                        showSelectedIcon: false,
                        style: const ButtonStyle(
                          visualDensity: VisualDensity.compact,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          padding: WidgetStatePropertyAll(
                            EdgeInsets.symmetric(horizontal: 6),
                          ),
                          minimumSize: WidgetStatePropertyAll(Size(36, 32)),
                          textStyle: WidgetStatePropertyAll(
                            TextStyle(fontSize: 12),
                          ),
                        ),
                        segments: const [
                          ButtonSegment(value: AppLanguage.zhHant, label: Text('繁')),
                          ButtonSegment(value: AppLanguage.zhHans, label: Text('简')),
                          ButtonSegment(value: AppLanguage.en, label: Text('EN')),
                        ],
                        selected: {settings.language},
                        onSelectionChanged: (sel) {
                          ref
                              .read(settingsProvider.notifier)
                              .setLanguage(sel.first);
                        },
                      ),
                      if (_currentPage < 2) ...[
                        const SizedBox(width: 4),
                        TextButton(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            minimumSize: const Size(0, 32),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () => _goToPage(2),
                          child: Text(
                            t('跳過', '跳过', 'Skip'),
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                // 三頁導覽內容
                Expanded(
                  child: PageView(
                    controller: _pageController,
                    onPageChanged: (idx) => setState(() => _currentPage = idx),
                    children: [
                      // 第 1 頁：自動計糧與月曆連動
                      _IntroPage(
                        icon: Icons.calculate_rounded,
                        themeColor: themeColor,
                        isDark: isDark,
                        badge: t('步驟 1 / 3 · 自動計糧', '步骤 1 / 3 · 自动算薪', 'Step 1 / 3 · Auto Payroll'),
                        title: t(
                          '月曆與計糧自動連動\n出糧唔使再按計數機',
                          '日历与算薪自动联动\n发薪不再按计算器',
                          'Calendar & Payroll Synced\nNo More Manual Math',
                        ),
                        description: t(
                          '只要喺月曆點選無薪假、假日開工或加班（OT），系統會自動按日薪加減金額，並支援 FPS、微信、支付寶、八達通及現金分拆記錄。',
                          '只要在日历点选无薪假、假日开工或加班（OT），系统会自动按日薪加减金额，并支持 FPS、微信、支付宝、八达通及现金拆分记录。',
                          'Log unpaid leave, holiday work, or OT on the calendar and monthly pay adjusts automatically—with split payment tracking across FPS, WeChat Pay, Alipay, Octopus, and Cash.',
                        ),
                        highlights: [
                          (
                            Icons.event_available_rounded,
                            t('一鍵登記年假、病假、無薪假及加班', '一键登记年假、病假、无薪假及加班', 'One-tap logging for annual, sick, unpaid leave & OT'),
                          ),
                          (
                            Icons.payments_rounded,
                            t('自動計算實發金額及多渠道付款餘額', '自动计算实发金额及多渠道付款余额', 'Auto net-pay calculation & multi-method split'),
                          ),
                        ],
                      ),

                      // 第 2 頁：法定假期補假與電子糧單
                      _IntroPage(
                        icon: Icons.verified_user_rounded,
                        themeColor: themeColor,
                        isDark: isDark,
                        badge: t('步驟 2 / 3 · 合規提醒', '步骤 2 / 3 · 合规提醒', 'Step 2 / 3 · Compliance'),
                        title: t(
                          '法定勞工假與補假追蹤\n電子簽名糧單隨時匯出',
                          '法定劳工假与补假追踪\n电子签名工资单随时导出',
                          'Statutory Holiday Tracking\n& Signed PDF Payslips',
                        ),
                        description: t(
                          '內置香港法定勞工假期，假日開工自動倒數 30／90 日補假期限；出糧時可讓外傭直接喺螢幕簽名，一鍵生成 PDF 糧單留底。',
                          '内置香港法定劳工假期，假日开工自动倒数 30／90 天补假期限；发薪时可让外佣直接在屏幕签名，一键生成 PDF 工资单留底。',
                          'Built-in HK statutory holidays with automatic 30/90-day compensatory leave deadlines. Capture on-screen helper signatures and export PDF payslips anytime.',
                        ),
                        highlights: [
                          (
                            Icons.notifications_active_rounded,
                            t('續約、簽證到期及補假截止前自動提醒', '续约、签证到期及补假截止前自动提醒', 'Smart alerts for visa renewal & comp-leave deadlines'),
                          ),
                          (
                            Icons.draw_rounded,
                            t('支援電子手寫簽名糧單及雲端備份', '支持电子手写签名工资单及云端备份', 'On-screen signature payslips & cloud backup'),
                          ),
                        ],
                      ),

                      // 第 3 頁：建立第一位僱員
                      SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: themeColor.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                t('步驟 3 / 3 · 開始設定', '步骤 3 / 3 · 开始设置', 'Step 3 / 3 · Quick Setup'),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? Colors.white : themeColor,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              t('新增第一位僱員資料', '新增第一位雇员资料', 'Add Your First Helper'),
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              t(
                                '已預填現行標準合約金額，你可按實際合約修改（日後可隨時喺設定調整）。',
                                '已预填现行标准合约金额，你可按实际合约修改（日后可随时在设置调整）。',
                                'Pre-filled with standard contract rates. Adjust if needed—you can edit anytime in Settings.',
                              ),
                              style: TextStyle(
                                fontSize: 13,
                                color: isDark ? Colors.white70 : Colors.black54,
                              ),
                            ),
                            const SizedBox(height: 14),
                            Card(
                              elevation: 0,
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.06)
                                  : themeColor.withValues(alpha: 0.05),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                                side: BorderSide(
                                  color: isDark
                                      ? Colors.white12
                                      : themeColor.withValues(alpha: 0.2),
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          flex: 2,
                                          child: TextField(
                                            controller: _nameController,
                                            decoration: InputDecoration(
                                              labelText: strings.shortNameLabel,
                                              hintText: 'Maria',
                                              border: const OutlineInputBorder(),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          flex: 3,
                                          child: TextField(
                                            controller: _fullNameController,
                                            decoration: InputDecoration(
                                              labelText: '${strings.fullNameLabel} (${t('選填', '选填', 'Optional')})',
                                              border: const OutlineInputBorder(),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: TextField(
                                            controller: _salaryController,
                                            keyboardType: TextInputType.number,
                                            decoration: InputDecoration(
                                              labelText: strings.monthlySalaryLabel,
                                              border: const OutlineInputBorder(),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: TextField(
                                            controller: _foodController,
                                            keyboardType: TextInputType.number,
                                            decoration: InputDecoration(
                                              labelText: strings.foodAllowanceInputLabel,
                                              border: const OutlineInputBorder(),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                    if (isCompactWidth) ...[
                                      InkWell(
                                        onTap: _pickContractDate,
                                        borderRadius: BorderRadius.circular(8),
                                        child: InputDecorator(
                                          decoration: InputDecoration(
                                            labelText: strings.contractDateLabel,
                                            border: const OutlineInputBorder(),
                                            suffixIcon: const Icon(
                                              Icons.calendar_today,
                                              size: 18,
                                            ),
                                          ),
                                          child: Text(
                                            DateFormat('yyyy-MM-dd')
                                                .format(_contractDate),
                                            style: const TextStyle(fontSize: 14),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 12),
                                      DropdownButtonFormField<int>(
                                        value: _payDay,
                                        isExpanded: true,
                                        decoration: InputDecoration(
                                          labelText: strings.payDayLabel,
                                          border: const OutlineInputBorder(),
                                        ),
                                        items: List.generate(31, (i) => i + 1)
                                            .map((day) => DropdownMenuItem(
                                                  value: day,
                                                  child: Text(
                                                    strings.payDayOption(day),
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ))
                                            .toList(),
                                        onChanged: (val) {
                                          if (val != null) {
                                            setState(() => _payDay = val);
                                          }
                                        },
                                      ),
                                    ] else
                                      Row(
                                        children: [
                                          Expanded(
                                            child: InkWell(
                                              onTap: _pickContractDate,
                                              borderRadius: BorderRadius.circular(8),
                                              child: InputDecorator(
                                                decoration: InputDecoration(
                                                  labelText: strings.contractDateLabel,
                                                  border: const OutlineInputBorder(),
                                                  suffixIcon: const Icon(
                                                    Icons.calendar_today,
                                                    size: 18,
                                                  ),
                                                ),
                                                child: Text(
                                                  DateFormat('yyyy-MM-dd')
                                                      .format(_contractDate),
                                                  style: const TextStyle(fontSize: 14),
                                                ),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: DropdownButtonFormField<int>(
                                              value: _payDay,
                                              isExpanded: true,
                                              decoration: InputDecoration(
                                                labelText: strings.payDayLabel,
                                                border: const OutlineInputBorder(),
                                              ),
                                              items: List.generate(31, (i) => i + 1)
                                                  .map((day) => DropdownMenuItem(
                                                        value: day,
                                                        child: Text(
                                                          strings.payDayOption(day),
                                                          overflow: TextOverflow.ellipsis,
                                                        ),
                                                      ))
                                                  .toList(),
                                              onChanged: (val) {
                                                if (val != null) {
                                                  setState(() => _payDay = val);
                                                }
                                              },
                                            ),
                                          ),
                                        ],
                                      ),
                                    const SizedBox(height: 10),
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.info_outline,
                                          size: 15,
                                          color: themeColor,
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            t(
                                              '自動推算簽證到期日：$visaPreview（首年年假 7 日）',
                                              '自动推算签证到期日：$visaPreview（首年年假 7 天）',
                                              'Auto visa expiry: $visaPreview (7 days annual leave)',
                                            ),
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: isDark
                                                  ? Colors.white60
                                                  : Colors.black54,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // 底部操作按鈕列
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
                  child: Row(
                    children: [
                      if (_currentPage > 0) ...[
                        OutlinedButton(
                          onPressed: _isSaving
                              ? null
                              : () => _goToPage(_currentPage - 1),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 14,
                            ),
                          ),
                          child: Text(t('上一步', '上一步', 'Back')),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _isSaving
                              ? null
                              : () {
                                  if (_currentPage < 2) {
                                    _goToPage(_currentPage + 1);
                                  } else {
                                    _completeOnboarding();
                                  }
                                },
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          icon: _isSaving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : Icon(
                                  _currentPage < 2
                                      ? Icons.arrow_forward_rounded
                                      : Icons.check_circle_rounded,
                                ),
                          label: Text(
                            _currentPage < 2
                                ? t('下一步', '下一步', 'Next')
                                : t(
                                    '完成並開始使用',
                                    '完成并开始使用',
                                    'Save & Get Started',
                                  ),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _IntroPage extends StatelessWidget {
  final IconData icon;
  final Color themeColor;
  final bool isDark;
  final String badge;
  final String title;
  final String description;
  final List<(IconData, String)> highlights;

  const _IntroPage({
    required this.icon,
    required this.themeColor,
    required this.isDark,
    required this.badge,
    required this.title,
    required this.description,
    required this.highlights,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: themeColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Icon(icon, size: 34, color: themeColor),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: themeColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              badge,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : themeColor,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            title,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            description,
            style: TextStyle(
              fontSize: 14,
              height: 1.5,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
          const SizedBox(height: 20),
          ...highlights.map(
            (h) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.06)
                      : Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Icon(h.$1, color: themeColor, size: 22),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        h.$2,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
