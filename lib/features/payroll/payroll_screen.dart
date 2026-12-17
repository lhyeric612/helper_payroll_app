import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/database/db_helper.dart';
import '../../core/providers/helper_provider.dart';
import '../../core/providers/settings_provider.dart';
import '../../core/providers/subscription_provider.dart';
import '../../core/widgets/helper_switcher.dart';
import '../../core/widgets/pro_badge.dart';
import '../subscription/paywall_sheet.dart';
import 'payslip_preview_screen.dart';
import '../../main.dart';

class PayrollScreen extends ConsumerStatefulWidget {
  final bool showRefreshButton;

  const PayrollScreen({
    super.key,
    this.showRefreshButton = true,
  });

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

  static const List<String> _availablePayments = [
    'FPS',
    'WeChatPay',
    'Alipay',
    'Octopus',
    'Cash',
  ];

  final List<String> _selectedPayments = ['FPS'];
  final Map<String, TextEditingController> _paymentControllers = {
    'FPS': TextEditingController(text: '0'),
  };

  @override
  void initState() {
    super.initState();
    _loadHistory();
    _syncCalendarDataForMonth();
  }

  Future<void> _loadHistory() async {
    final helperId = ref.read(helperProfileProvider).id;
    final data = await DbHelper.instance.getPayrollHistory(helperId);
    if (mounted) {
      setState(() => _history = data);
    }
  }

  String _formatDaysCount(double days) {
    if (days % 1 == 0) {
      return days.toInt().toString();
    }
    return days.toStringAsFixed(1);
  }

  Future<void> _syncCalendarDataForMonth() async {
    final helperId = ref.read(helperProfileProvider).id;
    final payMonthStr = DateFormat('yyyy-MM').format(_selectedMonth);
    final otDays = await DbHelper.instance.getOvertimeCountByMonth(helperId, payMonthStr);
    final unpaidDays = await DbHelper.instance.getUnpaidLeaveCountByMonth(helperId, payMonthStr);
    final dailyRate = ref.read(helperProfileProvider).dailyRate;
    final savedRecord = await DbHelper.instance.getPayrollByMonth(helperId, payMonthStr);

    if (mounted) {
      final otPay = otDays * dailyRate;
      _overtimeDaysController.text = _formatDaysCount(otDays);
      _overtimePayController.text = otPay == 0 ? '0' : otPay.toStringAsFixed(1);

      final deduction = unpaidDays * dailyRate;
      _unpaidDaysController.text = unpaidDays.toString();
      _unpaidDeductionController.text = deduction == 0 ? '0' : deduction.toStringAsFixed(1);

      if (savedRecord != null) {
        final savedBonus = (savedRecord['bonus'] as num?)?.toDouble() ?? 0;
        final savedDeduction = (savedRecord['deduction'] as num?)?.toDouble() ?? 0;
        _bonusController.text = savedBonus == 0 ? '0' : savedBonus.toStringAsFixed(1);
        _deductionController.text = savedDeduction == 0 ? '0' : savedDeduction.toStringAsFixed(1);

        final savedPayment = savedRecord['payment_method'] as String?;
        if (savedPayment != null && savedPayment.trim().isNotEmpty) {
          _applySavedPaymentString(savedPayment);
        } else {
          _resetPayments();
          _recalculateFirstPayment();
        }
      } else {
        _resetPayments();
        _recalculateFirstPayment();
      }
      setState(() {});
    }
  }

  void _applySavedPaymentString(String paymentStr) {
    for (final c in _paymentControllers.values) {
      c.dispose();
    }
    _paymentControllers.clear();
    _selectedPayments.clear();

    final parts = paymentStr.split(',');
    for (final part in parts) {
      final trimmed = part.trim();
      if (trimmed.isEmpty) continue;

      String? methodName;
      String amountStr = '0';

      final singleMatch = RegExp(r'^(.+?)\s*\(HK\$\s*([\d.]+)\)$').firstMatch(trimmed);
      if (singleMatch != null) {
        methodName = singleMatch.group(1)?.trim();
        amountStr = singleMatch.group(2) ?? '0';
      } else {
        final multiMatch = RegExp(r'^(.+?):\s*HK\$\s*([\d.]+)$').firstMatch(trimmed);
        if (multiMatch != null) {
          methodName = multiMatch.group(1)?.trim();
          amountStr = multiMatch.group(2) ?? '0';
        } else {
          methodName = trimmed;
        }
      }

      if (methodName == '八達通') methodName = 'Octopus';

      if (methodName != null &&
          _availablePayments.contains(methodName) &&
          !_selectedPayments.contains(methodName)) {
        _selectedPayments.add(methodName);
        _paymentControllers[methodName] = TextEditingController(text: amountStr);
      }
    }

    if (_selectedPayments.isEmpty) {
      _selectedPayments.add('FPS');
      _paymentControllers['FPS'] = TextEditingController(text: '0');
      _recalculateFirstPayment();
    }
  }

