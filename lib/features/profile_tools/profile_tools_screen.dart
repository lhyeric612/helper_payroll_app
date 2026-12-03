import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/providers/helper_provider.dart';
import '../../core/utils/payroll_calculator.dart';

class ProfileToolsScreen extends ConsumerStatefulWidget {
  const ProfileToolsScreen({super.key});

  @override
  ConsumerState<ProfileToolsScreen> createState() => _ProfileToolsScreenState();
}

class _ProfileToolsScreenState extends ConsumerState<ProfileToolsScreen> {
  // 基本檔案 Controllers
  late final TextEditingController _nameController;
  late final TextEditingController _salaryController;
  late final TextEditingController _foodController;
  late DateTime _visaExpiry;

  // 結算計算機變數
  DateTime _lastWorkDate = DateTime.now();
  final _unusedLeaveController = TextEditingController(text: '0');
  double? _proRataPay;
  double? _leavePay;
  double? _totalSettlement;

  @override
  void initState() {
    super.initState();
    final profile = ref.read(helperProfileProvider);
    _nameController = TextEditingController(text: profile.name);
    _salaryController = TextEditingController(
      text: profile.monthlySalary.toStringAsFixed(0),
    );
    _foodController = TextEditingController(
      text: profile.foodAllowance.toStringAsFixed(0),
    );
    _visaExpiry = DateTime.tryParse(profile.visaExpiry) ?? DateTime(2027, 6, 15);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _salaryController.dispose();
    _foodController.dispose();
    _unusedLeaveController.dispose();
    super.dispose();
  }

  /// 儲存姐姐資料到 SQLite 並同步全局狀態
  Future<void> _saveProfile() async {
    final salary = double.tryParse(_salaryController.text) ?? 4990;
    final food = double.tryParse(_foodController.text) ?? 1236;

    await ref.read(helperProfileProvider.notifier).updateProfile(
      name: _nameController.text.trim(),
      monthlySalary: salary,
      foodAllowance: food,
      visaExpiry: DateFormat('yyyy-MM-dd').format(_visaExpiry),
    );

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已儲存並同步僱員檔案')),
      );
    }
  }

  /// 計算終止合約 / 約滿結算
  void _calculateSettlement() {
    final salary = double.tryParse(_salaryController.text) ?? 4990;
    final food = double.tryParse(_foodController.text) ?? 1236;
    final unusedLeaveDays = double.tryParse(_unusedLeaveController.text) ?? 0;

    // 計算當月總日數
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
          // 1. 終止合約 / 約滿結算計算機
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
                      labelText: '未放有薪年假日數 Unused Annual Leave (日)',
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
          const SizedBox(height: 24),

          // 2. 姐姐基本檔案設定
          const Text(
            '僱員檔案設定 Helper Profile',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  TextField(
                    controller: _nameController,
                    decoration: const InputDecoration(
                      labelText: '僱員稱呼 Name',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _salaryController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: '月薪 (HK\$)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _foodController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: '膳食津貼 (HK\$)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('簽證到期日 Visa Expiry'),
                    subtitle: Text(DateFormat('yyyy-MM-dd').format(_visaExpiry)),
                    trailing: const Icon(Icons.edit_calendar),
                    onTap: () => _pickDate(
                      initialDate: _visaExpiry,
                      onSelected: (d) => setState(() => _visaExpiry = d),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _saveProfile,
                      icon: const Icon(Icons.save),
                      label: const Text('儲存檔案'),
                    ),
                  ),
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
