import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/providers/helper_provider.dart';
import '../../core/services/notification_service.dart';
import '../../core/utils/payroll_calculator.dart';

class ProfileToolsScreen extends ConsumerStatefulWidget {
  const ProfileToolsScreen({super.key});

  @override
  ConsumerState<ProfileToolsScreen> createState() => _ProfileToolsScreenState();
}

class _ProfileToolsScreenState extends ConsumerState<ProfileToolsScreen> {
  // 基本檔案 Controllers
  late final TextEditingController _fullNameController;
  late final TextEditingController _nameController;
  late final TextEditingController _salaryController;
  late final TextEditingController _dailyRateController;
  late final TextEditingController _foodController;
  late final TextEditingController _annualLeaveController;
  late DateTime _contractDate;
  late DateTime _visaExpiry;
  late int _renewalCount;
  late int _payDay;

  Timer? _debounce;

  // 結算計算機變數
  late DateTime _lastWorkDate;
  final _unusedLeaveController = TextEditingController(text: '0');
  double? _proRataPay;
  double? _leavePay;
  double? _totalSettlement;

  @override
  void initState() {
    super.initState();
    final profile = ref.read(helperProfileProvider);
    _fullNameController = TextEditingController(text: profile.fullName);
    _nameController = TextEditingController(text: profile.name);
    _salaryController = TextEditingController(
      text: profile.monthlySalary.toStringAsFixed(0),
    );
    _dailyRateController = TextEditingController(
      text: profile.dailyRate.toStringAsFixed(1),
    );
    _foodController = TextEditingController(
      text: profile.foodAllowance.toStringAsFixed(0),
    );
    _contractDate = profile.startDate;
    _visaExpiry = DateTime.tryParse(profile.visaExpiry) ??
        DateTime(_contractDate.year + 2, _contractDate.month, _contractDate.day);
    _renewalCount = profile.renewalCount;
    _payDay = profile.payDay;

    final autoLeave = _calculateAnnualLeave(_yearsOfService);
    _annualLeaveController = TextEditingController(
      text: autoLeave.toString(),
    );

    _lastWorkDate = DateTime(
      _contractDate.year + 2,
      _contractDate.month,
      _contractDate.day,
    );
  }

  /// 計算工作年期：
  /// 新合約為第 1 年，過咗 1 年後自動轉第 2 年；每次續約 +2 年（第 3 年、第 4 年...）
  int get _yearsOfService {
    final now = DateTime.now();
    final oneYearAfterContract = DateTime(
      _contractDate.year + 1,
      _contractDate.month,
      _contractDate.day,
    );
    final currentContractYear = now.isBefore(oneYearAfterContract) ? 1 : 2;
    return (_renewalCount * 2) + currentContractYear;
  }

  /// 根據香港勞工法例按工作年期自動計算年假：
  /// 第 1-2 年: 7 日，第 3 年: 8 日 ... 最多 14 日
  int _calculateAnnualLeave(int years) {
    if (years <= 2) return 7;
    final days = 7 + (years - 2);
    return days > 14 ? 14 : days;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _fullNameController.dispose();
    _nameController.dispose();
    _salaryController.dispose();
    _dailyRateController.dispose();
    _foodController.dispose();
    _annualLeaveController.dispose();
    _unusedLeaveController.dispose();
    super.dispose();
  }

