import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:table_calendar/table_calendar.dart';
import '../../core/database/db_helper.dart';
import '../../core/services/notification_service.dart';

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  final int _helperId = 1;
  DateTime _focusedDay = DateTime.now();
  DateTime _selectedDay = DateTime.now();
  CalendarFormat _calendarFormat = CalendarFormat.month;

  Map<String, List<Map<String, dynamic>>> _eventsByDate = {};
  List<Map<String, dynamic>> _pendingCompensations = [];

  @override
  void initState() {
    super.initState();
    _initAndLoad();
  }

  Future<void> _initAndLoad() async {
    await DbHelper.instance.importStatutoryHolidays(_helperId);
    await _loadCalendarData();
  }

  Future<void> _loadCalendarData() async {
    final allLeaves = await DbHelper.instance.getAllLeaveRecords(_helperId);
    final pending = await DbHelper.instance.getPendingCompensations(_helperId);

    final Map<String, List<Map<String, dynamic>>> grouped = {};
    for (final item in allLeaves) {
      final dateKey = item['date'] as String;
      grouped.putIfAbsent(dateKey, () => []).add(item);

      if (item['type'] == 'WORK_ON_HOLIDAY' &&
          item['is_compensated'] == 1 &&
          item['compensated_date'] != null &&
          (item['compensated_date'] as String).isNotEmpty) {
        final compDate = item['compensated_date'] as String;
        grouped.putIfAbsent(compDate, () => []).add({
          'id': item['id'],
          'date': compDate,
          'type': 'COMPENSATED',
          'note': '補回 ${item['date']} 假期',
          'is_virtual_comp': true,
        });
      }
    }

    if (mounted) {
      setState(() {
        _eventsByDate = grouped;
        _pendingCompensations = List<Map<String, dynamic>>.from(pending);
      });
    }
  }

  List<Map<String, dynamic>> _getEventsForDay(DateTime day) {
    final key = DateFormat('yyyy-MM-dd').format(day);
    return _eventsByDate[key] ?? [];
  }

  String _leaveTypeLabel(String type) {
    switch (type) {
      case 'ANNUAL':
        return '有薪年假';
      case 'SICK':
        return '病假';
      case 'UNPAID':
        return '無薪假';
      case 'OT':
        return '加班 OT';
      case 'COMPENSATED':
        return '補假日';
      case 'STATUTORY':
        return '勞工假';
      case 'REST_DAY':
        return '休息日';
      case 'WORK_ON_HOLIDAY':
        return '假日照常工作 (待補假)';
      default:
        return type;
    }
  }

  Color _leaveTypeColor(String type) {
    switch (type) {
      case 'ANNUAL':
        return Colors.teal;
      case 'SICK':
        return Colors.blue;
      case 'UNPAID':
        return Colors.grey.shade700;
      case 'OT':
        return Colors.redAccent;
      case 'COMPENSATED':
        return Colors.indigo;
      case 'STATUTORY':
        return Colors.purple;
      case 'REST_DAY':
        return Colors.green;
      case 'WORK_ON_HOLIDAY':
        return Colors.orange;
      default:
        return Colors.teal;
    }
  }

  Future<void> _showAddLeaveDialog() async {
    final dateStr = DateFormat('yyyy-MM-dd').format(_selectedDay);
    String selectedType = 'ANNUAL';
    final noteController = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text('登記假期 / 加班 ($dateStr)'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    value: selectedType,
                    decoration: const InputDecoration(
                      labelText: '類型',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'ANNUAL', child: Text('有薪年假 Annual Leave')),
                      DropdownMenuItem(value: 'SICK', child: Text('病假 Sick Leave')),
                      DropdownMenuItem(value: 'UNPAID', child: Text('無薪假 Unpaid Leave')),
                      DropdownMenuItem(value: 'OT', child: Text('加班 OT Day')),
                      DropdownMenuItem(value: 'COMPENSATED', child: Text('補假日 Compensated Leave')),
                      DropdownMenuItem(value: 'STATUTORY', child: Text('勞工假 Statutory Holiday')),
                      DropdownMenuItem(value: 'REST_DAY', child: Text('休息日 Rest Day')),
                      DropdownMenuItem(
                        value: 'WORK_ON_HOLIDAY',
                        child: Text('假日照常工作 (需補假)'),
                      ),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        setDialogState(() => selectedType = val);
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: noteController,
                    decoration: const InputDecoration(
                      labelText: '備註 Note (選填)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('取消'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('儲存'),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed != true) return;

    String? deadlineStr;
    if (selectedType == 'WORK_ON_HOLIDAY') {
      final deadline = _selectedDay.add(const Duration(days: 60));
      deadlineStr = DateFormat('yyyy-MM-dd').format(deadline);

      await NotificationService.instance.scheduleReminder(
        id: deadline.millisecondsSinceEpoch ~/ 100000,
        title: '補假期限提醒',
        body: '$dateStr 的待補假將於 7 日後（$deadlineStr）到期',
        scheduledDate: deadline.subtract(const Duration(days: 7)),
      );
    }

    await DbHelper.instance.insertLeaveRecord({
      'helper_id': _helperId,
      'date': dateStr,
      'type': selectedType,
      'is_compensated': selectedType == 'WORK_ON_HOLIDAY' ? 0 : 1,
      'deadline_date': deadlineStr,
      'note': noteController.text.trim(),
    });

    await _loadCalendarData();

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已登記 $dateStr ${_leaveTypeLabel(selectedType)}')),
    );
  }

  Future<void> _deleteLeave(int id) async {
    await DbHelper.instance.deleteLeaveRecord(id);
    await _loadCalendarData();

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已刪除紀錄')),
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
    await _loadCalendarData();

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已標記於 $dateStr 補假')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final selectedEvents = _getEventsForDay(_selectedDay);
    final selectedDateStr = DateFormat('yyyy-MM-dd').format(_selectedDay);

    return Scaffold(
      appBar: AppBar(
        title: const Text('月曆 Calendar'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadCalendarData,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddLeaveDialog,
        icon: const Icon(Icons.add),
        label: const Text('登記假期 / OT'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 80),
        children: [
          TableCalendar<Map<String, dynamic>>(
            firstDay: DateTime(2020),
            lastDay: DateTime(2035),
            focusedDay: _focusedDay,
            calendarFormat: _calendarFormat,
            onFormatChanged: (format) {
              setState(() {
                _calendarFormat = format;
              });
            },
            selectedDayPredicate: (day) => isSameDay(_selectedDay, day),
            eventLoader: _getEventsForDay,
            onDaySelected: (selectedDay, focusedDay) {
              setState(() {
                _selectedDay = selectedDay;
                _focusedDay = focusedDay;
              });
            },
            calendarStyle: const CalendarStyle(
              todayDecoration: BoxDecoration(
                color: Colors.tealAccent,
                shape: BoxShape.circle,
              ),
              selectedDecoration: BoxDecoration(
                color: Colors.teal,
                shape: BoxShape.circle,
              ),
            ),
            calendarBuilders: CalendarBuilders(
              markerBuilder: (context, day, events) {
                if (events.isEmpty) return null;
                return Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: events.take(3).map((e) {
                    final color = _leaveTypeColor(e['type'] as String);
                    return Container(
                      margin: const EdgeInsets.symmetric(horizontal: 1.5),
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                      ),
                    );
                  }).toList(),
                );
              },
            ),
          ),

          // 圖例 Legend
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Wrap(
              spacing: 12,
              runSpacing: 6,
              children: [
                _legendItem('年假', Colors.teal),
                _legendItem('病假', Colors.blue),
                _legendItem('無薪假', Colors.grey.shade700),
                _legendItem('OT日', Colors.redAccent),
                _legendItem('補假日', Colors.indigo),
                _legendItem('勞工假', Colors.purple),
                _legendItem('待補假', Colors.orange),
              ],
            ),
          ),
          const Divider(),

          // 當日假期紀錄
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Text(
              '$selectedDateStr 紀錄',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
          if (selectedEvents.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Card(
                child: ListTile(
                  title: Text('當日無紀錄'),
                  subtitle: Text('點擊右下角「登記假期 / OT」新增'),
                ),
              ),
            )
          else
            ...selectedEvents.map((item) {
              final type = item['type'] as String;
              final note = (item['note'] as String?) ?? '';
              final color = _leaveTypeColor(type);
              final isVirtual = item['is_virtual_comp'] == true;
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                child: Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: color.withValues(alpha: 0.15),
                      child: Icon(Icons.event_note, color: color),
                    ),
                    title: Text(_leaveTypeLabel(type)),
                    subtitle: note.isNotEmpty ? Text(note) : null,
                    trailing: isVirtual
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.delete_outline, color: Colors.red),
                            onPressed: () => _deleteLeave(item['id'] as int),
                          ),
                  ),
                ),
              );
            }),

          // 待補假清單
          if (_pendingCompensations.isNotEmpty) ...[
            const Divider(height: 28),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Text(
                '待補假清單 Pending Compensations',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
            ..._pendingCompensations.map((item) {
              final deadline = DateTime.parse(item['deadline_date'] as String);
              final daysLeft = deadline.difference(DateTime.now()).inDays;
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                child: Card(
                  child: ListTile(
                    leading: const Icon(Icons.warning_amber_rounded, color: Colors.orange),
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
                  ),
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  Widget _legendItem(String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 12, color: Colors.black87)),
      ],
    );
  }
}
