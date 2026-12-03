import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/db_helper.dart';

class HelperProfile {
  final String name;
  final double monthlySalary;
  final double foodAllowance;
  final String visaExpiry;
  final DateTime startDate;

  const HelperProfile({
    required this.name,
    required this.monthlySalary,
    required this.foodAllowance,
    required this.visaExpiry,
    required this.startDate,
  });

  factory HelperProfile.defaultProfile() {
    return HelperProfile(
      name: 'Maria',
      monthlySalary: 4990,
      foodAllowance: 1236,
      visaExpiry: '2027-06-15',
      startDate: DateTime(2024, 6, 15),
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
      state = HelperProfile(
        name: data['name'] as String,
        monthlySalary: (data['monthly_salary'] as num).toDouble(),
        foodAllowance: (data['food_allowance'] as num).toDouble(),
        visaExpiry: (data['visa_expiry'] as String?) ?? '2027-06-15',
        startDate: DateTime.tryParse(data['start_date'] as String) ?? DateTime(2024, 6, 15),
      );
    }
  }

  Future<void> updateProfile({
    required String name,
    required double monthlySalary,
    required double foodAllowance,
    required String visaExpiry,
  }) async {
    await DbHelper.instance.saveFirstHelper({
      'name': name,
      'start_date': state.startDate.toIso8601String().split('T').first,
      'monthly_salary': monthlySalary,
      'food_allowance': foodAllowance,
      'rest_day_of_week': DateTime.sunday,
      'visa_expiry': visaExpiry,
    });

    state = HelperProfile(
      name: name,
      monthlySalary: monthlySalary,
      foodAllowance: foodAllowance,
      visaExpiry: visaExpiry,
      startDate: state.startDate,
    );
  }
}

final helperProfileProvider =
    NotifierProvider<HelperProfileNotifier, HelperProfile>(
  HelperProfileNotifier.new,
);