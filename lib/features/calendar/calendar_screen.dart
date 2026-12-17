import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:table_calendar/table_calendar.dart';
import '../../core/database/db_helper.dart';
import '../../core/providers/helper_provider.dart';
import '../../core/providers/settings_provider.dart';
import '../../core/widgets/helper_switcher.dart';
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
  static const String _halfDayPrefix = '[HALF_DAY]';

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

  bool _isHalfDayOt(Map<String, dynamic> event) {
    if (event['type'] != 'OT') return false;
    final note = (event['note'] as String?) ?? '';
    return note.startsWith(_halfDayPrefix);
  }

  String _cleanNote(String rawNote) {
    if (rawNote.startsWith(_halfDayPrefix)) {
      return rawNote.substring(_halfDayPrefix.length).trim();
    }
    return rawNote.trim();
  }

  List<Map<String, dynamic>> _getEventsForDay(DateTime day) {
    final dateStr = DateFormat('yyyy-MM-dd').format(day);
    final list = _allRecords.where((r) => r['date'] == dateStr).toList();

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
        final isHalf = _isHalfDayOt(event);
        if (strings.lang == AppLanguage.en) {
          return isHalf ? '${strings.tagOt} (0.5d)' : '${strings.tagOt} (1d)';
        }
        return isHalf ? '${strings.tagOt}·半日' : '${strings.tagOt}·全日';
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
    String t(String zhHant, String zhHans, String en) => switch (strings.lang) {
          AppLanguage.zhHant => zhHant,
          AppLanguage.zhHans => zhHans,
          AppLanguage.en => en,
        };

    final helper = ref.read(helperProfileProvider);
    final dateStr = DateFormat('yyyy-MM-dd').format(_selectedDay);
    final isStatutoryDay = _allRecords.any(
      (r) => r['date'] == dateStr && r['type'] == 'STATUTORY',
    );

    String selectedCategory = 'ANNUAL';
    String compensationMode = 'COMPENSATE';
    String otDurationMode = 'FULL'; // 'FULL' (1.0日) or 'HALF' (0.5日)
    String noteText = '';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final isWorkDay = selectedCategory == 'WORK_DAY';
          final compDays = isStatutoryDay ? 90 : 30;
          final deadlinePreview = DateFormat('yyyy-MM-dd').format(
            _selectedDay.add(Duration(days: compDays)),
          );
          final otFactor = otDurationMode == 'HALF' ? 0.5 : 1.0;
          final otAmount = helper.dailyRate * otFactor;

          return AlertDialog(
            title: Text(strings.selectRecordType),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: selectedCategory,
                    decoration: const InputDecoration(border: OutlineInputBorder()),
                    items: [
                      DropdownMenuItem(
                        value: 'ANNUAL',
                        child: Text(strings.leaveTypeLabel('ANNUAL')),
                      ),
                      DropdownMenuItem(
                        value: 'SICK',
                        child: Text(strings.leaveTypeLabel('SICK')),
                      ),
                      DropdownMenuItem(
                        value: 'UNPAID',
                        child: Text(strings.leaveTypeLabel('UNPAID')),
                      ),
                      DropdownMenuItem(
                        value: 'WORK_DAY',
                        child: Text(
                          t('假日開工 / 加班', '假日开工 / 加班', 'Holiday Work / OT'),
                        ),
                      ),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        setDialogState(() {
                          selectedCategory = val;
                          if (isStatutoryDay) {
                            compensationMode = 'COMPENSATE';
                          }
                        });
                      }
                    },
                  ),
                  if (isWorkDay) ...[
                    const SizedBox(height: 14),
                    Text(
                      t('補償方式', '补偿方式', 'Compensation'),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<String>(
                        segments: [
                          ButtonSegment<String>(
                            value: 'COMPENSATE',
                            icon: const Icon(Icons.event_repeat),
                            label: Text(t('補假', '补假', 'Time Off')),
                          ),
                          ButtonSegment<String>(
                            value: 'PAY',
                            icon: const Icon(Icons.payments_outlined),
                            label: Text(t('補錢 (OT)', '补钱 (OT)', 'OT Pay')),
                          ),
                        ],
                        selected: {compensationMode},
                        onSelectionChanged: (sel) {
                          setDialogState(() => compensationMode = sel.first);
                        },
                      ),
                    ),
                    if (compensationMode == 'PAY') ...[
                      const SizedBox(height: 14),
                      Text(
                        t('加班時數', '加班时长', 'OT Duration'),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: SegmentedButton<String>(
                          segments: [
                            ButtonSegment<String>(
                              value: 'HALF',
                              label: Text(t('半日 (0.5 日)', '半日 (0.5 日)', 'Half Day (0.5d)')),
                            ),
                            ButtonSegment<String>(
                              value: 'FULL',
                              label: Text(t('全日 (1 日)', '全日 (1 日)', 'Full Day (1d)')),
                            ),
                          ],
                          selected: {otDurationMode},
                          onSelectionChanged: (sel) {
                            setDialogState(() => otDurationMode = sel.first);
                          },
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: (compensationMode == 'COMPENSATE'
                                ? Colors.orange
                                : Colors.redAccent)
                            .withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (compensationMode == 'COMPENSATE') ...[
                            Text(
                              t(
                                '將列入「待補假」，建議於 $deadlinePreview 前（$compDays 日內）安排補假。',
                                '将列入「待补假」，建议于 $deadlinePreview 前（$compDays 日内）安排补假。',
                                'Added to pending time-off. Recommended to compensate by $deadlinePreview (within $compDays days).',
                              ),
                              style: const TextStyle(fontSize: 12),
                            ),
                          ] else ...[
                            Text(
                              t(
                                '將計入本月加班費（${otDurationMode == 'HALF' ? '半日 0.5 日' : '全日 1 日'}：HK\$ ${otAmount.toStringAsFixed(1)}）。',
                                '将计入本月加班费（${otDurationMode == 'HALF' ? '半日 0.5 日' : '全日 1 日'}：HK\$ ${otAmount.toStringAsFixed(1)}）。',
                                'Added to monthly OT pay (${otDurationMode == 'HALF' ? 'Half Day 0.5d' : 'Full Day 1d'}: HK\$ ${otAmount.toStringAsFixed(1)}).',
                              ),
                              style: const TextStyle(fontSize: 12),
                            ),
                            if (isStatutoryDay) ...[
                              const SizedBox(height: 4),
                              Text(
                                t(
                                  '提示：當日為法定勞工假期，按《僱傭條例》一般須安排補假而不可補錢代替。',
                                  '提示：当日为法定劳工假期，按《雇佣条例》一般须安排补假而不可补钱代替。',
                                  'Note: Statutory holidays generally require compensatory leave rather than pay in lieu.',
                                ),
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Colors.deepOrange,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ],
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextFormField(
                    initialValue: noteText,
                    onChanged: (val) => noteText = val,
                    decoration: InputDecoration(
                      labelText: strings.noteOptional,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  FocusManager.instance.primaryFocus?.unfocus();
                  Navigator.pop(dialogContext, false);
                },
                child: Text(strings.cancelBtn),
              ),
              FilledButton(
                onPressed: () {
                  FocusManager.instance.primaryFocus?.unfocus();
                  Navigator.pop(dialogContext, true);
                },
                child: Text(strings.confirmBtn),
              ),
            ],
          );
        },
      ),
    );

    if (confirmed == true) {
      // 等待對話框退出動畫完全結束及內部 InheritedWidget 卸載後，再觸發跨頁面重建，避免 _dependents.isEmpty 斷言錯誤
      await Future.delayed(const Duration(milliseconds: 220));
      if (!mounted) return;

      final String dbType;
      if (selectedCategory == 'WORK_DAY') {
        dbType = compensationMode == 'COMPENSATE' ? 'WORK_ON_HOLIDAY' : 'OT';
      } else {
        dbType = selectedCategory;
      }

      final compDays = isStatutoryDay ? 90 : 30;
      final deadlineStr = dbType == 'WORK_ON_HOLIDAY'
          ? DateFormat('yyyy-MM-dd').format(_selectedDay.add(Duration(days: compDays)))
          : null;

      final rawUserNote = noteText.trim();
      final finalNote = (dbType == 'OT' && otDurationMode == 'HALF')
          ? (rawUserNote.isEmpty ? _halfDayPrefix : '$_halfDayPrefix $rawUserNote')
          : rawUserNote;

      await DbHelper.instance.insertLeaveRecord({
        'helper_id': helper.id,
        'date': dateStr,
        'type': dbType,
        'is_compensated': dbType == 'WORK_ON_HOLIDAY' ? 0 : 1,
        'deadline_date': deadlineStr,
        'note': finalNote,
      });
      if (!mounted) return;
      ref.read(leaveDataVersionProvider.notifier).notifyChanged();
      await _loadRecords();
    }
  }

  Future<void> _deleteRecord(int id) async {
    await DbHelper.instance.deleteLeaveRecord(id);
    if (!mounted) return;
    ref.read(leaveDataVersionProvider.notifier).notifyChanged();
    await _loadRecords();
  }

  Future<void> _compensateLeave(int id, AppStrings strings) async {
    final messenger = ScaffoldMessenger.of(context);
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked == null) return;

    await Future.delayed(const Duration(milliseconds: 200));
    if (!mounted) return;

    final compDateStr = DateFormat('yyyy-MM-dd').format(picked);
    await DbHelper.instance.markLeaveCompensated(id, compDateStr);
    if (!mounted) return;
    ref.read(leaveDataVersionProvider.notifier).notifyChanged();
    await _loadRecords();

    messenger.showSnackBar(
      SnackBar(
        content: Text(
          strings.lang == AppLanguage.en
              ? 'Compensated on $compDateStr'
              : '已安排於 $compDateStr 補假',
        ),
      ),
    );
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

    ref.listen<int>(leaveDataVersionProvider, (_, __) {
      _loadRecords();
    });

    ref.listen<int>(refreshTriggerProvider, (_, __) {
      _loadRecords();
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
            const HelperSwitcher(
              padding: EdgeInsets.fromLTRB(16, 10, 16, 2),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 6),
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
                        final rawNote = (item['note'] as String?) ?? '';
                        final note = _cleanNote(rawNote);
                        final color = _colorForType(type);
                        final isHalfOt = _isHalfDayOt(item);
                        final titleText = type == 'OT'
                            ? '${strings.leaveTypeLabel(type)} (${isHalfOt ? (strings.lang == AppLanguage.en ? 'Half Day 0.5d' : '半日 0.5 日') : (strings.lang == AppLanguage.en ? 'Full Day 1d' : '全日 1 日')})'
                            : strings.leaveTypeLabel(type);

                        return Card(
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: color.withValues(alpha: 0.15),
                              child: Icon(Icons.event, color: color),
                            ),
                            title: Text(titleText),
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
