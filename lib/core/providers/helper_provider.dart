import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/db_helper.dart';

class HelperProfile {
  final String fullName;
  final String name;
  final double monthlySalary;
  final double dailyRate;
  final double foodAllowance;
  final String visaExpiry;
  final DateTime startDate;
  final int annualLeaveDays;
  final int renewalCount;
  final int payDay;

  const HelperProfile({
    required this.fullName,
    required this.name,
    required this.monthlySalary,
    required this.dailyRate,
    required this.foodAllowance,
    required this.visaExpiry,
    required this.startDate,
    required this.annualLeaveDays,
    required this.renewalCount,
    required this.payDay,
  });

  factory HelperProfile.defaultProfile() {
    return HelperProfile(
      fullName: '',
      name: 'Maria',
      monthlySalary: 4990,
      dailyRate: 4990 / 30,
      foodAllowance: 1236,
      visaExpiry: '2026-06-15',
      startDate: DateTime(2024, 6, 15),
      annualLeaveDays: 7,
      renewalCount: 0,
      payDay: 28,
    );
  }
}

class HelperProfileNotifier extends Notifier<HelperProfile> {
  @override
  HelperProfile build() {
    _loadFromDb();
    return HelperProfile.defaultProfile();
  }

  Future<void> _loadFromDb() async {
    final data = await DbHelper.instance.getFirstHelper();
    if (data != null) {
      final salary = (data['monthly_salary'] as num).toDouble();
      state = HelperProfile(
        fullName: (data['full_name'] as String?) ?? '',
        name: data['name'] as String,
        monthlySalary: salary,
        dailyRate: (data['daily_rate'] as num?)?.toDouble() ?? (salary / 30),
        foodAllowance: (data['food_allowance'] as num).toDouble(),
        visaExpiry: (data['visa_expiry'] as String?) ?? '2026-06-15',
        startDate: DateTime.tryParse(data['start_date'] as String) ?? DateTime(2024, 6, 15),
        annualLeaveDays: (data['annual_leave_days'] as int?) ?? 7,
        renewalCount: (data['renewal_count'] as int?) ?? 0,
        payDay: (data['pay_day'] as int?) ?? 28,
      );
    }
  }

  Future<void> updateProfile({
    required String fullName,
    required String name,
    required double monthlySalary,
    required double dailyRate,
    required double foodAllowance,
    required DateTime startDate,
    required String visaExpiry,
    required int annualLeaveDays,
    required int renewalCount,
    required int payDay,
  }) async {
    await DbHelper.instance.saveFirstHelper({
      'full_name': fullName,
      'name': name,
      'start_date': startDate.toIso8601String().split('T').first,
      'monthly_salary': monthlySalary,
      'daily_rate': dailyRate,
      'food_allowance': foodAllowance,
      'rest_day_of_week': DateTime.sunday,
      'visa_expiry': visaExpiry,
      'annual_leave_days': annualLeaveDays,
      'renewal_count': renewalCount,
      'pay_day': payDay,
    });

    state = HelperProfile(
      fullName: fullName,
      name: name,
      monthlySalary: monthlySalary,
      dailyRate: dailyRate,
      foodAllowance: foodAllowance,
      visaExpiry: visaExpiry,
      startDate: startDate,
      annualLeaveDays: annualLeaveDays,
      renewalCount: renewalCount,
      payDay: payDay,
    );
  }
}

final helperProfileProvider =
    NotifierProvider<HelperProfileNotifier, HelperProfile>(
  HelperProfileNotifier.new,
);
