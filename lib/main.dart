import 'dart:async';
import 'dart:io' show Platform;
import 'package:cupertino_native_better/cupertino_native_better.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/database/db_helper.dart';
import 'core/providers/helper_provider.dart';
import 'core/providers/settings_provider.dart';
import 'core/services/family_share_service.dart';
import 'core/services/notification_service.dart';
import 'core/widgets/ad_banner_widget.dart';
import 'features/calendar/calendar_screen.dart';
import 'features/dashboard/dashboard_screen.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'features/payroll/payroll_screen.dart';
import 'features/settings/settings_screen.dart';
import 'firebase_options.dart';

/// 用於喺 iPhone Duo 右側懸浮 Refresh 掣觸發頁面重新整理
final refreshTriggerProvider = StateProvider<int>((ref) => 0);

/// 用於喺 iPhone Duo 右側懸浮 Add 掣觸發月曆頁登記假期 / OT
final addLeaveTriggerProvider = StateProvider<int>((ref) => 0);

/// 家庭共享狀態全域 Provider（避免重複建立 Firestore 監聽器）
final familyShareInfoProvider = StateProvider<FamilyShareInfo>(
  (ref) => const FamilyShareInfo(isSignedIn: false),
);

/// iOS Delete App 後會保留 Keychain 內的 Firebase Auth 登入狀態，
/// 透過 SharedPreferences（重裝後會清空）偵測全新安裝並自動登出。
Future<void> _clearKeychainIfFirstLaunchAfterReinstall() async {
  final prefs = await SharedPreferences.getInstance();
  final hasRunBefore = prefs.getBool('has_run_before') ?? false;

  if (!hasRunBefore) {
    try {
      await FirebaseAuth.instance.signOut();
    } catch (_) {}
    await prefs.setBool('has_run_before', true);
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    await _clearKeychainIfFirstLaunchAfterReinstall();
  } catch (_) {
    // Firebase 初始化失敗時維持單機離線模式運作
  }
  await NotificationService.instance.init();
  if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
    await MobileAds.instance.initialize();
  }

  final existingHelpers = await DbHelper.instance.getHelpers();
  final showOnboarding = existingHelpers.isEmpty;

  runApp(
    ProviderScope(
      child: HelperPayrollApp(showOnboarding: showOnboarding),
    ),
  );
}

class HelperPayrollApp extends ConsumerWidget {
  final bool showOnboarding;

  const HelperPayrollApp({
    super.key,
    this.showOnboarding = false,
  });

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
      home: showOnboarding ? const OnboardingScreen() : const MainScaffold(),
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
  bool _isDuoHardware = false;
  Timer? _syncRefreshDebounce;

  bool get _isLiquidGlass => !kIsWeb && Platform.isIOS;

  @override
  void initState() {
    super.initState();
    _checkDevice();
    _initFamilyRealtimeSync();
  }

  @override
  void dispose() {
    _syncRefreshDebounce?.cancel();
    FamilyShareService.stopRealtimeSync();
    super.dispose();
  }

  /// App 啟動時統一管理唯一一條家庭共享即時監聽通道，並合併高頻 UI 刷新
  Future<void> _initFamilyRealtimeSync() async {
    try {
      final info = await FamilyShareService.getStatus();
      if (!mounted) return;
      ref.read(familyShareInfoProvider.notifier).state = info;
      if (!info.hasHousehold) return;

      await FamilyShareService.startRealtimeSync(
        onRemoteDataUpdated: _scheduleDebouncedUiRefresh,
        onHouseholdUpdated: (updatedInfo) {
          if (!mounted) return;
          ref.read(familyShareInfoProvider.notifier).state = updatedInfo;
        },
      );
    } catch (_) {}
  }

  void _scheduleDebouncedUiRefresh() {
    _syncRefreshDebounce?.cancel();
    _syncRefreshDebounce = Timer(const Duration(milliseconds: 450), () {
      if (mounted) {
        _refreshAllDataAfterSync();
      }
    });
  }

  Future<void> _refreshAllDataAfterSync() async {
    await ref.read(helperListProvider.notifier).refresh();
    final helpers = ref.read(helperListProvider);
    final currentId = ref.read(helperProfileProvider).id;

    if (helpers.isNotEmpty) {
      final exists = helpers.any((h) => h.id == currentId);
      final targetId = exists ? currentId : helpers.first.id;
      await ref.read(helperProfileProvider.notifier).switchHelper(targetId);
    } else {
      final first = await DbHelper.instance.getFirstHelper();
      if (first != null) {
        await ref
            .read(helperProfileProvider.notifier)
            .switchHelper(first['id'] as int);
      }
    }

    ref.read(leaveDataVersionProvider.notifier).notifyChanged();
    ref.read(refreshTriggerProvider.notifier).state++;
  }

