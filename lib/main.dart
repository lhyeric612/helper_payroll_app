import 'dart:io' show Platform;
import 'package:cupertino_native_better/cupertino_native_better.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  bool _isTabExpanded = true;

  @override
  void initState() {
    super.initState();
    _checkDevice();
  }

  void _onTabSelected(int index) {
    if (_currentIndex != index) {
      HapticFeedback.selectionClick();
    }
    setState(() {
      _currentIndex = index;
      _isTabExpanded = true;
    });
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
        onGoToCalendar: () => _onTabSelected(1),
        onGoToPayroll: () => _onTabSelected(2),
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

    final double itemHeight = _isTabExpanded ? 52.0 : 44.0;
    final double itemWidth = _isTabExpanded ? 60.0 : 44.0;

    return Scaffold(
      body: Stack(
        children: [
          Column(
            children: [
              Expanded(
                child: NotificationListener<ScrollNotification>(
                  onNotification: (notification) {
                    if (_isIphoneDuo &&
                        notification is ScrollUpdateNotification &&
                        notification.metrics.axis == Axis.vertical) {
                      final delta = notification.scrollDelta ?? 0;
                      if (delta > 6 && _isTabExpanded) {
                        setState(() => _isTabExpanded = false);
                      } else if (delta < -6 && !_isTabExpanded) {
                        setState(() => _isTabExpanded = true);
                      }
                    }
                    return false;
                  },
                  child: IndexedStack(
                    index: _currentIndex,
                    children: pages,
                  ),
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
                  // 獨立圓形 Refresh 按鈕
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.lightImpact();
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
                        HapticFeedback.lightImpact();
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
                  // WhatsApp / Spotify 風格：流體滑動膠囊 + 跟隨捲動自動收合
                  LiquidGlassContainer(
                    config: const LiquidGlassConfig(
                      effect: CNGlassEffect.regular,
                      shape: CNGlassEffectShape.capsule,
                      interactive: true,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 8,
                        horizontal: 6,
                      ),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        width: itemWidth,
                        height: itemHeight * navItems.length,
                        child: Stack(
                          children: [
                            // 滑動選中膠囊背景
                            AnimatedPositioned(
                              duration: const Duration(milliseconds: 260),
                              curve: Curves.easeOutBack,
                              top: _currentIndex * itemHeight,
                              left: 0,
                              right: 0,
                              height: itemHeight,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: (isDark ? Colors.white : themeColor)
                                      .withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                              ),
                            ),
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: List.generate(navItems.length, (index) {
                                final item = navItems[index];
                                final isSelected = _currentIndex == index;
                                final color = isSelected
                                    ? (isDark ? Colors.white : themeColor)
                                    : (isDark ? Colors.white70 : Colors.black54);

                                return GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () => _onTabSelected(index),
                                  child: SizedBox(
                                    width: itemWidth,
                                    height: itemHeight,
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        AnimatedScale(
                                          scale: isSelected ? 1.12 : 1.0,
                                          duration: const Duration(milliseconds: 200),
                                          curve: Curves.easeOutBack,
                                          child: Icon(
                                            isSelected ? item.$2 : item.$1,
                                            color: color,
                                            size: 22,
                                          ),
                                        ),
                                        AnimatedSize(
                                          duration: const Duration(milliseconds: 200),
                                          curve: Curves.easeOutCubic,
                                          child: _isTabExpanded
                                              ? Padding(
                                                  padding: const EdgeInsets.only(top: 2),
                                                  child: Text(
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
                                                )
                                              : const SizedBox.shrink(),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }),
                            ),
                          ],
                        ),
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
