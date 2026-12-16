import 'dart:async';
import 'dart:io' show Platform;
import 'package:cupertino_native_better/cupertino_native_better.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/database/db_helper.dart';
import '../../core/providers/helper_provider.dart';
import '../../core/providers/settings_provider.dart';
import '../../core/providers/subscription_provider.dart';
import '../../core/services/notification_service.dart';
import '../../core/utils/payroll_calculator.dart';
import '../../core/widgets/pro_badge.dart';
import '../subscription/paywall_sheet.dart';

enum SalaryType { monthly, hourly }

class ManageHelperScreen extends ConsumerStatefulWidget {
  final int? helperId;
  final bool isCreatingNew;

  const ManageHelperScreen({
    super.key,
    this.helperId,
    this.isCreatingNew = false,
  });

  @override
  ConsumerState<ManageHelperScreen> createState() => _ManageHelperScreenState();
}

class _ManageHelperScreenState extends ConsumerState<ManageHelperScreen> {
  int? _editingHelperId;
  bool _isLoading = true;
  bool _isDuoHardware = false;
  SalaryType _salaryType = SalaryType.monthly;
  List<Map<String, dynamic>> _contractHistory = [];

  late final TextEditingController _fullNameController;
  late final TextEditingController _nameController;
  late final TextEditingController _salaryController;
  late final TextEditingController _dailyRateController;
  late final TextEditingController _hourlyRateController;
  late final TextEditingController _foodController;
  late final TextEditingController _annualLeaveController;
  late DateTime _contractDate;
  late DateTime _visaExpiry;
  late int _renewalCount;
  late int _payDay;

  Timer? _debounce;
  bool _showTerminateCalculator = false;

  late DateTime _lastWorkDate;
  final _unusedLeaveController = TextEditingController(text: '0');
  double? _proRataPay;
  double? _leavePay;
  double? _totalSettlement;

  @override
  void initState() {
    super.initState();
    _fullNameController = TextEditingController();
    _nameController = TextEditingController();
    _salaryController = TextEditingController();
    _dailyRateController = TextEditingController();
    _hourlyRateController = TextEditingController();
    _foodController = TextEditingController();
    _annualLeaveController = TextEditingController();
    _checkDevice();
    _initData();
  }

  Future<void> _checkDevice() async {
    if (!kIsWeb && Platform.isIOS) {
      try {
        final deviceInfo = DeviceInfoPlugin();
        final iosInfo = await deviceInfo.iosInfo;
        final name = iosInfo.name.toLowerCase();
        final modelName = iosInfo.modelName.toLowerCase();
        final machine = iosInfo.utsname.machine.toLowerCase();
        if (name.contains('duo') ||
            modelName.contains('duo') ||
            machine.contains('duo')) {
          if (mounted) {
            setState(() => _isDuoHardware = true);
          }
        }
      } catch (_) {}
    }
  }

  bool _resolveIsIphoneDuo(BuildContext context) {
    if (_isDuoHardware) return true;
    if (kIsWeb || !Platform.isIOS) return false;
    final size = MediaQuery.sizeOf(context);
    if (size.width <= 0 || size.height <= 0) return false;
    return (size.longestSide / size.shortestSide) < 1.65;
  }

  Future<void> _loadContractHistory() async {
    if (_editingHelperId == null) return;
    final list = await DbHelper.instance.getContractHistory(_editingHelperId!);
    if (mounted) {
      setState(() => _contractHistory = list);
    }
  }

