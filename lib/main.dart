import 'dart:io' show Platform;
import 'package:cupertino_native_better/cupertino_native_better.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'core/providers/settings_provider.dart';
import 'core/services/notification_service.dart';
import 'core/widgets/ad_banner_widget.dart';
import 'features/calendar/calendar_screen.dart';
import 'features/dashboard/dashboard_screen.dart';
import 'features/payroll/payroll_screen.dart';
import 'features/settings/settings_screen.dart';

/// 用於喺 iPhone Duo 右側懸浮 Refresh 掣觸發頁面重新整理
final refreshTriggerProvider = StateProvider<int>((ref) => 0);

/// 用於喺 iPhone Duo 右側懸浮 Add 掣觸發月曆頁登記假期 / OT
final addLeaveTriggerProvider = StateProvider<int>((ref) => 0);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await NotificationService.instance.init();
  if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
    await MobileAds.instance.initialize();
  }
  runApp(const ProviderScope(child: HelperPayrollApp()));
}

class HelperPayrollApp extends ConsumerWidget {
  const HelperPayrollApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);

    return MaterialApp(
      title: '外傭計糧計假助手',
      debugShowCheckedModeBanner: false,
      navigatorObservers: [CNTabBarRouteObserver()],
      themeMode: settings.isDarkMode ? ThemeMode.dark : ThemeMode.light,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: settings.themeColor,
          brightness: Brightness.light,
          surface: Colors.white,
        ),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: settings.themeColor,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(settings.textScale),
          ),
          child: child!,
        );
      },
      home: const MainScaffold(),
    );
  }
}

class MainScaffold extends ConsumerStatefulWidget {
  const MainScaffold({super.key});

  @override
  ConsumerState<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends ConsumerState<MainScaffold> {
  int _currentIndex = 0;
  bool _isIphoneDuo = false;

  @override
  void initState() {
    super.initState();
    _checkDevice();
  }

  Future<void> _checkDevice() async {
    if (!kIsWeb && Platform.isIOS) {
      try {
        final deviceInfo = DeviceInfoPlugin();
        final iosInfo = await deviceInfo.iosInfo;
        final name = iosInfo.name.toLowerCase();
        final modelName = iosInfo.modelName.toLowerCase();
        if (name.contains('duo') || modelName.contains('duo')) {
          if (mounted) {
            setState(() => _isIphoneDuo = true);
          }
        }
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final strings = AppStrings(settings.language);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final themeColor = settings.themeColor;

    final List<Widget> pages = [
      DashboardScreen(
        onGoToCalendar: () => setState(() => _currentIndex = 1),
        onGoToPayroll: () => setState(() => _currentIndex = 2),
        showRefreshButton: !_isIphoneDuo,
      ),
      CalendarScreen(
        showFab: !_isIphoneDuo,
      ),
      PayrollScreen(
        showRefreshButton: !_isIphoneDuo,
      ),
      const SettingsScreen(),
    ];

    final navItems = [
      (Icons.dashboard_outlined, Icons.dashboard, strings.navDashboard),
      (Icons.calendar_month_outlined, Icons.calendar_month, strings.navCalendar),
      (Icons.receipt_long_outlined, Icons.receipt_long, strings.navPayroll),
      (Icons.settings_outlined, Icons.settings, strings.navSettings),
    ];

    return Scaffold(
      body: Stack(
        children: [
          Column(
            children: [
              Expanded(
                child: IndexedStack(
                  index: _currentIndex,
                  children: pages,
                ),
              ),
              AdBannerWidget(
                rightPadding: _isIphoneDuo ? 76 : 0,
              ),
            ],
          ),
          if (_isIphoneDuo)
            Positioned(
              right: 8,
              bottom: 58,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 獨立圓形 Refresh 按鈕（似圖一嘅圓形 Menu 按鈕）
                  GestureDetector(
                    onTap: () {
                      ref.read(refreshTriggerProvider.notifier).state++;
                    },
                    child: LiquidGlassContainer(
                      config: const LiquidGlassConfig(
                        effect: CNGlassEffect.regular,
                        shape: CNGlassEffectShape.circle,
                        interactive: true,
                      ),
                      child: SizedBox(
                        width: 52,
                        height: 52,
                        child: Icon(
                          Icons.refresh_rounded,
                          color: isDark ? Colors.white : Colors.black87,
                          size: 24,
                        ),
                      ),
                    ),
                  ),
                  if (_currentIndex == 1) ...[
                    const SizedBox(height: 12),
                    GestureDetector(
                      onTap: () {
                        ref.read(addLeaveTriggerProvider.notifier).state++;
                      },
                      child: LiquidGlassContainer(
                        config: const LiquidGlassConfig(
                          effect: CNGlassEffect.regular,
                          shape: CNGlassEffectShape.circle,
                          interactive: true,
                        ),
                        child: SizedBox(
                          width: 52,
                          height: 52,
                          child: Icon(
                            Icons.add_rounded,
                            color: isDark ? Colors.white : Colors.black87,
                            size: 26,
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  // 垂直 Liquid Glass Tab Bar 膠囊
                  LiquidGlassContainer(
                    config: const LiquidGlassConfig(
                      effect: CNGlassEffect.regular,
                      shape: CNGlassEffectShape.capsule,
                      interactive: true,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 10,
                        horizontal: 6,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: List.generate(navItems.length, (index) {
                          final item = navItems[index];
                          final isSelected = _currentIndex == index;
                          final color = isSelected
                              ? (isDark ? Colors.white : themeColor)
                              : (isDark ? Colors.white70 : Colors.black54);

                          return GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => setState(() => _currentIndex = index),
                            child: Container(
                              width: 56,
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              decoration: isSelected
                                  ? BoxDecoration(
                                      color: (isDark ? Colors.white : themeColor)
                                          .withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(20),
                                    )
                                  : null,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    isSelected ? item.$2 : item.$1,
                                    color: color,
                                    size: 22,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    item.$3,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: isSelected
                                          ? FontWeight.bold
                                          : FontWeight.normal,
                                      color: color,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
      bottomNavigationBar: _isIphoneDuo
          ? null
          : NavigationBar(
              selectedIndex: _currentIndex,
              labelBehavior: NavigationDestinationLabelBehavior.alwaysHide,
              onDestinationSelected: (index) =>
                  setState(() => _currentIndex = index),
              destinations: navItems
                  .map(
                    (item) => NavigationDestination(
                      icon: Icon(item.$1),
                      selectedIcon: Icon(item.$2),
                      label: item.$3,
                    ),
                  )
                  .toList(),
            ),
    );
  }
}