  double _calculateNetPay(HelperProfile profile) {
    final overtimePay = double.tryParse(_overtimePayController.text) ?? 0;
    final unpaidDeduction = double.tryParse(_unpaidDeductionController.text) ?? 0;
    final bonus = double.tryParse(_bonusController.text) ?? 0;
    final deduction = double.tryParse(_deductionController.text) ?? 0;
    return profile.monthlySalary +
        profile.foodAllowance +
        overtimePay +
        bonus -
        unpaidDeduction -
        deduction;
  }

  double _getOtherPaymentsSum() {
    double otherSum = 0;
    for (int i = 1; i < _selectedPayments.length; i++) {
      final method = _selectedPayments[i];
      otherSum += double.tryParse(_paymentControllers[method]?.text ?? '0') ?? 0;
    }
    return otherSum;
  }

  String? _getPaymentValidationError(double netPay, AppStrings strings) {
    final isEn = strings.lang == AppLanguage.en;
    if (netPay < 0) {
      return isEn ? 'Net pay cannot be negative' : '實發金額不可為負數';
    }
    final otherSum = _getOtherPaymentsSum();
    if (otherSum > netPay + 0.01) {
      return isEn
          ? 'Total payment (HK\$ ${otherSum.toStringAsFixed(1)}) exceeds Net Pay (HK\$ ${netPay.toStringAsFixed(1)})'
          : '付款總金額 (HK\$ ${otherSum.toStringAsFixed(1)}) 超過實發金額 (HK\$ ${netPay.toStringAsFixed(1)})，請調整金額';
    }
    if (netPay > 0) {
      for (final method in _selectedPayments) {
        final raw = _paymentControllers[method]?.text.trim() ?? '';
        final val = double.tryParse(raw);
        if (raw.isEmpty || val == null) {
          return isEn ? 'Enter valid amount for $method' : '$method 請輸入有效金額';
        }
        if (val <= 0) {
          return isEn
              ? '$method amount must be > 0 (or unselect it)'
              : '$method 金額必須大於 0（如不使用請取消勾選）';
        }
      }
    }
    return null;
  }

  void _recalculateFirstPayment() {
    if (_selectedPayments.isEmpty) return;
    final profile = ref.read(helperProfileProvider);
    final netPay = _calculateNetPay(profile);
    final otherSum = _getOtherPaymentsSum();

    final firstAmount = (netPay - otherSum).clamp(0, double.infinity);
    final firstMethod = _selectedPayments.first;
    _paymentControllers[firstMethod]?.text = firstAmount.toStringAsFixed(1);
  }

  void _togglePaymentMethod(String method, bool selected) {
    if (selected && _selectedPayments.isNotEmpty && !ref.read(subscriptionProvider)) {
      showPaywallSheet(context);
      return;
    }
    setState(() {
      if (selected) {
        if (!_selectedPayments.contains(method)) {
          _selectedPayments.add(method);
          _paymentControllers[method] = TextEditingController(text: '0');
        }
      } else {
        if (_selectedPayments.length > 1) {
          _selectedPayments.remove(method);
          _paymentControllers[method]?.dispose();
          _paymentControllers.remove(method);
        }
      }
      _recalculateFirstPayment();
    });
  }

  String _formatPaymentMethodString() {
    if (_selectedPayments.length == 1) {
      final m = _selectedPayments.first;
      final amt = double.tryParse(_paymentControllers[m]?.text ?? '0') ?? 0;
      return '$m (HK\$ ${amt.toStringAsFixed(1)})';
    }
    return _selectedPayments.map((m) {
      final amt = double.tryParse(_paymentControllers[m]?.text ?? '0') ?? 0;
      return '$m: HK\$ ${amt.toStringAsFixed(1)}';
    }).join(', ');
  }

