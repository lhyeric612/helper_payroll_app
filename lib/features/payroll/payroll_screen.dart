import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/database/db_helper.dart';
import '../../core/providers/helper_provider.dart';
import 'payslip_preview_screen.dart';

class PayrollScreen extends ConsumerStatefulWidget {
  const PayrollScreen({super.key});

  @override
  ConsumerState<PayrollScreen> createState() => _PayrollScreenState();
}

class _PayrollScreenState extends ConsumerState<PayrollScreen> {
  List<Map<String, dynamic>> _history = [];
  DateTime _selectedMonth = DateTime.now();
  final _overtimeDaysController = TextEditingController(text: '0');
  final _overtimePayController = TextEditingController(text: '0');
  final _unpaidDaysController = TextEditingController(text: '0');
  final _unpaidDeductionController = TextEditingController(text: '0');
  final _bonusController = TextEditingController(text: '0');
  final _deductionController = TextEditingController(text: '0');

  @override
  void initState() {
    super.initState();
    _loadHistory();
    _syncUnpaidLeaveForMonth();
  }

  Future<void> _loadHistory() async {
    final data = await DbHelper.instance.getPayrollHistory(1);
    if (mounted) {
      setState(() => _history = data);
    }
  }

  /// 從日曆讀取當月已登記的無薪假日數，並自動計算扣款金額
  Future<void> _syncUnpaidLeaveForMonth() async {
    final payMonthStr = DateFormat('yyyy-MM').format(_selectedMonth);
    final unpaidDays = await DbHelper.instance.getUnpaidLeaveCountByMonth(1, payMonthStr);
    final dailyRate = ref.read(helperProfileProvider).dailyRate;

    if (mounted) {
      final deduction = unpaidDays * dailyRate;
      _unpaidDaysController.text = unpaidDays.toString();
      _unpaidDeductionController.text = deduction == 0 ? '0' : deduction.toStringAsFixed(1);
      setState(() {});
    }
  }

  @override
  void dispose() {
    _overtimeDaysController.dispose();
    _overtimePayController.dispose();
    _unpaidDaysController.dispose();
    _unpaidDeductionController.dispose();
    _bonusController.dispose();
    _deductionController.dispose();
    super.dispose();
  }

