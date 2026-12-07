import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum AppLanguage { zhHant, zhHans, en }

class AppSettings {
  final AppLanguage language;
  final double textScale;
  final Color themeColor;
  final bool isDarkMode;
  final int leaveReminderDays; // 0 = 無提醒, 1 = 明天, 3 = 未來3天, 5 = 未來5天

  const AppSettings({
    required this.language,
    required this.textScale,
    required this.themeColor,
    required this.isDarkMode,
    required this.leaveReminderDays,
  });

  factory AppSettings.defaults() {
    return const AppSettings(
      language: AppLanguage.zhHant,
      textScale: 1.0,
      themeColor: Colors.teal,
      isDarkMode: false,
      leaveReminderDays: 3,
    );
  }

  AppSettings copyWith({
    AppLanguage? language,
    double? textScale,
    Color? themeColor,
    bool? isDarkMode,
    int? leaveReminderDays,
  }) {
    return AppSettings(
      language: language ?? this.language,
      textScale: textScale ?? this.textScale,
      themeColor: themeColor ?? this.themeColor,
      isDarkMode: isDarkMode ?? this.isDarkMode,
      leaveReminderDays: leaveReminderDays ?? this.leaveReminderDays,
    );
  }
}

class SettingsNotifier extends Notifier<AppSettings> {
  @override
  AppSettings build() {
    return AppSettings.defaults();
  }

  void setLanguage(AppLanguage lang) {
    state = state.copyWith(language: lang);
  }

  void setTextScale(double scale) {
    state = state.copyWith(textScale: scale);
  }

  void setThemeColor(Color color) {
    state = state.copyWith(themeColor: color);
  }

  void toggleDarkMode(bool value) {
    state = state.copyWith(isDarkMode: value);
  }