  bool get _isCurrentMonth {
    final now = DateTime.now();
    return _selectedMonth.year > now.year ||
        (_selectedMonth.year == now.year && _selectedMonth.month >= now.month);
  }

  void _resetPayments() {
    for (final c in _paymentControllers.values) {
      c.dispose();
    }
    _paymentControllers.clear();
    _selectedPayments
      ..clear()
      ..add('FPS');
    _paymentControllers['FPS'] = TextEditingController(text: '0');
  }

  @override
  void dispose() {
    _overtimeDaysController.dispose();
    _overtimePayController.dispose();
    _unpaidDaysController.dispose();
    _unpaidDeductionController.dispose();
    _bonusController.dispose();
    _deductionController.dispose();
    for (final c in _paymentControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _changeMonth(int offset) {
    final target = DateTime(_selectedMonth.year, _selectedMonth.month + offset);
    final now = DateTime.now();
    final currentMonth = DateTime(now.year, now.month);
    if (target.isAfter(currentMonth)) return;

    setState(() {
      _selectedMonth = target;
      _bonusController.text = '0';
      _deductionController.text = '0';
      _resetPayments();
    });
    _syncCalendarDataForMonth();
  }

  Future<void> _deletePayrollRecord(int id, String payMonth) async {
    await DbHelper.instance.deletePayroll(id);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Deleted $payMonth payroll record')),
      );
    }
    await _loadHistory();
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(helperProfileProvider);
    final settings = ref.watch(settingsProvider);
    final strings = AppStrings(settings.language);
    final isPro = ref.watch(subscriptionProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final readOnlyFillColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.grey.shade100;

    ref.listen<int>(refreshTriggerProvider, (prev, next) {
      _loadHistory();
      _syncCalendarDataForMonth();
    });

    ref.listen(helperProfileProvider.select((p) => p.id), (_, __) {
      _loadHistory();
      _syncCalendarDataForMonth();
    });

    ref.listen<int>(leaveDataVersionProvider, (_, __) {
      _syncCalendarDataForMonth();
    });

    final payMonthStr = DateFormat('yyyy-MM').format(_selectedMonth);
    final overtimePay = double.tryParse(_overtimePayController.text) ?? 0;
    final unpaidDays = double.tryParse(_unpaidDaysController.text) ?? 0;
    final unpaidDeduction = double.tryParse(_unpaidDeductionController.text) ?? 0;
    final bonus = double.tryParse(_bonusController.text) ?? 0;
    final deduction = double.tryParse(_deductionController.text) ?? 0;
    final netPay = _calculateNetPay(profile);
    final paymentError = _getPaymentValidationError(netPay, strings);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // 多於一位外傭時顯示快速切換器
            const HelperSwitcher(),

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
                      onPressed: _isCurrentMonth ? null : () => _changeMonth(1),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      strings.helperLabel(profile.name),
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    const Divider(height: 24),
                    _infoRow(strings.basicSalary, profile.monthlySalary),
                    _infoRow(strings.foodAllowance, profile.foodAllowance),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _overtimeDaysController,
                            readOnly: true,
                            decoration: InputDecoration(
                              labelText: strings.overtimeDays,
                              border: const OutlineInputBorder(),
                              filled: true,
                              fillColor: readOnlyFillColor,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: _overtimePayController,
                            readOnly: true,
                            decoration: InputDecoration(
                              labelText: strings.overtimePay,
                              border: const OutlineInputBorder(),
                              filled: true,
                              fillColor: readOnlyFillColor,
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
                            controller: _unpaidDaysController,
                            readOnly: true,
                            decoration: InputDecoration(
                              labelText: strings.unpaidDays,
                              border: const OutlineInputBorder(),
                              filled: true,
                              fillColor: readOnlyFillColor,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: _unpaidDeductionController,
                            readOnly: true,
                            decoration: InputDecoration(
                              labelText: strings.unpaidDeduction,
                              border: const OutlineInputBorder(),
                              filled: true,
                              fillColor: readOnlyFillColor,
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
                            controller: _bonusController,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: InputDecoration(
                              labelText: strings.bonusLabel,
                              border: const OutlineInputBorder(),
                            ),
                            onChanged: (_) {
                              _recalculateFirstPayment();
                              setState(() {});
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: _deductionController,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: InputDecoration(
                              labelText: strings.deductionLabel,
                              border: const OutlineInputBorder(),
                            ),
                            onChanged: (_) {
                              _recalculateFirstPayment();
                              setState(() {});
                            },
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 24),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          strings.netPayLabel,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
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
                    const Divider(height: 24),
                    Row(
                      children: [
                        Text(
                          strings.paymentMethodsLabel,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                        if (!isPro) ...[
                          const SizedBox(width: 6),
                          const ProBadge(fontSize: 9),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: _availablePayments.map((method) {
                        final isSelected = _selectedPayments.contains(method);
                        return FilterChip(
                          label: Text(method),
                          selected: isSelected,
                          onSelected: (selected) => _togglePaymentMethod(method, selected),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),
                    ...List.generate(_selectedPayments.length, (index) {
                      final method = _selectedPayments[index];
                      final isFirst = index == 0;
                      final controller = _paymentControllers[method]!;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: TextField(
                          controller: controller,
                          readOnly: isFirst,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: InputDecoration(
                            labelText: isFirst
                                ? strings.paymentAutoBalance(method)
                                : strings.paymentAmount(method),
                            border: const OutlineInputBorder(),
                            filled: isFirst,
                            fillColor: isFirst ? readOnlyFillColor : null,
                          ),
                          onChanged: isFirst
                              ? null
                              : (_) {
                                  _recalculateFirstPayment();
                                  setState(() {});
                                },
                        ),
                      );
                    }),
                    if (paymentError != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Row(
                          children: [
                            const Icon(Icons.error_outline, color: Colors.red, size: 18),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                paymentError,
                                style: const TextStyle(
                                  color: Colors.red,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: paymentError != null
                  ? null
                  : () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => PayslipPreviewScreen(
                            helperId: profile.id,
                            helperName: profile.name,
                            payMonth: payMonthStr,
                            baseSalary: profile.monthlySalary,
                            foodAllowance: profile.foodAllowance,
                            overtimePay: overtimePay,
                            unpaidLeaveDays: unpaidDays,
                            unpaidLeaveDeduction: unpaidDeduction,
                            bonus: bonus,
                            deduction: deduction,
                            paymentMethod: _formatPaymentMethodString(),
                            onSaved: _loadHistory,
                          ),
                        ),
                      );
                    },
              icon: const Icon(Icons.receipt_long),
              label: Text(strings.previewBtn),
            ),
            const SizedBox(height: 24),
            Text(
              strings.payrollHistoryTitle,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            if (_history.isEmpty)
              Card(
                child: ListTile(
                  title: Text(strings.noPayrollHistory),
                  subtitle: Text(strings.noPayrollHistorySub),
                ),
              )
            else
              ..._history.map((item) {
                final itemOvertimePay = (item['overtime_pay'] as num?)?.toDouble() ?? 0;
                final itemUnpaidDays = (item['unpaid_leave_days'] as num?)?.toDouble() ?? 0;
                final itemUnpaidDeduction =
                    (item['unpaid_leave_deduction'] as num?)?.toDouble() ?? 0;
                final itemBonus = (item['bonus'] as num?)?.toDouble() ?? 0;
                final itemDeduction = (item['deduction'] as num?)?.toDouble() ?? 0;
                final itemNetPay = (item['net_pay'] as num).toDouble();
                final itemSignature = item['signature_data'] as String?;
                final itemPaymentMethod = item['payment_method'] as String?;
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.history, color: Colors.teal),
                    title: Text(strings.payslipTitle(item['pay_month'] as String)),
                    subtitle: Text(
                      '${strings.paidDateLabel((item['paid_date'] as String?) ?? '-')}${itemPaymentMethod != null && itemPaymentMethod.isNotEmpty ? ' · $itemPaymentMethod' : ''}',
                    ),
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
                            helperId: profile.id,
                            helperName: profile.name,
                            payMonth: item['pay_month'] as String,
                            baseSalary: (item['base_salary'] as num).toDouble(),
                            foodAllowance: (item['food_allowance'] as num).toDouble(),
                            overtimePay: itemOvertimePay,
                            unpaidLeaveDays: itemUnpaidDays,
                            unpaidLeaveDeduction: itemUnpaidDeduction,
                            bonus: itemBonus,
                            deduction: itemDeduction,
                            isSavedRecord: true,
                            signatureData: itemSignature,
                            paymentMethod: itemPaymentMethod,
                          ),
                        ),
                      );
                    },
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(String label, double amount) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          Text('HK\$ ${amount.toStringAsFixed(1)}'),
        ],
      ),
    );
  }
}
