import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/providers/helper_provider.dart';
import 'features/payroll/payslip_preview_screen.dart';
import 'features/calendar/calendar_screen.dart';
import 'features/dashboard/dashboard_screen.dart';
import 'features/profile_tools/profile_tools_screen.dart';

void main() {
  runApp(const ProviderScope(child: HelperPayrollApp()));
}

class HelperPayrollApp extends StatelessWidget {
  const HelperPayrollApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '外傭計糧計假助手',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
        useMaterial3: true,
      ),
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

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(helperProfileProvider);

    final List<Widget> pages = [
      DashboardScreen(
        onGoToCalendar: () => setState(() => _currentIndex = 1),
        onGoToPayroll: () => setState(() => _currentIndex = 2),
      ),
      const CalendarScreen(),
      PayslipPreviewScreen(
        helperName: profile.name,
        payMonth: '2026-12',
        baseSalary: profile.monthlySalary,
        foodAllowance: profile.foodAllowance,
      ),
      const ProfileToolsScreen(),
    ];

    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: pages,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (index) => setState(() => _currentIndex = index),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: '總覽'),
          NavigationDestination(icon: Icon(Icons.calendar_month_outlined), selectedIcon: Icon(Icons.calendar_month), label: '假期'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: '計糧'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: '工具'),
        ],
      ),
    );
  }
}