  void setLeaveReminderDays(int days) {
    state = state.copyWith(leaveReminderDays: days);
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(
  SettingsNotifier.new,
);

/// 多語言文字對照表 (繁體 / 簡體 / 英文)
class AppStrings {
  final AppLanguage lang;
  const AppStrings(this.lang);

  // Navigation
  String get navDashboard => switch (lang) {
        AppLanguage.zhHant => '總覽',
        AppLanguage.zhHans => '总览',
        AppLanguage.en => 'Home',
      };

  String get navCalendar => switch (lang) {
        AppLanguage.zhHant => '月曆',
        AppLanguage.zhHans => '月历',
        AppLanguage.en => 'Calendar',
      };

  String get navPayroll => switch (lang) {
        AppLanguage.zhHant => '計糧',
        AppLanguage.zhHans => '计薪',
        AppLanguage.en => 'Payroll',
      };

  String get navSettings => switch (lang) {
        AppLanguage.zhHant => '設定',
        AppLanguage.zhHans => '设置',
        AppLanguage.en => 'Settings',
      };

  // Settings Screen
  String get settingsTitle => switch (lang) {
        AppLanguage.zhHant => '設定',
        AppLanguage.zhHans => '设置',
        AppLanguage.en => 'Settings',
      };

  String get manageHelper => switch (lang) {
        AppLanguage.zhHant => '管理僱員',
        AppLanguage.zhHans => '管理雇员',
        AppLanguage.en => 'Manage Helper',
      };

  String get manageHelperSub => switch (lang) {
        AppLanguage.zhHant => '新增、更改僱員資料及終止合約',
        AppLanguage.zhHans => '新增、修改雇员资料及终止合约',
        AppLanguage.en => 'Add, edit helper profile & terminate contract',
      };

  String get languageLabel => switch (lang) {
        AppLanguage.zhHant => '語言設定',
        AppLanguage.zhHans => '语言设置',
        AppLanguage.en => 'Language',
      };

  String get textSizeLabel => switch (lang) {
        AppLanguage.zhHant => '文字大小',
        AppLanguage.zhHans => '文字大小',
        AppLanguage.en => 'Text Size',
      };

  String get sizeSmall => switch (lang) {
        AppLanguage.zhHant => '細',
        AppLanguage.zhHans => '小',
        AppLanguage.en => 'Small',
      };

  String get sizeNormal => switch (lang) {
        AppLanguage.zhHant => '標準',
        AppLanguage.zhHans => '标准',
        AppLanguage.en => 'Normal',
      };

  String get sizeLarge => switch (lang) {
        AppLanguage.zhHant => '大',
        AppLanguage.zhHans => '大',
        AppLanguage.en => 'Large',
      };

  String get sizeExtraLarge => switch (lang) {
        AppLanguage.zhHant => '特大',
        AppLanguage.zhHans => '特大',
        AppLanguage.en => 'Extra Large',
      };

  String get themeColorLabel => switch (lang) {
        AppLanguage.zhHant => '主題顏色',
        AppLanguage.zhHans => '主题颜色',
        AppLanguage.en => 'Theme Color',
      };

  String get darkModeLabel => switch (lang) {
        AppLanguage.zhHant => '夜間模式',
        AppLanguage.zhHans => '夜间模式',
        AppLanguage.en => 'Dark Mode',
      };

  String get leaveReminderLabel => switch (lang) {
        AppLanguage.zhHant => '放假提醒',
        AppLanguage.zhHans => '放假提醒',
        AppLanguage.en => 'Leave Reminder',
      };

  String get reminderNone => switch (lang) {
        AppLanguage.zhHant => '無提醒',
        AppLanguage.zhHans => '无提醒',
        AppLanguage.en => 'Off',
      };

  String get reminderTomorrow => switch (lang) {
        AppLanguage.zhHant => '明天放假提醒',
        AppLanguage.zhHans => '明天放假提醒',
        AppLanguage.en => 'Tomorrow',
      };

  String reminderDays(int days) => switch (lang) {
        AppLanguage.zhHant => '未來 $days 天放假提醒',
        AppLanguage.zhHans => '未来 $days 天放假提醒',
        AppLanguage.en => 'Next $days Days',
      };

  String get backupLabel => switch (lang) {
        AppLanguage.zhHant => '雲端備份與還原',
        AppLanguage.zhHans => '云端备份与还原',
        AppLanguage.en => 'Cloud Backup & Restore',
      };

  String backupPlatformSub(String provider) => switch (lang) {
        AppLanguage.zhHant => '$provider 備份與還原',
        AppLanguage.zhHans => '$provider 备份与还原',
        AppLanguage.en => '$provider Backup & Restore',
      };

  // Dashboard Screen
  String get dashboardTitle => switch (lang) {
        AppLanguage.zhHant => '總覽',
        AppLanguage.zhHans => '总览',
        AppLanguage.en => 'Dashboard',
      };

  String helperLabel(String name) => switch (lang) {
        AppLanguage.zhHant => '僱員：$name',
        AppLanguage.zhHans => '雇员：$name',
        AppLanguage.en => 'Helper: $name',
      };

  String get daysToPayday => switch (lang) {
        AppLanguage.zhHant => '距離出糧日',
        AppLanguage.zhHans => '距离发薪日',
        AppLanguage.en => 'To Payday',
      };

  String get annualLeaveTotal => switch (lang) {
        AppLanguage.zhHant => '本年度年假',
        AppLanguage.zhHans => '本年度年假',
        AppLanguage.en => 'Annual Leave',
      };

  String get annualLeaveRemaining => switch (lang) {
        AppLanguage.zhHant => '淨餘年假',
        AppLanguage.zhHans => '剩余年假',
        AppLanguage.en => 'Remaining',
      };

  String daysUnit(int count) => switch (lang) {
        AppLanguage.zhHant => '$count 日',
        AppLanguage.zhHans => '$count 天',
        AppLanguage.en => '$count d',
      };

  String get quickActions => switch (lang) {
        AppLanguage.zhHant => '快捷操作',
        AppLanguage.zhHans => '快捷操作',
        AppLanguage.en => 'Quick Actions',
      };

  String get calcPayrollNow => switch (lang) {
        AppLanguage.zhHant => '立即計糧',
        AppLanguage.zhHans => '立即计薪',
        AppLanguage.en => 'Calculate Payroll',
      };

  String get logLeave => switch (lang) {
        AppLanguage.zhHant => '登記假期',
        AppLanguage.zhHans => '登记假期',
        AppLanguage.en => 'Log Leave',
      };

  String get leaveRemindersTitle => switch (lang) {
        AppLanguage.zhHant => '放假提醒',
        AppLanguage.zhHans => '放假提醒',
        AppLanguage.en => 'Leave Reminders',
      };

  String get noUpcomingLeaves => switch (lang) {
        AppLanguage.zhHant => '暫無即將到來的假期',
        AppLanguage.zhHans => '暂无即将到来的假期',
        AppLanguage.en => 'No upcoming leaves',
      };

  String get tomorrowBadge => switch (lang) {
        AppLanguage.zhHant => '明天放假',
        AppLanguage.zhHans => '明天放假',
        AppLanguage.en => 'Tomorrow',
      };

  String daysLaterBadge(int days) => switch (lang) {
        AppLanguage.zhHant => '$days 日後',
        AppLanguage.zhHans => '$days 天后',
        AppLanguage.en => 'In $days d',
      };

  String get alertsTitle => switch (lang) {
        AppLanguage.zhHant => '待處理提醒',
        AppLanguage.zhHans => '待处理提醒',
        AppLanguage.en => 'Alerts',
      };

  String itemsCount(int count) => switch (lang) {
        AppLanguage.zhHant => '$count 項',
        AppLanguage.zhHans => '$count 项',
        AppLanguage.en => '$count items',
      };

  String get allGood => switch (lang) {
        AppLanguage.zhHant => '一切正常',
        AppLanguage.zhHans => '一切正常',
        AppLanguage.en => 'All Good',
      };

  String get noPendingCompensations => switch (lang) {
        AppLanguage.zhHant => '暫無未補放的勞工假或休息日',
        AppLanguage.zhHans => '暂无未补放的劳工假或休息日',
        AppLanguage.en => 'No pending statutory holidays or rest days',
      };

  String leaveTypeLabel(String type) => switch (type) {
        'ANNUAL' => switch (lang) {
            AppLanguage.zhHant => '有薪年假',
            AppLanguage.zhHans => '带薪年假',
            AppLanguage.en => 'Annual Leave',
          },
        'SICK' => switch (lang) {
            AppLanguage.zhHant => '病假',
            AppLanguage.zhHans => '病假',
            AppLanguage.en => 'Sick Leave',
          },
        'UNPAID' => switch (lang) {
            AppLanguage.zhHant => '無薪假',
            AppLanguage.zhHans => '无薪假',
            AppLanguage.en => 'Unpaid Leave',
          },
        'OT' => switch (lang) {
            AppLanguage.zhHant => '加班 (OT)',
            AppLanguage.zhHans => '加班 (OT)',
            AppLanguage.en => 'Overtime (OT)',
          },
        'COMPENSATED' => switch (lang) {
            AppLanguage.zhHant => '補假日',
            AppLanguage.zhHans => '补假日',
            AppLanguage.en => 'Compensated',
          },
        'STATUTORY' => switch (lang) {
            AppLanguage.zhHant => '勞工假',
            AppLanguage.zhHans => '劳工假',
            AppLanguage.en => 'Statutory Holiday',
          },
        'WORK_ON_HOLIDAY' => switch (lang) {
            AppLanguage.zhHant => '待補假',
            AppLanguage.zhHans => '待补假',
            AppLanguage.en => 'Pending Comp.',
          },
        'REST_DAY' => switch (lang) {
            AppLanguage.zhHant => '休息日',
            AppLanguage.zhHans => '休息日',
            AppLanguage.en => 'Rest Day',
          },
        _ => type,
      };

  // Calendar Screen
  String get calendarTitle => switch (lang) {
        AppLanguage.zhHant => '月曆',
        AppLanguage.zhHans => '月历',
        AppLanguage.en => 'Calendar',
      };

  String get tagAnnual => switch (lang) {
        AppLanguage.zhHant => '年假',
        AppLanguage.zhHans => '年假',
        AppLanguage.en => 'Annual',
      };

  String get tagSick => switch (lang) {
        AppLanguage.zhHant => '病假',
        AppLanguage.zhHans => '病假',
        AppLanguage.en => 'Sick',
      };

  String get tagUnpaid => switch (lang) {
        AppLanguage.zhHant => '無薪假',
        AppLanguage.zhHans => '无薪假',
        AppLanguage.en => 'Unpaid',
      };

  String get tagOt => switch (lang) {
        AppLanguage.zhHant => 'OT日',
        AppLanguage.zhHans => 'OT日',
        AppLanguage.en => 'OT',
      };

  String get tagCompensated => switch (lang) {
        AppLanguage.zhHant => '補假日',
        AppLanguage.zhHans => '补假日',
        AppLanguage.en => 'Comp.',
      };

  String get tagStatutory => switch (lang) {
        AppLanguage.zhHant => '勞工假',
        AppLanguage.zhHans => '劳工假',
        AppLanguage.en => 'Statutory',
      };

  String get tagPendingComp => switch (lang) {
        AppLanguage.zhHant => '待補假',
        AppLanguage.zhHans => '待补假',
        AppLanguage.en => 'Pending',
      };

  String dateRecordsTitle(String date) => switch (lang) {
        AppLanguage.zhHant => '$date 紀錄',
        AppLanguage.zhHans => '$date 记录',
        AppLanguage.en => '$date Records',
      };

  String get noRecordsForDate => switch (lang) {
        AppLanguage.zhHant => '當日暫無紀錄',
        AppLanguage.zhHans => '当日暂无记录',
        AppLanguage.en => 'No records for this date',
      };

  String get addLeaveOrOtBtn => switch (lang) {
        AppLanguage.zhHant => '登記假期 / OT',
        AppLanguage.zhHans => '登记假期 / OT',
        AppLanguage.en => 'Log Leave / OT',
      };

  String get selectRecordType => switch (lang) {
        AppLanguage.zhHant => '選擇登記項目',
        AppLanguage.zhHans => '选择登记项目',
        AppLanguage.en => 'Select Record Type',
      };

  String get noteOptional => switch (lang) {
        AppLanguage.zhHant => '備註 (選填)',
        AppLanguage.zhHans => '备注 (选填)',
        AppLanguage.en => 'Note (Optional)',
      };

  // Payroll Screen
  String get payrollTitle => switch (lang) {
        AppLanguage.zhHant => '計糧',
        AppLanguage.zhHans => '计薪',
        AppLanguage.en => 'Payroll',
      };

  String get basicSalary => switch (lang) {
        AppLanguage.zhHant => '基本月薪',
        AppLanguage.zhHans => '基本月薪',
        AppLanguage.en => 'Basic Salary',
      };

  String get foodAllowance => switch (lang) {
        AppLanguage.zhHant => '膳食津貼',
        AppLanguage.zhHans => '膳食津贴',
        AppLanguage.en => 'Food Allowance',
      };

  String get overtimeDays => switch (lang) {
        AppLanguage.zhHant => '加班日數',
        AppLanguage.zhHans => '加班天数',
        AppLanguage.en => 'OT Days',
      };

  String get overtimePay => switch (lang) {
        AppLanguage.zhHant => '加班 (HK\$)',
        AppLanguage.zhHans => '加班 (HK\$)',
        AppLanguage.en => 'OT Pay (HK\$)',
      };

  String get unpaidDays => switch (lang) {
        AppLanguage.zhHant => '無薪假日數',
        AppLanguage.zhHans => '无薪假天数',
        AppLanguage.en => 'Unpaid Days',
      };

  String get unpaidDeduction => switch (lang) {
        AppLanguage.zhHant => '無薪假扣款 (HK\$)',
        AppLanguage.zhHans => '无薪假扣款 (HK\$)',
        AppLanguage.en => 'Unpaid Ded. (HK\$)',
      };

  String get bonusLabel => switch (lang) {
        AppLanguage.zhHant => '花紅 / 補水 (HK\$)',
        AppLanguage.zhHans => '奖金 / 补贴 (HK\$)',
        AppLanguage.en => 'Bonus (HK\$)',
      };

  String get deductionLabel => switch (lang) {
        AppLanguage.zhHant => '扣款 (HK\$)',
        AppLanguage.zhHans => '扣款 (HK\$)',
        AppLanguage.en => 'Deduction (HK\$)',
      };

  String get netPayLabel => switch (lang) {
        AppLanguage.zhHant => '實發金額',
        AppLanguage.zhHans => '实发金额',
        AppLanguage.en => 'Net Pay',
      };

  String get paymentMethodsLabel => switch (lang) {
        AppLanguage.zhHant => '付款方式 (可多選)',
        AppLanguage.zhHans => '付款方式 (可多选)',
        AppLanguage.en => 'Payment Methods (Multi-select)',
      };

  String paymentAutoBalance(String method) => switch (lang) {
        AppLanguage.zhHant => '$method 金額 (自動計算餘額)',
        AppLanguage.zhHans => '$method 金额 (自动计算余额)',
        AppLanguage.en => '$method Amount (Auto Balance)',
      };

  String paymentAmount(String method) => switch (lang) {
        AppLanguage.zhHant => '$method 金額 (HK\$)',
        AppLanguage.zhHans => '$method 金额 (HK\$)',
        AppLanguage.en => '$method Amount (HK\$)',
      };

  String get previewBtn => switch (lang) {
        AppLanguage.zhHant => '預覽',
        AppLanguage.zhHans => '预览',
        AppLanguage.en => 'Preview',
      };

  String get payrollHistoryTitle => switch (lang) {
        AppLanguage.zhHant => '過往出糧紀錄',
        AppLanguage.zhHans => '过往发薪记录',
        AppLanguage.en => 'Payroll History',
      };

  String get noPayrollHistory => switch (lang) {
        AppLanguage.zhHant => '暫無出糧紀錄',
        AppLanguage.zhHans => '暂无发薪记录',
        AppLanguage.en => 'No payroll records yet',
      };

  String get noPayrollHistorySub => switch (lang) {
        AppLanguage.zhHant => '儲存出糧紀錄後會顯示於此',
        AppLanguage.zhHans => '保存发薪记录后会显示于此',
        AppLanguage.en => 'Saved records will appear here',
      };

  String payslipTitle(String month) => switch (lang) {
        AppLanguage.zhHant => '$month 糧單',
        AppLanguage.zhHans => '$month 薪资单',
        AppLanguage.en => '$month Payslip',
      };

  String paidDateLabel(String date) => switch (lang) {
        AppLanguage.zhHant => '出糧日期：$date',
        AppLanguage.zhHans => '发薪日期：$date',
        AppLanguage.en => 'Paid Date: $date',
      };

  String localizePaymentString(String raw) {
    if (lang == AppLanguage.en) {
      return raw.replaceAll('八達通', 'Octopus');
    }
    return raw.replaceAll('Octopus', '八達通');
  }

  // Payslip Preview Screen
  String get payslipPreviewTitle => switch (lang) {
        AppLanguage.zhHant => '糧單預覽',
        AppLanguage.zhHans => '薪资单预览',
        AppLanguage.en => 'Payslip Preview',
      };

  String get officialPayslip => switch (lang) {
        AppLanguage.zhHant => '電子糧單 OFFICIAL PAYSLIP',
        AppLanguage.zhHans => '电子薪资单 OFFICIAL PAYSLIP',
        AppLanguage.en => 'OFFICIAL PAYSLIP',
      };

  String get employeeNameLabel => switch (lang) {
        AppLanguage.zhHant => '僱員姓名',
        AppLanguage.zhHans => '雇员姓名',
        AppLanguage.en => 'Employee',
      };

  String get payMonthLabel => switch (lang) {
        AppLanguage.zhHant => '支薪月份',
        AppLanguage.zhHans => '发薪月份',
        AppLanguage.en => 'Month',
      };

  String get paymentMethodLabel => switch (lang) {
        AppLanguage.zhHant => '付款方式',
        AppLanguage.zhHans => '付款方式',
        AppLanguage.en => 'Payment',
      };

  String get overtimePayLabel => switch (lang) {
        AppLanguage.zhHant => '加班費',
        AppLanguage.zhHans => '加班费',
        AppLanguage.en => 'Overtime Pay',
      };

  String get bonusItemLabel => switch (lang) {
        AppLanguage.zhHant => '額外津貼/補水',
        AppLanguage.zhHans => '额外津贴/补贴',
        AppLanguage.en => 'Bonus',
      };

  String get unpaidLeaveItemLabel => switch (lang) {
        AppLanguage.zhHant => '無薪假扣款',
        AppLanguage.zhHans => '无薪假扣款',
        AppLanguage.en => 'Unpaid Leave',
      };

  String get deductionItemLabel => switch (lang) {
        AppLanguage.zhHant => '扣減項目',
        AppLanguage.zhHans => '扣减项目',
        AppLanguage.en => 'Deduction',
      };

  String get employeeSignatureLabel => switch (lang) {
        AppLanguage.zhHant => '僱員確認簽署：',
        AppLanguage.zhHans => '雇员确认签署：',
        AppLanguage.en => 'Employee Signature: ',
      };

  String get tapToSign => switch (lang) {
        AppLanguage.zhHant => '點擊此處簽名',
        AppLanguage.zhHans => '点击此处签名',
        AppLanguage.en => 'Tap to sign',
      };

  String get notSigned => switch (lang) {
        AppLanguage.zhHant => '未簽名',
        AppLanguage.zhHans => '未签名',
        AppLanguage.en => 'Not signed',
      };

  String get signRequiredHint => switch (lang) {
        AppLanguage.zhHant => '請先請僱員點擊上方簽名區簽名，方可儲存出糧紀錄',
        AppLanguage.zhHans => '请先请雇员点击上方签名区签名，方可保存发薪记录',
        AppLanguage.en => 'Please ask the employee to sign above before saving',
      };

  String get savePayrollBtn => switch (lang) {
        AppLanguage.zhHant => '儲存本月出糧紀錄',
        AppLanguage.zhHans => '保存本月发薪记录',
        AppLanguage.en => 'Save Payroll Record',
      };

  String get sharePayslipBtn => switch (lang) {
        AppLanguage.zhHant => 'WhatsApp / 分享糧單圖片',
        AppLanguage.zhHans => 'WhatsApp / 分享薪资单图片',
        AppLanguage.en => 'WhatsApp / Share Payslip',
      };

  String get eSignTitle => switch (lang) {
        AppLanguage.zhHant => '僱員電子簽名',
        AppLanguage.zhHans => '雇员电子签名',
        AppLanguage.en => 'Employee E-Sign',
      };

  String get eSignHint => switch (lang) {
        AppLanguage.zhHant => '請於下方白色區域簽名',
        AppLanguage.zhHans => '请于下方白色区域签名',
        AppLanguage.en => 'Please sign in the white area below',
      };

  String get clearBtn => switch (lang) {
        AppLanguage.zhHant => '清除',
        AppLanguage.zhHans => '清除',
        AppLanguage.en => 'Clear',
      };

  String get cancelBtn => switch (lang) {
        AppLanguage.zhHant => '取消',
        AppLanguage.zhHans => '取消',
        AppLanguage.en => 'Cancel',
      };

  String get confirmBtn => switch (lang) {
        AppLanguage.zhHant => '確認',
        AppLanguage.zhHans => '确认',
        AppLanguage.en => 'Confirm',
      };

  // Helper List & Manage Helper Screen
  String get manageHelpersTitle => switch (lang) {
        AppLanguage.zhHant => '管理僱員',
        AppLanguage.zhHans => '管理雇员',
        AppLanguage.en => 'Manage Helpers',
      };

  String get addHelperBtn => switch (lang) {
        AppLanguage.zhHant => '新增僱員',
        AppLanguage.zhHans => '新增雇员',
        AppLanguage.en => 'Add Helper',
      };

  String get helperProfileTitle => switch (lang) {
        AppLanguage.zhHant => '僱員資料',
        AppLanguage.zhHans => '雇员资料',
        AppLanguage.en => 'Helper Profile',
      };

  String get helperProfileSection => switch (lang) {
        AppLanguage.zhHant => '僱員檔案設定',
        AppLanguage.zhHans => '雇员档案设置',
        AppLanguage.en => 'Helper Profile',
      };

  String get autoSaveHint => switch (lang) {
        AppLanguage.zhHant => '更改後自動儲存',
        AppLanguage.zhHans => '更改后自动保存',
        AppLanguage.en => 'Auto-saved',
      };

  String get fullNameLabel => switch (lang) {
        AppLanguage.zhHant => '全名',
        AppLanguage.zhHans => '全名',
        AppLanguage.en => 'Full Name',
      };

  String get shortNameLabel => switch (lang) {
        AppLanguage.zhHant => '稱呼',
        AppLanguage.zhHans => '称呼',
        AppLanguage.en => 'Name',
      };

  String get monthlySalaryLabel => switch (lang) {
        AppLanguage.zhHant => '月薪 (HK\$)',
        AppLanguage.zhHans => '月薪 (HK\$)',
        AppLanguage.en => 'Monthly Salary (HK\$)',
      };

  String get dailyRateLabel => switch (lang) {
        AppLanguage.zhHant => '日薪 (HK\$)',
        AppLanguage.zhHans => '日薪 (HK\$)',
        AppLanguage.en => 'Daily Rate (HK\$)',
      };

  String get foodAllowanceInputLabel => switch (lang) {
        AppLanguage.zhHant => '膳食津貼 (HK\$)',
        AppLanguage.zhHans => '膳食津贴 (HK\$)',
        AppLanguage.en => 'Food Allowance (HK\$)',
      };

  String get payDayLabel => switch (lang) {
        AppLanguage.zhHant => '出糧日',
        AppLanguage.zhHans => '发薪日',
        AppLanguage.en => 'Pay Day',
      };

  String payDayOption(int day) => switch (lang) {
        AppLanguage.zhHant => '每月 $day 日',
        AppLanguage.zhHans => '每月 $day 日',
        AppLanguage.en => 'Day $day',
      };

  String get contractDateLabel => switch (lang) {
        AppLanguage.zhHant => '簽約日期',
        AppLanguage.zhHans => '签约日期',
        AppLanguage.en => 'Contract Date',
      };

  String get visaExpiryInputLabel => switch (lang) {
        AppLanguage.zhHant => '簽證到期日',
        AppLanguage.zhHans => '签证到期日',
        AppLanguage.en => 'Visa Expiry',
      };

  String get annualLeaveSettingLabel => switch (lang) {
        AppLanguage.zhHant => '年假設定',
        AppLanguage.zhHans => '年假设置',
        AppLanguage.en => 'Annual Leave (Days)',
      };

  String get yearsOfServiceLabel => switch (lang) {
        AppLanguage.zhHant => '工作年期',
        AppLanguage.zhHans => '工作年期',
        AppLanguage.en => 'Years of Service',
      };

  String yearNumber(int year) => switch (lang) {
        AppLanguage.zhHant => '第 $year 年',
        AppLanguage.zhHans => '第 $year 年',
        AppLanguage.en => 'Year $year',
      };

  String get renewBtn => switch (lang) {
        AppLanguage.zhHant => '續約',
        AppLanguage.zhHans => '续约',
        AppLanguage.en => 'Renew',
      };

  String get saveNewHelperBtn => switch (lang) {
        AppLanguage.zhHant => '儲存新僱員',
        AppLanguage.zhHans => '保存新雇员',
        AppLanguage.en => 'Save New Helper',
      };

  String get terminateContractBtn => switch (lang) {
        AppLanguage.zhHant => '終止合約',
        AppLanguage.zhHans => '终止合约',
        AppLanguage.en => 'Terminate Contract',
      };

  String get collapseTerminateBtn => switch (lang) {
        AppLanguage.zhHant => '收起終止合約計算機',
        AppLanguage.zhHans => '收起终止合约计算器',
        AppLanguage.en => 'Hide Termination Calculator',
      };

  String get settlementCalcTitle => switch (lang) {
        AppLanguage.zhHant => '終止合約 / 約滿結算計算機',
        AppLanguage.zhHans => '终止合约 / 约满结算计算器',
        AppLanguage.en => 'Termination / Settlement Calculator',
      };

  String get lastWorkingDayLabel => switch (lang) {
        AppLanguage.zhHant => '最後工作日',
        AppLanguage.zhHans => '最后工作日',
        AppLanguage.en => 'Last Working Day',
      };

  String get unusedAnnualLeaveLabel => switch (lang) {
        AppLanguage.zhHant => '未放有薪年假日數',
        AppLanguage.zhHans => '未放带薪年假天数',
        AppLanguage.en => 'Unused Annual Leave (Days)',
      };

  String get calcSettlementBtn => switch (lang) {
        AppLanguage.zhHant => '計算結算金額',
        AppLanguage.zhHans => '计算结算金额',
        AppLanguage.en => 'Calculate Settlement',
      };

  String get proRataPayLabel => switch (lang) {
        AppLanguage.zhHant => '按比例工資 (Pro-rata)',
        AppLanguage.zhHans => '按比例工资 (Pro-rata)',
        AppLanguage.en => 'Pro-rata Salary',
      };

  String get unusedLeaveCashLabel => switch (lang) {
        AppLanguage.zhHant => '未放年假折現',
        AppLanguage.zhHans => '未放年假折现',
        AppLanguage.en => 'Unused Leave Pay',
      };

  String get totalSettlementLabel => switch (lang) {
        AppLanguage.zhHant => '預計結算總額',
        AppLanguage.zhHans => '预计结算总额',
        AppLanguage.en => 'Estimated Total',
      };

  String get activeBadge => switch (lang) {
        AppLanguage.zhHant => '使用中',
        AppLanguage.zhHans => '使用中',
        AppLanguage.en => 'Active',
      };

  String visaExpiryLabel(String date) => switch (lang) {
        AppLanguage.zhHant => '簽證到期：$date',
        AppLanguage.zhHans => '签证到期：$date',
        AppLanguage.en => 'Visa Expiry: $date',
      };

  String get noHelpersHint => switch (lang) {
        AppLanguage.zhHant => '暫無僱員資料，請點擊右下角新增',
        AppLanguage.zhHans => '暂无雇员资料，请点击右下角新增',
        AppLanguage.en => 'No helpers yet, tap bottom right to add',
      };

  String get keepOneHelperMsg => switch (lang) {
        AppLanguage.zhHant => '至少需保留一名僱員檔案',
        AppLanguage.zhHans => '至少需保留一名雇员档案',
        AppLanguage.en => 'At least one helper profile is required',
      };

  String get deleteHelperTitle => switch (lang) {
        AppLanguage.zhHant => '刪除僱員檔案',
        AppLanguage.zhHans => '删除雇员档案',
        AppLanguage.en => 'Delete Helper Profile',
      };

  String deleteHelperConfirm(String name) => switch (lang) {
        AppLanguage.zhHant => '確定要刪除「$name」的檔案嗎？',
        AppLanguage.zhHans => '确定要删除「$name」的档案吗？',
        AppLanguage.en => 'Are you sure you want to delete "$name"?',
      };

  String get deleteBtn => switch (lang) {
        AppLanguage.zhHant => '刪除',
        AppLanguage.zhHans => '删除',
        AppLanguage.en => 'Delete',
      };

  String switchedHelperMsg(String name) => switch (lang) {
        AppLanguage.zhHant => '已切換至僱員：$name',
        AppLanguage.zhHans => '已切换至雇员：$name',
        AppLanguage.en => 'Switched to helper: $name',
      };
}
