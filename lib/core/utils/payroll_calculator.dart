class PayrollCalculator {
  /// 根據入職日期計算當前合約年度應享有的有薪年假 (Annual Leave)
  /// 香港《僱傭條例》：第1-2年 7日，第3年起每年加1日，上限14日
  static int getAnnualLeaveEntitlement(DateTime startDate, DateTime targetDate) {
    int years = targetDate.year - startDate.year;
    if (targetDate.month < startDate.month ||
        (targetDate.month == startDate.month && targetDate.day < startDate.day)) {
      years--;
    }
    if (years < 2) return 7;
    int days = 7 + (years - 1);
    return days > 14 ? 14 : days;
  }

  /// 計算「勞工假」補假最後限期 (必須在該假日前後 60 日內補放)
  static DateTime getStatutoryHolidayDeadline(DateTime holidayDate) {
    return holidayDate.add(const Duration(days: 60));
  }

  /// 計算「休息日」補假最後限期 (必須在原定休息日後 30 日內補放)
  static DateTime getRestDayDeadline(DateTime restDayDate) {
    return restDayDate.add(const Duration(days: 30));
  }

  /// 計算單日工資 (用於 Pro-rata 結算或未放年假折現)
  /// 傳統做法：(月薪 + 膳食津貼) / 當月總日數 或 / 30 (視乎合約/雙方習慣，結算通常用平均日薪)
  static double calculateDailyRate({
    required double monthlySalary,
    required double foodAllowance,
    int daysInMonth = 30,
  }) {
    return (monthlySalary + foodAllowance) / daysInMonth;
  }

  /// 計算終止合約 / 約滿按比例工資 (Pro-rata)
  static double calculateProRataSalary({
    required double monthlySalary,
    required double foodAllowance,
    required int workedDays,
    required int totalDaysInMonth,
  }) {
    final dailyRate = (monthlySalary + foodAllowance) / totalDaysInMonth;
    return double.parse((dailyRate * workedDays).toStringAsFixed(1));
  }
}