import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:table_calendar/table_calendar.dart';
import '../../core/database/db_helper.dart';
import '../../core/providers/helper_provider.dart';
import '../../core/providers/settings_provider.dart';
import '../../main.dart';

class CalendarScreen extends ConsumerStatefulWidget {
  final bool showFab;

  const CalendarScreen({
    super.key,
    this.showFab = true,
  });

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  DateTime _focusedDay = DateTime.now();
  DateTime _selectedDay = DateTime.now();
  List<Map<String, dynamic>> _allRecords = [];

  @override
  void initState() {
    super.initState();
    _initAndLoad();
  }

  Future<void> _initAndLoad() async {
    final helperId = ref.read(helperProfileProvider).id;
    await DbHelper.instance.importStatutoryHolidays(helperId);
    await _loadRecords();
  }

  Future<void> _loadRecords() async {
    final helperId = ref.read(helperProfileProvider).id;
    final data = await DbHelper.instance.getAllLeaveRecords(helperId);
    if (mounted) {
      setState(() => _allRecords = data);
    }
  }

  List<Map<String, dynamic>> _getEventsForDay(DateTime day) {
    final dateStr = DateFormat('yyyy-MM-dd').format(day);
    final list = _allRecords.where((r) => r['date'] == dateStr).toList();

    // 將已補假的紀錄，同時顯示在補假當日 (compensated_date)
    for (final r in _allRecords) {
      if (r['type'] == 'WORK_ON_HOLIDAY' &&
          r['is_compensated'] == 1 &&
          r['compensated_date'] == dateStr) {
        list.add({
          ...r,
          'type': 'COMPENSATED',
          'note': '補回 ${r['date']} 假期',
        });
      }
    }
    return list;
  }

  Color _colorForType(String type) {
    switch (type) {
      case 'ANNUAL':
        return Colors.teal;
      case 'SICK':
        return Colors.blue;
      case 'UNPAID':
        return Colors.grey.shade600;
      case 'OT':
        return Colors.redAccent;
      case 'COMPENSATED':
        return Colors.indigo;
      case 'STATUTORY':
        return Colors.purple;
      case 'WORK_ON_HOLIDAY':
        return Colors.orange;
      default:
        return Colors.teal;
    }
  }

  String _shortTagForEvent(Map<String, dynamic> event, AppStrings strings) {
    final type = event['type'] as String;
    final note = (event['note'] as String?)?.trim() ?? '';
    if (type == 'STATUTORY' && note.isNotEmpty) {
      return note;
    }
    switch (type) {
      case 'ANNUAL':
        return strings.tagAnnual;
      case 'SICK':
        return strings.tagSick;
      case 'UNPAID':
        return strings.tagUnpaid;
      case 'OT':
        return strings.tagOt;
      case 'COMPENSATED':
        return strings.tagCompensated;
      case 'STATUTORY':
        return strings.tagStatutory;
      case 'WORK_ON_HOLIDAY':
        return strings.tagPendingComp;
      default:
        return type;
    }
  }

  Future<void> _showAddRecordDialog(AppStrings strings) async {
    String selectedType = 'ANNUAL';
    final noteController = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(strings.selectRecordType),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: selectedType,
                decoration: const InputDecoration(border: OutlineInputBorder()),
                items: [
                  DropdownMenuItem(value: 'ANNUAL', child: Text(strings.leaveTypeLabel('ANNUAL'))),
                  DropdownMenuItem(value: 'SICK', child: Text(strings.leaveTypeLabel('SICK'))),
                  DropdownMenuItem(value: 'UNPAID', child: Text(strings.leaveTypeLabel('UNPAID'))),
                  DropdownMenuItem(value: 'OT', child: Text(strings.leaveTypeLabel('OT'))),
                  DropdownMenuItem(value: 'WORK_ON_HOLIDAY', child: Text(strings.leaveTypeLabel('WORK_ON_HOLIDAY'))),
                ],
                onChanged: (val) {
                  if (val != null) setDialogState(() => selectedType = val);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: noteController,
                decoration: InputDecoration(
                  labelText: strings.noteOptional,
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(strings.cancelBtn),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(strings.confirmBtn),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true) {
      final helperId = ref.read(helperProfileProvider).id;
      final dateStr = DateFormat('yyyy-MM-dd').format(_selectedDay);
      final deadlineStr = selectedType == 'WORK_ON_HOLIDAY'
          ? DateFormat('yyyy-MM-dd').format(_selectedDay.add(const Duration(days: 60)))
          : null;

      await DbHelper.instance.insertLeaveRecord({
        'helper_id': helperId,
        'date': dateStr,
        'type': selectedType,
        'is_compensated': selectedType == 'WORK_ON_HOLIDAY' ? 0 : 1,
        'deadline_date': deadlineStr,
        'note': noteController.text.trim(),
      });
      ref.read(leaveDataVersionProvider.notifier).notifyChanged();
      await _loadRecords();
    }
    noteController.dispose();
  }

  Future<void> _deleteRecord(int id) async {
    await DbHelper.instance.deleteLeaveRecord(id);
    ref.read(leaveDataVersionProvider.notifier).notifyChanged();
    await _loadRecords();
  }

  Future<void> _compensateLeave(int id, AppStrings strings) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked == null) return;