  void _changeMonth(int offset) {
    setState(() {
      _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month + offset);
    });
    _syncUnpaidLeaveForMonth();
  }

  void _onOvertimeDaysChanged(String value, double dailyRate) {
    final days = double.tryParse(value) ?? 0;
    final calculatedPay = days * dailyRate;
    _overtimePayController.text = calculatedPay == 0
        ? '0'
        : calculatedPay.toStringAsFixed(1);
    setState(() {});
  }

  void _onUnpaidDaysChanged(String value, double dailyRate) {
    final days = double.tryParse(value) ?? 0;
    final calculatedDeduction = days * dailyRate;
    _unpaidDeductionController.text = calculatedDeduction == 0
        ? '0'
        : calculatedDeduction.toStringAsFixed(1);
    setState(() {});
  }

  Future<void> _savePayrollRecord(HelperProfile profile) async {
    final overtimePay = double.tryParse(_overtimePayController.text) ?? 0;
    final unpaidDays = double.tryParse(_unpaidDaysController.text) ?? 0;
    final unpaidDeduction = double.tryParse(_unpaidDeductionController.text) ?? 0;
    final bonus = double.tryParse(_bonusController.text) ?? 0;
    final deduction = double.tryParse(_deductionController.text) ?? 0;
    final netPay = profile.monthlySalary +
        profile.foodAllowance +
        overtimePay +
        bonus -
        unpaidDeduction -
        deduction;
    final payMonthStr = DateFormat('yyyy-MM').format(_selectedMonth);

    final row = {
      'helper_id': 1,
      'pay_month': payMonthStr,
      'base_salary': profile.monthlySalary,
      'food_allowance': profile.foodAllowance,
      'overtime_pay': overtimePay,
      'unpaid_leave_days': unpaidDays,
      'unpaid_leave_deduction': unpaidDeduction,
      'bonus': bonus,
      'deduction': deduction,
      'net_pay': netPay,
      'is_paid': 1,
      'paid_date': DateFormat('yyyy-MM-dd').format(DateTime.now()),
    };

    // 檢查當月是否已有紀錄
    final existing = await DbHelper.instance.getPayrollByMonth(1, payMonthStr);

    if (existing != null) {
      if (!mounted) return;
      final confirm = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('本月已有出糧紀錄'),
          content: Text('$payMonthStr 已經有出糧紀錄，是否覆蓋更新為 HK\$ ${netPay.toStringAsFixed(1)}？'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('覆蓋更新'),
            ),
          ],
        ),
      );

      if (confirm != true) return;
      await DbHelper.instance.updatePayroll(existing['id'] as int, row);
    } else {
      await DbHelper.instance.insertPayroll(row);
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已儲存 $payMonthStr 出糧紀錄 (HK\$ ${netPay.toStringAsFixed(1)})')),
      );
    }

    await _loadHistory();
  }

  Future<void> _deletePayrollRecord(int id, String payMonth) async {
    await DbHelper.instance.deletePayroll(id);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已刪除 $payMonth 出糧紀錄')),
      );
    }
    await _loadHistory();
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(helperProfileProvider);
    final payMonthStr = DateFormat('yyyy-MM').format(_selectedMonth);
    final overtimePay = double.tryParse(_overtimePayController.text) ?? 0;
    final unpaidDeduction = double.tryParse(_unpaidDeductionController.text) ?? 0;
    final bonus = double.tryParse(_bonusController.text) ?? 0;
    final deduction = double.tryParse(_deductionController.text) ?? 0;
    final netPay = profile.monthlySalary +
        profile.foodAllowance +
        overtimePay +
        bonus -
        unpaidDeduction -
        deduction;

    return Scaffold(
      appBar: AppBar(
        title: const Text('計糧 Payroll'),
        actions: [
          IconButton(
            icon: const Icon(Icons.sync),
            tooltip: '同步日曆無薪假',
            onPressed: _syncUnpaidLeaveForMonth,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // 月份選擇器
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    icon: const Icon(Icons.chevron_left),
                    onPressed: () => _changeMonth(-1),
                  ),
                  Text(
                    payMonthStr,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  IconButton(
                    icon: const Icon(Icons.chevron_right),
                    onPressed: () => _changeMonth(1),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // 薪金明細與輸入
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '僱員：${profile.name}',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const Divider(height: 24),
                  _infoRow('基本月薪 Basic Salary', profile.monthlySalary),
                  _infoRow('膳食津貼 Food Allowance', profile.foodAllowance),
                  const SizedBox(height: 12),
                  // 加班日數 & 加班金額
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _overtimeDaysController,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(
                            labelText: '加班日數',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (val) => _onOvertimeDaysChanged(val, profile.dailyRate),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _overtimePayController,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(
                            labelText: '加班 (HK\$)',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  // 無薪假日數 & 無薪假扣款
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _unpaidDaysController,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(
                            labelText: '無薪假日數',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (val) => _onUnpaidDaysChanged(val, profile.dailyRate),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _unpaidDeductionController,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(
                            labelText: '無薪假扣款 (HK\$)',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  // 花紅/補水 & 扣款
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _bonusController,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(
                            labelText: '花紅 / 補水 (HK\$)',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _deductionController,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(
                            labelText: '扣款 (HK\$)',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        '實發金額 Net Pay',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      Text(
                        'HK\$ ${netPay.toStringAsFixed(1)}',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: Colors.teal,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          // 操作按鈕
          FilledButton.icon(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => PayslipPreviewScreen(
                    helperName: profile.name,
                    payMonth: payMonthStr,
                    baseSalary: profile.monthlySalary,
                    foodAllowance: profile.foodAllowance,
                    overtimePay: overtimePay,
                    unpaidLeaveDeduction: unpaidDeduction,
                    bonus: bonus,
                    deduction: deduction,
                  ),
                ),
              );
            },
            icon: const Icon(Icons.receipt_long),
            label: const Text('預覽及分享糧單'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => _savePayrollRecord(profile),
            icon: const Icon(Icons.save_alt),
            label: const Text('儲存本月出糧紀錄'),
          ),

          const SizedBox(height: 24),
          const Text(
            '過往出糧紀錄 Payroll History',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          if (_history.isEmpty)
            const Card(
              child: ListTile(
                title: Text('暫無出糧紀錄'),
                subtitle: Text('儲存出糧紀錄後會顯示於此'),
              ),
            )
          else
            ..._history.map((item) {
              final itemOvertimePay = (item['overtime_pay'] as num?)?.toDouble() ?? 0;
              final itemUnpaidDeduction =
                  (item['unpaid_leave_deduction'] as num?)?.toDouble() ?? 0;
              final itemBonus = (item['bonus'] as num?)?.toDouble() ?? 0;
              final itemDeduction = (item['deduction'] as num?)?.toDouble() ?? 0;
              final itemNetPay = (item['net_pay'] as num).toDouble();
              return Card(
                child: ListTile(
                  leading: const Icon(Icons.history, color: Colors.teal),
                  title: Text('${item['pay_month']} 糧單'),
                  subtitle: Text('出糧日期：${item['paid_date'] ?? '-'}'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'HK\$ ${itemNetPay.toStringAsFixed(1)}',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.teal,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline, color: Colors.red),
                        onPressed: () => _deletePayrollRecord(
                          item['id'] as int,
                          item['pay_month'] as String,
                        ),
                      ),
                    ],
                  ),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => PayslipPreviewScreen(
                          helperName: profile.name,
                          payMonth: item['pay_month'] as String,
                          baseSalary: (item['base_salary'] as num).toDouble(),
                          foodAllowance: (item['food_allowance'] as num).toDouble(),
                          overtimePay: itemOvertimePay,
                          unpaidLeaveDeduction: itemUnpaidDeduction,
                          bonus: itemBonus,
                          deduction: itemDeduction,
                        ),
                      ),
                    );
                  },
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _infoRow(String label, double amount) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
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
