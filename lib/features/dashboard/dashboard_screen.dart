import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/database/db_helper.dart';
import '../../core/providers/helper_provider.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  final VoidCallback onGoToCalendar;
  final VoidCallback onGoToPayroll;

  const DashboardScreen({
    super.key,
    required this.onGoToCalendar,
    required this.onGoToPayroll,
  });

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  final int _helperId = 1;

  List<Map<String, dynamic>> _pendingCompensations = [];
  int _usedAnnualLeaveDays = 0;

  @override
  void initState() {
    super.initState();
    _loadDashboardData();
  }

  Future<void> _loadDashboardData() async {
    final pending = await DbHelper.instance.getPendingCompensations(_helperId);
    final usedLeave = await DbHelper.instance.getUsedAnnualLeaveCount(
      _helperId,
      DateTime.now().year,
    );
    if (mounted) {
      setState(() {
        _pendingCompensations = List<Map<String, dynamic>>.from(pending);
        _usedAnnualLeaveDays = usedLeave;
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
    final annualLeaveDays = profile.annualLeaveDays;
    final remainingAnnualLeave = annualLeaveDays - _usedAnnualLeaveDays;
    final daysToPayday = _daysUntilNextPayday(profile.payDay);

    return Scaffold(
      appBar: AppBar(
        title: const Text('總覽 Dashboard'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadDashboardData,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadDashboardData,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // 頂部狀態卡
            Card(
              elevation: 0,
              color: Colors.teal.shade50,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '僱員：${profile.name}',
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
                            label: '距離出糧日',
                            value: '$daysToPayday 日',
                            icon: Icons.payments_outlined,
                          ),
                        ),
                        Expanded(
                          child: _StatItem(
                            label: '本年度年假',
                            value: '$annualLeaveDays 日',
                            icon: Icons.beach_access_outlined,
                          ),
                        ),
                        Expanded(
                          child: _StatItem(
                            label: '淨餘年假',
                            value: '$remainingAnnualLeave 日',
                            icon: Icons.event_available_outlined,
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
            const Text(
              '快捷操作 Quick Actions',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: widget.onGoToPayroll,
                    icon: const Icon(Icons.receipt_long),
                    label: const Text('立即計糧'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: widget.onGoToCalendar,
                    icon: const Icon(Icons.calendar_month),
                    label: const Text('登記假期'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // 緊急提醒區
            Row(
              children: [
                const Text(
                  '待處理提醒 Alerts',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                Text(
                  '${_pendingCompensations.length} 項',
                  style: const TextStyle(color: Colors.grey),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (_pendingCompensations.isEmpty)
              const Card(
                child: ListTile(
                  leading: Icon(Icons.check_circle_outline, color: Colors.teal),
                  title: Text('一切正常'),
                  subtitle: Text('暫無未補放的勞工假或休息日'),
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
                    title: Text('${item['date']} (${item['note'] ?? '待補假'})'),
                    subtitle: Text('補假期限：${item['deadline_date']}'),
                    trailing: Text(
                      daysLeft >= 0 ? '剩 $daysLeft 日' : '已逾期',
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
    );
  }
}

class _StatItem extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;

  const _StatItem({
    required this.label,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: Colors.teal, size: 26),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(fontSize: 12, color: Colors.black54),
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