    final compDateStr = DateFormat('yyyy-MM-dd').format(picked);
    await DbHelper.instance.markLeaveCompensated(id, compDateStr);
    ref.read(leaveDataVersionProvider.notifier).notifyChanged();
    await _loadRecords();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            strings.lang == AppLanguage.en
                ? 'Compensated on $compDateStr'
                : '已安排於 $compDateStr 補假',
          ),
        ),
      );
    }
  }

  void _changeMonth(int offset) {
    setState(() {
      _focusedDay = DateTime(_focusedDay.year, _focusedDay.month + offset, 1);
    });
  }

  Widget _buildAppleDayCell(
    BuildContext context,
    DateTime day,
    AppStrings strings, {
    bool isToday = false,
    bool isSelected = false,
    bool isOutside = false,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final events = _getEventsForDay(day);
    final dividerColor = isDark ? Colors.white12 : Colors.grey.shade200;

    Color dayTextColor;
    if (isToday) {
      dayTextColor = Colors.white;
    } else if (isOutside) {
      dayTextColor = isDark ? Colors.white24 : Colors.grey.shade400;
    } else if (day.weekday == DateTime.sunday || day.weekday == DateTime.saturday) {
      dayTextColor = isDark ? Colors.white54 : Colors.grey.shade600;
    } else {
      dayTextColor = isDark ? Colors.white : Colors.black87;
    }

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: dividerColor, width: 0.6),
        ),
        color: isSelected && !isToday
            ? (isDark ? Colors.white.withValues(alpha: 0.08) : Colors.grey.shade100)
            : Colors.transparent,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isToday ? Colors.redAccent : Colors.transparent,
              shape: BoxShape.circle,
              border: isSelected && !isToday
                  ? Border.all(color: Theme.of(context).colorScheme.primary, width: 1.2)
                  : null,
            ),
            child: Text(
              '${day.day}',
              style: TextStyle(
                fontSize: 13,
                fontWeight: isToday || isSelected ? FontWeight.bold : FontWeight.w500,
                color: dayTextColor,
              ),
            ),
          ),
          const SizedBox(height: 2),
          ...events.take(2).map((e) {
            final type = e['type'] as String;
            final color = _colorForType(type);
            final label = _shortTagForEvent(e, strings);
            return Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 2),
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
              decoration: BoxDecoration(
                color: color.withValues(alpha: isDark ? 0.35 : 0.18),
                borderRadius: BorderRadius.circular(3),
                border: Border(
                  left: BorderSide(color: color, width: 2.5),
                ),
              ),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 9.5,
                  height: 1.15,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : color.withValues(alpha: 0.95),
                ),
              ),
            );
          }),
          if (events.length > 2)
            Text(
              '+${events.length - 2}',
              style: TextStyle(
                fontSize: 8.5,
                color: isDark ? Colors.white54 : Colors.grey.shade600,
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final strings = AppStrings(settings.language);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    ref.listen<int>(addLeaveTriggerProvider, (prev, next) {
      _showAddRecordDialog(strings);
    });

    ref.listen(helperProfileProvider.select((p) => p.id), (_, __) {
      _initAndLoad();
    });

    final selectedDateStr = DateFormat('yyyy-MM-dd').format(_selectedDay);
    final dayRecords = _getEventsForDay(_selectedDay);

    final yearText = '${_focusedDay.year}';
    final monthText = strings.lang == AppLanguage.en
        ? DateFormat('MMMM').format(_focusedDay)
        : '${_focusedDay.month}月';

    final weekdays = strings.lang == AppLanguage.en
        ? const ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat']
        : const ['日', '一', '二', '三', '四', '五', '六'];

    return Scaffold(
      floatingActionButton: widget.showFab
          ? FloatingActionButton.extended(
              onPressed: () => _showAddRecordDialog(strings),
              icon: const Icon(Icons.add),
              label: Text(strings.addLeaveOrOtBtn),
            )
          : null,
      body: SafeArea(
        child: Column(
          children: [
            // Apple 原生風格大標題列
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 6),
              child: Row(
                children: [
                  Text(
                    strings.lang == AppLanguage.en ? '$monthText ' : '$yearText年 ',
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      color: strings.lang == AppLanguage.en
                          ? (isDark ? Colors.white : Colors.black87)
                          : (isDark ? Colors.white38 : Colors.grey.shade500),
                    ),
                  ),
                  Text(
                    strings.lang == AppLanguage.en ? yearText : monthText,
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      color: strings.lang == AppLanguage.en
                          ? (isDark ? Colors.white38 : Colors.grey.shade500)
                          : (isDark ? Colors.white : Colors.black87),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.chevron_left),
                    onPressed: () => _changeMonth(-1),
                  ),
                  IconButton(
                    icon: const Icon(Icons.today, size: 20),
                    onPressed: () {
                      setState(() {
                        _focusedDay = DateTime.now();
                        _selectedDay = DateTime.now();
                      });
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.chevron_right),
                    onPressed: () => _changeMonth(1),
                  ),
                ],
              ),
            ),

            // 星期列
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: weekdays
                    .map(
                      (w) => Expanded(
                        child: Center(
                          child: Text(
                            w,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: isDark ? Colors.white54 : Colors.grey.shade600,
                            ),
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),

            // Apple 風格月曆網格
            TableCalendar(
              firstDay: DateTime(2020, 1, 1),
              lastDay: DateTime(2035, 12, 31),
              focusedDay: _focusedDay,
              headerVisible: false,
              daysOfWeekVisible: false,
              rowHeight: 74,
              selectedDayPredicate: (day) => isSameDay(_selectedDay, day),
              eventLoader: _getEventsForDay,
              onDaySelected: (selectedDay, focusedDay) {
                setState(() {
                  _selectedDay = selectedDay;
                  _focusedDay = focusedDay;
                });
              },
              onPageChanged: (focusedDay) {
                setState(() => _focusedDay = focusedDay);
              },
              calendarBuilders: CalendarBuilders(
                defaultBuilder: (context, day, focusedDay) =>
                    _buildAppleDayCell(context, day, strings),
                outsideBuilder: (context, day, focusedDay) =>
                    _buildAppleDayCell(context, day, strings, isOutside: true),
                todayBuilder: (context, day, focusedDay) =>
                    _buildAppleDayCell(
                      context,
                      day,
                      strings,
                      isToday: true,
                      isSelected: isSameDay(_selectedDay, day),
                    ),
                selectedBuilder: (context, day, focusedDay) =>
                    _buildAppleDayCell(
                      context,
                      day,
                      strings,
                      isToday: isSameDay(DateTime.now(), day),
                      isSelected: true,
                    ),
                markerBuilder: (context, date, events) => const SizedBox.shrink(),
              ),
            ),

            const Divider(height: 1),

            // 選中日期的詳細紀錄
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  strings.dateRecordsTitle(selectedDateStr),
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
              ),
            ),
            Expanded(
              child: dayRecords.isEmpty
                  ? Center(
                      child: Text(
                        strings.noRecordsForDate,
                        style: const TextStyle(color: Colors.grey),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 80),
                      itemCount: dayRecords.length,
                      itemBuilder: (context, index) {
                        final item = dayRecords[index];
                        final type = item['type'] as String;
                        final note = (item['note'] as String?) ?? '';
                        final color = _colorForType(type);
                        return Card(
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: color.withValues(alpha: 0.15),
                              child: Icon(Icons.event, color: color),
                            ),
                            title: Text(strings.leaveTypeLabel(type)),
                            subtitle: note.isNotEmpty ? Text(note) : null,
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (type == 'WORK_ON_HOLIDAY' && item['is_compensated'] == 0)
                                  TextButton(
                                    onPressed: () => _compensateLeave(item['id'] as int, strings),
                                    child: Text(
                                      strings.lang == AppLanguage.en ? 'Compensate' : '補假',
                                    ),
                                  ),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                                  onPressed: () => _deleteRecord(item['id'] as int),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
