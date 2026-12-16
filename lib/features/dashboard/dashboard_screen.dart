import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/database/db_helper.dart';
import '../../core/providers/helper_provider.dart';
import '../../core/providers/settings_provider.dart';
import '../../core/widgets/helper_switcher.dart';
import '../../main.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  final VoidCallback onGoToCalendar;
  final VoidCallback onGoToPayroll;
  final bool showRefreshButton;

  const DashboardScreen({
    super.key,
    required this.onGoToCalendar,
    required this.onGoToPayroll,
    this.showRefreshButton = true,
  });

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  List<Map<String, dynamic>> _pendingCompensations = [];
  List<Map<String, dynamic>> _upcomingLeaves = [];
  int _usedAnnualLeaveDays = 0;

  @override
  void initState() {
    super.initState();
    _loadDashboardData();
  }

  Future<void> _loadDashboardData() async {
    final helperId = ref.read(helperProfileProvider).id;
    final reminderDays = ref.read(settingsProvider).leaveReminderDays;

    final pending = await DbHelper.instance.getPendingCompensations(helperId);
    final usedLeave = await DbHelper.instance.getUsedAnnualLeaveCount(
      helperId,
      DateTime.now().year,
    );
    final upcoming = await DbHelper.instance.getUpcomingLeaves(
      helperId,
      reminderDays,
    );

    if (mounted) {
      setState(() {
        _pendingCompensations = List<Map<String, dynamic>>.from(pending);
        _usedAnnualLeaveDays = usedLeave;
        _upcomingLeaves = upcoming;
      });
    }
  }

  int _daysUntilNextPayday(int payDayOfMonth) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final maxDaysInMonth = DateTime(now.year, now.month + 1, 0).day;
    final clampedDay = payDayOfMonth > maxDaysInMonth ? maxDaysInMonth : payDayOfMonth;

    DateTime nextPayday = DateTime(now.year, now.month, clampedDay);
    if (today.isAfter(nextPayday)) {
      final nextMonthMax = DateTime(now.year, now.month + 2, 0).day;
      final nextClampedDay = payDayOfMonth > nextMonthMax ? nextMonthMax : payDayOfMonth;
      nextPayday = DateTime(now.year, now.month + 1, nextClampedDay);
    }
    return nextPayday.difference(today).inDays;
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(helperProfileProvider);
    final settings = ref.watch(settingsProvider);
    final strings = AppStrings(settings.language);

    ref.listen<int>(refreshTriggerProvider, (prev, next) {
      _loadDashboardData();
    });

    ref.listen(settingsProvider.select((s) => s.leaveReminderDays), (_, __) {
      _loadDashboardData();
    });
    ref.listen(helperProfileProvider.select((p) => p.id), (_, __) {
      _loadDashboardData();
    });
    ref.listen(leaveDataVersionProvider, (_, __) {
      _loadDashboardData();
    });

    final annualLeaveDays = profile.annualLeaveDays;
    final remainingAnnualLeave = annualLeaveDays - _usedAnnualLeaveDays;
    final daysToPayday = _daysUntilNextPayday(profile.payDay);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _loadDashboardData,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // 多於一位外傭時顯示快速切換器
              const HelperSwitcher(),

              // 頂部狀態卡
              Card(
                elevation: 0,
                color: settings.themeColor.withValues(alpha: 0.12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        strings.helperLabel(profile.name),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: _StatItem(
                              label: strings.daysToPayday,
                              value: strings.daysUnit(daysToPayday),
                              icon: Icons.payments_outlined,
                              color: settings.themeColor,
                            ),
                          ),
                          Expanded(
                            child: _StatItem(
                              label: strings.annualLeaveTotal,
                              value: strings.daysUnit(annualLeaveDays),
                              icon: Icons.beach_access_outlined,
                              color: settings.themeColor,
                            ),
                          ),
                          Expanded(
                            child: _StatItem(
                              label: strings.annualLeaveRemaining,
                              value: strings.daysUnit(remainingAnnualLeave),
                              icon: Icons.event_available_outlined,
                              color: settings.themeColor,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // 快捷操作
              Text(
                strings.quickActions,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: widget.onGoToPayroll,
                      icon: const Icon(Icons.receipt_long),
                      label: Text(strings.calcPayrollNow),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: widget.onGoToCalendar,
                      icon: const Icon(Icons.calendar_month),
                      label: Text(strings.logLeave),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // 即將放假提醒
              if (settings.leaveReminderDays > 0) ...[
                Row(
                  children: [
                    Text(
                      strings.leaveRemindersTitle,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    const Spacer(),
                    Text(
                      settings.leaveReminderDays == 1
                          ? strings.tomorrowBadge
                          : strings.reminderDays(settings.leaveReminderDays),
                      style: const TextStyle(color: Colors.grey),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (_upcomingLeaves.isEmpty)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.event_note_outlined, color: Colors.grey),
                      title: Text(strings.noUpcomingLeaves),
                    ),
                  )
                else
                  ..._upcomingLeaves.map((item) {
                    final dateStr = item['date'] as String;
                    final type = item['type'] as String;
                    final note = (item['note'] as String?) ?? '';
                    final leaveDate = DateTime.parse(dateStr);
                    final now = DateTime.now();
                    final today = DateTime(now.year, now.month, now.day);
                    final daysLeft = leaveDate.difference(today).inDays;

                    return Card(
                      child: ListTile(
                        leading: Icon(
                          Icons.beach_access,
                          color: settings.themeColor,
                        ),
                        title: Text('$dateStr · ${strings.leaveTypeLabel(type)}'),
                        subtitle: note.isNotEmpty ? Text(note) : null,
                        trailing: Text(
                          daysLeft == 1
                              ? strings.tomorrowBadge
                              : strings.daysLaterBadge(daysLeft),
                          style: TextStyle(
                            color: settings.themeColor,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        onTap: widget.onGoToCalendar,
                      ),
                    );
                  }),
                const SizedBox(height: 24),
              ],

              // 緊急提醒區
              Row(
                children: [
                  Text(
                    strings.alertsTitle,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const Spacer(),
                  Text(
                    strings.itemsCount(_pendingCompensations.length),
                    style: const TextStyle(color: Colors.grey),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (_pendingCompensations.isEmpty)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.check_circle_outline, color: Colors.teal),
                    title: Text(strings.allGood),
                    subtitle: Text(strings.noPendingCompensations),
                  ),
                )
              else
                ..._pendingCompensations.map((item) {
                  final deadline = DateTime.parse(item['deadline_date']);
                  final daysLeft = deadline.difference(DateTime.now()).inDays;
                  return Card(
                    child: ListTile(
                      leading: Icon(
                        Icons.warning_amber_rounded,
                        color: daysLeft <= 7 ? Colors.red : Colors.orange,
                      ),
                      title: Text('${item['date']} (${item['note'] ?? 'Pending'})'),
                      subtitle: Text('Deadline: ${item['deadline_date']}'),
                      trailing: Text(
                        daysLeft >= 0 ? '${daysLeft}d' : 'Overdue',
                        style: TextStyle(
                          color: daysLeft <= 7 ? Colors.red : Colors.teal,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      onTap: widget.onGoToCalendar,
                    ),
                  );
                }),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatItem extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _StatItem({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: color, size: 26),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                value,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
