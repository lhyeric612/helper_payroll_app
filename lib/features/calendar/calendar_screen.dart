import 'package:flutter/material.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:intl/intl.dart';
import '../../core/constants/hk_holidays.dart';
import '../../core/database/db_helper.dart';
import '../../core/utils/payroll_calculator.dart';

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  DateTime _focusedDay = DateTime.now();
  DateTime? _selectedDay;
  final int _helperId = 1; // MVP 暫時預設第一位姐姐
  final int _restDayOfWeek = DateTime.sunday; // 預設逢星期日放假

  List _pendingCompensations = [];

  @override
  void initState() {
    super.initState();
    _selectedDay = _focusedDay;
    _loadPendingCompensations();
  }

  Future<void> _loadPendingCompensations() async {
    final data = await DbHelper.instance.getPendingCompensations(_helperId);
    if (mounted) {
      setState(() => _pendingCompensations = data);
    }
  }

  /// 檢查該日是否為香港法定勞工假
  HkHoliday? _getStatutoryHoliday(DateTime day) {
    for (final holiday in hkStatutoryHolidays) {
      if (isSameDay(holiday.date, day)) {
        return holiday;
      }
    }
    return null;
  }

  /// 彈出底部選單記錄假期或補假
  void _showDayActionSheet(DateTime day) {
    final holiday = _getStatutoryHoliday(day);
    final isRestDay = day.weekday == _restDayOfWeek;
    final dateStr = DateFormat('yyyy-MM-dd').format(day);

    showModalBottomSheet(
      context: context,
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$dateStr ${holiday != null ? "(${holiday.nameZh})" : isRestDay ? "(固定休息日)" : ""}',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                if (holiday != null || isRestDay)
                  ListTile(
                    leading: const Icon(Icons.work_history, color: Colors.orange),
                    title: const Text('當日照常工作（列入待補假）'),
                    subtitle: Text(
                      holiday != null ? '法例規定須於 60 日內補假' : '法例規定須於 30 日內補假',
                    ),
                    onTap: () async {
                      final deadline = holiday != null
                          ? PayrollCalculator.getStatutoryHolidayDeadline(day)
                          : PayrollCalculator.getRestDayDeadline(day);

                      await DbHelper.instance.insertLeaveRecord({
                        'helper_id': _helperId,
                        'date': dateStr,
                        'type': 'WORK_ON_HOLIDAY',
                        'is_compensated': 0,
                        'deadline_date': DateFormat('yyyy-MM-dd').format(deadline),
                        'note': holiday != null ? holiday.nameZh : '休息日',
                      });

                      if (context.mounted) Navigator.pop(context);
                      _loadPendingCompensations();
                    },
                  ),
                ListTile(
                  leading: const Icon(Icons.beach_access, color: Colors.green),
                  title: const Text('標記為有薪年假 (Annual Leave)'),
                  onTap: () async {
                    await DbHelper.instance.insertLeaveRecord({
                      'helper_id': _helperId,
                      'date': dateStr,
                      'type': 'ANNUAL',
                      'is_compensated': 1,
                    });
                    if (context.mounted) Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('已記錄 $dateStr 為年假')),
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.sick, color: Colors.blueGrey),
                  title: const Text('標記為病假 (Sick Leave)'),
                  onTap: () async {
                    await DbHelper.instance.insertLeaveRecord({
                      'helper_id': _helperId,
                      'date': dateStr,
                      'type': 'SICK',
                      'is_compensated': 1,
                    });
                    if (context.mounted) Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('已記錄 $dateStr 為病假')),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('假期日曆 Calendar')),
      body: Column(
        children: [
          TableCalendar(
            firstDay: DateTime(2025, 1, 1),
            lastDay: DateTime(2028, 12, 31),
            focusedDay: _focusedDay,
            selectedDayPredicate: (day) => isSameDay(_selectedDay, day),
            onDaySelected: (selectedDay, focusedDay) {
              setState(() {
                _selectedDay = selectedDay;
                _focusedDay = focusedDay;
              });
              _showDayActionSheet(selectedDay);
            },
            calendarBuilders: CalendarBuilders(
              markerBuilder: (context, date, events) {
                final holiday = _getStatutoryHoliday(date);
                final isRestDay = date.weekday == _restDayOfWeek;

                if (holiday != null) {
                  return Positioned(
                    bottom: 4,
                    child: Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: Colors.red,
                        shape: BoxShape.circle,
                      ),
                    ),
                  );
                } else if (isRestDay) {
                  return Positioned(
                    bottom: 4,
                    child: Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: Colors.teal,
                        shape: BoxShape.circle,
                      ),
                    ),
                  );
                }
                return null;
              },
            ),
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                const Text(
                  '待補假清單 Pending Compensations',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                Text('${_pendingCompensations.length} 項',
                    style: const TextStyle(color: Colors.grey)),
              ],
            ),
          ),
          Expanded(
            child: _pendingCompensations.isEmpty
                ? const Center(
                    child: Text('暫無待補假期', style: TextStyle(color: Colors.grey)),
                  )
                : ListView.builder(
                    itemCount: _pendingCompensations.length,
                    itemBuilder: (context, index) {
                      final item = _pendingCompensations[index];
                      final deadline = DateTime.parse(item['deadline_date']);
                      final daysLeft = deadline.difference(DateTime.now()).inDays;

                      return ListTile(
                        leading: const Icon(Icons.warning_amber_rounded,
                            color: Colors.orange),
                        title: Text('${item['date']} (${item['note'] ?? ''})'),
                        subtitle: Text('補假期限：${item['deadline_date']}'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              daysLeft >= 0 ? '剩 $daysLeft 日' : '已逾期',
                              style: TextStyle(
                                color: daysLeft <= 7 ? Colors.red : Colors.teal,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(width: 8),
                            TextButton(
                              onPressed: () => _markAsCompensated(item['id'] as int),
                              child: const Text('已補假'),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _markAsCompensated(int recordId) async {
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2025),
      lastDate: DateTime(2028),
    );
    if (pickedDate == null) return;

    final dateStr = DateFormat('yyyy-MM-dd').format(pickedDate);
    await DbHelper.instance.markLeaveCompensated(recordId, dateStr);
    await _loadPendingCompensations();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已標記於 $dateStr 補假')),
      );
    }
  }
}