  Future<void> _initData() async {
    if (widget.isCreatingNew) {
      final now = DateTime.now();
      final twoYearsLater = DateTime(now.year + 2, now.month, now.day);
      _fullNameController.text = '';
      _nameController.text = 'New Helper';
      _salaryType = SalaryType.monthly;
      _salaryController.text = '4990';
      _dailyRateController.text = (4990 / 30).toStringAsFixed(1);
      _hourlyRateController.text = '60';
      _foodController.text = '1236';
      _contractDate = now;
      _visaExpiry = twoYearsLater;
      _lastWorkDate = twoYearsLater;
      _renewalCount = 0;
      _payDay = 28;
      _annualLeaveController.text = '7';
      setState(() => _isLoading = false);
      return;
    }

    HelperProfile profile = ref.read(helperProfileProvider);
    final targetId = widget.helperId ?? profile.id;
    final data = await DbHelper.instance.getHelperById(targetId);
    if (data != null) {
      profile = HelperProfile.fromMap(data);
    }

    _editingHelperId = profile.id;
    _fullNameController.text = profile.fullName;
    _nameController.text = profile.name;
    _salaryType = (data?['salary_type'] as String?) == 'hourly'
        ? SalaryType.hourly
        : SalaryType.monthly;
    _salaryController.text = profile.monthlySalary.toStringAsFixed(0);
    _dailyRateController.text = profile.dailyRate.toStringAsFixed(1);
    final hourlyVal = (data?['hourly_rate'] as num?)?.toDouble() ?? 0.0;
    _hourlyRateController.text = hourlyVal > 0
        ? (hourlyVal % 1 == 0 ? hourlyVal.toStringAsFixed(0) : hourlyVal.toStringAsFixed(1))
        : '60';
    _foodController.text = profile.foodAllowance.toStringAsFixed(0);
    _contractDate = profile.startDate;
    _visaExpiry = DateTime.tryParse(profile.visaExpiry) ??
        DateTime(_contractDate.year + 2, _contractDate.month, _contractDate.day);
    _renewalCount = profile.renewalCount;
    _payDay = profile.payDay;
    _annualLeaveController.text = _calculateAnnualLeave(_yearsOfService).toString();
    _lastWorkDate = DateTime(
      _contractDate.year + 2,
      _contractDate.month,
      _contractDate.day,
    );

    await _loadContractHistory();

    if (mounted) {
      setState(() => _isLoading = false);
    }
  }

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
    _hourlyRateController.dispose();
    _foodController.dispose();
    _annualLeaveController.dispose();
    _unusedLeaveController.dispose();
    super.dispose();
  }

  void _scheduleAutoSave() {
    if (widget.isCreatingNew && _editingHelperId == null) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      _autoSaveProfile();
    });
  }

  void _onSalaryChanged(String value) {
    final salary = double.tryParse(value);
    if (salary != null && salary >= 0) {
      final autoDaily = salary / 30;
      _dailyRateController.text = autoDaily.toStringAsFixed(1);
    }
    _scheduleAutoSave();
  }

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
    _scheduleAutoSave();
  }

  Future<void> _renewContract(AppStrings strings) async {
    String t(String zhHant, String zhHans, String en) => switch (strings.lang) {
          AppLanguage.zhHant => zhHant,
          AppLanguage.zhHans => zhHans,
          AppLanguage.en => en,
        };

    final newContractDate = _visaExpiry;
    final newVisaExpiry = DateTime(
      newContractDate.year + 2,
      newContractDate.month,
      newContractDate.day,
    );
    final nextYearsOfService = ((_renewalCount + 1) * 2) + 1;
    final suggestedAnnualLeave = _calculateAnnualLeave(nextYearsOfService);

    SalaryType dialogSalaryType = _salaryType;
    final dialogSalaryCtrl = TextEditingController(text: _salaryController.text);
    final dialogDailyCtrl = TextEditingController(text: _dailyRateController.text);
    final dialogHourlyCtrl = TextEditingController(text: _hourlyRateController.text);
    final dialogFoodCtrl = TextEditingController(text: _foodController.text);
    final dialogLeaveCtrl = TextEditingController(text: suggestedAnnualLeave.toString());

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(t('合約續約及薪金調整', '合约续约及薪金调整', 'Contract Renewal & Pay Adjustment')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t(
                          '新合約期：${DateFormat('yyyy-MM-dd').format(newContractDate)} 至 ${DateFormat('yyyy-MM-dd').format(newVisaExpiry)}',
                          '新合约期：${DateFormat('yyyy-MM-dd').format(newContractDate)} 至 ${DateFormat('yyyy-MM-dd').format(newVisaExpiry)}',
                          'New Term: ${DateFormat('yyyy-MM-dd').format(newContractDate)} to ${DateFormat('yyyy-MM-dd').format(newVisaExpiry)}',
                        ),
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        t(
                          '續約前之舊薪金及膳食津貼將自動保存至歷史紀錄。',
                          '续约前之旧薪金及膳食津贴将自动保存至历史记录。',
                          'Previous salary and food allowance will be archived automatically.',
                        ),
                        style: const TextStyle(fontSize: 11, color: Colors.black54),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<SalaryType>(
                    segments: [
                      ButtonSegment<SalaryType>(
                        value: SalaryType.monthly,
                        label: Text(t('月薪制', '月薪制', 'Monthly')),
                      ),
                      ButtonSegment<SalaryType>(
                        value: SalaryType.hourly,
                        label: Text(t('時薪制', '时薪制', 'Hourly')),
                      ),
                    ],
                    selected: {dialogSalaryType},
                    onSelectionChanged: (sel) {
                      setDialogState(() => dialogSalaryType = sel.first);
                    },
                  ),
                ),
                const SizedBox(height: 12),
                if (dialogSalaryType == SalaryType.monthly) ...[
                  TextField(
                    controller: dialogSalaryCtrl,
                    keyboardType: TextInputType.number,
                    onChanged: (val) {
                      final s = double.tryParse(val);
                      if (s != null && s >= 0) {
                        dialogDailyCtrl.text = (s / 30).toStringAsFixed(1);
                      }
                    },
                    decoration: InputDecoration(
                      labelText: strings.monthlySalaryLabel,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: dialogDailyCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: strings.dailyRateLabel,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ] else
                  TextField(
                    controller: dialogHourlyCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: t('時薪 (HK\$)', '时薪 (HK\$)', 'Hourly Rate (HK\$)'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                const SizedBox(height: 10),
                TextField(
                  controller: dialogFoodCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: strings.foodAllowanceInputLabel,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: dialogLeaveCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: strings.annualLeaveSettingLabel,
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(strings.cancelBtn),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(t('確認續約', '确认续约', 'Confirm Renewal')),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true) {
      if (_editingHelperId != null) {
        final oldSalary = double.tryParse(_salaryController.text) ?? 4990;
        final oldDaily = double.tryParse(_dailyRateController.text) ?? (oldSalary / 30);
        final oldHourly = double.tryParse(_hourlyRateController.text) ?? 0;
        final oldFood = double.tryParse(_foodController.text) ?? 1236;
        final oldLeave = int.tryParse(_annualLeaveController.text) ?? 7;

        await DbHelper.instance.insertContractHistory({
          'helper_id': _editingHelperId!,
          'renewal_number': _renewalCount,
          'start_date': DateFormat('yyyy-MM-dd').format(_contractDate),
          'end_date': DateFormat('yyyy-MM-dd').format(_visaExpiry),
          'salary_type': _salaryType.name,
          'monthly_salary': oldSalary,
          'daily_rate': oldDaily,
          'hourly_rate': oldHourly,
          'food_allowance': oldFood,
          'annual_leave_days': oldLeave,
          'archived_at': DateFormat('yyyy-MM-dd').format(DateTime.now()),
        });
      }

      final newSalary = double.tryParse(dialogSalaryCtrl.text) ?? 4990;
      final newDaily = double.tryParse(dialogDailyCtrl.text) ?? (newSalary / 30);
      final newHourly = double.tryParse(dialogHourlyCtrl.text) ?? 0;
      final newFood = double.tryParse(dialogFoodCtrl.text) ?? 1236;
      final newLeave = int.tryParse(dialogLeaveCtrl.text) ?? suggestedAnnualLeave;

      setState(() {
        _renewalCount += 1;
        _contractDate = newContractDate;
        _visaExpiry = newVisaExpiry;
        _lastWorkDate = newVisaExpiry;
        _salaryType = dialogSalaryType;
        _salaryController.text = newSalary.toStringAsFixed(0);
        _dailyRateController.text = newDaily.toStringAsFixed(1);
        _hourlyRateController.text =
            newHourly % 1 == 0 ? newHourly.toStringAsFixed(0) : newHourly.toStringAsFixed(1);
        _foodController.text = newFood.toStringAsFixed(0);
        _annualLeaveController.text = newLeave.toString();
      });

      await _autoSaveProfile();
      await _loadContractHistory();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              strings.lang == AppLanguage.en
                  ? 'Renewed (Year $_yearsOfService)! Previous contract archived.'
                  : '已完成續約（進入第 $_yearsOfService 年），舊合約資料已保存！',
            ),
          ),
        );
      }
    }

    dialogSalaryCtrl.dispose();
    dialogDailyCtrl.dispose();
    dialogHourlyCtrl.dispose();
    dialogFoodCtrl.dispose();
    dialogLeaveCtrl.dispose();
  }

  Future<void> _deleteHistoryItem(int id) async {
    await DbHelper.instance.deleteContractHistory(id);
    await _loadContractHistory();
  }

  Future<void> _saveNewHelper(AppStrings strings) async {
    final isPro = ref.read(subscriptionProvider);
    final existingHelpers = ref.read(helperListProvider);
    if (existingHelpers.isNotEmpty && !isPro) {
      showPaywallSheet(context);
      return;
    }

    final salary = double.tryParse(_salaryController.text) ?? 4990;
    final dailyRate = double.tryParse(_dailyRateController.text) ?? (salary / 30);
    final hourlyRate = double.tryParse(_hourlyRateController.text) ?? 0;
    final food = double.tryParse(_foodController.text) ?? 1236;
    final annualLeaveDays = int.tryParse(_annualLeaveController.text) ?? 7;
    final helperName = _nameController.text.trim().isEmpty
        ? 'New Helper'
        : _nameController.text.trim();

    final newId = await ref.read(helperProfileProvider.notifier).createHelper(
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

    await DbHelper.instance.updateHelper(newId, {
      'salary_type': _salaryType.name,
      'hourly_rate': hourlyRate,
    });

    _editingHelperId = newId;

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            strings.lang == AppLanguage.en
                ? 'Added helper: $helperName'
                : '已新增僱員：$helperName',
          ),
        ),
      );
      Navigator.pop(context);
    }
  }

  Future<void> _autoSaveProfile() async {
    final salary = double.tryParse(_salaryController.text) ?? 4990;
    final dailyRate = double.tryParse(_dailyRateController.text) ?? (salary / 30);
    final hourlyRate = double.tryParse(_hourlyRateController.text) ?? 0;
    final food = double.tryParse(_foodController.text) ?? 1236;
    final annualLeaveDays = int.tryParse(_annualLeaveController.text) ?? 7;
    final helperName = _nameController.text.trim();

    await ref.read(helperProfileProvider.notifier).updateProfile(
          helperId: _editingHelperId,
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

    if (_editingHelperId != null) {
      await DbHelper.instance.updateHelper(_editingHelperId!, {
        'salary_type': _salaryType.name,
        'hourly_rate': hourlyRate,
      });
    }

    final reminderDate = DateTime(
      _visaExpiry.year,
      _visaExpiry.month - 3,
      _visaExpiry.day,
    );
    await NotificationService.instance.scheduleReminder(
      id: 9998 + (_editingHelperId ?? 0),
      title: '合約及簽證續約提醒',
      body: '$helperName 的合約及簽證將於 3 個月後（${DateFormat('yyyy-MM-dd').format(_visaExpiry)}）到期，請準備續約事宜。',
      scheduledDate: reminderDate,
    );
  }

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
    final isIphoneDuo = _resolveIsIphoneDuo(context);
    final settings = ref.watch(settingsProvider);
    final strings = AppStrings(settings.language);
    final isPro = ref.watch(subscriptionProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    String t(String zhHant, String zhHans, String en) => switch (settings.language) {
          AppLanguage.zhHant => zhHant,
          AppLanguage.zhHans => zhHans,
          AppLanguage.en => en,
        };

    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: !isIphoneDuo,
          title: Text(strings.helperProfileTitle),
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !isIphoneDuo,
        title: Text(widget.isCreatingNew ? strings.addHelperBtn : strings.helperProfileTitle),
      ),
      body: Stack(
        children: [
          Padding(
            padding: EdgeInsets.only(right: isIphoneDuo ? 50 : 0),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      strings.helperProfileSection,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    if (!widget.isCreatingNew)
                      Text(
                        strings.autoSaveHint,
                        style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.primary),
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
                                decoration: InputDecoration(
                                  labelText: strings.fullNameLabel,
                                  border: const OutlineInputBorder(),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              flex: 2,
                              child: TextField(
                                controller: _nameController,
                                onChanged: (_) => _scheduleAutoSave(),
                                decoration: InputDecoration(
                                  labelText: strings.shortNameLabel,
                                  border: const OutlineInputBorder(),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: SegmentedButton<SalaryType>(
                            segments: [
                              ButtonSegment<SalaryType>(
                                value: SalaryType.monthly,
                                label: Text(t('月薪制', '月薪制', 'Monthly')),
                                icon: const Icon(Icons.calendar_month_outlined),
                              ),
                              ButtonSegment<SalaryType>(
                                value: SalaryType.hourly,
                                label: Text(t('時薪制', '时薪制', 'Hourly')),
                                icon: const Icon(Icons.schedule_outlined),
                              ),
                            ],
                            selected: {_salaryType},
                            onSelectionChanged: (Set<SalaryType> newSelection) {
                              setState(() {
                                _salaryType = newSelection.first;
                              });
                              _scheduleAutoSave();
                            },
                          ),
                        ),
                        const SizedBox(height: 12),
                        if (_salaryType == SalaryType.monthly)
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _salaryController,
                                  keyboardType: TextInputType.number,
                                  onChanged: _onSalaryChanged,
                                  decoration: InputDecoration(
                                    labelText: strings.monthlySalaryLabel,
                                    border: const OutlineInputBorder(),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: TextField(
                                  controller: _dailyRateController,
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  onChanged: (_) => _scheduleAutoSave(),
                                  decoration: InputDecoration(
                                    labelText: strings.dailyRateLabel,
                                    border: const OutlineInputBorder(),
                                  ),
                                ),
                              ),
                            ],
                          )
                        else
                          TextField(
                            controller: _hourlyRateController,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            onChanged: (_) => _scheduleAutoSave(),
                            decoration: InputDecoration(
                              labelText: t('時薪 (HK\$)', '时薪 (HK\$)', 'Hourly Rate (HK\$)'),
                              hintText: t('例如：60', '例如：60', 'e.g. 60'),
                              border: const OutlineInputBorder(),
                            ),
                          ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _foodController,
                                keyboardType: TextInputType.number,
                                onChanged: (_) => _scheduleAutoSave(),
                                decoration: InputDecoration(
                                  labelText: strings.foodAllowanceInputLabel,
                                  border: const OutlineInputBorder(),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: DropdownButtonFormField<int>(
                                value: _payDay,
                                decoration: InputDecoration(
                                  labelText: strings.payDayLabel,
                                  border: const OutlineInputBorder(),
                                ),
                                items: List.generate(31, (i) => i + 1)
                                    .map((day) => DropdownMenuItem(
                                          value: day,
                                          child: Text(strings.payDayOption(day)),
                                        ))
                                    .toList(),
                                onChanged: (val) {
                                  if (val != null) {
                                    setState(() => _payDay = val);
                                    _scheduleAutoSave();
                                  }
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(strings.contractDateLabel),
                          subtitle: Text(DateFormat('yyyy-MM-dd').format(_contractDate)),
                          trailing: const Icon(Icons.edit_calendar),
                          onTap: () => _pickDate(
                            initialDate: _contractDate,
                            onSelected: _onContractDateSelected,
                          ),
                        ),
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(strings.visaExpiryInputLabel),
                          subtitle: Text(DateFormat('yyyy-MM-dd').format(_visaExpiry)),
                          trailing: const Icon(Icons.edit_calendar),
                          onTap: () => _pickDate(
                            initialDate: _visaExpiry,
                            onSelected: (d) {
                              setState(() => _visaExpiry = d);
                              _scheduleAutoSave();
                            },
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _annualLeaveController,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => _scheduleAutoSave(),
                          decoration: InputDecoration(
                            labelText: strings.annualLeaveSettingLabel,
                            border: const OutlineInputBorder(),
                          ),
                        ),
                        if (!widget.isCreatingNew) ...[
                          const SizedBox(height: 16),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    strings.yearsOfServiceLabel,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: isDark ? Colors.white60 : Colors.black54,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    strings.yearNumber(_yearsOfService),
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                              FilledButton.icon(
                                onPressed: () => _renewContract(strings),
                                icon: const Icon(Icons.autorenew),
                                label: Text(strings.renewBtn),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),

                // 過往合約紀錄（續約前保存之薪金及津貼）
                if (!widget.isCreatingNew && _contractHistory.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Text(
                    t('過往合約紀錄', '过往合约记录', 'Previous Contract History'),
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  ..._contractHistory.map((item) {
                    final sType = (item['salary_type'] as String?) ?? 'monthly';
                    final mSalary = (item['monthly_salary'] as num).toDouble();
                    final dRate = (item['daily_rate'] as num).toDouble();
                    final hRate = (item['hourly_rate'] as num?)?.toDouble() ?? 0.0;
                    final fAllow = (item['food_allowance'] as num).toDouble();
                    final aLeave = (item['annual_leave_days'] as int?) ?? 7;
                    final startStr = item['start_date'] as String;
                    final endStr = item['end_date'] as String;
                    final renewalNum = (item['renewal_number'] as int?) ?? 0;

                    final termLabel = renewalNum == 0
                        ? t('首份合約', '首份合约', 'Initial Contract')
                        : t('第 $renewalNum 次續約', '第 $renewalNum 次续约', 'Renewal #$renewalNum');

                    final salaryText = sType == 'hourly'
                        ? t('時薪 HK\$ ${hRate.toStringAsFixed(1)}', '时薪 HK\$ ${hRate.toStringAsFixed(1)}', 'Hourly HK\$ ${hRate.toStringAsFixed(1)}')
                        : t(
                            '月薪 HK\$ ${mSalary.toStringAsFixed(0)}（日薪 HK\$ ${dRate.toStringAsFixed(1)}）',
                            '月薪 HK\$ ${mSalary.toStringAsFixed(0)}（日薪 HK\$ ${dRate.toStringAsFixed(1)}）',
                            'Monthly HK\$ ${mSalary.toStringAsFixed(0)} (Daily HK\$ ${dRate.toStringAsFixed(1)})',
                          );

                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor:
                              Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
                          child: Icon(
                            Icons.history_edu,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                        title: Text(
                          '$termLabel ($startStr ~ $endStr)',
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            '$salaryText\n${t('膳食津貼', '膳食津贴', 'Food Allowance')}: HK\$ ${fAllow.toStringAsFixed(0)} · ${t('年假', '年假', 'Annual Leave')}: $aLeave ${t('日', '日', 'days')}',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        isThreeLine: true,
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline, color: Colors.red, size: 20),
                          onPressed: () => _deleteHistoryItem(item['id'] as int),
                        ),
                      ),
                    );
                  }),
                ],

                const SizedBox(height: 16),

                if (widget.isCreatingNew && !isIphoneDuo)
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: FilledButton.icon(
                      onPressed: () => _saveNewHelper(strings),
                      icon: const Icon(Icons.save),
                      label: Text(strings.saveNewHelperBtn),
                    ),
                  )
                else if (!widget.isCreatingNew) ...[
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.red,
                        side: const BorderSide(color: Colors.red),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: () {
                        if (!isPro) {
                          showPaywallSheet(context);
                          return;
                        }
                        setState(() {
                          _showTerminateCalculator = !_showTerminateCalculator;
                        });
                      },
                      icon: Icon(_showTerminateCalculator ? Icons.expand_less : Icons.cancel_outlined),
                      label: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_showTerminateCalculator ? strings.collapseTerminateBtn : strings.terminateContractBtn),
                          if (!isPro) ...[
                            const SizedBox(width: 8),
                            const ProBadge(),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (_showTerminateCalculator) ...[
                    const SizedBox(height: 20),
                    Text(
                      strings.settlementCalcTitle,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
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
                              title: Text(strings.lastWorkingDayLabel),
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
                              decoration: InputDecoration(
                                labelText: strings.unusedAnnualLeaveLabel,
                                border: const OutlineInputBorder(),
                              ),
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton(
                                onPressed: _calculateSettlement,
                                child: Text(strings.calcSettlementBtn),
                              ),
                            ),
                            if (_totalSettlement != null) ...[
                              const Divider(height: 24),
                              _resultRow(strings.proRataPayLabel, _proRataPay!),
                              _resultRow(strings.unusedLeaveCashLabel, _leavePay!),
                              const SizedBox(height: 6),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    strings.totalSettlementLabel,
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                  ),
                                  Text(
                                    'HK\$ ${_totalSettlement!.toStringAsFixed(1)}',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 18,
                                      color: Theme.of(context).colorScheme.primary,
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
                ],
              ],
            ),
          ),
          if (isIphoneDuo)
            Positioned(
              right: 8,
              bottom: widget.isCreatingNew ? 256 : 320,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: LiquidGlassContainer(
                      config: const LiquidGlassConfig(
                        effect: CNGlassEffect.regular,
                        shape: CNGlassEffectShape.circle,
                        interactive: true,
                      ),
                      child: SizedBox(
                        width: 52,
                        height: 52,
                        child: Icon(
                          Icons.arrow_back_ios_new_rounded,
                          color: isDark ? Colors.white : Colors.black87,
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                  if (widget.isCreatingNew) ...[
                    const SizedBox(height: 12),
                    GestureDetector(
                      onTap: () => _saveNewHelper(strings),
                      child: LiquidGlassContainer(
                        config: const LiquidGlassConfig(
                          effect: CNGlassEffect.regular,
                          shape: CNGlassEffectShape.circle,
                          interactive: true,
                        ),
                        child: SizedBox(
                          width: 52,
                          height: 52,
                          child: Icon(
                            Icons.save_rounded,
                            color: isDark ? Colors.white : Colors.black87,
                            size: 24,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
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