  /// 文字輸入防抖自動儲存 (停手 500ms 後自動儲存)
  void _scheduleAutoSave() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      _autoSaveProfile();
    });
  }

  /// 當月薪改變時自動計算日薪 (月薪 ÷ 30) 並自動儲存
  void _onSalaryChanged(String value) {
    final salary = double.tryParse(value);
    if (salary != null && salary >= 0) {
      final autoDaily = salary / 30;
      _dailyRateController.text = autoDaily.toStringAsFixed(1);
    }
    _scheduleAutoSave();
  }

  /// 選擇簽約日期後，自動計算 2 年後的到期日、最後工作日及年假，並立即儲存
  void _onContractDateSelected(DateTime pickedDate) {
    final twoYearsLater = DateTime(
      pickedDate.year + 2,
      pickedDate.month,
      pickedDate.day,
    );
    setState(() {
      _contractDate = pickedDate;
      _visaExpiry = twoYearsLater;
      _lastWorkDate = twoYearsLater;
      _annualLeaveController.text = _calculateAnnualLeave(_yearsOfService).toString();
    });
    _autoSaveProfile();
  }

  /// 撳續約按鈕後自動續約 (+1 次數、更新簽約日與到期日 +2 年、更新年假與最後工作日並儲存)
  Future<void> _renewContract() async {
    final newContractDate = _visaExpiry;
    final newVisaExpiry = DateTime(
      newContractDate.year + 2,
      newContractDate.month,
      newContractDate.day,
    );

    setState(() {
      _renewalCount += 1;
      _contractDate = newContractDate;
      _visaExpiry = newVisaExpiry;
      _lastWorkDate = newVisaExpiry;
      _annualLeaveController.text = _calculateAnnualLeave(_yearsOfService).toString();
    });

    await _autoSaveProfile();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '已自動續約（進入第 $_yearsOfService 年）！新合約期至 ${DateFormat('yyyy-MM-dd').format(newVisaExpiry)}',
          ),
        ),
      );
    }
  }

  /// 自動儲存姐姐資料到 SQLite、同步全局狀態，並排程到期前 3 個月續約提醒
  Future<void> _autoSaveProfile() async {
    final salary = double.tryParse(_salaryController.text) ?? 4990;
    final dailyRate = double.tryParse(_dailyRateController.text) ?? (salary / 30);
    final food = double.tryParse(_foodController.text) ?? 1236;
    final annualLeaveDays = int.tryParse(_annualLeaveController.text) ?? 7;
    final helperName = _nameController.text.trim();

    await ref.read(helperProfileProvider.notifier).updateProfile(
      fullName: _fullNameController.text.trim(),
      name: helperName,
      monthlySalary: salary,
      dailyRate: dailyRate,
      foodAllowance: food,
      startDate: _contractDate,
      visaExpiry: DateFormat('yyyy-MM-dd').format(_visaExpiry),
      annualLeaveDays: annualLeaveDays,
      renewalCount: _renewalCount,
      payDay: _payDay,
    );

    // 計算到期日前 3 個月並排程續約提醒
    final reminderDate = DateTime(
      _visaExpiry.year,
      _visaExpiry.month - 3,
      _visaExpiry.day,
    );
    await NotificationService.instance.scheduleReminder(
      id: 9998,
      title: '合約及簽證續約提醒',
      body: '$helperName 的合約及簽證將於 3 個月後（${DateFormat('yyyy-MM-dd').format(_visaExpiry)}）到期，請準備續約事宜。',
      scheduledDate: reminderDate,
    );
  }

  /// 計算終止合約 / 約滿結算
  void _calculateSettlement() {
    final salary = double.tryParse(_salaryController.text) ?? 4990;
    final food = double.tryParse(_foodController.text) ?? 1236;
    final unusedLeaveDays = double.tryParse(_unusedLeaveController.text) ?? 0;

    final totalDaysInMonth = DateTime(
      _lastWorkDate.year,
      _lastWorkDate.month + 1,
      0,
    ).day;

    final proRata = PayrollCalculator.calculateProRataSalary(
      monthlySalary: salary,
      foodAllowance: food,
      workedDays: _lastWorkDate.day,
      totalDaysInMonth: totalDaysInMonth,
    );

    final dailyRate = PayrollCalculator.calculateDailyRate(
      monthlySalary: salary,
      foodAllowance: food,
      daysInMonth: totalDaysInMonth,
    );
    final leaveCash = double.parse((dailyRate * unusedLeaveDays).toStringAsFixed(1));

    setState(() {
      _proRataPay = proRata;
      _leavePay = leaveCash;
      _totalSettlement = double.parse((proRata + leaveCash).toStringAsFixed(1));
    });
  }

  Future<void> _pickDate({
    required DateTime initialDate,
    required ValueChanged<DateTime> onSelected,
  }) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null) {
      onSelected(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('檔案與工具 Profile & Tools')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // 1. 僱員檔案設定 (自動儲存)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                '僱員檔案設定 Helper Profile',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              Text(
                '更改後自動儲存',
                style: TextStyle(fontSize: 12, color: Colors.teal.shade700),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: _fullNameController,
                          onChanged: (_) => _scheduleAutoSave(),
                          decoration: const InputDecoration(
                            labelText: '全名 Full Name',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: _nameController,
                          onChanged: (_) => _scheduleAutoSave(),
                          decoration: const InputDecoration(
                            labelText: '稱呼 Name',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _salaryController,
                          keyboardType: TextInputType.number,
                          onChanged: _onSalaryChanged,
                          decoration: const InputDecoration(
                            labelText: '月薪 (HK\$)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _dailyRateController,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          onChanged: (_) => _scheduleAutoSave(),
                          decoration: const InputDecoration(
                            labelText: '日薪 (HK\$)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _foodController,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => _scheduleAutoSave(),
                          decoration: const InputDecoration(
                            labelText: '膳食津貼 (HK\$)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          value: _payDay,
                          decoration: const InputDecoration(
                            labelText: '出糧日 Pay Day',
                            border: OutlineInputBorder(),
                          ),
                          items: List.generate(31, (i) => i + 1)
                              .map((day) => DropdownMenuItem(
                                    value: day,
                                    child: Text('每月 $day 日'),
                                  ))
                              .toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setState(() => _payDay = val);
                              _autoSaveProfile();
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('簽約日期 Contract Date'),
                    subtitle: Text(DateFormat('yyyy-MM-dd').format(_contractDate)),
                    trailing: const Icon(Icons.edit_calendar),
                    onTap: () => _pickDate(
                      initialDate: _contractDate,
                      onSelected: _onContractDateSelected,
                    ),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('簽證到期日 Visa Expiry'),
                    subtitle: Text(DateFormat('yyyy-MM-dd').format(_visaExpiry)),
                    trailing: const Icon(Icons.edit_calendar),
                    onTap: () => _pickDate(
                      initialDate: _visaExpiry,
                      onSelected: (d) {
                        setState(() => _visaExpiry = d);
                        _autoSaveProfile();
                      },
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _annualLeaveController,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => _scheduleAutoSave(),
                    decoration: const InputDecoration(
                      labelText: '年假設定 Annual Leave',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '工作年期 Years of Service',
                            style: TextStyle(fontSize: 13, color: Colors.black54),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '第 $_yearsOfService 年',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      FilledButton.icon(
                        onPressed: _renewContract,
                        icon: const Icon(Icons.autorenew),
                        label: const Text('續約'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          // 2. 終止合約 / 約滿結算計算機
          const Text(
            '終止合約 / 約滿結算計算機',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('最後工作日 Last Working Day'),
                    subtitle: Text(DateFormat('yyyy-MM-dd').format(_lastWorkDate)),
                    trailing: const Icon(Icons.calendar_today),
                    onTap: () => _pickDate(
                      initialDate: _lastWorkDate,
                      onSelected: (d) => setState(() => _lastWorkDate = d),
                    ),
                  ),
                  TextField(
                    controller: _unusedLeaveController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: '未放有薪年假日數 Unused Annual Leave',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _calculateSettlement,
                      child: const Text('計算結算金額'),
                    ),
                  ),
                  if (_totalSettlement != null) ...[
                    const Divider(height: 24),
                    _resultRow('按比例工資 (Pro-rata)', _proRataPay!),
                    _resultRow('未放年假折現', _leavePay!),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          '預計結算總額',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        Text(
                          'HK\$ ${_totalSettlement!.toStringAsFixed(1)}',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 18,
                            color: Colors.teal,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _resultRow(String label, double amount) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.black54)),
          Text('HK\$ ${amount.toStringAsFixed(1)}'),
        ],
      ),
    );
  }
}
