import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/db_helper.dart';

class HelperProfile {
  final int id;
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
    required this.id,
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
      id: 1,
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

  factory HelperProfile.fromMap(Map<String, dynamic> data) {
    final salary = (data['monthly_salary'] as num).toDouble();
    return HelperProfile(
      id: data['id'] as int,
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

class HelperListNotifier extends Notifier<List<HelperProfile>> {
  @override
  List<HelperProfile> build() {
    refresh();
    return const [];
  }

  Future<void> refresh() async {
    try {
      final rows = await DbHelper.instance.getAllHelpers();
      state = rows
          .map((row) => HelperProfile.fromMap(Map<String, dynamic>.from(row)))
          .toList();
    } catch (_) {
      final first = await DbHelper.instance.getFirstHelper();
      state = first != null ? [HelperProfile.fromMap(first)] : const [];
    }
  }
}

final helperListProvider =
    NotifierProvider<HelperListNotifier, List<HelperProfile>>(
  HelperListNotifier.new,
);

class HelperProfileNotifier extends Notifier<HelperProfile> {
  @override
  HelperProfile build() {
    _loadFromDb();
    return HelperProfile.defaultProfile();
  }

  Future<void> _loadFromDb() async {
    final data = await DbHelper.instance.getFirstHelper();
    if (data != null) {
      state = HelperProfile.fromMap(data);
    }
    await ref.read(helperListProvider.notifier).refresh();
  }

  Future<void> switchHelper(int helperId) async {
    final data = await DbHelper.instance.getHelperById(helperId);
    if (data != null) {
      state = HelperProfile.fromMap(data);
    }
  }

  Future<int> createHelper({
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
    final newId = await DbHelper.instance.insertHelper({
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
      id: newId,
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
    await ref.read(helperListProvider.notifier).refresh();
    return newId;
  }

  Future<void> updateProfile({
    int? helperId,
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
    final targetId = helperId ?? state.id;
    final row = {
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
    };

    final existing = await DbHelper.instance.getHelperById(targetId);
    if (existing == null) {
      await DbHelper.instance.saveFirstHelper(row);
    } else {
      await DbHelper.instance.updateHelper(targetId, row);
    }

    if (targetId == state.id) {
      state = HelperProfile(
        id: targetId,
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
    await ref.read(helperListProvider.notifier).refresh();
  }

  Future<void> deleteHelper(int helperId) async {
    await DbHelper.instance.deleteHelper(helperId);
    await ref.read(helperListProvider.notifier).refresh();

    if (state.id == helperId) {
      final remaining = ref.read(helperListProvider);
      if (remaining.isNotEmpty) {
        state = remaining.first;
      } else {
        state = HelperProfile.defaultProfile();
      }
    }
  }
}

final helperProfileProvider =
    NotifierProvider<HelperProfileNotifier, HelperProfile>(
  HelperProfileNotifier.new,
);

class LeaveDataVersionNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void notifyChanged() => state++;
}

final leaveDataVersionProvider =
    NotifierProvider<LeaveDataVersionNotifier, int>(
  LeaveDataVersionNotifier.new,
);
