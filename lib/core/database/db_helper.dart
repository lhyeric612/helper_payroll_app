import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../services/family_share_service.dart';

class DbHelper {
  static final DbHelper instance = DbHelper._init();
  static Database? _database;

  DbHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('helper_payroll.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(
      path,
      version: 11,
      onCreate: _createDB,
      onUpgrade: _upgradeDB,
    );
  }

  Future<void> _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE helpers (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        full_name TEXT DEFAULT '',
        name TEXT NOT NULL,
        start_date TEXT NOT NULL,
        salary_type TEXT DEFAULT 'monthly',
        monthly_salary REAL NOT NULL,
        daily_rate REAL DEFAULT 166.3,
        hourly_rate REAL DEFAULT 0,
        food_allowance REAL NOT NULL,
        rest_day_of_week INTEGER NOT NULL,
        visa_expiry TEXT,
        annual_leave_days INTEGER DEFAULT 7,
        renewal_count INTEGER DEFAULT 0,
        pay_day INTEGER DEFAULT 28
      )
    ''');

    await db.execute('''
      CREATE TABLE leave_records (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        helper_id INTEGER NOT NULL,
        date TEXT NOT NULL,
        type TEXT NOT NULL,
        is_compensated INTEGER DEFAULT 0,
        compensated_date TEXT,
        deadline_date TEXT,
        note TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE payroll_records (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        helper_id INTEGER NOT NULL,
        pay_month TEXT NOT NULL,
        base_salary REAL NOT NULL,
        food_allowance REAL NOT NULL,
        overtime_pay REAL DEFAULT 0,
        unpaid_leave_days REAL DEFAULT 0,
        unpaid_leave_deduction REAL DEFAULT 0,
        bonus REAL DEFAULT 0,
        deduction REAL DEFAULT 0,
        net_pay REAL NOT NULL,
        is_paid INTEGER DEFAULT 0,
        paid_date TEXT,
        signature_data TEXT,
        payment_method TEXT DEFAULT 'FPS'
      )
    ''');

    await db.execute('''
      CREATE TABLE contract_history (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        helper_id INTEGER NOT NULL,
        renewal_number INTEGER DEFAULT 0,
        start_date TEXT NOT NULL,
        end_date TEXT NOT NULL,
        salary_type TEXT DEFAULT 'monthly',
        monthly_salary REAL NOT NULL,
        daily_rate REAL NOT NULL,
        hourly_rate REAL DEFAULT 0,
        food_allowance REAL NOT NULL,
        annual_leave_days INTEGER DEFAULT 7,
        archived_at TEXT NOT NULL
      )
    ''');
  }

  Future<void> _upgradeDB(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute("ALTER TABLE helpers ADD COLUMN full_name TEXT DEFAULT ''");
      await db.execute("ALTER TABLE helpers ADD COLUMN hourly_rate REAL DEFAULT 20.8");
    }
    if (oldVersion < 3) {
      await db.execute("ALTER TABLE helpers ADD COLUMN daily_rate REAL DEFAULT 166.3");
    }
    if (oldVersion < 4) {
      await db.execute("ALTER TABLE payroll_records ADD COLUMN overtime_pay REAL DEFAULT 0");
    }
    if (oldVersion < 5) {
      await db.execute("ALTER TABLE helpers ADD COLUMN annual_leave_days INTEGER DEFAULT 7");
      await db.execute("ALTER TABLE helpers ADD COLUMN renewal_count INTEGER DEFAULT 0");
    }
    if (oldVersion < 6) {
      await db.execute("ALTER TABLE payroll_records ADD COLUMN unpaid_leave_days REAL DEFAULT 0");
      await db.execute("ALTER TABLE payroll_records ADD COLUMN unpaid_leave_deduction REAL DEFAULT 0");
    }
    if (oldVersion < 7) {
      await db.execute("ALTER TABLE helpers ADD COLUMN pay_day INTEGER DEFAULT 28");
    }
    if (oldVersion < 8) {
      await db.execute("ALTER TABLE payroll_records ADD COLUMN signature_data TEXT");
    }
    if (oldVersion < 9) {
      await db.execute("ALTER TABLE payroll_records ADD COLUMN payment_method TEXT DEFAULT 'FPS'");
    }
    if (oldVersion < 10) {
      await db.execute("ALTER TABLE helpers ADD COLUMN salary_type TEXT DEFAULT 'monthly'");
      try {
        await db.execute("ALTER TABLE helpers ADD COLUMN hourly_rate REAL DEFAULT 0");
      } catch (_) {
        // Ignore if hourly_rate already exists from v2 upgrade
      }
    }
    if (oldVersion < 11) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS contract_history (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          helper_id INTEGER NOT NULL,
          renewal_number INTEGER DEFAULT 0,
          start_date TEXT NOT NULL,
          end_date TEXT NOT NULL,
          salary_type TEXT DEFAULT 'monthly',
          monthly_salary REAL NOT NULL,
          daily_rate REAL NOT NULL,
          hourly_rate REAL DEFAULT 0,
          food_allowance REAL NOT NULL,
          annual_leave_days INTEGER DEFAULT 7,
          archived_at TEXT NOT NULL
        )
      ''');
    }
  }

  Future<int> insertHelper(Map<String, dynamic> row) async {
    final db = await instance.database;
    final id = await db.insert('helpers', row);
    FamilyShareService.scheduleAutoPush();
    return id;
  }

  Future<List<Map<String, dynamic>>> getHelpers() async {
    final db = await instance.database;
    return await db.query('helpers', orderBy: 'id ASC');
  }

  Future<Map<String, dynamic>?> getHelperById(int id) async {
    final db = await instance.database;
    final res = await db.query('helpers', where: 'id = ?', whereArgs: [id], limit: 1);
    if (res.isNotEmpty) return res.first;
    return null;
  }

  Future<int> updateHelper(int id, Map<String, dynamic> row) async {
    final db = await instance.database;
    final count = await db.update('helpers', row, where: 'id = ?', whereArgs: [id]);
    FamilyShareService.scheduleAutoPush();
    return count;
  }

  Future<int> deleteHelper(int id) async {
    final db = await instance.database;
    final histories = await db.query(
      'contract_history',
      columns: ['id'],
      where: 'helper_id = ?',
      whereArgs: [id],
    );
    await db.delete('contract_history', where: 'helper_id = ?', whereArgs: [id]);
    final count = await db.delete('helpers', where: 'id = ?', whereArgs: [id]);
    for (final h in histories) {
      FamilyShareService.deleteRemoteDoc('contract_history', h['id'] as int);
    }
    FamilyShareService.deleteRemoteDoc('helpers', id);
    FamilyShareService.scheduleAutoPush();
    return count;
  }

  Future<int> insertContractHistory(Map<String, dynamic> row) async {
    final db = await instance.database;
    final id = await db.insert('contract_history', row);
    FamilyShareService.scheduleAutoPush();
    return id;
  }

  Future<List<Map<String, dynamic>>> getContractHistory(int helperId) async {
    final db = await instance.database;
    return await db.query(
      'contract_history',
      where: 'helper_id = ?',
      whereArgs: [helperId],
      orderBy: 'id DESC',
    );
  }

  Future<int> deleteContractHistory(int id) async {
    final db = await instance.database;
    final count = await db.delete('contract_history', where: 'id = ?', whereArgs: [id]);
    FamilyShareService.deleteRemoteDoc('contract_history', id);
    FamilyShareService.scheduleAutoPush();
    return count;
  }

  Future<int> insertLeaveRecord(Map<String, dynamic> row) async {
    final db = await instance.database;
    final id = await db.insert('leave_records', row);
    FamilyShareService.scheduleAutoPush();
    return id;
  }

  /// 從 assets/holidays.json 讀取並自動匯入香港法定勞工假期（防重複）
  Future<void> importStatutoryHolidays(int helperId) async {
    final db = await instance.database;
    final String jsonString = await rootBundle.loadString('assets/holidays.json');
    final Map<String, dynamic> holidays = json.decode(jsonString) as Map<String, dynamic>;
    bool insertedAny = false;

    for (final entry in holidays.entries) {
      final existing = await db.query(
        'leave_records',
        where: 'helper_id = ? AND date = ? AND type = ?',
        whereArgs: [helperId, entry.key, 'STATUTORY'],
        limit: 1,
      );
      if (existing.isEmpty) {
        await db.insert('leave_records', {
          'helper_id': helperId,
          'date': entry.key,
          'type': 'STATUTORY',
          'is_compensated': 1,
          'note': entry.value.toString(),
        });
        insertedAny = true;
      }
    }
    if (insertedAny) {
      FamilyShareService.scheduleAutoPush();
    }
  }

  /// 讀取所有假期紀錄（用於日曆標記顯示）
  Future<List<Map<String, dynamic>>> getAllLeaveRecords(int helperId) async {
    final db = await instance.database;
    return await db.query(
      'leave_records',
      where: 'helper_id = ?',
      whereArgs: [helperId],
      orderBy: 'date DESC, id DESC',
    );
  }

  /// 查詢未來 N 天內將會放假的紀錄 (排除 OT 與 WORK_ON_HOLIDAY)
  Future<List<Map<String, dynamic>>> getUpcomingLeaves(int helperId, int daysAhead) async {
    if (daysAhead <= 0) return [];
    final db = await instance.database;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrowStr = today.add(const Duration(days: 1)).toIso8601String().split('T').first;
    final endStr = today.add(Duration(days: daysAhead)).toIso8601String().split('T').first;

    final res = await db.query(
      'leave_records',
      where: 'helper_id = ? AND date >= ? AND date <= ? AND type NOT IN (?, ?)',
      whereArgs: [helperId, tomorrowStr, endStr, 'OT', 'WORK_ON_HOLIDAY'],
      orderBy: 'date ASC',
    );

    final compRes = await db.query(
      'leave_records',
      where: 'helper_id = ? AND type = ? AND is_compensated = 1 AND compensated_date >= ? AND compensated_date <= ?',
      whereArgs: [helperId, 'WORK_ON_HOLIDAY', tomorrowStr, endStr],
      orderBy: 'compensated_date ASC',
    );

    final List<Map<String, dynamic>> combined = List<Map<String, dynamic>>.from(res);
    for (final item in compRes) {
      combined.add({
        'id': item['id'],
        'date': item['compensated_date'],
        'type': 'COMPENSATED',
        'note': '補回 ${item['date']} 假期',
      });
    }
    combined.sort((a, b) => (a['date'] as String).compareTo(b['date'] as String));
    return combined;
  }

  /// 刪除指定假期紀錄
  Future<int> deleteLeaveRecord(int id) async {
    final db = await instance.database;
    final count = await db.delete(
      'leave_records',
      where: 'id = ?',
      whereArgs: [id],
    );
    FamilyShareService.deleteRemoteDoc('leave_records', id);
    FamilyShareService.scheduleAutoPush();
    return count;
  }

  Future<List<Map<String, dynamic>>> getPendingCompensations(int helperId) async {
    final db = await instance.database;
    return await db.query(
      'leave_records',
      where: 'helper_id = ? AND type = ? AND is_compensated = 0',
      whereArgs: [helperId, 'WORK_ON_HOLIDAY'],
      orderBy: 'deadline_date ASC',
    );
  }

  /// 計算指定年份已放的年假日數
  Future<int> getUsedAnnualLeaveCount(int helperId, int year) async {
    final db = await instance.database;
    final res = await db.query(
      'leave_records',
      where: 'helper_id = ? AND type = ? AND date LIKE ?',
      whereArgs: [helperId, 'ANNUAL', '$year-%'],
    );
    return res.length;
  }

  /// 計算指定月份已登記的無薪假日數 (payMonth 格式: 'yyyy-MM')
  Future<int> getUnpaidLeaveCountByMonth(int helperId, String payMonth) async {
    final db = await instance.database;
    final res = await db.query(
      'leave_records',
      where: 'helper_id = ? AND type = ? AND date LIKE ?',
      whereArgs: [helperId, 'UNPAID', '$payMonth-%'],
    );
    return res.length;
  }

  /// 計算指定月份已登記的加班 (OT) 日數，支援半日 (0.5) 與全日 (1.0) (payMonth 格式: 'yyyy-MM')
  Future<double> getOvertimeCountByMonth(int helperId, String payMonth) async {
    final db = await instance.database;
    final res = await db.query(
      'leave_records',
      where: 'helper_id = ? AND type = ? AND date LIKE ?',
      whereArgs: [helperId, 'OT', '$payMonth-%'],
    );
    double total = 0.0;
    for (final row in res) {
      final note = (row['note'] as String?) ?? '';
      if (note.startsWith('[HALF_DAY]')) {
        total += 0.5;
      } else {
        total += 1.0;
      }
    }
    return total;
  }

  Future<int> insertPayroll(Map<String, dynamic> row) async {
    final db = await instance.database;
    final id = await db.insert('payroll_records', row);
    FamilyShareService.scheduleAutoPush();
    return id;
  }

  Future<Map<String, dynamic>?> getFirstHelper() async {
    final db = await instance.database;
    final res = await db.query('helpers', limit: 1);
    if (res.isNotEmpty) return res.first;
    return null;
  }

  Future<void> saveFirstHelper(Map<String, dynamic> row) async {
    final db = await instance.database;
    final existing = await getFirstHelper();
    if (existing == null) {
      await db.insert('helpers', row);
    } else {
      await db.update(
        'helpers',
        row,
        where: 'id = ?',
        whereArgs: [existing['id']],
      );
    }
    FamilyShareService.scheduleAutoPush();
  }

  Future<int> markLeaveCompensated(int id, String compensatedDate) async {
    final db = await instance.database;
    final count = await db.update(
      'leave_records',
      {
        'is_compensated': 1,
        'compensated_date': compensatedDate,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    FamilyShareService.scheduleAutoPush();
    return count;
  }

  Future<List<Map<String, dynamic>>> getPayrollHistory(int helperId) async {
    final db = await instance.database;
    return await db.query(
      'payroll_records',
      where: 'helper_id = ?',
      whereArgs: [helperId],
      orderBy: 'pay_month DESC, id DESC',
    );
  }

  Future<Map<String, dynamic>?> getPayrollByMonth(int helperId, String payMonth) async {
    final db = await instance.database;
    final res = await db.query(
      'payroll_records',
      where: 'helper_id = ? AND pay_month = ?',
      whereArgs: [helperId, payMonth],
      limit: 1,
    );
    if (res.isNotEmpty) return res.first;
    return null;
  }

  Future<int> updatePayroll(int id, Map<String, dynamic> row) async {
    final db = await instance.database;
    final count = await db.update(
      'payroll_records',
      row,
      where: 'id = ?',
      whereArgs: [id],
    );
    FamilyShareService.scheduleAutoPush();
    return count;
  }

  Future<int> deletePayroll(int id) async {
    final db = await instance.database;
    final count = await db.delete(
      'payroll_records',
      where: 'id = ?',
      whereArgs: [id],
    );
    FamilyShareService.deleteRemoteDoc('payroll_records', id);
    FamilyShareService.scheduleAutoPush();
    return count;
  }

  Future<void> closeDatabase() async {
    final db = _database;
    if (db != null) {
      await db.close();
      _database = null;
    }
  }

  Future<List> getAllHelpers() async {
    final db = await database;
    return await db.query('helpers', orderBy: 'id ASC');
  }
}