  Future<void> _checkDevice() async {
    if (!kIsWeb && Platform.isIOS) {
      try {
        final deviceInfo = DeviceInfoPlugin();
        final iosInfo = await deviceInfo.iosInfo;
        final name = iosInfo.name.toLowerCase();
        final modelName = iosInfo.modelName.toLowerCase();
        final machine = iosInfo.utsname.machine.toLowerCase();

        if (name.contains('duo') ||
            modelName.contains('duo') ||
            machine.contains('duo')) {
          if (mounted) {
            setState(() => _isDuoHardware = true);
          }
        }
      } catch (_) {}
    }
  }

  bool _resolveIsIphoneDuo(BuildContext context) {
    if (_isDuoHardware) return true;
    if (!_isLiquidGlass) return false;

    final size = MediaQuery.sizeOf(context);
    if (size.width <= 0 || size.height <= 0) return false;

    final aspectRatio = size.longestSide / size.shortestSide;
    return aspectRatio < 1.65;
  }

  void _onTabSelected(int index) {
    if (_currentIndex != index) {
      HapticFeedback.selectionClick();
    }
    setState(() {
      _currentIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isIphoneDuo = _resolveIsIphoneDuo(context);
    final settings = ref.watch(settingsProvider);
    final strings = AppStrings(settings.language);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final themeColor = settings.themeColor;

    final List<Widget> pages = [
      DashboardScreen(
        onGoToCalendar: () => _onTabSelected(1),
        onGoToPayroll: () => _onTabSelected(2),
        showRefreshButton: !isIphoneDuo,
      ),
      CalendarScreen(
        showFab: !isIphoneDuo,
      ),
      PayrollScreen(
        showRefreshButton: !isIphoneDuo,
      ),
      const SettingsScreen(),
    ];

    final navItems = [
      (Icons.dashboard_outlined, Icons.dashboard, strings.navDashboard),
      (Icons.calendar_month_outlined, Icons.calendar_month, strings.navCalendar),
      (Icons.receipt_long_outlined, Icons.receipt_long, strings.navPayroll),
      (Icons.settings_outlined, Icons.settings, strings.navSettings),
    ];

    const double itemHeight = 52.0;
    const double itemWidth = 60.0;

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
              SafeArea(
                top: false,
                bottom: isIphoneDuo || !_isLiquidGlass,
                child: AdBannerWidget(
                  rightPadding: isIphoneDuo ? 68 : 0,
                ),
              ),
              if (_isLiquidGlass && !isIphoneDuo)
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final tabWidth =
                            (constraints.maxWidth - 16) / navItems.length;
                        return LiquidGlassContainer(
                          config: const LiquidGlassConfig(
                            effect: CNGlassEffect.regular,
                            shape: CNGlassEffectShape.capsule,
                            interactive: true,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: 6,
                              horizontal: 8,
                            ),
                            child: SizedBox(
                              height: 50,
                              child: Stack(
                                children: [
                                  AnimatedPositioned(
                                    duration: const Duration(milliseconds: 260),
                                    curve: Curves.easeOutBack,
                                    left: _currentIndex * tabWidth,
                                    top: 0,
                                    bottom: 0,
                                    width: tabWidth,
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: (isDark ? Colors.white : themeColor)
                                            .withValues(alpha: 0.16),
                                        borderRadius: BorderRadius.circular(25),
                                      ),
                                    ),
                                  ),
                                  Row(
                                    children:
                                        List.generate(navItems.length, (index) {
                                      final item = navItems[index];
                                      final isSelected = _currentIndex == index;
                                      final color = isSelected
                                          ? (isDark ? Colors.white : themeColor)
                                          : (isDark
                                              ? Colors.white70
                                              : Colors.black54);

                                      return Expanded(
                                        child: GestureDetector(
                                          behavior: HitTestBehavior.opaque,
                                          onTap: () => _onTabSelected(index),
                                          child: Column(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              AnimatedScale(
                                                scale: isSelected ? 1.12 : 1.0,
                                                duration: const Duration(
                                                    milliseconds: 200),
                                                curve: Curves.easeOutBack,
                                                child: Icon(
                                                  isSelected
                                                      ? item.$2
                                                      : item.$1,
                                                  color: color,
                                                  size: 22,
                                                ),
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
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
            ],
          ),
          if (isIphoneDuo)
            Positioned(
              right: 8,
              bottom: 58,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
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
                      child: SizedBox(
                        width: itemWidth,
                        height: itemHeight * navItems.length,
                        child: Stack(
                          children: [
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
                                          duration:
                                              const Duration(milliseconds: 200),
                                          curve: Curves.easeOutBack,
                                          child: Icon(
                                            isSelected ? item.$2 : item.$1,
                                            color: color,
                                            size: 22,
                                          ),
                                        ),
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(top: 2),
                                          child: Text(
                                            item.$3,
                                            maxLines: 1,
                                            overflow:
                                                TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: isSelected
                                                  ? FontWeight.bold
                                                  : FontWeight.normal,
                                              color: color,
                                            ),
                                          ),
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
      bottomNavigationBar: _isLiquidGlass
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
